/// 집중 기록 계산 (화면·네이티브와 무관한 순수 함수 — test/focus_stats_test.dart에서 검증)
library;

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// 하루 단위 이동. Duration(days: 1) 대신 달력으로 더해 서머타임이 있는 지역에서도 어긋나지 않는다.
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// 그 주의 일요일 (한 주는 일~토). 홈 화면 위젯(FocusWidget.kt)도 같은 기준이다.
DateTime weekStart(DateTime d) => addDays(d, -(d.weekday % 7));

/// 잔디 색 단계: 0 = 빈칸(10분 미만), 1 = 2시간 미만, 2시간마다 한 단계, 5 = 8시간 이상
int focusLevel(Duration d) {
  if (d.inMinutes < 10) return 0;
  return (d.inHours ~/ 2 + 1).clamp(1, 5);
}

/// 폰 기록과 계정 기록을 합친다: 날짜마다 더 긴 쪽을 쓴다.
/// (더하면 같은 시간이 두 번 셀 수 있고, 몇 번을 합쳐도 결과가 같아야 안전하게 다시 올릴 수 있다)
Map<DateTime, Duration> mergeDays(Map<DateTime, Duration> a, Map<DateTime, Duration> b) {
  final out = {...a};
  b.forEach((d, v) {
    if (v > (out[d] ?? Duration.zero)) out[d] = v;
  });
  return out;
}

/// 계정에 저장하는 형식: {'2026-12-03': 초}
Map<String, int> encodeDays(Map<DateTime, Duration> days) => {
      for (final e in days.entries) e.key.toIso8601String().substring(0, 10): e.value.inSeconds.clamp(0, 86400),
    };

Map<DateTime, Duration> decodeDays(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if (DateTime.tryParse('${e.key}') != null && e.value is num)
            DateTime.parse('${e.key}'): Duration(seconds: (e.value as num).toInt()),
    };

class FocusStats {
  /// 날짜(0시) → 그날 집중 시간
  final Map<DateTime, Duration> days;
  const FocusStats(this.days);

  /// 구간들을 자정 기준으로 나눠 날짜별로 더한다
  factory FocusStats.fromSessions(Iterable<(DateTime, DateTime)> sessions) {
    final days = <DateTime, Duration>{};
    for (final (start, end) in sessions) {
      var s = start;
      while (s.isBefore(end)) {
        final day = dayOf(s);
        final next = addDays(day, 1);
        final e = end.isBefore(next) ? end : next;
        days[day] = (days[day] ?? Duration.zero) + e.difference(s);
        s = e;
      }
    }
    return FocusStats(days);
  }

  Duration on(DateTime d) => days[dayOf(d)] ?? Duration.zero;

  /// [from]부터 [count]일 동안의 합계
  Duration sum(DateTime from, int count) {
    var t = Duration.zero;
    for (var i = 0; i < count; i++) {
      t += on(addDays(from, i));
    }
    return t;
  }

  /// 최근 7일(오늘 포함) 하루 평균. 기록을 시작한 지 7일이 안 됐으면 시작한 날부터 나눈다.
  Duration recentAverage(DateTime today) {
    var n = 7;
    while (n > 1 && !days.keys.any((d) => !d.isAfter(addDays(today, 1 - n)))) {
      n--;
    }
    return sum(addDays(today, 1 - n), n) ~/ n;
  }

  /// 최근 7일의 하루 평균이 그 전 7일보다 얼마나 다른지. 그 전 7일이 모두 기록 기간이 아니면 비교하지 않는다(null).
  Duration? vsPrevious(DateTime today) {
    if (!days.keys.any((d) => !d.isAfter(addDays(today, -13)))) return null;
    return (sum(addDays(today, -6), 7) - sum(addDays(today, -13), 7)) ~/ 7;
  }
}

/// 막대그래프 눈금 최댓값(시간): 2시간 단위로 올림
int chartTopHours(Duration max) {
  final h = (max.inMinutes / 60 / 2).ceil() * 2;
  return h < 2 ? 2 : h;
}
