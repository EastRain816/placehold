import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'pause_sheet.dart';
import 'permission_screen.dart';

/// 01 홈 — 제한 중 / 02 홈 — 일시 해제 (+ 장소 밖, 일시 해제 중 상태)
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final place = s.activePlace;
    final status = s.status;
    final paused = status.isPaused;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LocationPill(
                label: place?.name ?? '등록한 장소 밖',
                live: place != null,
                onTap: () async {
                  await s.checkLocationNow();
                  if (context.mounted) toast(context, s.activePlace == null ? '지금은 등록한 장소 밖이에요' : '${s.activePlace!.name} 안에 있어요');
                },
              ),
              const Spacer(),
            ],
          ),
          if (!s.perms.coreReady) ...[
            const SizedBox(height: 12),
            _PermissionBanner(onTap: () => Navigator.of(context).push(PermissionScreen.route())),
          ],
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: _Hero(place: place, status: status),
          ),
          const Spacer(),
          if (place == null)
            PrimaryButton(label: '지금 위치 확인', onTap: () => s.checkLocationNow())
          else if (paused)
            PrimaryButton(
              label: '지금 다시 잠그기',
              onTap: () async => s.setStatus(await Native.resume()),
            )
          else
            PrimaryButton(label: '일시 해제', onTap: () => showPauseSheet(context)),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final Place? place;
  final AppStatus status;
  const _Hero({required this.place, required this.status});

  @override
  Widget build(BuildContext context) {
    final active = place != null;
    final paused = status.isPaused;
    final String headline;
    final Color headlineColor;
    if (!active) {
      headline = '제한 없음';
      headlineColor = AppColors.textTertiary;
    } else if (paused) {
      final left = status.pausedUntil!.difference(DateTime.now());
      headline = '일시 해제 중 · ${left.inMinutes + 1}분 남음';
      headlineColor = AppColors.textSecondary;
    } else {
      headline = '제한 중';
      headlineColor = AppColors.primary;
    }

    return Column(
      children: [
        Container(
          width: 88,
          height: 88,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active && !paused ? AppColors.primarySoft : AppColors.fillMuted,
            borderRadius: BorderRadius.circular(44),
          ),
          child: Opacity(opacity: active && !paused ? 1 : 0.35, child: icon('lock', size: 36)),
        ),
        const SizedBox(height: 24),
        Text(headline, textAlign: TextAlign.center, style: AppText.w(15, AppText.bold, color: headlineColor)),
        const SizedBox(height: 6),
        Text(formatDuration(status.focusToday),
            textAlign: TextAlign.center, style: AppText.w(44, AppText.bold, spacing: -0.88)),
        const SizedBox(height: 6),
        Text('오늘 집중한 시간',
            textAlign: TextAlign.center, style: AppText.w(15, AppText.regular, color: AppColors.textSecondary)),
        const SizedBox(height: 32),
        if (active && place!.apps.isNotEmpty) _BlockedApps(apps: place!.apps),
      ],
    );
  }
}

class _BlockedApps extends StatelessWidget {
  final List<BlockedApp> apps;
  const _BlockedApps({required this.apps});

  @override
  Widget build(BuildContext context) {
    final shown = apps.take(3).map((a) => a.label).join(' · ');
    final rest = apps.length - 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(shown, overflow: TextOverflow.ellipsis, style: AppText.w(13, AppText.medium))),
          const SizedBox(width: 6),
          Text(rest > 0 ? '외 $rest개 차단' : '차단',
              style: AppText.w(13, AppText.regular, color: AppColors.textTertiary)),
        ],
      ),
    );
  }
}

class _LocationPill extends StatelessWidget {
  final String label;
  final bool live;
  final VoidCallback onTap;
  const _LocationPill({required this.label, required this.live, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(opacity: live ? 1 : 0.3, child: icon('live_dot', size: 8)),
              const SizedBox(width: 8),
              Text(label, style: AppText.w(13, AppText.medium)),
            ],
          ),
        ),
      );
}

class _PermissionBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _PermissionBanner({required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('권한 설정이 필요해요', style: AppText.w(15, AppText.bold)),
                      const SizedBox(height: 2),
                      Text('위치 "항상 허용"과 접근성 서비스가 있어야 앱을 잠글 수 있어요',
                          style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                icon('chevron_right', size: 20),
              ],
            ),
          ),
        ),
      );
}
