import 'package:flutter_test/flutter_test.dart';
import 'package:placehold/focus_stats.dart';

void main() {
  Duration h(num v) => Duration(minutes: (v * 60).round());

  test('자정을 넘긴 구간은 날짜별로 나뉜다', () {
    final s = FocusStats.fromSessions([(DateTime(2026, 12, 2, 22), DateTime(2026, 12, 4, 1, 30))]);
    expect(s.on(DateTime(2026, 12, 2)), h(2));
    expect(s.on(DateTime(2026, 12, 3)), h(24));
    expect(s.on(DateTime(2026, 12, 4)), h(1.5));
  });

  test('같은 날 여러 구간은 더해진다', () {
    final s = FocusStats.fromSessions([
      (DateTime(2026, 12, 3, 9), DateTime(2026, 12, 3, 10)),
      (DateTime(2026, 12, 3, 13), DateTime(2026, 12, 3, 15)),
    ]);
    expect(s.on(DateTime(2026, 12, 3, 20)), h(3));
  });

  test('잔디 색 단계 경계', () {
    expect([0, 9 / 60, 10 / 60, 1.99, 2, 4, 6, 7.99, 8, 15].map((v) => focusLevel(h(v))),
        [0, 0, 1, 1, 2, 3, 4, 4, 5, 5]);
  });

  test('주 시작은 일요일', () {
    expect(weekStart(DateTime(2026, 12, 3)), DateTime(2026, 11, 29)); // 목
    expect(weekStart(DateTime(2026, 12, 6)), DateTime(2026, 12, 6)); // 일
    expect(weekStart(DateTime(2026, 12, 5)), DateTime(2026, 11, 29)); // 토
  });

  test('최근 7일 평균과 그 전 7일 비교', () {
    final today = DateTime(2026, 12, 16);
    final s = FocusStats({
      DateTime(2026, 12, 2): h(50), // 14일 전: 비교에 들어가지 않는다
      DateTime(2026, 12, 3): h(7),
      DateTime(2026, 12, 10): h(7),
      DateTime(2026, 12, 16): h(7),
    });
    expect(s.recentAverage(today), h(2));
    expect(s.vsPrevious(today), h(1));
    // 기록을 시작한 지 이틀째: 이틀로 나누고, 비교는 하지 않는다
    final early = FocusStats({DateTime(2026, 12, 15): h(1), DateTime(2026, 12, 16): h(3)});
    expect(early.recentAverage(today), h(2));
    expect(early.vsPrevious(today), isNull);
    expect(const FocusStats({}).recentAverage(today), Duration.zero);
  });

  test('막대그래프 눈금', () {
    expect([0, 0.5, 2, 3.3, 12, 13].map((v) => chartTopHours(h(v))), [2, 2, 2, 4, 12, 14]);
  });

  test('폰과 계정 기록은 날짜마다 더 긴 쪽으로 합치고, 저장 형식은 되돌릴 수 있다', () {
    final a = {DateTime(2026, 12, 1): h(1), DateTime(2026, 12, 2): h(5)};
    final b = {DateTime(2026, 12, 1): h(3), DateTime(2026, 12, 3): h(2)};
    final m = mergeDays(a, b);
    expect(m, {DateTime(2026, 12, 1): h(3), DateTime(2026, 12, 2): h(5), DateTime(2026, 12, 3): h(2)});
    expect(mergeDays(m, b), m);
    expect(encodeDays(m)['2026-12-01'], 3 * 3600);
    expect(decodeDays(encodeDays(m)), m);
    expect(decodeDays(null), isEmpty);
  });
}
