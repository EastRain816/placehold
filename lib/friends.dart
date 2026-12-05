import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'account.dart';
import 'cloud_sync.dart';
import 'focus_stats.dart';

/// 친구에게 보이는 내 정보. 장소·차단 앱·이메일이 든 users/{uid}와 분리된 문서다.
class Profile {
  final String uid, nickname, code;
  final FocusStats stats;
  Profile(this.uid, Map<String, dynamic> d)
      : nickname = '${d['nickname'] ?? ''}',
        code = '${d['code'] ?? ''}',
        stats = FocusStats(decodeDays(d['days']));
}

class Friendship {
  final String id, other, otherName;
  final bool accepted, fromMe;
  Friendship(String id, Map<String, dynamic> d, String me)
      : this._(id, d, me, (d['users'] as List).firstWhere((u) => u != me) as String);
  Friendship._(this.id, Map<String, dynamic> d, String me, this.other)
      : otherName = '${(d['names'] as Map)[other] ?? '친구'}',
        accepted = d['accepted'] == true,
        fromMe = d['from'] == me;
}

class FriendsException implements Exception {
  final String message;
  const FriendsException(this.message);
}

/// 친구 기능 (Firestore, 규칙은 firestore.rules)
///   profiles/{uid}     { nickname, code, days(최근 5주) }  본인 + 수락한 친구만 읽기
///   codes/{code}       { uid, nickname }  친구 코드 → 사람. 코드를 아는 사람만 하나씩 조회 (목록 조회 불가)
///   friendships/{a_b}  { users, from, accepted, names }  두 사람만 읽기, 수락은 받은 사람만
class Friends {
  Friends._();
  static final _db = FirebaseFirestore.instance;
  static String get _me => Account.I.user!.uid;
  static DocumentReference<Map<String, dynamic>> _profile(String uid) => _db.collection('profiles').doc(uid);

  static Stream<Profile?> profile(String uid) =>
      _profile(uid).snapshots().map((s) => s.exists ? Profile(uid, s.data()!) : null);

  static Stream<List<Friendship>> list() {
    final me = _me;
    return _db.collection('friendships').where('users', arrayContains: me).snapshots(includeMetadataChanges: true).map(
        // 서버에 반영되기 전의 수락은 빼 둔다 (그때 상대 프로필을 읽으면 규칙이 거부한다)
        (q) => [for (final d in q.docs) if (!d.metadata.hasPendingWrites) Friendship(d.id, d.data(), me)]..sort((a, b) => a.otherName.compareTo(b.otherName)));
  }

  static Map<String, int> _recentDays() {
    final from = addDays(weekStart(DateTime.now()), -28);
    return encodeDays({
      for (final e in CloudSync.I.cloudDays.entries)
        if (!e.key.isBefore(from)) e.key: e.value,
    });
  }

  static Future<void> create(String nickname) async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // 헷갈리는 0/O, 1/I 제외
    final r = Random.secure();
    final code = List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
    final batch = _db.batch()
      ..set(_db.collection('codes').doc(code), {'uid': _me, 'nickname': nickname})
      ..set(_profile(_me), {'nickname': nickname, 'code': code, 'days': _recentDays()});
    await batch.commit();
  }

  /// 집중 기록이 바뀔 때마다 CloudSync가, 그리고 친구 화면을 열 때 부른다.
  static Future<void> publish() async {
    // 로그인 직후 아직 기록을 받지 못했을 때 빈 값으로 덮지 않는다
    if (Account.I.user == null || CloudSync.I.cloudDays.isEmpty) return;
    try {
      final p = await _profile(_me).get(const GetOptions(source: Source.server));
      if (p.exists) await _profile(_me).update({'days': _recentDays()});
    } catch (e) {
      debugPrint('친구 공유 기록 갱신 실패 (다음에 다시 시도): $e');
    }
  }

  /// 코드로 친구 요청. 상대가 이미 나에게 요청했다면 바로 수락한다.
  static Future<String> request(String input, Profile mine) async {
    final code = input.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(code)) throw const FriendsException('친구 코드는 8자리예요');
    if (code == mine.code) throw const FriendsException('내 코드예요. 친구의 코드를 입력해 주세요');
    final found = (await _db.collection('codes').doc(code).get()).data();
    if (found == null) throw const FriendsException('코드를 찾을 수 없어요');
    final other = found['uid'] as String;
    final users = [_me, other]..sort();
    final ref = _db.collection('friendships').doc(users.join('_'));
    final old = (await ref.get()).data();
    if (old != null) {
      if (old['accepted'] == true) throw const FriendsException('이미 친구예요');
      if (old['from'] == _me) throw const FriendsException('이미 요청했어요. 친구가 수락하면 연결돼요');
      await accept(ref.id);
      return '${found['nickname']}님과 친구가 됐어요';
    }
    await ref.set({
      'users': users,
      'from': _me,
      'accepted': false,
      'names': {_me: mine.nickname, other: found['nickname']},
    });
    return '${found['nickname']}님에게 친구 요청을 보냈어요';
  }

  static Future<void> accept(String id) => _db.collection('friendships').doc(id).update({'accepted': true});
  static Future<void> remove(String id) => _db.collection('friendships').doc(id).delete();

  /// 계정 탈퇴: 프로필·코드·친구 관계를 모두 지운다
  static Future<void> deleteAll() async {
    final DocumentSnapshot<Map<String, dynamic>> p;
    try {
      p = await _profile(_me).get(const GetOptions(source: Source.server));
    } on FirebaseException catch (e) {
      // 친구 규칙을 아직 게시하지 않은 서버라면 지울 데이터도 없다
      if (e.code == 'permission-denied') return;
      rethrow;
    }
    if (!p.exists) return;
    final links = await _db.collection('friendships').where('users', arrayContains: _me).get();
    final batch = _db.batch()
      ..delete(_db.collection('codes').doc(p.data()!['code'] as String))
      ..delete(p.reference);
    for (final d in links.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
  }

  static String message(Object? e) {
    debugPrint('친구 기능 오류: $e');
    return switch (e) {
        FriendsException(:final message) => message,
        FirebaseException(code: 'permission-denied') => '친구 기능을 쓸 권한이 없어요 (서버 보안 규칙을 확인해 주세요)',
        FirebaseException(code: 'unavailable') => '인터넷 연결을 확인해 주세요',
        _ => '처리하지 못했어요. 잠시 후 다시 시도해 주세요',
      };
  }
}
