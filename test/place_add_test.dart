import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:placehold/models.dart';
import 'package:placehold/screens/place_add_screen.dart';

/// 새 장소의 이름: 직접 적은 이름 > 검색 결과 이름 > 주소
void main() {
  Future<Place> add(WidgetTester tester, {String? name, String? search}) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    String? saved;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('placehold/native'), (c) async {
      switch (c.method) {
        case 'lastLocation' || 'currentLocation':
          return {'lat': 36.1, 'lng': 129.3};
        case 'reverseGeocode':
          return '한동로 558';
        case 'searchAddress':
          return [
            {'lat': 37.5, 'lng': 127.0, 'address': '서울역'}
          ];
        case 'savePlaces':
          saved = c.arguments as String;
          return '';
        case 'getStatus' || 'checkNow':
          return <String, Object?>{};
      }
      return null;
    });
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: const PlaceAddScreen()));
    await tester.pumpAndSettle();
    if (name != null) await tester.enterText(find.byType(TextField).at(0), name);
    if (search != null) {
      await tester.enterText(find.byType(TextField).at(1), search);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('장소 추가'));
    await tester.pumpAndSettle();
    return Place.listFromJson(saved!).last;
  }

  testWidgets('직접 적은 이름은 검색해도 유지된다', (t) async {
    final p = await add(t, name: '내 자리', search: 'seoul');
    expect((p.name, p.address), ('내 자리', '서울역'));
  });
  testWidgets('이름을 비우면 검색 결과 이름', (t) async => expect((await add(t, search: 'seoul')).name, '서울역'));
  testWidgets('검색도 안 하면 주소', (t) async => expect((await add(t)).name, '한동로 558'));
}
