import 'package:flutter/material.dart';

import '../account.dart';
import '../cloud_sync.dart';
import '../theme.dart';
import '../widgets.dart';

/// 로그인 방식 고르기 (디자인에 없는 화면 — 디자인 토큰과 컴포넌트를 그대로 사용)
///
/// - Google로 계속하기 / 이메일로 계속하기: 장소·설정이 내 계정에 백업돼 다른 폰에서도 쓸 수 있다
/// - 게스트로 시작하기: 로그인 없이 이 폰에만 저장한다 (나중에 설정에서 로그인 가능)
///
/// [firstRun]이면 첫 실행 화면(닫기 버튼 없음), 아니면 설정에서 연 화면(닫기 가능, 게스트 버튼 없음).
class LoginScreen extends StatefulWidget {
  final bool firstRun;
  const LoginScreen({super.key, this.firstRun = false});

  static Route<bool> route({bool firstRun = false}) =>
      MaterialPageRoute(builder: (_) => LoginScreen(firstRun: firstRun), fullscreenDialog: true);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool busy = false;

  Future<void> _google() async {
    setState(() => busy = true);
    try {
      await Account.I.signInWithGoogle();
      await _afterSignIn();
    } on AccountCanceled {
      // 사용자가 창을 닫음
    } on AccountException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _email() async {
    final ok = await Navigator.of(context).push<bool>(EmailAuthScreen.route());
    if (ok == true) await _afterSignIn();
  }

  Future<void> _guest() async {
    await Account.I.continueAsGuest();
    if (mounted) Navigator.of(context).pop(false);
  }

  /// 로그인 직후 클라우드와 맞춘다. 둘 다 데이터가 있으면 어느 쪽을 쓸지 묻는다.
  Future<void> _afterSignIn() async {
    await CloudSync.I.claimDevice(); // 이 기기가 이 계정의 유일한 로그인 기기가 된다
    await CloudSync.I.syncNow(askConflict: (cloud, phone) => askSyncConflict(context, cloud, phone));
    if (mounted) {
      toast(context, '${Account.I.label}(으)로 로그인했어요');
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.firstRun,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              if (!widget.firstRun)
                NavBar(title: '로그인', leadingIcon: 'close', onLeading: () => Navigator.pop(context, false))
              else
                const SizedBox(height: 56),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                  children: [
                    Center(
                      child: Container(
                        width: 88,
                        height: 88,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(44)),
                        child: icon('lock', size: 36),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(widget.firstRun ? 'PlaceHold에 오신 걸 환영해요' : '계정에 로그인',
                        textAlign: TextAlign.center, style: AppText.w(24, AppText.bold, spacing: -0.48)),
                    const SizedBox(height: 10),
                    Text(
                      '장소와 설정, 집중 기록이 내 계정에 저장돼요.',
                      textAlign: TextAlign.center,
                      style: AppText.w(15, AppText.regular, color: AppColors.textSecondary, height: 1.55),
                    ),
                    const SizedBox(height: 32),
                    _AuthButton(
                      label: 'Google로 계속하기',
                      leading: const _GoogleMark(),
                      onTap: busy ? null : _google,
                    ),
                    const SizedBox(height: 10),
                    _AuthButton(
                      label: '이메일로 계속하기',
                      leading: const Icon(Icons.mail_outline_rounded, color: AppColors.textPrimary, size: 22),
                      onTap: busy ? null : _email,
                    ),
                    if (busy) ...[
                      const SizedBox(height: 20),
                      const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                    ],
                  ],
                ),
              ),
              if (widget.firstRun)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    children: [
                      TextLinkButton(label: '게스트로 시작하기', color: AppColors.primary, onTap: _guest),
                      Text('게스트는 이 폰에만 저장돼요. 나중에 설정에서 로그인할 수 있어요.',
                          textAlign: TextAlign.center,
                          style: AppText.w(12, AppText.regular, color: AppColors.textTertiary)),
                      const SizedBox(height: 8),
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

/// 폰과 클라우드에 서로 다른 장소가 있을 때 어느 쪽을 쓸지 묻는다
Future<bool?> askSyncConflict(BuildContext context, int cloudPlaces, int phonePlaces) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      title: const Text('어떤 설정을 쓸까요?'),
      content: Text('내 계정에 저장된 장소 $cloudPlaces개와 이 폰의 장소 $phonePlaces개가 서로 달라요.\n\n'
          '고르지 않은 쪽의 장소는 지워져요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, null), child: const Text('나중에')),
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('이 폰 설정 올리기')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('계정 설정 불러오기')),
      ],
    ),
  );
}

