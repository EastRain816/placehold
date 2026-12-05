import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account.dart';
import '../focus_stats.dart';
import '../friends.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login_screen.dart';
import 'records_screen.dart';

Future<void> _run(BuildContext context, Future<String?> Function() job) async {
  String? msg;
  try {
    msg = await job().timeout(const Duration(seconds: 10));
  } catch (e) {
    msg = Friends.message(e);
  }
  if (msg != null && context.mounted) toast(context, msg);
}

Widget _page(BuildContext context, String title, Widget body) => Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          NavBar(title: title, leadingIcon: 'chevron_left', onLeading: () => Navigator.pop(context)),
          Expanded(child: body),
        ]),
      ),
    );

Widget _notice(String text, [Widget? action]) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(text,
            textAlign: TextAlign.center,
            style: AppText.w(15, AppText.regular, color: AppColors.textSecondary, height: 1.5)),
        if (action != null) ...[const SizedBox(height: 20), action],
      ]),
    );

/// 친구: 내 코드, 친구 추가, 받은·보낸 요청, 친구 목록
class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key});
  static Route<void> route() => MaterialPageRoute(builder: (_) => const FriendsScreen());

  @override
  Widget build(BuildContext context) => _page(
        context,
        '친구',
        ListenableBuilder(
          listenable: Account.I,
          builder: (context, _) {
            final u = Account.I.user;
            if (u == null) {
              return _notice('로그인하면 친구와 집중 기록을 함께 볼 수 있어요',
                  PrimaryButton(label: '로그인', onTap: () => Navigator.of(context).push(LoginScreen.route())));
            }
            return _Body(key: ValueKey(u.uid), uid: u.uid);
          },
        ),
      );
}

class _Body extends StatefulWidget {
  final String uid;
  const _Body({super.key, required this.uid});
  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final mine = Friends.profile(widget.uid);
  late final links = Friends.list();
  final code = TextEditingController();
  final nickname = TextEditingController();

  @override
  void initState() {
    super.initState();
    Friends.publish(); // 친구에게 보일 기록을 최신으로
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: mine,
        builder: (context, snap) {
          if (snap.hasError) return _notice(Friends.message(snap.error));
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          }
          final p = snap.data;
          return p == null ? _setup() : _main(p);
        },
      );

  Widget _setup() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const SectionLabel('닉네임'),
          const SizedBox(height: 10),
          InputField(controller: nickname, hint: '친구에게 보일 이름 (12자까지)'),
          const SizedBox(height: 10),
          const Caption('친구가 되면 서로의 날짜별 집중 시간을 볼 수 있어요.'),
          const SizedBox(height: 24),
          PrimaryButton(
            label: '친구 기능 시작',
            onTap: () => _run(context, () async {
              final n = nickname.text.trim();
              if (n.isEmpty || n.length > 12) return '닉네임을 1~12자로 입력해 주세요';
              FocusScope.of(context).unfocus();
              await Friends.create(n);
              return null;
            }),
          ),
        ],
      );

  Widget _main(Profile p) => StreamBuilder(
        stream: links,
        builder: (context, snap) {
          if (snap.hasError) return _notice(Friends.message(snap.error));
          final all = snap.data ?? const <Friendship>[];
          final received = all.where((f) => !f.accepted && !f.fromMe).toList();
          final sent = all.where((f) => !f.accepted && f.fromMe).toList();
          final friends = all.where((f) => f.accepted).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
            children: [
              CardGroup(children: [
                ListRow(
                  title: p.nickname,
                  subtitle: '내 친구 코드 ${p.code}',
                  value: '복사',
                  valueEmphasis: true,
                  chevron: false,
                  onTap: () => _run(context, () async {
                    await Clipboard.setData(ClipboardData(text: p.code));
                    return '친구 코드를 복사했어요';
                  }),
                ),
              ]),
              const SizedBox(height: 24),
              const SectionLabel('친구 추가'),
              const SizedBox(height: 10),
              InputField(controller: code, hint: '친구 코드 8자리'),
              const SizedBox(height: 10),
              PrimaryButton(
                label: '친구 요청',
                onTap: () => _run(context, () async {
                  FocusScope.of(context).unfocus();
                  final m = await Friends.request(code.text, p);
                  code.clear();
                  return m;
                }),
              ),
              if (received.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionLabel('받은 요청'),
                const SizedBox(height: 10),
                CardGroup(children: [for (final f in received) _request(f)]),
              ],
              if (sent.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionLabel('보낸 요청'),
                const SizedBox(height: 10),
                CardGroup(children: [for (final f in sent) _request(f)]),
              ],
              const SizedBox(height: 24),
              const SectionLabel('친구'),
              const SizedBox(height: 10),
              CardGroup(children: [
                if (friends.isEmpty)
                  const ListRow(title: '아직 친구가 없어요', titleColor: AppColors.textTertiary, chevron: false),
                for (final f in friends) _FriendRow(key: ValueKey(f.id), f: f),
              ]),
            ],
          );
        },
      );

  Widget _request(Friendship f) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(children: [
          Expanded(child: Text(f.otherName, style: AppText.w(16, AppText.medium))),
          TextButton(
            onPressed: () => _run(context, () async {
              await Friends.remove(f.id);
              return null;
            }),
            child: Text(f.fromMe ? '취소' : '거절', style: const TextStyle(color: AppColors.textSecondary)),
          ),
          if (!f.fromMe)
            TextButton(
              onPressed: () => _run(context, () async {
                await Friends.accept(f.id);
                return '${f.otherName}님과 친구가 됐어요';
              }),
              child: const Text('수락'),
            ),
        ]),
      );
}

