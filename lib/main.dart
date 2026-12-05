import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart';
import 'app_state.dart';
import 'cloud_sync.dart';
import 'screens/blocked_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/places_screen.dart';
import 'screens/records_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 15+(targetSdk 35+)는 edge-to-edge가 강제된다.
  // 버전마다 모양이 달라지지 않도록 모든 버전에서 edge-to-edge로 그리고 SafeArea로 여백을 맞춘다.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));

  // 네이티브 BlockActivity는 initialRoute를 "/blocked"로 지정해 같은 main()으로 들어온다
  final isBlock = WidgetsBinding.instance.platformDispatcher.defaultRouteName == '/blocked';
  runApp(PlaceHoldApp(blockMode: isBlock));
}

class PlaceHoldApp extends StatelessWidget {
  final bool blockMode;
  const PlaceHoldApp({super.key, required this.blockMode});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlaceHold',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: blockMode ? const BlockedScreen() : const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  bool onboardingShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppState.I.addListener(_onChange);
    Account.I.addListener(_onChange);
    CloudSync.I.addListener(_onChange);
    _start();
  }

  /// 첫 실행 순서: ① 로그인 방식 고르기(Google/이메일/게스트) → ② 권한 안내 → ③ 위치 확인·계정 동기화
  Future<void> _start() async {
    await AppState.I.init();
    await Account.I.init();
    await CloudSync.I.loadMeta();
    if (!mounted) return;
    if (Account.I.mode == AccountMode.undecided) {
      await Navigator.of(context).push(LoginScreen.route(firstRun: true));
    }
    // 처음 설치했다면 다른 화면보다 먼저 권한 안내(온보딩)를 끝까지 진행한다.
    // 이후 권한이 빠지면 홈 화면 배너 → 권한 설정 화면으로 다시 안내한다.
    if (mounted && !AppState.I.status.onboardingDone && !onboardingShown) {
      onboardingShown = true;
      await Navigator.of(context).push(OnboardingScreen.route());
    }
    await AppState.I.checkLocationNow();
    // 로그인 상태면 다른 폰에서 바뀐 내용을 가져온다
    if (mounted && Account.I.signedIn) {
      await CloudSync.I.syncNow(askConflict: (c, p) => askSyncConflict(context, c, p));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppState.I.removeListener(_onChange);
    Account.I.removeListener(_onChange);
    CloudSync.I.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    setState(() {});
    final other = CloudSync.I.kickedBy;
    if (other == null) return;
    CloudSync.I.kickedBy = null;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('다른 기기에서 로그인했어요'),
        content: Text('$other에서 같은 계정으로 로그인해서 이 폰은 로그아웃됐어요.\n\n'
            '장소와 잠금은 이 폰에서 게스트로 그대로 쓸 수 있어요.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('확인'))],
      ),
    );
  }

  /// 설정 화면(권한·접근성)에서 돌아오면 상태를 다시 읽는다
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && AppState.I.loaded) {
      AppState.I.refresh().then((_) async {
        await AppState.I.checkLocationNow();
        // 로그인할 때 인터넷이 끊겨 기기 등록을 못 했으면 다시 시도, 아니면 쌓인 집중 기록만 올린다
        if (await CloudSync.I.claimPending) {
          await CloudSync.I.syncNow(askConflict: (c, p) => askSyncConflict(context, c, p));
        } else {
          await CloudSync.I.pushRecords();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppState.I.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.primary)));
    }
    // const로 만들면 AppState가 바뀌어도 탭 화면이 다시 그려지지 않으므로 매번 새로 만든다
    // ignore: prefer_const_constructors
    final pages = <Widget>[HomeScreen(), RecordsScreen(), PlacesScreen(), SettingsScreen()];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(bottom: false, child: pages[tab]),
      bottomNavigationBar: AppTabBar(index: tab, onTap: (i) => setState(() => tab = i)),
    );
  }
}
