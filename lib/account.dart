import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'native.dart';

/// 계정 상태
/// - undecided: 아직 첫 선택(로그인/게스트)을 하지 않음
/// - guest: 로그인 없이 사용. 모든 데이터는 이 폰에만 저장된다
/// - signedIn: Firebase 로그인. 장소·설정이 내 계정(Firestore)에 백업·동기화된다
enum AccountMode { undecided, guest, signedIn }

/// 로그인 관리 (Google / 이메일·비밀번호 / 게스트)
///
/// Firebase 설정 파일(google-services.json)이 없거나 초기화에 실패하면 [available]이 false가 되고,
/// 앱은 지금처럼 게스트(로컬 전용)로만 동작한다.
class Account extends ChangeNotifier {
  Account._();
  static final Account I = Account._();

  static const _modeKey = 'account_mode';

  bool available = false;
  AccountMode mode = AccountMode.undecided;
  User? get user => available ? FirebaseAuth.instance.currentUser : null;
  bool get signedIn => user != null;

  /// 화면에 보여 줄 계정 이름
  String get label {
    final u = user;
    if (u == null) return '게스트';
    return u.email ?? u.displayName ?? '로그인됨';
  }

  String get providerLabel {
    final ids = user?.providerData.map((p) => p.providerId).toSet() ?? {};
    if (ids.contains('google.com')) return 'Google';
    if (ids.contains('password')) return '이메일';
    return '';
  }

  Future<void> init() async {
    try {
      await Firebase.initializeApp();
      // 개발용: adb reverse tcp:9099 tcp:9099, tcp:8080 tcp:8080 을 한 뒤 --dart-define=FIREBASE_EMULATOR=127.0.0.1 로
      // 디버그 실행하면 실제 계정 대신 로컬 Firebase를 쓴다 (10.0.2.2는 Android 17 로컬 네트워크 제한에 걸린다)
      const emulator = String.fromEnvironment('FIREBASE_EMULATOR');
      if (kDebugMode && emulator.isNotEmpty) {
        await FirebaseAuth.instance.useAuthEmulator(emulator, 9099, automaticHostMapping: false);
        FirebaseFirestore.instance.useFirestoreEmulator(emulator, 8080, automaticHostMapping: false);
      }
      available = true;
    } catch (e) {
      debugPrint('Firebase 초기화 실패 (google-services.json 확인): $e');
      available = false;
    }
    final saved = await Native.kvGet(_modeKey);
    if (signedIn) {
      mode = AccountMode.signedIn;
    } else if (saved == 'guest') {
      mode = AccountMode.guest;
    } else if (!available) {
      // Firebase를 쓸 수 없으면 선택지 없이 게스트로 동작한다
      mode = AccountMode.guest;
    } else {
      mode = AccountMode.undecided;
    }
    notifyListeners();
  }

  Future<void> _setMode(AccountMode m) async {
    mode = m;
    await Native.kvSet(_modeKey, m == AccountMode.guest ? 'guest' : (m == AccountMode.signedIn ? 'signedIn' : null));
    notifyListeners();
  }

  Future<void> continueAsGuest() => _setMode(AccountMode.guest);

  // ---------------------------------------------------------------- Google

  bool _googleReady = false;

