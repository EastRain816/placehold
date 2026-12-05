import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'place_add_screen.dart';
import 'place_settings_screen.dart';

/// 03 장소
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        LargeTitle(
          '장소',
          trailing: Material(
            color: AppColors.surface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(PlaceAddScreen.route()),
              child: SizedBox(width: 40, height: 40, child: Center(child: icon('plus', size: 22))),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (s.places.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                Text('아직 등록한 장소가 없어요', style: AppText.w(16, AppText.medium)),
                const SizedBox(height: 4),
                Text('오른쪽 위 + 버튼으로 첫 장소를 추가해 보세요',
                    style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
              ],
            ),
          )
        else
          CardGroup(children: [
            for (final p in s.places)
              ListRow(
                title: p.name,
                subtitle: p.subtitle,
                value: p.id == s.status.activePlaceId ? '현재 위치' : null,
                valueEmphasis: true,
                onTap: () => Navigator.of(context).push(PlaceSettingsScreen.route(p.id)),
              ),
          ]),
        const SizedBox(height: 16),
        const Caption('등록한 장소에 들어가면 앱이 자동으로 잠겨요.'),
      ],
    );
  }
}
