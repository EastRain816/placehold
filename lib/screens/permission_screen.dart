import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

/// 권한 설정 화면 (디자인에 없는 기술 검증용 화면 — 디자인 토큰과 컴포넌트를 그대로 사용)
///
/// 단계마다 이 기기의 Android 버전에 맞는 안내 문구와 동작을 보여 준다.
/// 실제 분기 판단은 네이티브 VersionPolicy.kt가 하고, 여기서는 그 결과(DeviceInfo)를 읽어 쓴다.
class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const PermissionScreen());

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  /// API 30+에서 백그라운드 요청이 시스템에 의해 무시되면(이미 거부 등) 앱 설정으로 안내한다
  bool backgroundFallback = false;

  @override
  void initState() {
    super.initState();
    AppState.I.addListener(_onChange);
    AppState.I.reloadPerms();
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final d = s.device;
    final p = s.perms;

    final fgDone = p.location == LocationAccess.foreground || p.location == LocationAccess.always;
    final bgDone = p.location == LocationAccess.always;

    // ---------- 1단계: 위치 ----------
    final String locDesc;
    if (!d.hasSeparateBackgroundLocation) {
      locDesc = 'Android 9 이하에서는 위치를 허용하면 백그라운드에서도 바로 동작해요.';
    } else if (d.canRequestBackgroundWithForeground) {
      locDesc = 'Android 10: 다이얼로그에서 "항상 허용"을 바로 선택할 수 있어요.';
    } else {
      locDesc = '먼저 "앱 사용 중에만 허용"을 선택하세요. "항상 허용"은 다음 단계에서 설정해요.'
          '${d.userCanChooseApproximate ? '\n"정확한 위치"가 켜져 있어야 작은 반경도 감지돼요.' : ''}';
    }

    // ---------- 2단계: 백그라운드 위치 ----------
    final String bgDesc;
    if (!d.hasSeparateBackgroundLocation) {
      bgDesc = 'Android 9 이하에는 별도 권한이 없어요. 1단계로 충분해요.';
    } else if (d.canRequestBackgroundWithForeground) {
      bgDesc = '1단계에서 "앱 사용 중에만"을 골랐다면 여기서 "항상 허용"으로 바꿔요.';
    } else {
      bgDesc = 'Android 11 이상은 설정 화면에서 직접 "항상 허용"을 골라야 해요.';
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            NavBar(title: '권한 설정', leadingIcon: 'chevron_left', onLeading: () => Navigator.pop(context)),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
                children: [
                  _DeviceCard(device: d),
                  const SizedBox(height: 16),
                  if (!p.locationServicesOn) ...[
                    CardGroup(children: [
                      _Step(
                        title: '기기 위치 서비스가 꺼져 있어요',
                        desc: '빠른 설정에서 위치를 켜야 지오펜스가 동작해요.',
                        done: false,
                        action: '위치 켜기',
                        onAction: Native.openLocationSettings,
                      ),
                    ]),
                    const SizedBox(height: 12),
                  ],
                  const SectionLabel('필수'),
                  const SizedBox(height: 10),
                  CardGroup(children: [
                    _Step(
                      index: 1,
                      title: p.location == LocationAccess.approximate ? '정확한 위치로 바꿔 주세요' : '위치 권한',
                      desc: p.location == LocationAccess.approximate
                          ? 'Android 12+에서 "대략적 위치"만 허용됐어요. 대략적 위치는 오차가 수 km라 장소를 감지할 수 없어요.'
                          : locDesc,
                      done: fgDone,
                      action: p.location == LocationAccess.approximate ? '정확한 위치 허용' : '허용하기',
                      onAction: () async => s.setPerms(await Native.requestLocation()),
                    ),
                    _Step(
                      index: 2,
                      title: '위치 "항상 허용"',
                      desc: backgroundFallback && !bgDone
                          ? '시스템이 요청을 띄우지 않았어요. 앱 정보 → 권한 → 위치에서 "항상 허용"을 선택하세요.'
                          : bgDesc,
                      done: bgDone,
                      enabled: fgDone,
                      action: backgroundFallback ? '앱 정보 열기' : '항상 허용으로 변경',
                      onAction: () async {
                        if (backgroundFallback) return Native.openAppDetails();
                        final before = DateTime.now();
                        final r = await Native.requestBackground();
                        s.setPerms(r);
                        // 화면 전환 없이 바로 돌아왔다면 시스템이 요청을 무시한 것 → 설정 화면 안내
                        if (r.location != LocationAccess.always &&
                            DateTime.now().difference(before) < const Duration(milliseconds: 600)) {
                          setState(() => backgroundFallback = true);
                        }
                      },
                    ),
                    _Step(
                      index: 3,
                      title: '접근성 서비스 켜기',
                      desc: '설정 → 접근성 → 설치된 앱 → "PlaceHold 앱 잠금"을 켜 주세요. 어떤 앱이 열렸는지만 확인해요.'
                          '${d.accessibilityMayBeRestricted ? '\n\nAndroid 13+: APK 파일로 설치했다면 "제한된 설정" 안내가 뜨며 켜지지 않아요. '
                              '앱 정보 → 오른쪽 위 ⋮ → "제한된 설정 허용" 후 다시 시도하세요.' : ''}',
                      done: p.accessibility,
                      action: '접근성 설정 열기',
                      onAction: Native.openAccessibilitySettings,
                      secondaryAction: d.accessibilityMayBeRestricted && !p.accessibility ? '앱 정보 열기' : null,
                      onSecondary: Native.openAppDetails,
                    ),
                  ]),
                  const SizedBox(height: 24),
                  const SectionLabel('권장'),
                  const SizedBox(height: 10),
                  CardGroup(children: [
                    _Step(
                      title: '알림',
                      desc: d.needsNotificationPermission
                          ? 'Android 13+는 알림 권한을 따로 받아야 장소 진입·이탈 알림을 보여 줄 수 있어요.'
                          : 'Android 12 이하는 알림이 기본 허용이에요. 설정에서 꺼 둔 경우만 다시 켜 주세요.',
                      done: p.notifications == 'granted',
                      action: d.needsNotificationPermission ? '허용하기' : '알림 설정 열기',
                      onAction: () async => s.setPerms(await Native.requestNotifications()),
                    ),
                    _Step(
                      title: '배터리 최적화 제외',
                      desc: '일부 기기는 백그라운드 앱을 강제로 종료해요. 제외해 두면 감지가 안정적이에요.',
                      done: p.batteryUnrestricted,
                      action: '제외하기',
                      onAction: Native.requestBatteryUnrestricted,
                    ),
                  ]),
                  if (s.lastGeofenceMessage != null) ...[
                    const SizedBox(height: 16),
                    Caption('마지막 지오펜스 등록: ${s.lastGeofenceMessage}'),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int? index;
  final String title;
  final String desc;
  final bool done;
  final bool enabled;
  final String action;
  final VoidCallback onAction;
  final String? secondaryAction;
  final VoidCallback? onSecondary;

  const _Step({
    this.index,
    required this.title,
    required this.desc,
    required this.done,
    this.enabled = true,
    required this.action,
    required this.onAction,
    this.secondaryAction,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? AppColors.primary : AppColors.fillMuted,
              borderRadius: BorderRadius.circular(12),
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                : Text(index?.toString() ?? '·', style: AppText.w(12, AppText.bold, color: AppColors.textSecondary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Opacity(
              opacity: enabled || done ? 1 : 0.45,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.w(16, AppText.medium)),
                  const SizedBox(height: 4),
                  Text(desc, style: AppText.w(13, AppText.regular, color: AppColors.textSecondary, height: 1.45)),
                  if (!done) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SmallButton(label: action, onTap: enabled ? onAction : null, filled: true),
                        if (secondaryAction != null) _SmallButton(label: secondaryAction!, onTap: onSecondary),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  const _SmallButton({required this.label, this.onTap, this.filled = false});

  @override
  Widget build(BuildContext context) => Material(
        color: filled ? AppColors.primarySoft : AppColors.bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(label,
                style: AppText.w(13, AppText.bold, color: filled ? AppColors.primary : AppColors.textSecondary)),
          ),
        ),
      );
}

/// 이 기기에 적용되는 버전 분기 요약
class _DeviceCard extends StatelessWidget {
  final DeviceInfo device;
  const _DeviceCard({required this.device});

  @override
  Widget build(BuildContext context) {
    final d = device;
    final rows = <(String, String)>[
      ('백그라운드 위치', !d.hasSeparateBackgroundLocation ? '별도 권한 없음 (API ≤28)' : d.canRequestBackgroundWithForeground ? '한 번에 요청 (API 29)' : '설정 화면에서 따로 (API 30+)'),
      ('대략적 위치 선택', d.userCanChooseApproximate ? '가능 → 정확도 확인 (API 31+)' : '없음'),
      ('알림 권한', d.needsNotificationPermission ? '런타임 요청 (API 33+)' : '기본 허용 (API ≤32)'),
      ('접근성 제한된 설정', d.accessibilityMayBeRestricted ? '적용될 수 있음 (API 33+)' : '해당 없음'),
      ('주소 검색 API', d.hasAsyncGeocoder ? '비동기 리스너 (API 33+)' : '백그라운드 스레드 (API ≤32)'),
    ];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Android ${d.release} (API ${d.sdkInt})', style: AppText.w(17, AppText.bold)),
          const SizedBox(height: 2),
          Text(d.model, style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                      width: 116,
                      child: Text(r.$1, style: AppText.w(13, AppText.medium, color: AppColors.textSecondary))),
                  Expanded(child: Text(r.$2, style: AppText.w(13, AppText.medium))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