  /// Google 계정 선택 창(Android Credential Manager)을 띄워 로그인한다.
  /// 서버 클라이언트 ID는 google-services.json에서 자동으로 읽힌다.
  Future<void> signInWithGoogle() async {
    _requireFirebase();
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize();
      _googleReady = true;
    }
    try {
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw const AccountException('Google 인증 정보를 받지 못했어요. 다시 시도해 주세요.');
      await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      await _setMode(AccountMode.signedIn);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const AccountCanceled();
      throw AccountException('Google 로그인에 실패했어요 (${e.code.name})');
    } on FirebaseAuthException catch (e) {
      throw AccountException(_message(e));
    }
  }

  // ---------------------------------------------------------------- 이메일

  Future<void> signInWithEmail(String email, String password) async {
    _requireFirebase();
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password);
      await _setMode(AccountMode.signedIn);
    } on FirebaseAuthException catch (e) {
      throw AccountException(_message(e));
    }
  }

  Future<void> signUpWithEmail(String email, String password) async {
    _requireFirebase();
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email.trim(), password: password);
      await _setMode(AccountMode.signedIn);
    } on FirebaseAuthException catch (e) {
      throw AccountException(_message(e));
    }
  }

  Future<void> sendPasswordReset(String email) async {
    _requireFirebase();
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AccountException(_message(e));
    }
  }

  // ---------------------------------------------------------------- 로그아웃

  /// 로그아웃하면 게스트로 돌아간다. 이 폰에 있는 장소와 설정은 그대로 남는다.
  Future<void> signOut() async {
    if (available) {
      await FirebaseAuth.instance.signOut();
      if (_googleReady) {
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}
      }
    }
    await _setMode(AccountMode.guest);
  }

  // ---------------------------------------------------------------- 탈퇴

  bool get isGoogleAccount => user?.providerData.any((p) => p.providerId == 'google.com') ?? false;

  /// 계정 탈퇴: ① 본인 확인(다시 로그인) → ② 클라우드에 저장된 내 데이터 삭제 → ③ Firebase 계정 삭제 → 게스트로.
  /// Firebase는 최근에 로그인한 경우에만 계정 삭제를 허용하므로 ①을 항상 먼저 한다.
  /// 이 폰에 있는 장소와 설정은 지우지 않는다 (게스트로 계속 쓸 수 있게).
  Future<void> deleteAccount({String? password, required Future<void> Function() deleteCloudData}) async {
    final u = user;
    if (u == null) return;
    try {
      if (isGoogleAccount) {
        final google = GoogleSignIn.instance;
        if (!_googleReady) {
          await google.initialize();
          _googleReady = true;
        }
        final account = await google.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) throw const AccountException('본인 확인에 실패했어요. 다시 시도해 주세요.');
        await u.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      } else {
        if (password == null || password.isEmpty) throw const AccountException('비밀번호를 입력해 주세요');
        await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: password));
      }
      await deleteCloudData();
      await u.delete();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const AccountCanceled();
      throw AccountException('본인 확인에 실패했어요 (${e.code.name})');
    } on FirebaseAuthException catch (e) {
      throw AccountException(_message(e));
    }
    if (_googleReady) {
      try {
        await GoogleSignIn.instance.disconnect();
      } catch (_) {}
    }
    await _setMode(AccountMode.guest);
  }

  void _requireFirebase() {
    if (!available) throw const AccountException('로그인 기능을 쓸 수 없어요 (Firebase 설정 파일이 없어요)');
  }

  static String _message(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => '이메일 형식이 올바르지 않아요',
        'user-disabled' => '사용이 중지된 계정이에요',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => '이메일 또는 비밀번호가 맞지 않아요',
        'email-already-in-use' => '이미 가입된 이메일이에요. 로그인해 주세요',
        'weak-password' => '비밀번호는 6자 이상으로 정해 주세요',
        'network-request-failed' => '인터넷 연결을 확인해 주세요',
        'too-many-requests' => '시도가 너무 많아요. 잠시 후 다시 시도해 주세요',
        'operation-not-allowed' => 'Firebase 콘솔에서 이 로그인 방법이 꺼져 있어요',
        'account-exists-with-different-credential' => '같은 이메일이 다른 방법(Google/이메일)으로 이미 가입돼 있어요',
        _ => '로그인에 실패했어요 (${e.code})',
      };
}

class AccountException implements Exception {
  final String message;
  const AccountException(this.message);
  @override
  String toString() => message;
}

/// 사용자가 로그인 창을 닫은 경우 (오류 메시지를 띄우지 않는다)
class AccountCanceled implements Exception {
  const AccountCanceled();
}
