import 'dart:async';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

/// 첫 실행 권한 안내 (디자인에 없는 화면 — 디자인 토큰과 컴포넌트를 그대로 사용)
///
/// 소개 → 위치 → 접근성 → 알림 → 배터리 → 완료 순서로 한 화면에 하나씩 안내한다.
/// - 단계 구성과 문구는 기기의 Android 버전(DeviceInfo)에 맞춰 달라진다.
/// - 권한이 허용되면(설정 화면에서 돌아오면) 자동으로 다음 단계로 넘어간다.
/// - 접근성은 사용자가 가장 헤매는 단계라서
///   ① 무엇을 보고 무엇을 안 보는지 먼저 밝히고(동의 후 이동),
///   ② 설정 화면에서 누를 곳을 그림으로 보여 주고,
///   ③ 가능한 기기에서는 "PlaceHold 앱 잠금" 화면으로 바로 보내고,
///   ④ 켜는 순간 앱으로 자동으로 돌아오게 한다(네이티브 BlockAccessibilityService).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const OnboardingScreen(), fullscreenDialog: true);

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Step { intro, location, accessibility, notifications, battery, done }

class _OnboardingScreenState extends State<OnboardingScreen> with WidgetsBindingObserver {
  late final List<_Step> steps;
  int index = 0;
  bool backgroundFallback = false; // API 30+: 시스템이 백그라운드 위치 요청을 무시했을 때
  bool showRestrictedHelp = false;
  Timer? _advance;

  AppState get s => AppState.I;
  _Step get step => steps[index];

