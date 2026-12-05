import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../kakao_map_view.dart';
import '../location_search.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'app_picker_screen.dart';
import 'map_picker_screen.dart';

/// 07 장소 추가
///
/// 위치는 기본으로 현재 GPS 위치를 쓰고, 검색창에 장소명·주소를 입력하면 Kakao Local API로 찾는다
/// (키가 없으면 기기 내장 Geocoder). 지도에서 직접 고를 수도 있다.
class PlaceAddScreen extends StatefulWidget {
  const PlaceAddScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const PlaceAddScreen(), fullscreenDialog: true);

  @override
  State<PlaceAddScreen> createState() => _PlaceAddScreenState();
}

class _PlaceAddScreenState extends State<PlaceAddScreen> {
  final name = TextEditingController();
  final search = TextEditingController();

  /// 검색 결과로 자동으로 채운 이름. 사용자가 직접 적은 이름은 덮어쓰지 않으려고 구분한다.
  String _autoName = '';
  void _fillName(String v) {
    if (name.text.trim().isNotEmpty && name.text != _autoName) return;
    name.text = _autoName = v;
  }

  double? lat, lng;
  String address = '';
  int radius = 50;
  List<BlockedApp> apps = [];
  bool locating = true;
  List<LocationResult> results = [];
  String? resultsTitle; // "검색 결과 (Kakao)"
  double? myLat, myLng; // 검색 결과 거리 계산 기준이 되는 내 위치

  @override
  void initState() {
    super.initState();
    _useCurrentLocation();
  }

  /// 위치를 두 단계로 정한다.
  ///  1) 기기가 마지막으로 알던 위치로 지도를 바로 띄운다 (수십 ms).
  ///  2) GPS로 정확한 현재 위치를 받으면(처음엔 몇 초 걸림) 그 위치로 옮긴다.
  /// 주소는 지도를 띄운 뒤 따로 채운다 — 주소를 기다리느라 지도가 늦게 뜨지 않게.
  Future<void> _useCurrentLocation() async {
    setState(() => locating = true);
    final last = await Native.lastLocation();
    if (!mounted) return;
    if (last != null) _setLocation(last.lat, last.lng);

    final fresh = await Native.currentLocation();
    if (!mounted) return;
    setState(() => locating = false);
    if (fresh == null) {
      if (last == null) {
        toast(context, '현재 위치를 가져오지 못했어요. 위치 권한과 위치 서비스를 확인하거나 주소를 검색하세요.');
      }
      return;
    }
    // 사용자가 그새 검색·지도로 다른 곳을 골랐다면 덮어쓰지 않는다
    if (last != null && (lat != last.lat || lng != last.lng)) return;
    // 마지막 위치와 거의 같으면(약 15m 이내) 지도를 다시 움직이지 않는다
    if (last != null && _roughMeters(last.lat, last.lng, fresh.lat, fresh.lng) < 15) return;
    _setLocation(fresh.lat, fresh.lng);
  }

  /// 지도 위치를 즉시 바꾸고, 주소는 뒤이어 채운다
  void _setLocation(double la, double ln) {
    setState(() {
      lat = myLat = la;
      lng = myLng = ln;
      _fillName('');
      if (address.isEmpty) address = '주소 찾는 중…';
    });
    LocationSearch.reverse(la, ln).then((a) {
      // 그 사이 위치가 또 바뀌었으면 이전 결과는 버린다
      if (!mounted || lat != la || lng != ln) return;
      setState(() => address = a ?? '현재 위치');
    });
  }