class _FriendRow extends StatefulWidget {
  final Friendship f;
  const _FriendRow({super.key, required this.f});
  @override
  State<_FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends State<_FriendRow> {
  late final stream = Friends.profile(widget.f.other);
  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: stream,
        builder: (context, snap) {
          final p = snap.data;
          final week = p?.stats.sum(addDays(dayOf(DateTime.now()), -6), 7);
          return ListRow(
            title: p?.nickname ?? widget.f.otherName,
            subtitle: p == null ? null : '최근 7일 ${formatDuration(week!)}',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FriendScreen(f: widget.f))),
          );
        },
      );
}

/// 친구 한 명의 최근 5주 잔디
class FriendScreen extends StatefulWidget {
  final Friendship f;
  const FriendScreen({super.key, required this.f});
  @override
  State<FriendScreen> createState() => _FriendScreenState();
}

class _FriendScreenState extends State<FriendScreen> {
  late final stream = Friends.profile(widget.f.other);
  DateTime selected = dayOf(DateTime.now());

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('친구를 끊을까요?'),
        content: const Text('서로의 기록을 더 이상 볼 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('끊기', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(context, () async {
      await Friends.remove(widget.f.id);
      if (mounted) Navigator.pop(context);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: stream,
        builder: (context, snap) {
          final p = snap.data;
          final today = dayOf(DateTime.now());
          return _page(
            context,
            p?.nickname ?? widget.f.otherName,
            snap.hasError
                ? _notice('이 친구의 기록을 볼 수 없어요')
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      if (p != null)
                        FocusCard(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${selected.month}월 ${selected.day}일 | ${weekdayNames[selected.weekday % 7]}요일',
                                style: AppText.w(15, AppText.regular, color: AppColors.textSecondary)),
                            Text(formatDuration(p.stats.on(selected)), style: AppText.w(28, AppText.bold)),
                            const SizedBox(height: 16),
                            FocusHeatmap(
                              stats: p.stats,
                              first: heatmapStart(today),
                              today: today,
                              selected: selected,
                              onPick: (d) => setState(() => selected = d),
                            ),
                            const SizedBox(height: 12),
                            const FocusLegend(),
                          ]),
                        ),
                      const SizedBox(height: 12),
                      const Caption('친구가 앱을 마지막으로 연 때까지의 기록이에요.'),
                      const SizedBox(height: 12),
                      TextLinkButton(label: '친구 끊기', color: AppColors.danger, onTap: _remove),
                    ],
                  ),
          );
        },
      );
}
