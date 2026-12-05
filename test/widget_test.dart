import 'package:flutter_test/flutter_test.dart';
import 'package:placehold/models.dart';

void main() {
  test('Place JSON round-trip', () {
    const p = Place(
      id: '1', name: '역삼동 중앙도서관', lat: 37.5, lng: 127.03, radius: 100,
      enabled: true, address: '서울 강남구 역삼동', apps: [BlockedApp('com.google.android.youtube', '유튜브')],
    );
    final back = Place.listFromJson(Place.listToJson([p])).single;
    expect(back.name, p.name);
    expect(back.apps.single.pkg, 'com.google.android.youtube');
    expect(back.subtitle, '반경 100m · 앱 1개');
  });

  test('formatDuration', () {
    expect(formatDuration(const Duration(hours: 2, minutes: 45)), '2시간 45분');
    expect(formatDuration(const Duration(minutes: 7)), '7분');
  });

  test('snapRadius maps old values to 25/50/100', () {
    expect(snapRadius(200), 100);
    expect(snapRadius(50), 50);
    expect(snapRadius(30), 25);
  });
}
