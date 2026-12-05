import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../cloud_sync.dart';
import '../focus_stats.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'friends_screen.dart';

/// 일요일부터. DateTime.weekday(월 1 ~ 일 7)로 찾을 때는 % 7
const weekdayNames = ['일', '월', '화', '수', '목', '금', '토'];

/// 잔디 색 (0 = 빈칸 ~ 5 = 8시간 이상)
const _levels = [
  Color(0xFFF1F3F6),
  Color(0xFFD3DDFB),
  Color(0xFFA3B8F6),
  Color(0xFF6A8AF0),
  Color(0xFF2F5BEA),
  Color(0xFF17307F),
];
const _barColor = Color(0xFFCBD7FB);

/// 잔디에 보여 줄 주 수 (한 달 정도)
const _weeks = 5;
DateTime heatmapStart(DateTime today) => addDays(weekStart(today), -7 * (_weeks - 1));

/// 기록: 위는 최근 한 달의 잔디, 아래는 고른 날이 있는 주의 막대그래프
class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});
  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  FocusStats? stats;
  DateTime? picked; // null이면 오늘

  DateTime get today => dayOf(DateTime.now());
  DateTime get selected => picked ?? today;

  /// 잔디의 첫날. 이보다 이전 기록은 보여 주지 않는다.
  DateTime get firstDay => heatmapStart(today);

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 앱 상태가 갱신될 때마다(30초·앱 복귀) 진행 중인 시간도 다시 읽는다
  @override
  void didUpdateWidget(RecordsScreen old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    final s = await CloudSync.I.focusStats();
    if (mounted) setState(() => stats = s);
  }

  void _pick(DateTime d) => setState(() => picked = d.isBefore(today) ? dayOf(d) : null);

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s == null) return const SizedBox.shrink();
    final diff = s.vsPrevious(today);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        LargeTitle(
          '기록',
          trailing: TextButton.icon(
            onPressed: () => Navigator.of(context).push(FriendsScreen.route()),
            icon: const Icon(Icons.group_outlined, size: 20),
            label: Text('친구', style: AppText.w(15, AppText.bold, color: AppColors.primary)),
          ),
        ),
        const SizedBox(height: 16),
        FocusCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('집중 기록', style: AppText.w(17, AppText.bold)),
              const SizedBox(height: 4),
              Text(
                s.days.isEmpty
                    ? '등록한 장소에 있던 시간이 오늘부터 쌓여요'
                    : '최근 7일 하루 평균 ${formatDuration(s.recentAverage(today))}${_diffText(diff)}',
                style: AppText.w(13, AppText.regular, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              FocusHeatmap(stats: s, first: firstDay, today: today, selected: selected, onPick: _pick),
              const SizedBox(height: 12),
              const FocusLegend(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FocusCard(child: _chart(s)),
      ],
    );
  }

  String _diffText(Duration? d) {
    if (d == null) return '';
    if (d.inMinutes == 0) return ' · 이전 7일과 같아요';
    return '\n이전 7일보다 ${d.isNegative ? '-' : '+'}${formatDuration(d.abs())}';
  }

  Widget _chart(FocusStats s) {
    // 고른 날이 있는 주의 일~토. 이번 주는 오늘까지만.
    final start = weekStart(selected);
    final dates = [
      for (var i = 0; i < 7; i++)
        if (!addDays(start, i).isAfter(today)) addDays(start, i),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${selected.month}월 ${selected.day}일 | ${weekdayNames[selected.weekday % 7]}요일',
                style: AppText.w(15, AppText.regular, color: AppColors.textSecondary),
              ),
            ),
            _Arrow(Icons.chevron_left_rounded, '이전 날',
                selected.isAfter(firstDay) ? () => _pick(addDays(selected, -1)) : null),
            _Arrow(Icons.chevron_right_rounded, '다음 날',
                selected.isBefore(today) ? () => _pick(addDays(selected, 1)) : null),
          ],
        ),
        Text(formatDuration(s.on(selected)), style: AppText.w(28, AppText.bold, spacing: -0.56)),
        const SizedBox(height: 12),
        _Bars(
          values: [for (final d in dates) s.on(d)],
          labels: [for (final d in dates) weekdayNames[d.weekday % 7]],
          selected: dates.indexOf(selected),
          onPick: (i) => _pick(dates[i]),
        ),
      ],
    );
  }
}

