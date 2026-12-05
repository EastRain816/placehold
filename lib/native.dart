import 'package:flutter/services.dart';

import 'models.dart';

/// 네이티브(Kotlin) 쪽 기능을 부르는 얇은 래퍼. 채널 이름과 메서드는 NativeBridge.kt와 맞춘다.
class Native {
  static const _ch = MethodChannel('placehold/native');

  static void setHandler(Future<dynamic> Function(MethodCall call)? handler) => _ch.setMethodCallHandler(handler);

  static Future<DeviceInfo> deviceInfo() async => DeviceInfo.fromMap(await _ch.invokeMethod('getDeviceInfo') as Map);

  static Future<PermissionState> permissions() async => PermissionState.fromMap(await _ch.invokeMethod('getPermissions') as Map);
  static Future<PermissionState> requestLocation() async => PermissionState.fromMap(await _ch.invokeMethod('requestLocation') as Map);
  static Future<PermissionState> requestBackground() async =>
      PermissionState.fromMap(await _ch.invokeMethod('requestBackground') as Map);
  static Future<PermissionState> requestNotifications() async =>
      PermissionState.fromMap(await _ch.invokeMethod('requestNotifications') as Map);
  static Future<void> openAccessibilitySettings() => _ch.invokeMethod('openAccessibilitySettings');
  static Future<void> openAppDetails() => _ch.invokeMethod('openAppDetails');
  static Future<void> openLocationSettings() => _ch.invokeMethod('openLocationSettings');
  static Future<void> requestBatteryUnrestricted() => _ch.invokeMethod('requestBatteryUnrestricted');

  static Future<List<Place>> places() async => Place.listFromJson(await _ch.invokeMethod('getPlaces') as String);
  static Future<String> savePlaces(List<Place> l) async => (await _ch.invokeMethod('savePlaces', Place.listToJson(l))) as String;
  static Future<Map> checkNow() async => (await _ch.invokeMethod('checkNow')) as Map;
  /// 기기가 마지막으로 알던 위치 (즉시 반환, 없으면 null)
  static Future<({double lat, double lng})?> lastLocation() async {
    final m = await _ch.invokeMethod('lastLocation') as Map?;
    if (m == null) return null;
    return (lat: (m['lat'] as num).toDouble(), lng: (m['lng'] as num).toDouble());
  }

  /// 지금 위치 (GPS를 새로 잡아야 하면 몇 초 걸린다)
  static Future<({double lat, double lng})?> currentLocation() async {
    final m = await _ch.invokeMethod('currentLocation') as Map?;
    if (m == null) return null;
    return (lat: (m['lat'] as num).toDouble(), lng: (m['lng'] as num).toDouble());
  }

  static Future<String?> reverseGeocode(double lat, double lng) async =>
      await _ch.invokeMethod('reverseGeocode', {'lat': lat, 'lng': lng}) as String?;
  static Future<List<Map>> searchAddress(String q) async => ((await _ch.invokeMethod('searchAddress', q)) as List).cast<Map>();

  static Future<AppStatus> status() async => AppStatus.fromMap(await _ch.invokeMethod('getStatus') as Map);

  /// [since] 이후의 집중 구간들. 진행 중인 구간도 포함한다.
  static Future<List<(DateTime, DateTime)>> focusSessions(DateTime since) async {
    final l = ((await _ch.invokeMethod('getFocusSessions', since.millisecondsSinceEpoch)) as List).cast<int>();
    return [
      for (var i = 0; i + 1 < l.length; i += 2)
        (DateTime.fromMillisecondsSinceEpoch(l[i]), DateTime.fromMillisecondsSinceEpoch(l[i + 1])),
    ];
  }

  static Future<AppStatus> pause(int minutes) async => AppStatus.fromMap(await _ch.invokeMethod('pause', minutes) as Map);
  static Future<AppStatus> resume() async => AppStatus.fromMap(await _ch.invokeMethod('resume') as Map);
  static Future<void> setNotificationsEnabled(bool v) => _ch.invokeMethod('setNotificationsEnabled', v);
  static Future<void> setOnboardingDone(bool v) => _ch.invokeMethod('setOnboardingDone', v);
  static Future<bool> pinWidget() async => await _ch.invokeMethod<bool>('pinWidget') ?? false;
  static Future<String> deviceId() async => (await _ch.invokeMethod<String>('getDeviceId'))!;
  static Future<String?> kvGet(String key) async => await _ch.invokeMethod<String>('kvGet', key);
  static Future<void> kvSet(String key, String? value) => _ch.invokeMethod('kvSet', {'key': key, 'value': value});

  static Future<List<InstalledApp>> installedApps() async {
    final l = (await _ch.invokeMethod('getInstalledApps')) as List;
    return l.map((e) {
      final m = e as Map;
      return InstalledApp(m['pkg'] as String, m['label'] as String, m['icon'] as Uint8List);
    }).toList();
  }

  static final Map<String, Uint8List?> _iconCache = {};
  static Future<Uint8List?> appIcon(String pkg) async =>
      _iconCache[pkg] ??= await _ch.invokeMethod<Uint8List>('getAppIcon', pkg);

  static Future<bool> launchApp(String pkg) async => (await _ch.invokeMethod('launchApp', pkg)) as bool;
  static Future<void> goHome() => _ch.invokeMethod('goHome');
  static Future<void> finish() => _ch.invokeMethod('finish');
  static Future<Map> blockInfo() async => (await _ch.invokeMethod('getBlockInfo')) as Map;
}

class InstalledApp {
  final String pkg;
  final String label;
  final Uint8List icon;
  const InstalledApp(this.pkg, this.label, this.icon);
}
