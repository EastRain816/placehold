import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'cloud_sync.dart';
import 'models.dart';
import 'native.dart';

/// 앱 전역 상태. 실제 데이터는 네이티브 저장소에 있고, 여기서는 읽어 와서 화면에 뿌린다.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  List<Place> places = [];
  AppStatus status = const AppStatus();
  PermissionState perms = const PermissionState();
  DeviceInfo device = const DeviceInfo();
  String? lastGeofenceMessage;
  bool loaded = false;
  Timer? _ticker;

  Place? get activePlace {
    final id = status.activePlaceId;
    if (id == null) return null;
    for (final p in places) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> init() async {
    device = await Native.deviceInfo();
    await refresh();
    loaded = true;
    notifyListeners();
    // 집중 시간·일시 해제 남은 시간 표시를 위해 30초마다 상태만 다시 읽는다
    _ticker ??= Timer.periodic(const Duration(seconds: 30), (_) => refreshStatus());
  }

  Future<void> refresh() async {
    places = await Native.places();
    perms = await Native.permissions();
    status = await Native.status();
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    status = await Native.status();
    notifyListeners();
  }

  /// 지오펜스 지연을 보정하기 위해 현재 위치로 진입 여부를 직접 확인한다
  Future<void> checkLocationNow() async {
    try {
      await Native.checkNow();
    } on PlatformException catch (_) {}
    await refreshStatus();
  }

  Future<void> savePlaces(List<Place> l) async {
    places = l;
    notifyListeners();
    lastGeofenceMessage = await Native.savePlaces(l);
    status = await Native.status();
    notifyListeners();
    CloudSync.I.schedulePush(); // 로그인 상태면 내 계정에 백업
  }

  Future<void> upsertPlace(Place p) async {
    final l = [...places];
    final i = l.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      l[i] = p;
    } else {
      l.add(p);
    }
    await savePlaces(l);
  }

  Future<void> deletePlace(String id) => savePlaces(places.where((p) => p.id != id).toList());

  Future<void> setPerms(PermissionState p) async {
    perms = p;
    notifyListeners();
  }

  Future<void> reloadPerms() async {
    perms = await Native.permissions();
    notifyListeners();
  }

  void setStatus(AppStatus s) {
    status = s;
    notifyListeners();
  }
}
