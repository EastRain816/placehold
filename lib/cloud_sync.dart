import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'account.dart';
import 'app_state.dart';
import 'focus_stats.dart';
import 'friends.dart';
import 'models.dart';
import 'native.dart';

/// 장소·설정을 내 계정(Firestore users/{uid})에 백업하고 다른 폰과 맞춘다.
///
/// 저장 구조 — 문서 하나에 내 데이터만 둔다 (보안 규칙으로 본인만 읽고 쓰기):
///   users/{uid} {
///     places:   [ {id, name, lat, lng, radius, enabled, address, apps:[{pkg,label}]} ... ],
///     settings: { notificationsEnabled },
///     days:     { '2026-12-03': 집중한 초, ... },   // 날짜별 합계만. 들어가고 나간 시각은 올리지 않는다
///     activeDevice: { id, model },                  // 지금 로그인돼 있는 기기 하나
///     updatedAt, updatedBy(기기 모델)
///   }
///
/// 한 계정 한 기기: 마지막에 로그인한 기기가 activeDevice가 된다. 다른 기기는 그 사실을 알게 되는 순간
/// 로그아웃(게스트)되고, 그 폰의 장소·기록은 남는다. 쓰기는 모두 트랜잭션 안에서 activeDevice를 확인하므로
/// 밀려난 폰이 오프라인 동안 바꾼 내용으로 계정을 덮어쓰지 않는다.
///
/// 동기화하지 않는 것: 지금 어느 장소 안에 있는지, 일시 해제 상태, 권한, 오늘 통계 (기기마다 다르다).
///
/// 어느 쪽이 바뀌었는지는 "마지막으로 맞췄을 때의 내용"(로컬에 저장)과 비교해서 판단한다.
///  - 폰만 바뀜 → 올린다 / 클라우드만 바뀜 → 내려받는다 / 둘 다 바뀜 → 사용자에게 묻는다
class CloudSync extends ChangeNotifier {
  CloudSync._();
  static final CloudSync I = CloudSync._();

  static const _lastKey = 'sync_last_snapshot';
  static const _lastAtKey = 'sync_last_at';

  DateTime? lastSyncedAt;
  bool syncing = false;
  String? lastError;
  bool _applying = false; // 클라우드 내용을 폰에 적용하는 중에는 다시 올리지 않는다
  Timer? _pushTimer;

  // ---------------------------------------------------------------- 한 계정 한 기기

  static const _claimKey = 'claim_pending';
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _watch;

  /// 다른 기기에 밀려 로그아웃됐을 때 그 기기 이름. 화면이 안내한 뒤 null로 되돌린다.
  String? kickedBy;

  /// 로그인 직후 호출: 다음 동기화 때 이 기기를 activeDevice로 등록한다 (실패하면 다음에 다시 시도)
  Future<void> claimDevice() => Native.kvSet(_claimKey, '1');

  Future<bool> get claimPending async => await Native.kvGet(_claimKey) != null;

  Future<Map<String, dynamic>> _me() async => {'id': await Native.deviceId(), 'model': AppState.I.device.model};

  static void _guard(Map<String, dynamic>? data, String myId) {
    final d = data?['activeDevice'];
    if (d is Map && d['id'] != myId) throw _OtherDevice('${d['model'] ?? '다른 기기'}');
  }

