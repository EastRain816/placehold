import 'package:flutter/material.dart';

import '../account.dart';
import '../app_state.dart';
import '../cloud_sync.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login_screen.dart';
import 'permission_screen.dart';

/// 05 설정
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final d = s.device;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const LargeTitle('설정'),
        const SizedBox(height: 16),
        if (Account.I.available) ...[
          // const로 두면 로그인·동기화 상태가 바뀌어도 다시 그려지지 않는다 → 직접 구독하는 위젯으로
          _AccountCard(),
          const SizedBox(height: 16),
        ],
        CardGroup(children: [
          ListRow(
            title: '알림',
            subtitle: '장소 진입·해제 시 알려줘요',
            chevron: false,
            toggle: s.status.notificationsEnabled && s.perms.notifications == 'granted',
            onToggle: (v) async {
              await Native.setNotificationsEnabled(v);
              // 켤 때 권한이 없으면 버전에 맞게 요청 (API 33+ 런타임 권한 / 그 이하 설정 화면)
              if (v && s.perms.notifications != 'granted') s.setPerms(await Native.requestNotifications());
              await s.refreshStatus();
              CloudSync.I.schedulePush();
            },
          ),
        ]),
        const SizedBox(height: 16),
        CardGroup(children: [
          ListRow(
            title: '홈 화면에 위젯 추가',
            subtitle: '오늘 집중 시간과 최근 5주 기록',
            onTap: () async {
              if (!await Native.pinWidget() && context.mounted) {
                toast(context, '홈 화면을 길게 눌러 위젯에서 PlaceHold를 추가해 주세요');
              }
            },
          ),
          ListRow(title: '개인정보 및 위치정보', onTap: () => _showPrivacy(context)),
        ]),
        const SizedBox(height: 16),
        CardGroup(children: [
          ListRow(
            title: '권한 및 버전 정보',
            value: 'API ${d.sdkInt}',
            onTap: () => Navigator.of(context).push(PermissionScreen.route()),
          ),
        ]),
        const SizedBox(height: 16),
        Caption(Account.I.signedIn
            ? '실시간 위치는 기기 안에서만 처리돼요.'
            : ''),
        // 로그아웃·계정 탈퇴는 실수로 누르지 않도록 맨 아래에 둔다
        if (Account.I.available) _AccountActions(),
      ],
    );
  }

  void _showPrivacy(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + MediaQuery.viewPaddingOf(c).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('개인정보 및 위치정보', style: AppText.w(20, AppText.bold)),
            const SizedBox(height: 12),
            Text(
              '• 위치는 등록한 장소에 들어왔는지 판단하는 데만 사용해요.\n'
              '• 장소, 설정, 날짜별 집중 시간은 이 기기에 저장되고, 로그인하면 내 계정에도 백업돼요.\n'
              '• 열어본 횟수는 이 기기에만 저장돼요.\n'
              '• 친구 기능을 쓰면 수락한 친구에게 닉네임과 날짜별 집중 시간이 보여요.\n'
              '• 접근성 서비스는 지금 열린 앱의 패키지 이름만 확인하고, 화면 내용은 읽지 않아요.',
              style: AppText.w(14, AppText.regular, color: AppColors.textSecondary, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

/// 계정 상태 카드 (맨 위): 게스트면 로그인 안내, 로그인 상태면 계정·동기화 상태·지금 동기화
class _AccountCard extends StatelessWidget {
  String _ago(DateTime? t) {
    if (t == null) return '아직 동기화 안 됨';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '방금 동기화됨';
    if (d.inHours < 1) return '${d.inMinutes}분 전 동기화됨';
    if (d.inDays < 1) return '${d.inHours}시간 전 동기화됨';
    return '${t.month}/${t.day} 동기화됨';
  }

  Future<void> _syncNow(BuildContext context) async {
    final sync = CloudSync.I;
    await sync.syncNow(askConflict: (c, p) => askSyncConflict(context, c, p));
    if (!context.mounted) return;
    toast(context, sync.lastError ?? '동기화했어요');
  }

  @override
  Widget build(BuildContext context) {
    // 로그인·동기화 상태가 바뀌면 이 카드만 다시 그린다
    return ListenableBuilder(
      listenable: Listenable.merge([Account.I, CloudSync.I]),
      builder: (context, _) {
        final a = Account.I;
        final sync = CloudSync.I;
        if (!a.signedIn) {
          return CardGroup(children: [
            ListRow(
              title: '게스트로 사용 중',
              subtitle: '로그인하면 장소와 설정을 다른 폰에서도 쓸 수 있어요',
              value: '로그인',
              valueEmphasis: true,
              onTap: () => Navigator.of(context).push(LoginScreen.route()),
            ),
          ]);
        }
        return CardGroup(children: [
          ListRow(
            title: a.label,
            subtitle: '${a.providerLabel} 계정 · ${sync.syncing ? '동기화 중…' : _ago(sync.lastSyncedAt)}',
            chevron: false,
          ),
          ListRow(
            title: '지금 동기화',
            subtitle: sync.lastError,
            value: sync.syncing ? '동기화 중…' : null,
            onTap: sync.syncing ? null : () => _syncNow(context),
          ),
        ]);
      },
    );
  }
}

/// 맨 아래: 로그아웃 → 계정 탈퇴 (로그인 상태에서만)
class _AccountActions extends StatelessWidget {
  Future<void> _signOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('로그아웃할까요?'),
        content: const Text('이 폰의 장소와 설정, 집중 기록은 그대로 남고, 이후 변경은 내 계정에 백업되지 않아요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('로그아웃')),
        ],
      ),
    );
    if (ok != true) return;
    // 마지막 기록까지 올리고 로그아웃 (인터넷이 없으면 기다리지 않는다)
    await CloudSync.I.pushRecords().timeout(const Duration(seconds: 4), onTimeout: () {});
    await CloudSync.I.reset();
    await Account.I.signOut();
    if (context.mounted) toast(context, '로그아웃했어요. 이제 게스트로 사용해요');
  }

  Future<void> _delete(BuildContext context) async {
    final a = Account.I;
    final password = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('계정을 탈퇴할까요?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('내 계정에 백업된 장소와 설정, 집중 기록, 친구 목록이 영구히 삭제되고, 되돌릴 수 없어요.\n'
                '이 폰에 있는 장소와 설정은 남아서 게스트로 계속 쓸 수 있어요.'),
            const SizedBox(height: 12),
            Text(a.isGoogleAccount ? '본인 확인을 위해 Google 계정을 한 번 더 선택해요.' : '본인 확인을 위해 비밀번호를 입력해 주세요.',
                style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
            if (!a.isGoogleAccount) ...[
              const SizedBox(height: 8),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(hintText: '비밀번호'),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('탈퇴', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await a.deleteAccount(password: password.text, deleteCloudData: CloudSync.I.deleteCloudData);
      if (context.mounted) toast(context, '계정을 탈퇴했어요. 이 폰에서는 게스트로 계속 쓸 수 있어요');
    } on AccountCanceled {
      // 본인 확인 창을 닫음
    } on AccountException catch (e) {
      if (context.mounted) toast(context, e.message);
    } catch (e) {
      if (context.mounted) toast(context, '탈퇴하지 못했어요: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Account.I,
      builder: (context, _) {
        if (!Account.I.signedIn) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            children: [
              CardGroup(children: [
                ListRow(
                  title: '로그아웃',
                  subtitle: '이 폰의 장소와 설정은 그대로 남아요',
                  titleColor: AppColors.danger,
                  chevron: false,
                  onTap: () => _signOut(context),
                ),
              ]),
              const SizedBox(height: 4),
              TextLinkButton(label: '계정 탈퇴', color: AppColors.textTertiary, onTap: () => _delete(context)),
            ],
          ),
        );
      },
    );
  }
}
