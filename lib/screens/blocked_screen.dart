import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'pause_sheet.dart';

/// 06 앱 차단됨 — 네이티브 BlockActivity가 "/blocked" 라우트로 띄운다.
class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  String? pkg;
  String label = '';

  @override
  void initState() {
    super.initState();
    _load();
    // 차단 화면이 떠 있는 상태에서 다른 차단 앱을 열면 onNewIntent로 내용만 바뀐다
    Native.setHandler((call) async {
      if (call.method == 'blockInfoChanged') await _load();
    });
  }

  Future<void> _load() async {
    final info = await Native.blockInfo();
    await AppState.I.refresh();
    if (!mounted) return;
    setState(() {
      pkg = info['pkg'] as String?;
      label = (info['label'] as String?) ?? '';
    });
  }

  Future<void> _backToFocus() async {
    await Native.goHome();
    await Native.finish();
  }

  Future<void> _unlock() async {
    final minutes = await showPauseSheet(context);
    if (minutes == null || pkg == null) return;
    await Native.launchApp(pkg!);
    await Native.finish();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final place = s.activePlace;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToFocus();
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 34),
            child: Column(
              children: [
                const Spacer(),
                if (pkg != null)
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AppIconBox(pkg: pkg!, size: 72),
                        Positioned(
                          left: 58,
                          top: 58,
                          child: Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: AppColors.surface, width: 3),
                            ),
                            child: icon('lock_badge', size: 16),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 28),
                Text('$label${_josa(label)} 지금 잠겨 있어요',
                    textAlign: TextAlign.center, style: AppText.w(24, AppText.bold, spacing: -0.48)),
                const SizedBox(height: 8),
                Text(
                  '${place?.name ?? '등록한 장소'}${_eulreul(place?.name ?? '장소')} 벗어나면\n다시 사용할 수 있어요',
                  textAlign: TextAlign.center,
                  style: AppText.w(15, AppText.regular, color: AppColors.textSecondary, height: 1.5),
                ),
                const SizedBox(height: 32),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    children: [
                      _Stat(value: formatDuration(s.status.focusToday), label: '오늘 집중'),
                      Container(width: 1, height: 36, color: AppColors.border),
                      _Stat(value: '${s.status.openCountToday}번', label: '열어본 횟수'),
                    ],
                  ),
                ),
                const Spacer(),
                PrimaryButton(label: '집중으로 돌아가기', onTap: _backToFocus),
                const SizedBox(height: 8),
                TextLinkButton(label: '잠시 해제하기', onTap: _unlock),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat({required this.value, required this.label});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          children: [
            Text(value, style: AppText.w(20, AppText.bold, spacing: -0.4)),
            const SizedBox(height: 4),
            Text(label, style: AppText.w(13, AppText.regular, color: AppColors.textSecondary)),
          ],
        ),
      );
}

bool _hasBatchim(String word) {
  if (word.isEmpty) return false;
  final c = word.codeUnitAt(word.length - 1);
  if (c < 0xAC00 || c > 0xD7A3) return false;
  return (c - 0xAC00) % 28 != 0;
}

String _josa(String w) => _hasBatchim(w) ? '은' : '는';
String _eulreul(String w) => _hasBatchim(w) ? '을' : '를';
