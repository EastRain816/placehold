import 'dart:convert';

import 'package:http/http.dart' as http;

import 'native.dart';

/// 검색 결과 한 건
class LocationResult {
  final String name; // 장소 이름 (예: 한동대학교). 주소 검색 결과면 주소와 같다
  final String address; // 표시용 주소 (도로명 우선)
  final double lat;
  final double lng;
  final String? category; // 예: "교육,학문 > 학교 > 대학교"
  final int? distanceM; // 기준 좌표를 줬을 때만

  const LocationResult({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    this.category,
    this.distanceM,
  });

  /// 목록에 보여 줄 보조 설명: "주소 · 350m"
  String get subtitle => [
        if (address.isNotEmpty && address != name) address,
        if (distanceM != null) distanceM! >= 1000 ? '${(distanceM! / 1000).toStringAsFixed(1)}km' : '${distanceM}m',
      ].join(' · ');
}

/// 장소 검색·주소 변환.
///
/// - Kakao Local API 키가 있으면 Kakao를 쓴다 (가게·건물 이름 검색 가능).
/// - 키가 없거나 네트워크·API 오류가 나면 기기 내장 Android Geocoder(Kotlin GeocoderHelper)로 자동 전환한다.
///
/// 키는 코드에 넣지 않고 빌드할 때 넣는다:
///   flutter run --dart-define=KAKAO_REST_KEY=발급받은_REST_API_키
class LocationSearch {
  static const _key = String.fromEnvironment('KAKAO_REST_KEY');
  static const _host = 'dapi.kakao.com';
  static const _timeout = Duration(seconds: 6);

  static bool get kakaoEnabled => _key.isNotEmpty;

  /// 화면에 "검색 출처"를 보여 줄 때 쓴다
  static String get providerLabel => kakaoEnabled ? 'Kakao' : '기기 내장 검색';

  static Future<Map<String, dynamic>> _get(String path, Map<String, String> params) async {
    final res = await http
        .get(Uri.https(_host, path, params), headers: {'Authorization': 'KakaoAK $_key'})
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw KakaoException(res.statusCode, utf8.decode(res.bodyBytes));
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  static int? _int(Object? v) => v == null || v == '' ? null : int.tryParse(v.toString());

  static LocationResult _fromPlace(Map d) => LocationResult(
        name: d['place_name'] as String,
        address: (d['road_address_name'] as String?)?.isNotEmpty == true
            ? d['road_address_name'] as String
            : d['address_name'] as String,
        lat: double.parse(d['y'] as String),
        lng: double.parse(d['x'] as String),
        category: d['category_name'] as String?,
        distanceM: _int(d['distance']),
      );

  /// 이름·주소로 검색. near를 주면 가까운 결과에 거리 정보가 붙는다.
  static Future<List<LocationResult>> search(String query, {double? nearLat, double? nearLng}) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    if (kakaoEnabled) {
      try {
        // 1) 키워드(장소 이름) 검색
        final kw = await _get('/v2/local/search/keyword.json', {
          'query': q,
          'size': '10',
          if (nearLat != null && nearLng != null) ...{'y': '$nearLat', 'x': '$nearLng'},
        });
        final places = (kw['documents'] as List).map((e) => _fromPlace(e as Map)).toList();
        if (places.isNotEmpty) return places;

        // 2) 장소가 없으면 주소로 다시 검색 ("포항시 북구 흥해읍 한동로 558" 같은 입력)
        final ad = await _get('/v2/local/search/address.json', {'query': q, 'size': '10'});
        return (ad['documents'] as List).map((e) {
          final d = e as Map;
          final road = d['road_address'] as Map?;
          final addr = (road?['address_name'] as String?) ?? d['address_name'] as String;
          return LocationResult(
            name: (road?['building_name'] as String?)?.isNotEmpty == true ? road!['building_name'] as String : addr,
            address: addr,
            lat: double.parse(d['y'] as String),
            lng: double.parse(d['x'] as String),
          );
        }).toList();
      } catch (_) {
        // 아래 기기 내장 검색으로 넘어간다
      }
    }
    final r = await Native.searchAddress(q).timeout(const Duration(seconds: 8), onTimeout: () => <Map>[]);
    return r
        .map((m) => LocationResult(
              name: m['address'] as String,
              address: m['address'] as String,
              lat: (m['lat'] as num).toDouble(),
              lng: (m['lng'] as num).toDouble(),
            ))
        .toList();
  }

  /// 좌표 → 주소. 건물 이름이 있으면 뒤에 붙인다 (예: "경북 포항시 북구 흥해읍 한동로 558 한동대학교")
  static Future<String?> reverse(double lat, double lng) async {
    if (kakaoEnabled) {
      try {
        final res = await _get('/v2/local/geo/coord2address.json', {'x': '$lng', 'y': '$lat'});
        final docs = res['documents'] as List;
        if (docs.isNotEmpty) {
          final d = docs.first as Map;
          final road = d['road_address'] as Map?;
          if (road != null) {
            final building = road['building_name'] as String? ?? '';
            return [road['address_name'] as String, if (building.isNotEmpty) building].join(' ');
          }
          final jibun = d['address'] as Map?;
          if (jibun != null) return jibun['address_name'] as String;
        }
      } catch (_) {
        // 아래 기기 내장 검색으로 넘어간다
      }
    }
    // 기기 내장 Geocoder는 응답이 끝없이 늦을 수 있어 시간 제한을 둔다
    return Native.reverseGeocode(lat, lng).timeout(const Duration(seconds: 8), onTimeout: () => null);
  }
}

class KakaoException implements Exception {
  final int status;
  final String body;
  KakaoException(this.status, this.body);
  @override
  String toString() => 'Kakao API $status: $body';
}