class FocusCard extends StatelessWidget {
  final Widget child;
  const FocusCard({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: child,
      );
}

class _Arrow extends StatelessWidget {
  final IconData data;
  final String tip;
  final VoidCallback? onTap;
  const _Arrow(this.data, this.tip, this.onTap);
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: tip,
        icon: Icon(data),
        color: AppColors.textSecondary,
        disabledColor: AppColors.fillMuted,
        visualDensity: VisualDensity.compact,
      );
}

class FocusLegend extends StatelessWidget {
  const FocusLegend({super.key});
  @override
  Widget build(BuildContext context) {
    final style = AppText.w(11, AppText.regular, color: AppColors.textSecondary);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text('10분', style: style),
        const SizedBox(width: 6),
        for (final c in _levels.skip(1))
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2.5)),
          ),
        const SizedBox(width: 6),
        Text('8시간 이상', style: style),
      ],
    );
  }
}

// ---------------------------------------------------------------- 잔디
/// 달력처럼 가로는 일~토, 세로는 주 (맨 아래가 이번 주)
class FocusHeatmap extends StatelessWidget {
  final FocusStats stats;
  final DateTime first;
  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onPick;
  const FocusHeatmap(
      {super.key, required this.stats, required this.first, required this.today, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final small = AppText.w(11, AppText.regular, color: AppColors.textSecondary);
    return Column(
      children: [
        Row(
          children: [
            for (final w in weekdayNames) Expanded(child: Text(w, textAlign: TextAlign.center, style: small)),
          ],
        ),
        const SizedBox(height: 4),
        for (var w = 0; w < _weeks; w++)
          Row(
            children: [
              for (var d = 0; d < 7; d++) Expanded(child: _cell(addDays(first, w * 7 + d))),
            ],
          ),
      ],
    );
  }

  Widget _cell(DateTime day) {
    if (day.isAfter(today)) return const SizedBox(height: 28);
    return Semantics(
      button: true,
      label: '${day.month}월 ${day.day}일 ${formatDuration(stats.on(day))}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onPick(day),
        child: Container(
          height: 24,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: _levels[focusLevel(stats.on(day))],
            borderRadius: BorderRadius.circular(6),
            border: day == selected ? Border.all(color: AppColors.textPrimary, width: 1.5) : null,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 막대그래프 (fl_chart)
class _Bars extends StatelessWidget {
  final List<Duration> values;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onPick;
  const _Bars({required this.values, required this.labels, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final top = chartTopHours(values.reduce((a, b) => a > b ? a : b));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('$top시간', style: AppText.w(12, AppText.regular, color: AppColors.textSecondary)),
        const SizedBox(height: 4),
        SizedBox(
          height: 200,
          child: LayoutBuilder(builder: (context, box) {
            // 이번 주처럼 7일이 안 돼도 막대 너비와 요일 자리는 같게, 왼쪽부터 채운다
            const gap = 7.0;
            final width = math.max(12.0, (box.maxWidth - gap * 6) / 7);
            final radius = BorderRadius.circular(8);
            return BarChart(
              BarChartData(
                minY: 0,
                maxY: top.toDouble(),
                alignment: BarChartAlignment.start,
                groupsSpace: gap,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(horizontalLines: [
                  HorizontalLine(
                      y: top.toDouble(), color: AppColors.textTertiary, strokeWidth: 1, dashArray: const [6, 6]),
                ]),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  topTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (v, meta) {
                        final on = v.toInt() == selected;
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(labels[v.toInt()],
                              style: AppText.w(12, on ? AppText.bold : AppText.regular,
                                  color: on ? AppColors.primary : AppColors.textSecondary)),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  handleBuiltInTouches: false,
                  allowTouchBarBackDraw: true,
                  touchCallback: (e, r) {
                    final i = r?.spot?.touchedBarGroupIndex;
                    if (e is FlTapUpEvent && i != null) onPick(i);
                  },
                ),
                barGroups: [
                  for (var i = 0; i < values.length; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                        toY: values[i].inSeconds / 3600,
                        width: width,
                        color: i == selected ? AppColors.primary : _barColor,
                        borderRadius: radius,
                        backDrawRodData:
                            BackgroundBarChartRodData(show: true, toY: top.toDouble(), color: AppColors.bg),
                      ),
                    ]),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}
