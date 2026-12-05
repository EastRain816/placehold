import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../kakao_map_view.dart';
import '../location_search.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

class PickedLocation {
  final double lat;
  final double lng;
  final String address;
  const PickedLocation(this.lat, this.lng, this.address);
}

/// 지도에서 위치 고르기 (디자인에 없는 화면 — 디자인 토큰과 컴포넌트를 그대로 사용)
///
/// 지도를 움직이면 가운데 핀 위치가 장소의 중심이 된다.
/// 지도 타일은 API 키가 필요 없는 OpenStreetMap을 쓴다(인터넷 필요).
class MapPickerScreen extends StatefulWidget {
  final double lat;
  final double lng;
  final int radius;
  const MapPickerScreen({
    super.key,
    required this.lat,
    required this.lng,
    required this.radius,
  });

  static Future<PickedLocation?> open(
    BuildContext context, {
    required double lat,
    required double lng,
    required int radius,
  }) => Navigator.of(context).push<PickedLocation>(
    MaterialPageRoute(
      builder: (_) => MapPickerScreen(lat: lat, lng: lng, radius: radius),
    ),
  );

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final map = MapController(); // OSM 대체 지도용
  final kakao = KakaoMapController(); // Kakao 지도용
  final search = TextEditingController();
  late LatLng center = LatLng(widget.lat, widget.lng);
  String address = '';
  bool resolving = false;
  List<LocationResult> results = [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _resolveAddress();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// 지도가 멈추면 0.4초 뒤 가운데 좌표의 주소를 찾는다
  void _scheduleResolve() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _resolveAddress);
  }

  int _resolveSeq = 0;

  /// 가장 마지막 요청의 결과만 반영한다. 오류가 나도 "찾는 중" 상태는 반드시 풀린다.
  Future<void> _resolveAddress() async {
    final seq = ++_resolveSeq;
    final c = center;
    setState(() => resolving = true);
    String? a;
    try {
      a = await LocationSearch.reverse(c.latitude, c.longitude);
    } catch (_) {
      a = null;
    }
    if (!mounted || seq != _resolveSeq) return;
    setState(() {
      address = a ?? '';
      resolving = false;
    });
  }

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    final r = await LocationSearch.search(
      q,
      nearLat: center.latitude,
      nearLng: center.longitude,
    );
    if (!mounted) return;
    if (r.isEmpty) return toast(context, '"$q" 위치를 찾지 못했어요');
    if (r.length == 1) return _moveTo(r.first);
    setState(() => results = r);
  }

  void _moveTo(LocationResult r) {
    final p = LatLng(r.lat, r.lng);
    setState(() {
      results = [];
      center = p;
      address = r.name == r.address ? r.address : '${r.address} ${r.name}';
    });
    _moveMaps(p);
  }

  Future<void> _goToCurrent() async {
    final loc = await Native.currentLocation();
    if (!mounted) return;
    if (loc == null) return toast(context, '현재 위치를 가져오지 못했어요');
    final p = LatLng(loc.lat, loc.lng);
    setState(() => center = p);
    _moveMaps(p);
    _scheduleResolve();
  }

  /// 지금 보이는 지도(Kakao 또는 OSM)를 해당 좌표로 옮긴다
  void _moveMaps(LatLng p) {
    kakao.moveTo(p.latitude, p.longitude);
    try {
      map.move(p, 17);
    } catch (_) {
      // OSM 지도가 화면에 없으면(Kakao 사용 중) 무시
    }
  }

  /// Kakao 지도가 멈췄을 때: 가운데 좌표를 받아 주소를 찾는다
  /// Kakao 지도가 멈췄을 때. 사용자가 직접 끌거나 확대한 경우에만 새 위치로 보고 주소를 찾는다.
  /// (크기 변화로 지도가 스스로 가운데를 다시 맞춘 경우는 무시해야 반복이 생기지 않는다)
  void _onKakaoIdle(double lat, double lng, bool byUser) {
    if (!byUser) return;
    final p = LatLng(lat, lng);
    if ((p.latitude - center.latitude).abs() < 1e-7 &&
        (p.longitude - center.longitude).abs() < 1e-7) {
      return;
    }
    setState(() => center = p);
    _scheduleResolve();
  }

  Widget _osmMap() => Stack(
    alignment: Alignment.center,
    children: [
      FlutterMap(
        mapController: map,
        options: MapOptions(
          initialCenter: center,
          initialZoom: 17,
          minZoom: 5,
          maxZoom: 19,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          ),
          onPositionChanged: (camera, hasGesture) {
            if (hasGesture) setState(() => center = camera.center);
          },
          onMapEvent: (e) {
            if (e is MapEventMoveEnd || e is MapEventFlingAnimationEnd) {
              _scheduleResolve();
            }
          },
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'kr.ac.handong.placehold',
          ),
          CircleLayer(
            circles: [
              CircleMarker(
                point: center,
                radius: widget.radius.toDouble(),
                useRadiusInMeter: true,
                color: AppColors.primary.withValues(alpha: 0.12),
                borderColor: AppColors.primary,
                borderStrokeWidth: 1.5,
              ),
            ],
          ),
          // OpenStreetMap 타일 이용 조건: 출처 표기 필수
          SimpleAttributionWidget(
            source: Text(
              'OpenStreetMap contributors',
              style: AppText.w(
                10,
                AppText.regular,
                color: AppColors.textSecondary,
              ),
            ),
            backgroundColor: AppColors.surface.withValues(alpha: 0.8),
          ),
        ],
      ),
      // 가운데 고정 핀 (디자인의 Center 점) — Kakao 지도는 지도 안에서 직접 그린다
      IgnorePointer(child: icon('map_center', size: 22)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            NavBar(
              title: '지도에서 선택',
              leadingIcon: 'close',
              onLeading: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
              child: InputField(
                controller: search,
                hint: '장소 이름이나 주소로 이동',
                prefix: icon('search', size: 20),
                onSubmitted: _search,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: KakaoMapView(
                          lat: widget.lat,
                          lng: widget.lng,
                          radius: widget.radius,
                          interactive: true,
                          controller: kakao,
                          onIdle: _onKakaoIdle,
                          // Kakao 지도를 쓸 수 없으면 OpenStreetMap으로 대체
                          fallback: _osmMap(),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        top: 12,
                        child: Material(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _goToCurrent,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Text(
                                '현재 위치',
                                style: AppText.w(
                                  13,
                                  AppText.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (results.isNotEmpty)
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 12,
                          child: _ResultList(results: results, onPick: _moveTo),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 주소 길이(1줄/2줄)에 따라 이 영역 높이가 바뀌면 지도 크기가 바뀌고,
                  // 지도가 다시 가운데를 맞추며 주소를 또 찾는 반복(떨림)이 생긴다 → 높이를 2줄로 고정한다.
                  Container(
                    height: 46,
                    alignment: Alignment.centerLeft,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      resolving
                          ? '주소 찾는 중…'
                          : (address.isEmpty ? '주소를 찾지 못했어요' : address),
                      style: AppText.w(
                        15,
                        AppText.medium,
                        color: resolving
                            ? AppColors.textTertiary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  PrimaryButton(
                    label: '이 위치로 설정',
                    onTap: () => Navigator.pop(
                      context,
                      PickedLocation(
                        center.latitude,
                        center.longitude,
                        address,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 주소 검색 결과 목록 (여러 개일 때 고르게 한다)
class _ResultList extends StatelessWidget {
  final List<LocationResult> results;
  final ValueChanged<LocationResult> onPick;
  const _ResultList({required this.results, required this.onPick});

  @override
  Widget build(BuildContext context) => Material(
    elevation: 4,
    shadowColor: Colors.black26,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 300),
      child: SingleChildScrollView(
        child: CardGroup(
          children: [
            for (final r in results)
              ListRow(
                title: r.name,
                subtitle: r.subtitle.isEmpty ? null : r.subtitle,
                chevron: false,
                onTap: () => onPick(r),
              ),
          ],
        ),
      ),
    ),
  );
}
