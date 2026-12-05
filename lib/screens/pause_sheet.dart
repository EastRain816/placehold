import 'package:flutter/material.dart';

import '../app_state.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

/// 02 홈 — 일시 해제 바텀시트. 해제되면 선택한 분(minute)을, 취소하면 null을 돌려준다.
Future<int?> showPauseSheet(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.scrim.withValues(alpha: 0.45),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => const _PauseSheet(),
  );
}

class _PauseSheet extends StatefulWidget {
  const _PauseSheet();
  @override
  State<_PauseSheet> createState() => _PauseSheetState();
}

class _PauseSheetState extends State<_PauseSheet> {
  int minutes = 15;

  Future<void> _confirm() async {
    final s = await Native.pause(minutes);
    AppState.I.setStatus(s);
    if (mounted) Navigator.pop(context, minutes);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 5,
            decoration: BoxDecoration(color: AppColors.fillMuted, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(height: 24),
          Text('얼마나 쉬어갈까요?', style: AppText.w(22, AppText.bold, spacing: -0.44)),
          const SizedBox(height: 6),
          Text('시간이 지나면 자동으로 다시 잠겨요', style: AppText.w(14, AppText.regular, color: AppColors.textSecondary)),
          const SizedBox(height: 24),
          Segmented<int>(
            options: const [(5, '5분'), (15, '15분'), (30, '30분')],
            selected: minutes,
            onChanged: (v) => setState(() => minutes = v),
            itemHeight: 48,
            fontSize: 16,
            background: AppColors.bg,
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: '$minutes분 동안 해제', onTap: _confirm),
        ],
      ),
    );
  }
}
