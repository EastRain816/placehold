import 'package:flutter/material.dart';

import '../app_state.dart';
import '../kakao_map_view.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'app_picker_screen.dart';
import 'map_picker_screen.dart';

/// 04 장소 설정
class PlaceSettingsScreen extends StatefulWidget {
  final String placeId;
  const PlaceSettingsScreen({super.key, required this.placeId});

  static Route<void> route(String id) => MaterialPageRoute(builder: (_) => PlaceSettingsScreen(placeId: id));

  @override
  State<PlaceSettingsScreen> createState() => _PlaceSettingsScreenState();
}

class _PlaceSettingsScreenState extends State<PlaceSettingsScreen> {
  late Place place = AppState.I.places.firstWhere((p) => p.id == widget.placeId);
  late final name = TextEditingController(text: place.name);

  Future<void> _save() async {
    // 켜기/끄기 기능을 없앴으므로 저장하면 항상 켜진 상태로 둔다 (예전에 꺼 둔 장소도 다시 켜짐)
    await AppState.I.upsertPlace(
        place.copyWith(name: name.text.trim().isEmpty ? place.name : name.text.trim(), enabled: true));
    if (mounted) Navigator.pop(context);
  }

  /// 지도에서 장소 중심을 다시 고른다 (저장을 눌러야 반영)
  Future<void> _changeLocation() async {
    final picked = await MapPickerScreen.open(context, lat: place.lat, lng: place.lng, radius: place.radius);
    if (picked == null || !mounted) return;
    setState(() => place = place.copyWith(
          lat: picked.lat,
          lng: picked.lng,
          address: picked.address.isEmpty ? place.address : picked.address,
        ));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('장소 삭제'),
        content: Text('"${place.name}"을(를) 삭제할까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('삭제', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok != true) return;
    await AppState.I.deletePlace(place.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            NavBar(
              title: '장소 설정',
              leadingIcon: 'chevron_left',
              onLeading: () => Navigator.pop(context),
              actionLabel: '저장',
              onAction: _save,
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
                children: [
                  const SectionLabel('이름'),
                  const SizedBox(height: 10),
                  InputField(controller: name),
                  const SizedBox(height: 28),
                  SectionLabel('감지 반경', action: '위치 변경', onAction: _changeLocation),
                  const SizedBox(height: 10),
                  PlaceMapPreview(
                    lat: place.lat,
                    lng: place.lng,
                    radius: place.radius,
                    address: place.address,
                    onTap: _changeLocation,
                  ),
                  const SizedBox(height: 10),
                  Segmented<int>(
                    options: radiusSegments,
                    selected: place.radius,
                    onChanged: (v) => setState(() => place = place.copyWith(radius: v)),
                  ),
                  const SizedBox(height: 28),
                  SectionLabel(
                    '차단할 앱',
                    action: '추가',
                    onAction: () async {
                      final r = await AppPickerScreen.open(context, place.apps);
                      if (r != null) setState(() => place = place.copyWith(apps: r));
                    },
                  ),
                  const SizedBox(height: 10),
                  if (place.apps.isEmpty)
                    CardGroup(children: [
                      ListRow(title: '차단할 앱이 없어요', titleColor: AppColors.textTertiary, chevron: false),
                    ])
                  else
                    CardGroup(
                      dividerInset: 74,
                      children: [
                        for (final a in place.apps)
                          AppRow(
                            pkg: a.pkg,
                            label: a.label,
                            onDelete: () => setState(
                                () => place = place.copyWith(apps: place.apps.where((x) => x.pkg != a.pkg).toList())),
                          ),
                      ],
                    ),
                  // ---- 디자인 이외: 장소 삭제 ----
                  const SizedBox(height: 28),
                  TextLinkButton(label: '장소 삭제', color: AppColors.danger, onTap: _delete),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