class _AuthButton extends StatelessWidget {
  final String label;
  final Widget leading;
  final VoidCallback? onTap;
  const _AuthButton({required this.label, required this.leading, this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 56,
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  SizedBox(width: 24, child: Center(child: leading)),
                  Expanded(
                    child: Text(label, textAlign: TextAlign.center, style: AppText.w(16, AppText.bold)),
                  ),
                  const SizedBox(width: 24),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Google "G" 표시 (색 원 4개 대신 단순한 글자 표시)
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();
  @override
  Widget build(BuildContext context) => Text('G',
      style: AppText.w(20, AppText.bold, color: const Color(0xFF4285F4)));
}

/// 이메일 로그인 / 회원가입 / 비밀번호 재설정
class EmailAuthScreen extends StatefulWidget {
  const EmailAuthScreen({super.key});

  static Route<bool> route() => MaterialPageRoute(builder: (_) => const EmailAuthScreen());

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final password2 = TextEditingController();
  bool signUp = false;
  bool busy = false;
  String? error;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final e = email.text.trim();
    if (!e.contains('@')) return setState(() => error = '이메일을 확인해 주세요');
    if (password.text.length < 6) return setState(() => error = '비밀번호는 6자 이상이에요');
    if (signUp && password.text != password2.text) return setState(() => error = '비밀번호가 서로 달라요');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signUp) {
        await Account.I.signUpWithEmail(e, password.text);
      } else {
        await Account.I.signInWithEmail(e, password.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on AccountException catch (ex) {
      setState(() => error = ex.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _reset() async {
    final e = email.text.trim();
    if (!e.contains('@')) return setState(() => error = '비밀번호를 재설정할 이메일을 먼저 입력해 주세요');
    try {
      await Account.I.sendPasswordReset(e);
      if (mounted) toast(context, '$e 로 비밀번호 재설정 메일을 보냈어요');
    } on AccountException catch (ex) {
      setState(() => error = ex.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            NavBar(
              title: signUp ? '이메일로 가입' : '이메일로 로그인',
              leadingIcon: 'chevron_left',
              onLeading: () => Navigator.pop(context, false),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  Segmented<bool>(
                    options: const [(false, '로그인'), (true, '회원가입')],
                    selected: signUp,
                    onChanged: (v) => setState(() {
                      signUp = v;
                      error = null;
                    }),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('이메일'),
                  const SizedBox(height: 10),
                  InputField(controller: email, hint: 'name@example.com'),
                  const SizedBox(height: 20),
                  const SectionLabel('비밀번호'),
                  const SizedBox(height: 10),
                  _PasswordField(controller: password, hint: '6자 이상'),
                  if (signUp) ...[
                    const SizedBox(height: 10),
                    _PasswordField(controller: password2, hint: '비밀번호 확인'),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    Text(error!, style: AppText.w(14, AppText.medium, color: AppColors.danger)),
                  ],
                  if (!signUp) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _reset,
                        child: Text('비밀번호를 잊었어요', style: AppText.w(13, AppText.medium, color: AppColors.textSecondary)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: busy
                  ? const SizedBox(height: 56, child: Center(child: CircularProgressIndicator(color: AppColors.primary)))
                  : PrimaryButton(label: signUp ? '가입하기' : '로그인', onTap: _submit),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  const _PasswordField({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: TextField(
          controller: controller,
          obscureText: true,
          style: AppText.w(16, AppText.medium),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.w(16, AppText.medium, color: AppColors.textTertiary),
            border: InputBorder.none,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
      );
}
