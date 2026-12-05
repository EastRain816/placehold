import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:placehold/focus_stats.dart';
import 'package:placehold/screens/records_screen.dart';
import 'package:placehold/theme.dart';

/// 예시 기록으로 기록 화면이 오류 없이 그려지고 화살표가 하루씩 움직이는지 확인한다.
/// SHOT=파일경로 를 주면 화면을 PNG로 남긴다 (SHOT_FONT: 한글 글꼴 파일).
void main() {
  testWidgets('기록 화면', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3; // 갤럭시 A8 (360dp)
    addTearDown(tester.view.reset);

    final today = dayOf(DateTime.now());
    final list = <int>[];
    for (var i = 1; i < 130; i++) {
      final minutes = (i * 37 + i * i * 13) % 600;
      if (i % 3 == 0) continue;
      final start = DateTime(today.year, today.month, today.day - i, 9);
      list.addAll([start.millisecondsSinceEpoch, start.add(Duration(minutes: minutes)).millisecondsSinceEpoch]);
    }
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('placehold/native'), (c) async => c.method == 'getFocusSessions' ? list : null);

    final font = Platform.environment['SHOT_FONT'];
    if (font != null) {
      final bytes = File(font).readAsBytesSync();
      await (FontLoader('Shot')..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
    }
    Future<void> shot(String name) async {
      final dir = Platform.environment['SHOT'];
      if (dir != null) await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$dir/$name.png')));
    }

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme().copyWith(textTheme: buildTheme().textTheme.apply(fontFamily: font == null ? null : 'Shot')),
      home: const Scaffold(body: SafeArea(child: RecordsScreen())),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(BarChart), findsOneWidget);
    String label(DateTime d) => '${d.month}월 ${d.day}일 | ';
    expect(find.textContaining(label(today)), findsOneWidget);
    expect(find.text('주'), findsNothing);
    // 이번 주는 일요일부터 오늘까지, 지난주는 일~토 7일
    int bars() => tester.widget<BarChart>(find.byType(BarChart)).data.barGroups.length;
    expect(bars(), today.weekday % 7 + 1);
    await shot('rec_today');
    for (var i = 1; i <= 8; i++) {
      await tester.tap(find.byTooltip('이전 날'));
      await tester.pumpAndSettle();
      expect(find.textContaining(label(addDays(today, -i))), findsOneWidget);
      expect(bars(), i <= today.weekday % 7 ? today.weekday % 7 + 1 : 7);
    }
    await shot('rec_back8');
    await tester.tap(find.byTooltip('다음 날'));
    await tester.pumpAndSettle();
    expect(find.textContaining(label(addDays(today, -7))), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