  static double _roughMeters(double la1, double ln1, double la2, double ln2) {
    const m = 111320.0; // 위도 1도 ≈ 111km
    final dy = (la1 - la2) * m;
    final dx = (ln1 - ln2) * m * math.cos(la1 * math.pi / 180);
    return math.sqrt(dx * dx + dy * dy);
  }

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) return;
    setState(() => locating = true);
    final r = await LocationSearch.search(q, nearLat: myLat, nearLng: myLng);
    if (!mounted) return;
    setState(() => locating = false);
    if (r.isEmpty) {
      toast(context, '"$q" 위치를 찾지 못했어요. 다른 이름으로 검색하거나 지도에서 골라 주세요.');
      return;
    }
    // 결과가 하나면 바로 적용, 여러 개면 목록에서 고르게 한다
    if (r.length == 1) return _apply(r.first);
    setState(() {
      results = r;
      resultsTitle = '검색 결과 (${LocationSearch.providerLabel})';
    });
  }

  /// 결과를 고르면 위치를 옮기고, 장소 이름도 그 이름으로 채운다
  void _apply(LocationResult r) => setState(() {
        results = [];
        lat = r.lat;
        lng = r.lng;
        address = r.address;
        search.text = r.name;
        _fillName(r.name);
      });

  /// 지금 있지 않은 곳도 등록할 수 있도록 지도에서 직접 고른다
  Future<void> _pickOnMap() async {
    FocusScope.of(context).unfocus();
    // 아직 위치가 없으면 서울시청을 기본 중심으로 쓴다
    final picked = await MapPickerScreen.open(context, lat: lat ?? 37.5665, lng: lng ?? 126.9780, radius: radius);
    if (picked == null || !mounted) return;
    setState(() {
      results = [];
      _fillName('');
      lat = picked.lat;
      lng = picked.lng;
      address = picked.address.isEmpty ? '선택한 위치' : picked.address;
    });
  }

  Future<void> _save() async {
    if (lat == null) return toast(context, '위치를 먼저 정해 주세요');
    // 주소가 아직 안 왔으면 빈 값으로 저장한다
    final addr = address == '주소 찾는 중…' ? '' : address;
    final typed = name.text.trim();
    await AppState.I.upsertPlace(Place(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: typed.isNotEmpty ? typed : (addr.isEmpty ? '새 장소' : addr),
      lat: lat!,
      lng: lng!,
      radius: radius,
      enabled: true,
      address: addr,
      apps: apps,
    ));
    await AppState.I.checkLocationNow();
    if (mounted) Navigator.pop(context);
  }

  String get appsTitle {
    if (apps.isEmpty) return '앱을 선택하세요';
    final names = apps.take(2).map((a) => a.label).join(', ');
    return apps.length > 2 ? '$names 외 ${apps.length - 2}개' : names;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            NavBar(title: '새 장소', leadingIcon: 'close', onLeading: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  const SectionLabel('이름'),
                  const SizedBox(height: 10),
                  InputField(controller: name, hint: '예: 도서관, 스터디카페'),
                  const SizedBox(height: 28),
                  const SectionLabel('위치'),
                  const SizedBox(height: 10),
                  InputField(
                    controller: search,
                    hint: '위치 검색 (장소나 주소)',
                    prefix: icon('search', size: 20),
                    onSubmitted: _search,
                  ),
                  const SizedBox(height: 10),
                  if (results.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(resultsTitle ?? '',
                                style: AppText.w(13, AppText.medium, color: AppColors.textSecondary)),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => results = []),
                            child: Text('닫기', style: AppText.w(13, AppText.bold, color: AppColors.primary)),
                          ),
                        ],
                      ),
                    ),
                    CardGroup(children: [
                      for (final r in results)
                        ListRow(
                          title: r.name,
                          subtitle: r.subtitle.isEmpty ? null : r.subtitle,
                          chevron: false,
                          onTap: () => _apply(r),
                        ),
                    ]),
                    const SizedBox(height: 10),
                  ],
                  Stack(
                    children: [
                      PlaceMapPreview(
                        lat: lat,
                        lng: lng,
                        radius: radius,
                        address: address,
                        height: 180,
                        outlined: false,
                        onTap: _pickOnMap,
                      ),
                      Positioned(
                        right: 12,
                        top: 12,
                        child: locating
                            ? const SizedBox(
                                width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary))
                            : Row(
                                children: [
                                  _MapChip(label: '지도에서 선택', onTap: _pickOnMap),
                                  const SizedBox(width: 6),
                                  _MapChip(label: '현재 위치', onTap: _useCurrentLocation),
                                ],
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const SectionLabel('감지 반경'),
                  const SizedBox(height: 10),
                  Segmented<int>(
                    options: radiusSegments,
                    selected: radius,
                    onChanged: (v) => setState(() => radius = v),
                  ),
                  const SizedBox(height: 28),
                  const SectionLabel('차단할 앱'),
                  const SizedBox(height: 10),
                  CardGroup(children: [
                    ListRow(
                      title: appsTitle,
                      titleColor: apps.isEmpty ? AppColors.textTertiary : null,
                      value: '${apps.length}개',
                      onTap: () async {
                        FocusScope.of(context).unfocus(); // 돌아왔을 때 키보드가 다시 뜨지 않도록
                        final r = await AppPickerScreen.open(context, apps);
                        if (r != null) setState(() => apps = r);
                      },
                    ),
                  ]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: PrimaryButton(label: '장소 추가', onTap: lat == null ? null : _save),
            ),
          ],
        ),
      ),
    );
  }
}

/// 지도 카드 위 작은 버튼
class _MapChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _MapChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(label, style: AppText.w(13, AppText.bold, color: AppColors.primary)),
          ),
        ),
      );
}