  /// activeDevice를 확인하고 쓴다. [build]는 서버의 현재 내용을 받아 바꿀 부분만 돌려준다.
  Future<void> _write(Map<String, dynamic> Function(Map<String, dynamic> server) build, {bool claim = false}) async {
    final doc = _doc;
    if (doc == null) return;
    final me = await _me();
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final server = (await tx.get(doc)).data();
      if (!claim) _guard(server, me['id'] as String);
      tx.set(doc, {...build(server ?? {}), 'activeDevice': me}, SetOptions(merge: true));
    });
  }

  void _startWatch() {
    final doc = _doc;
    if (doc == null || _watch != null) return;
    _watch = doc.snapshots().listen((snap) async {
      // 캐시에 남은 예전 내용으로 판단하지 않는다
      if (snap.metadata.isFromCache || snap.metadata.hasPendingWrites || !snap.exists) return;
      try {
        _guard(snap.data(), await Native.deviceId());
        await _setCloudDays(mergeDays(cloudDays, decodeDays(snap.data()?['days'])));
      } on _OtherDevice catch (e) {
        await _kick(e.model);
      }
    }, onError: (Object e) => debugPrint('계정 상태 확인 실패: $e'));
  }

  Future<void> _kick(String model) async {
    if (_doc == null || await claimPending) return;
    await reset();
    await Account.I.signOut();
    kickedBy = model;
    notifyListeners();
  }

  // ---------------------------------------------------------------- 집중 기록

  static const _daysKey = 'cloud_days';
  static const _ownerKey = 'records_uid';
  static const _sinceKey = 'records_since';

  /// 계정에 저장된 날짜별 집중 시간 (오프라인에서도 보이도록 폰에 복사해 둔 것)
  Map<DateTime, Duration> cloudDays = {};

  Future<void> _setCloudDays(Map<DateTime, Duration> d) async {
    if (_doc == null) return;
    cloudDays = d;
    await Native.kvSet(_daysKey, jsonEncode(encodeDays(d)));
    notifyListeners();
  }

  /// 이 폰에서 기록한 날짜별 집중 시간. 로그인 중이면 이 계정의 것만
  /// (같은 폰에서 다른 계정으로 바꿔 로그인하면 이전 계정의 기록이 넘어가지 않게).
  Future<Map<DateTime, Duration>> _phoneDays() async {
    final since = DateTime.fromMillisecondsSinceEpoch(
        _doc == null ? 0 : int.parse(await Native.kvGet(_sinceKey) ?? '0'));
    final sessions = await Native.focusSessions(since);
    final days = FocusStats.fromSessions([for (final (s, e) in sessions) (s.isBefore(since) ? since : s, e)]).days;
    if (_doc != null) {
      final day = DateTime.tryParse(await Native.kvGet(_carryDayKey) ?? '');
      final sec = int.parse(await Native.kvGet(_carrySecKey) ?? '0');
      if (day != null && sec > 0) days[day] = (days[day] ?? Duration.zero) + Duration(seconds: sec);
    }
    return days;
  }

  // 이어받은 시간. 이름을 바꾸면 Store.kt의 focusMsToday(홈·차단 화면의 "오늘")도 같이 바꿔야 한다.
  static const _carryDayKey = 'carry_day';
  static const _carrySecKey = 'carry_sec';

  /// 낮에 폰을 바꿔 로그인한 경우: 이전 폰에서 오늘 쌓은 시간을 이어받아 이 폰의 시간을 그 위에 더한다
  Future<void> _carryOver() async {
    await Native.kvSet(_carryDayKey, null);
    final today = dayOf(DateTime.now());
    final more = (cloudDays[today] ?? Duration.zero) - ((await _phoneDays())[today] ?? Duration.zero);
    await Native.kvSet(_carrySecKey, '${more.isNegative ? 0 : more.inSeconds}');
    await Native.kvSet(_carryDayKey, encodeDays({today: more}).keys.single);
  }

  /// 화면에 보여 줄 기록: 이 폰 + (로그인 중이면) 계정
  Future<FocusStats> focusStats() async => FocusStats(mergeDays(await _phoneDays(), _doc == null ? {} : cloudDays));

  /// 이 폰의 기록을 계정에 올린다. 1분 이상 늘어난 날만 보낸다.
  Future<void> pushRecords() async {
    if (_doc == null || await claimPending) return;
    final changed = {
      for (final e in (await _phoneDays()).entries)
        if (e.value - (cloudDays[e.key] ?? Duration.zero) >= const Duration(minutes: 1)) e.key: e.value,
    };
    if (changed.isEmpty) return;
    var merged = cloudDays;
    try {
      await _write((server) {
        merged = mergeDays(decodeDays(server['days']), changed);
        return {'days': encodeDays({for (final d in changed.keys) d: merged[d]!})};
      });
      await _setCloudDays(merged);
      await Friends.publish();
    } on _OtherDevice catch (e) {
      await _kick(e.model);
    } catch (e) {
      debugPrint('집중 기록 백업 실패 (다음에 다시 시도): $e');
    }
  }

  Future<void> _rememberOwner() async {
    final uid = Account.I.user?.uid;
    final owner = await Native.kvGet(_ownerKey);
    if (uid == null || owner == uid) return;
    await Native.kvSet(_sinceKey, owner == null ? '0' : '${DateTime.now().millisecondsSinceEpoch}');
    await Native.kvSet(_ownerKey, uid);
  }

  DocumentReference<Map<String, dynamic>>? get _doc {
    final u = Account.I.user;
    if (u == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(u.uid);
  }

  Future<void> loadMeta() async {
    final at = await Native.kvGet(_lastAtKey);
    lastSyncedAt = at == null ? null : DateTime.fromMillisecondsSinceEpoch(int.parse(at));
    cloudDays = decodeDays(jsonDecode(await Native.kvGet(_daysKey) ?? '{}'));
    notifyListeners();
  }

  // ---------------------------------------------------------------- 스냅샷 (비교용 정규화)

  static Map<String, dynamic> _localData() {
    final s = AppState.I;
    final places = [...s.places]..sort((a, b) => a.id.compareTo(b.id));
    return {
      'places': places.map((p) => p.toJson()).toList(),
      'settings': {
        'notificationsEnabled': s.status.notificationsEnabled,
      },
    };
  }

  static Map<String, dynamic> _normalize(Map<String, dynamic> data) {
    final places = ((data['places'] ?? []) as List)
        .map((e) => Place.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final st = Map<String, dynamic>.from((data['settings'] ?? {}) as Map);
    return {
      'places': places.map((p) => p.toJson()).toList(),
      'settings': {
        'notificationsEnabled': (st['notificationsEnabled'] ?? true) as bool,
      },
    };
  }

  static String _key(Map<String, dynamic> data) => jsonEncode(data);

  // ---------------------------------------------------------------- 동기화

  /// 로그인 직후·앱 시작 시 호출. 둘 다 바뀌었으면 [askConflict]로 사용자에게 고르게 한다
  /// (true: 클라우드 것을 쓰기 / false: 이 폰 것을 올리기).
  Future<void> syncNow({required Future<bool?> Function(int cloudPlaces, int phonePlaces) askConflict}) async {
    final doc = _doc;
    if (doc == null || syncing) return;
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      await _rememberOwner();
      final claimed = await claimPending;
      if (claimed) {
        await _write((_) => {}, claim: true);
        await Native.kvSet(_claimKey, null);
      }
      _startWatch();
      final snap = await doc.get(const GetOptions(source: Source.server));
      _guard(snap.data(), await Native.deviceId());
      await _setCloudDays(mergeDays(cloudDays, decodeDays(snap.data()?['days'])));
      if (claimed) await _carryOver();
      await pushRecords();
      final local = _localData();
      final localKey = _key(local);
      // 예전 버전이 저장한 내용에는 지금 없는 설정이 있을 수 있어 같은 형식으로 맞춘 뒤 비교한다
      final saved = await Native.kvGet(_lastKey);
      final last = saved == null ? null : _key(_normalize(jsonDecode(saved) as Map<String, dynamic>));

      if (!snap.exists || snap.data()?['places'] == null) {
        // 클라우드가 비어 있음 → 이 폰 것을 올린다
        await _push(local);
        return;
      }
      final remote = _normalize(snap.data()!);
      final remoteKey = _key(remote);

      if (remoteKey == localKey) {
        await _markSynced(localKey);
      } else if ((local['places'] as List).isEmpty && last == null) {
        // 이 폰에 장소가 하나도 없고 처음 맞추는 것 → 클라우드 것을 그대로 쓴다
        await _apply(remote);
      } else if (last == localKey) {
        // 폰은 그대로고 클라우드만 바뀜 (다른 폰에서 수정)
        await _apply(remote);
      } else if (last == remoteKey) {
        // 클라우드는 그대로고 폰만 바뀜
        await _push(local);
      } else {
        final useCloud = await askConflict(
          (remote['places'] as List).length,
          (local['places'] as List).length,
        );
        if (useCloud == null) return; // 나중에 정하기
        useCloud ? await _apply(remote) : await _push(local);
      }
    } on _OtherDevice catch (e) {
      await _kick(e.model);
    } catch (e) {
      lastError = '동기화 실패: $e';
      debugPrint(lastError);
    } finally {
      await AppState.I.refreshStatus();
      syncing = false;
      notifyListeners();
    }
  }

  /// 폰에서 장소·설정을 바꿀 때마다 호출. 짧은 시간 안의 여러 변경은 한 번에 올린다.
  void schedulePush() {
    if (_applying || _doc == null) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(milliseconds: 800), () async {
      try {
        await _push(_localData());
      } on _OtherDevice catch (e) {
        await _kick(e.model);
      } catch (e) {
        lastError = '백업 실패: $e';
        notifyListeners();
      }
    });
  }

  Future<void> _push(Map<String, dynamic> local) async {
    if (_doc == null || await claimPending) return;
    await _write((_) => {
          ...local,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': AppState.I.device.model,
        });
    await _markSynced(_key(local));
  }

  Future<void> _apply(Map<String, dynamic> remote) async {
    _applying = true;
    try {
      final places = (remote['places'] as List).map((e) => Place.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      final st = remote['settings'] as Map<String, dynamic>;
      await Native.setNotificationsEnabled(st['notificationsEnabled'] as bool);
      await AppState.I.savePlaces(places); // 네이티브 저장 + 지오펜스 재등록
      await AppState.I.checkLocationNow();
      await _markSynced(_key(_localData()));
    } finally {
      _applying = false;
    }
  }

  Future<void> _markSynced(String key) async {
    lastSyncedAt = DateTime.now();
    await Native.kvSet(_lastKey, key);
    await Native.kvSet(_lastAtKey, '${lastSyncedAt!.millisecondsSinceEpoch}');
    notifyListeners();
  }

  /// 계정 탈퇴 시 클라우드에 저장된 내 문서를 지운다 (로그인 상태에서만 가능)
  Future<void> deleteCloudData() async {
    _pushTimer?.cancel();
    final doc = _doc;
    await _watch?.cancel();
    _watch = null;
    if (doc != null) await Friends.deleteAll();
    await doc?.delete();
    await reset();
    await Native.kvSet(_ownerKey, null); // 폰에 남은 기록은 다음에 로그인하는 계정이 이어받는다
  }

  /// 로그아웃할 때 비교 기준을 지운다 (다른 계정으로 로그인하면 처음부터 다시 맞춘다)
  Future<void> reset() async {
    _pushTimer?.cancel();
    final w = _watch;
    _watch = null;
    await w?.cancel();
    cloudDays = {};
    await Native.kvSet(_daysKey, null);
    await Native.kvSet(_claimKey, null);
    await Native.kvSet(_carryDayKey, null);
    lastSyncedAt = null;
    await Native.kvSet(_lastKey, null);
    await Native.kvSet(_lastAtKey, null);
    notifyListeners();
  }
}

/// 이 계정이 다른 기기에서 로그인됨
class _OtherDevice implements Exception {
  final String model;
  const _OtherDevice(this.model);
}