  @override
  void initState() {
    super.initState();
    final p = s.perms;
    // 이미 허용된 선택 단계는 처음부터 빼서 화면 수를 줄인다
    steps = [
      _Step.intro,
      _Step.location,
      _Step.accessibility,
      if (p.notifications != 'granted') _Step.notifications,
      if (!p.batteryUnrestricted) _Step.battery,
      _Step.done,
    ];
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_onChange);
  }

  @override
  void dispose() {
    _advance?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_onChange);
    super.dispose();
  }

  /// 설정 화면에서 돌아오면 권한을 다시 읽는다
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) s.reloadPerms();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    // 지금 단계의 권한이 허용되면 잠시 체크 표시를 보여 준 뒤 다음으로 넘어간다
    if (_isDone(step) && step != _Step.intro && step != _Step.done) {
      _advance?.cancel();
      _advance = Timer(const Duration(milliseconds: 700), _next);
    }
  }

  bool _isDone(_Step st) {
    final p = s.perms;
    return switch (st) {
      _Step.location => p.location == LocationAccess.always && p.locationServicesOn,
      _Step.accessibility => p.accessibility,
      _Step.notifications => p.notifications == 'granted',
      _Step.battery => p.batteryUnrestricted,
      _ => false,
    };
  }

  void _next() {
    _advance?.cancel();
    if (!mounted) return;
    if (index < steps.length - 1) setState(() => index++);
  }

  Future<void> _finish() async {
    await Native.setOnboardingDone(true);
    await s.refreshStatus();
    if (mounted) Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------- 단계별 동작

  Future<void> _locationAction() async {
    final p = s.perms;
    final d = s.device;
    if (!p.locationServicesOn) return Native.openLocationSettings();
    if (p.location == LocationAccess.denied || p.location == LocationAccess.approximate) {
      return s.setPerms(await Native.requestLocation());
    }
    if (p.location == LocationAccess.foreground && d.hasSeparateBackgroundLocation) {
      if (backgroundFallback) return Native.openAppDetails();
      final before = DateTime.now();
      final r = await Native.requestBackground();
      s.setPerms(r);
      // 화면 전환 없이 바로 돌아왔다면 시스템이 요청을 무시한 것 → 앱 정보 화면으로 안내
      if (r.location != LocationAccess.always && DateTime.now().difference(before) < const Duration(milliseconds: 600)) {
        setState(() => backgroundFallback = true);
      }
    }
  }

  ({String title, String desc, String button}) _locationCopy() {
    final p = s.perms;
    final d = s.device;
    const why = '등록한 장소에 들어왔는지 알아차리려면 앱이 꺼져 있을 때도 위치를 확인해야 해요.';
    if (!p.locationServicesOn) {
      return (title: '기기 위치를 켜 주세요', desc: '휴대폰의 위치 기능이 꺼져 있어요. 빠른 설정에서 위치를 켜 주세요.', button: '위치 켜기');
    }
    switch (p.location) {
      case LocationAccess.always:
        return (title: '위치 권한이 준비됐어요', desc: why, button: '다음');
      case LocationAccess.approximate:
        return (
          title: '정확한 위치가 필요해요',
          desc: '"대략적 위치"는 오차가 수 km라 장소를 구분할 수 없어요. 다음 창에서 "정확한 위치"를 켜 주세요.',
          button: '정확한 위치 허용',
        );
      case LocationAccess.foreground:
        return (
          title: '"항상 허용"으로 바꿔 주세요',
          desc: backgroundFallback
              ? '요청 창이 뜨지 않았어요. 앱 정보 → 권한 → 위치에서 "항상 허용"을 선택해 주세요.'
              : '설정 화면이 열리면 "항상 허용"을 선택한 뒤 뒤로 돌아와 주세요. $why',
          button: backgroundFallback ? '앱 정보 열기' : '항상 허용으로 변경',
        );
      case LocationAccess.denied:
        final hint = !d.hasSeparateBackgroundLocation
            ? '다음 창에서 "허용"을 눌러 주세요.'
            : d.canRequestBackgroundWithForeground
                ? '다음 창에서 "항상 허용"을 눌러 주세요.'
                : '먼저 "앱 사용 중에만 허용"을 누르면, 이어서 "항상 허용"으로 바꾸는 화면을 안내해 드려요.'
                    '${d.userCanChooseApproximate ? ' "정확한 위치"도 켜 주세요.' : ''}';
        return (title: '위치 권한이 필요해요', desc: '$why $hint', button: '위치 허용');
    }
  }

  // ---------------------------------------------------------------- 화면

  @override
  Widget build(BuildContext context) {
    final done = _isDone(step);
    late final IconData iconData;
    late final String title;
    late final String desc;
    late final String button;
    late final VoidCallback onButton;
    Widget? extra;
    var skippable = true;

    switch (step) {
      case _Step.intro:
        iconData = Icons.lock_outline_rounded;
        title = '장소에 들어가면\n딴짓 앱을 잠가 드려요';
        desc = '도서관, 스터디카페처럼 집중하고 싶은 곳을 등록하면, 그 안에서는 고른 앱이 열리지 않아요. '
            '그러려면 권한 몇 가지가 필요해요.';
        button = '시작하기';
        onButton = _next;
        skippable = false;
        extra = _Checklist(items: [
          ('위치', '장소에 들어왔는지 확인'),
          ('접근성', '잠글 앱이 열렸는지 확인'),
          if (steps.contains(_Step.notifications)) ('알림', '장소 진입·이탈 알림'),
          if (steps.contains(_Step.battery)) ('배터리', '백그라운드에서 꺼지지 않게'),
        ]);
      case _Step.location:
        final c = _locationCopy();
        iconData = Icons.location_on_outlined;
        title = c.title;
        desc = c.desc;
        button = done ? '다음' : c.button;
        onButton = done ? _next : _locationAction;
      case _Step.accessibility:
        iconData = Icons.accessibility_new_rounded;
        title = done ? '접근성 서비스가 켜져 있어요' : '접근성 서비스를 켜 주세요';
        desc = '잠글 앱이 열리는 순간을 알아차리기 위해 Android 접근성 기능을 사용해요.';
        button = done ? '다음' : '동의하고 설정 열기';
        onButton = done ? _next : () => Native.openAccessibilitySettings();
        extra = done ? null : _AccessibilityHelp(
          device: s.device,
          showRestricted: showRestrictedHelp,
          onToggleRestricted: () => setState(() => showRestrictedHelp = !showRestrictedHelp),
        );
      case _Step.notifications:
        iconData = Icons.notifications_none_rounded;
        title = done ? '알림이 켜져 있어요' : '알림을 허용해 주세요';
        desc = s.device.needsNotificationPermission
            ? '장소에 도착하거나 벗어날 때 알려 드려요. 다음 창에서 "허용"을 눌러 주세요.'
            : '알림이 꺼져 있어요. 설정에서 PlaceHold 알림을 켜면 장소에 도착하거나 벗어날 때 알려 드려요.';
        button = done ? '다음' : (s.device.needsNotificationPermission ? '알림 허용' : '알림 설정 열기');
        onButton = done ? _next : () async => s.setPerms(await Native.requestNotifications());
      case _Step.battery:
        iconData = Icons.battery_charging_full_rounded;
        title = done ? '배터리 최적화에서 빠졌어요' : '배터리 최적화에서\n빼 주세요';
        desc = s.device.isSamsung
            ? '삼성 휴대폰은 오래 쓰지 않은 앱을 자동으로 멈춰요. 제외해 두면 장소 감지가 끊기지 않아요.'
            : '일부 휴대폰은 백그라운드 앱을 강제로 멈춰요. 제외해 두면 장소 감지가 끊기지 않아요.';
        button = done ? '다음' : '제외하기';
        onButton = done ? _next : () => Native.requestBatteryUnrestricted();
      case _Step.done:
        final ready = s.perms.coreReady;
        iconData = ready ? Icons.check_rounded : Icons.info_outline_rounded;
        title = ready ? '준비가 끝났어요' : '나중에 마저 설정할 수 있어요';
        desc = ready
            ? '이제 장소 탭에서 집중할 장소와 잠글 앱을 등록해 보세요.'
            : '위치 "항상 허용"과 접근성 서비스가 있어야 앱을 잠글 수 있어요. 홈 화면의 안내나 설정 → 권한 및 버전 정보에서 이어서 할 수 있어요.';
        button = '시작하기';
        onButton = _finish;
        skippable = false;
    }

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              _Progress(index: index, count: steps.length),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                  children: [
                    Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: done ? AppColors.primary : AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(44),
                        ),
                        child: Icon(done ? Icons.check_rounded : iconData,
                            size: 40, color: done ? Colors.white : AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(title,
                        textAlign: TextAlign.center,
                        style: AppText.w(24, AppText.bold, spacing: -0.48, height: 1.35)),
                    const SizedBox(height: 10),
                    Text(desc,
                        textAlign: TextAlign.center,
                        style: AppText.w(15, AppText.regular, color: AppColors.textSecondary, height: 1.55)),
                    if (extra != null) ...[const SizedBox(height: 24), extra],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  children: [
                    PrimaryButton(label: button, onTap: onButton),
                    if (skippable && !done)
                      TextLinkButton(label: '나중에 할게요', onTap: _next)
                    else
                      const SizedBox(height: 48),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 상단 진행 표시
class _Progress extends StatelessWidget {
  final int index;
  final int count;
  const _Progress({required this.index, required this.count});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= index ? AppColors.primary : AppColors.fillMuted,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

/// 소개 화면의 필요한 권한 목록
class _Checklist extends StatelessWidget {
  final List<(String, String)> items;
  const _Checklist({required this.items});

  @override
  Widget build(BuildContext context) => CardGroup(children: [
        for (final it in items) ListRow(title: it.$1, subtitle: it.$2, chevron: false),
      ]);
}

/// 접근성 단계 도움말: ① 하는 일/안 하는 일 ② 설정 화면 따라하기 그림 ③ 제한된 설정 안내
class _AccessibilityHelp extends StatelessWidget {
  final DeviceInfo device;
  final bool showRestricted;
  final VoidCallback onToggleRestricted;
  const _AccessibilityHelp({required this.device, required this.showRestricted, required this.onToggleRestricted});

  @override
  Widget build(BuildContext context) {
    // 제조사마다 접근성 안의 메뉴 이름이 다르다
    final listName = device.isSamsung ? '설치된 서비스(또는 설치된 앱)' : '다운로드한 앱(또는 설치된 서비스)';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ① Prominent disclosure: 무엇을 보고 무엇을 보지 않는지
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PlaceHold가 접근성으로 하는 일', style: AppText.w(15, AppText.bold)),
              const SizedBox(height: 12),
              const _Fact(ok: true, text: '지금 열린 앱이 무엇인지만 확인해요'),
              const _Fact(ok: true, text: '잠글 앱이면 잠금 화면을 띄워요'),
              const _Fact(ok: false, text: '화면 내용, 입력한 글자, 비밀번호는 읽지 않아요'),
              const _Fact(ok: false, text: '어떤 정보도 외부로 보내지 않아요'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // ② 설정 화면 따라하기
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text('설정 화면에서 이렇게 해 주세요', style: AppText.w(14, AppText.medium, color: AppColors.textSecondary)),
        ),
        _GuideStep(
          number: 1,
          text: '목록에서 "PlaceHold 앱 잠금"을 눌러요',
          hint: '바로 안 보이면 접근성 → $listName에 있어요',
          mock: const _MockRow(title: 'PlaceHold 앱 잠금', trailing: Text('사용 안 함'), highlight: true),
        ),
        _GuideStep(
          number: 2,
          text: '스위치를 켜요',
          mock: _MockRow(
            title: '사용',
            highlight: true,
            trailing: IgnorePointer(child: AppToggle(value: true, onChanged: (_) {})),
          ),
        ),
        _GuideStep(
          number: 3,
          text: '확인 창에서 "허용"을 눌러요',
          hint: '켜는 순간 PlaceHold로 자동으로 돌아와요',
          mock: const _MockDialog(),
        ),
        // ③ Android 13+: 파일로 설치한 앱은 "제한된 설정"에 막힐 수 있다
        if (device.accessibilityMayBeRestricted) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: onToggleRestricted,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('스위치가 회색이라 켜지지 않나요?',
                        style: AppText.w(14, AppText.bold, color: AppColors.primary)),
                  ),
                  Icon(showRestricted ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: AppColors.primary),
                ],
              ),
            ),
          ),
          if (showRestricted)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Android 13부터는 스토어가 아닌 곳(파일 등)으로 설치한 앱의 접근성을 "제한된 설정"으로 막아요.\n\n'
                    '1. 아래 버튼으로 PlaceHold의 앱 정보를 열어요\n'
                    '2. 오른쪽 위 ⋮ 를 눌러 "제한된 설정 허용"을 선택해요\n'
                    '3. 다시 "동의하고 설정 열기"를 눌러 켜요',
                    style: AppText.w(14, AppText.regular, color: AppColors.textSecondary, height: 1.55),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Material(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: Native.openAppDetails,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Text('앱 정보 열기', style: AppText.w(13, AppText.bold, color: AppColors.primary)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  final bool ok;
  final String text;
  const _Fact({required this.ok, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
                size: 18, color: ok ? AppColors.primary : AppColors.textTertiary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: AppText.w(14, AppText.regular, height: 1.4))),
          ],
        ),
      );
}

