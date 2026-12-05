import 'dart:convert';

class BlockedApp {
  final String pkg;
  final String label;
  const BlockedApp(this.pkg, this.label);

  Map<String, dynamic> toJson() => {'pkg': pkg, 'label': label};
  factory BlockedApp.fromJson(Map<String, dynamic> j) => BlockedApp(j['pkg'] as String, (j['label'] ?? j['pkg']) as String);
}

/// 감지 반경 선택지(m). 100m면 충분히 넓으므로 25/50/100으로 둔다.
const radiusOptions = [25, 50, 100];
const radiusSegments = [(25, '25m'), (50, '50m'), (100, '100m')];

/// 예전에 저장된 값(예: 200m)도 가장 가까운 선택지로 맞춘다
int snapRadius(int r) =>
    radiusOptions.reduce((a, b) => (r - a).abs() <= (r - b).abs() ? a : b);

class Place {
  final String id;
  final String name;
  final double lat;
  final double lng;
  final int radius;
  final bool enabled;
  final String address;
  final List<BlockedApp> apps;

  const Place({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.radius,
    required this.enabled,
    required this.address,
    required this.apps,
  });

  Place copyWith({String? name, double? lat, double? lng, int? radius, bool? enabled, String? address, List<BlockedApp>? apps}) =>
      Place(
        id: id,
        name: name ?? this.name,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        radius: radius ?? this.radius,
        enabled: enabled ?? this.enabled,
        address: address ?? this.address,
        apps: apps ?? this.apps,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'lat': lat,
        'lng': lng,
        'radius': radius,
        'enabled': enabled,
        'address': address,
        'apps': apps.map((a) => a.toJson()).toList(),
      };

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        radius: snapRadius((j['radius'] ?? 100) as int),
        enabled: (j['enabled'] ?? true) as bool,
        address: (j['address'] ?? '') as String,
        apps: ((j['apps'] ?? []) as List).map((e) => BlockedApp.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );

  static List<Place> listFromJson(String s) =>
      (jsonDecode(s) as List).map((e) => Place.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  static String listToJson(List<Place> l) => jsonEncode(l.map((p) => p.toJson()).toList());

  /// "반경 100m · 앱 6개" / "꺼짐"
  String get subtitle => enabled ? '반경 ${radius}m · 앱 ${apps.length}개' : '꺼짐';
}

class AppStatus {
  final String? activePlaceId;
  final bool simulated;
  final DateTime? pausedUntil;
  final Duration focusToday;
  final int openCountToday;
  final bool notificationsEnabled;
  final bool onboardingDone;

  const AppStatus({
    this.activePlaceId,
    this.simulated = false,
    this.pausedUntil,
    this.focusToday = Duration.zero,
    this.openCountToday = 0,
    this.notificationsEnabled = true,
    this.onboardingDone = false,
  });

  bool get isPaused => pausedUntil != null && pausedUntil!.isAfter(DateTime.now());

  factory AppStatus.fromMap(Map m) {
    final until = (m['pausedUntil'] ?? 0) as int;
    return AppStatus(
      activePlaceId: m['activePlaceId'] as String?,
      simulated: (m['simulated'] ?? false) as bool,
      pausedUntil: until > 0 ? DateTime.fromMillisecondsSinceEpoch(until) : null,
      focusToday: Duration(milliseconds: (m['focusMsToday'] ?? 0) as int),
      openCountToday: (m['openCountToday'] ?? 0) as int,
      notificationsEnabled: (m['notificationsEnabled'] ?? true) as bool,
      onboardingDone: (m['onboardingDone'] ?? false) as bool,
    );
  }
}

/// 위치 권한 단계: always > foreground > approximate > denied
enum LocationAccess { denied, approximate, foreground, always }

class PermissionState {
  final LocationAccess location;
  final bool locationServicesOn;
  final String notifications; // granted | denied | blocked
  final bool accessibility;
  final bool batteryUnrestricted;

  const PermissionState({
    this.location = LocationAccess.denied,
    this.locationServicesOn = true,
    this.notifications = 'denied',
    this.accessibility = false,
    this.batteryUnrestricted = false,
  });

  bool get coreReady => location == LocationAccess.always && accessibility && locationServicesOn;

  String get locationLabel => switch (location) {
        LocationAccess.always => '항상 허용',
        LocationAccess.foreground => '앱 사용 중에만',
        LocationAccess.approximate => '대략적 위치',
        LocationAccess.denied => '허용 안 됨',
      };

  factory PermissionState.fromMap(Map m) => PermissionState(
        location: LocationAccess.values.byName((m['location'] ?? 'denied') as String),
        locationServicesOn: (m['locationServicesOn'] ?? true) as bool,
        notifications: (m['notifications'] ?? 'denied') as String,
        accessibility: (m['accessibility'] ?? false) as bool,
        batteryUnrestricted: (m['batteryUnrestricted'] ?? false) as bool,
      );
}

class DeviceInfo {
  final int sdkInt;
  final String release;
  final String model;
  final String manufacturer; // 소문자 (samsung, google, xiaomi ...)
  final bool hasSeparateBackgroundLocation;
  final bool canRequestBackgroundWithForeground;
  final bool userCanChooseApproximate;
  final bool needsNotificationPermission;
  final bool accessibilityMayBeRestricted;
  final bool hasAsyncGeocoder;

  bool get isSamsung => manufacturer.contains('samsung');

  const DeviceInfo({
    this.sdkInt = 0,
    this.release = '',
    this.model = '',
    this.manufacturer = '',
    this.hasSeparateBackgroundLocation = true,
    this.canRequestBackgroundWithForeground = false,
    this.userCanChooseApproximate = true,
    this.needsNotificationPermission = true,
    this.accessibilityMayBeRestricted = true,
    this.hasAsyncGeocoder = true,
  });

  factory DeviceInfo.fromMap(Map m) => DeviceInfo(
        sdkInt: m['sdkInt'] as int,
        release: m['release'] as String,
        model: m['model'] as String,
        manufacturer: (m['manufacturer'] ?? '') as String,
        hasSeparateBackgroundLocation: m['hasSeparateBackgroundLocation'] as bool,
        canRequestBackgroundWithForeground: m['canRequestBackgroundWithForeground'] as bool,
        userCanChooseApproximate: m['userCanChooseApproximate'] as bool,
        needsNotificationPermission: m['needsNotificationPermission'] as bool,
        accessibilityMayBeRestricted: m['accessibilityMayBeRestricted'] as bool,
        hasAsyncGeocoder: m['hasAsyncGeocoder'] as bool,
      );
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  if (h == 0) return '$m분';
  return '$h시간 $m분';
}