/// 번호 + 설명 + 실제 설정 화면을 흉내 낸 작은 그림
class _GuideStep extends StatelessWidget {
  final int number;
  final String text;
  final String? hint;
  final Widget mock;
  const _GuideStep({required this.number, required this.text, this.hint, required this.mock});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)),
              child: Text('$number', style: AppText.w(12, AppText.bold, color: Colors.white)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: AppText.w(15, AppText.medium)),
                  if (hint != null) ...[
                    const SizedBox(height: 2),
                    Text(hint!, style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
                  ],
                  const SizedBox(height: 8),
                  mock,
                ],
              ),
            ),
          ],
        ),
      );
}

/// 설정 화면의 한 줄을 흉내 낸 그림 (누를 곳을 파란 테두리로 강조)
class _MockRow extends StatelessWidget {
  final String title;
  final Widget trailing;
  final bool highlight;
  const _MockRow({required this.title, required this.trailing, this.highlight = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: highlight ? AppColors.primary : AppColors.border, width: highlight ? 2 : 1),
        ),
        child: Row(
          children: [
            Expanded(child: Text(title, style: AppText.w(14, AppText.medium))),
            DefaultTextStyle(
              style: AppText.w(12, AppText.regular, color: AppColors.textTertiary),
              child: trailing,
            ),
          ],
        ),
      );
}

/// "허용" 확인 창을 흉내 낸 그림
class _MockDialog extends StatelessWidget {
  const _MockDialog();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('PlaceHold 앱 잠금이(가) 기기를 제어하도록 허용할까요?',
                style: AppText.w(12, AppText.regular, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('거부', style: AppText.w(13, AppText.medium, color: AppColors.textTertiary)),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primary, width: 2),
                  ),
                  child: Text('허용', style: AppText.w(13, AppText.bold, color: AppColors.primary)),
                ),
              ],
            ),
          ],
        ),
      );
}
