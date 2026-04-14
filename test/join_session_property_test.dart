// Feature: the-hut, Property 8: Valid join code adds player to session
// Feature: the-hut, Property 9: Invalid join code returns error
// Feature: the-hut, Property 10: Joining a session records attendance
//
// Validates: Requirements 5.1, 5.2, 5.4, 13.1, 13.2
//
// Property 8: For any active lobby session and any authenticated player not
// already in that session, submitting the correct join code should result in
// the player appearing in players_in_session for that session.
//
// Property 9: For any string that does not correspond to an active session's
// join code, submitting it as a join attempt should return an error and not
// modify any session state.
//
// Property 10: For any player joining any session, the player's
// attendance_count should increment by exactly 1, and a participation record
// containing session_id, user_id, and join timestamp should be created.

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

enum SessionStatus { lobby, live, ended }

enum JoinResult { ok, notFound, full, alreadyJoined }

class GameSession {
  final String id;
  final String joinCode;
  final SessionStatus status;

  const GameSession({
    required this.id,
    required this.joinCode,
    required this.status,
  });
}

/// Mirrors a row in `players_in_session`.
class PlayerInSession {
  final String sessionId;
  final String userId;
  final int score;
  final DateTime joinedAt;

  const PlayerInSession({
    required this.sessionId,
    required this.userId,
    required this.score,
    required this.joinedAt,
  });
}

/// Mirrors a row in `users` (attendance tracking fields only).
class UserRecord {
  final String id;
  int attendanceCount;

  UserRecord({required this.id, this.attendanceCount = 0});
}

// ── In-memory join session store ──────────────────────────────────────────────

/// Simulates the `join_session` Edge Function logic and the relevant DB tables:
/// - game_sessions (read-only for join)
/// - players_in_session (insert on join)
/// - users.attendance_count (increment on join)
class JoinSessionStore {
  final _sessions = <GameSession>[];
  final _players = <PlayerInSession>[];
  final _users = <String, UserRecord>{};
  int _sessionCounter = 0;
  int _userCounter = 0;

  static const int maxPlayers = 300;

  // ── Setup helpers ──────────────────────────────────────────────────────────

  /// Creates an active lobby session with the given join code.
  GameSession addLobbySession(String joinCode) {
    final session = GameSession(
      id: 'session-${++_sessionCounter}',
      joinCode: joinCode.toUpperCase(),
      status: SessionStatus.lobby,
    );
    _sessions.add(session);
    return session;
  }

  /// Creates a user record and returns the user id.
  String addUser() {
    final id = 'user-${++_userCounter}';
    _users[id] = UserRecord(id: id);
    return id;
  }

  /// Fills a session with [count] dummy players (for capacity testing).
  void fillSession(String sessionId, int count) {
    for (var i = 0; i < count; i++) {
      final uid = addUser();
      _players.add(PlayerInSession(
        sessionId: sessionId,
        userId: uid,
        score: 0,
        joinedAt: DateTime.now(),
      ));
    }
  }

  // ── Core join logic (mirrors Edge Function) ────────────────────────────────

  /// Attempts to join a session using [joinCode] as [userId].
  /// Returns a [JoinResult] and the updated player count.
  ({JoinResult result, int playerCount, String? sessionId}) joinSession({
    required String userId,
    required String joinCode,
  }) {
    // Look up active lobby session by join code
    final session = _sessions.where(
      (s) => s.joinCode == joinCode.toUpperCase() && s.status == SessionStatus.lobby,
    ).firstOrNull;

    if (session == null) {
      return (result: JoinResult.notFound, playerCount: 0, sessionId: null);
    }

    // Check if already joined
    final alreadyIn = _players.any(
      (p) => p.sessionId == session.id && p.userId == userId,
    );
    if (alreadyIn) {
      final count = _playerCount(session.id);
      return (result: JoinResult.alreadyJoined, playerCount: count, sessionId: session.id);
    }

    // Check capacity
    final count = _playerCount(session.id);
    if (count >= maxPlayers) {
      return (result: JoinResult.full, playerCount: count, sessionId: session.id);
    }

    // Insert player into session (joined_at = participation record — Task 7.2)
    _players.add(PlayerInSession(
      sessionId: session.id,
      userId: userId,
      score: 0,
      joinedAt: DateTime.now(),
    ));

    // Increment attendance_count (Task 7.1)
    _users.putIfAbsent(userId, () => UserRecord(id: userId));
    _users[userId]!.attendanceCount += 1;

    final newCount = _playerCount(session.id);
    return (result: JoinResult.ok, playerCount: newCount, sessionId: session.id);
  }

  // ── Query helpers ──────────────────────────────────────────────────────────

  int _playerCount(String sessionId) =>
      _players.where((p) => p.sessionId == sessionId).length;

  bool isPlayerInSession(String sessionId, String userId) =>
      _players.any((p) => p.sessionId == sessionId && p.userId == userId);

  PlayerInSession? getParticipationRecord(String sessionId, String userId) =>
      _players.where((p) => p.sessionId == sessionId && p.userId == userId).firstOrNull;

  int getAttendanceCount(String userId) => _users[userId]?.attendanceCount ?? 0;

  void clear() {
    _sessions.clear();
    _players.clear();
    _users.clear();
    _sessionCounter = 0;
    _userCounter = 0;
  }
}

// ── Generators ────────────────────────────────────────────────────────────────

const _joinCodeChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

/// Generates a random valid 6-character uppercase alphanumeric join code.
String randomJoinCode(Random rng) {
  return List.generate(6, (_) => _joinCodeChars[rng.nextInt(_joinCodeChars.length)]).join();
}

/// Generates a random string that is guaranteed NOT to be [existingCode].
String randomDifferentCode(Random rng, String existingCode) {
  String code;
  do {
    code = randomJoinCode(rng);
  } while (code == existingCode);
  return code;
}

// ── Property tests ────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(17); // fixed seed for reproducibility

  // ── Property 8: Valid join code adds player to session ────────────────────

  group('Property 8 — Valid join code adds player to session', () {
    // Validates: Requirements 5.1

    test(
      'submitting the correct join code adds the player to players_in_session',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final joinCode = randomJoinCode(rng);
          final session = store.addLobbySession(joinCode);
          final userId = store.addUser();

          final (:result, :playerCount, :sessionId) = store.joinSession(
            userId: userId,
            joinCode: joinCode,
          );

          expect(
            result,
            equals(JoinResult.ok),
            reason: 'Valid join code should return ok (run $i)',
          );
          expect(
            sessionId,
            equals(session.id),
            reason: 'Returned session_id should match the lobby session (run $i)',
          );
          expect(
            store.isPlayerInSession(session.id, userId),
            isTrue,
            reason: 'Player should appear in players_in_session after joining (run $i)',
          );
          expect(
            playerCount,
            equals(1),
            reason: 'Player count should be 1 after first join (run $i)',
          );
        }
      },
    );

    test(
      'player count increments correctly as multiple players join',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final joinCode = randomJoinCode(rng);
          final session = store.addLobbySession(joinCode);

          final numPlayers = 1 + rng.nextInt(10); // 1..10 players
          for (var p = 0; p < numPlayers; p++) {
            final uid = store.addUser();
            final (:result, :playerCount, sessionId: _) = store.joinSession(
              userId: uid,
              joinCode: joinCode,
            );
            expect(result, equals(JoinResult.ok),
                reason: 'Player $p join should succeed (run $i)');
            expect(playerCount, equals(p + 1),
                reason: 'Player count should be ${p + 1} after player $p joins (run $i)');
          }

          // Verify all players are in the session
          for (final uid in store._users.keys) {
            expect(
              store.isPlayerInSession(session.id, uid),
              isTrue,
              reason: 'All joined players should be in session (run $i)',
            );
          }
        }
      },
    );

    test(
      'duplicate join returns alreadyJoined and does not add a second record',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final joinCode = randomJoinCode(rng);
          store.addLobbySession(joinCode);
          final userId = store.addUser();

          // First join
          final first = store.joinSession(userId: userId, joinCode: joinCode);
          expect(first.result, equals(JoinResult.ok));

          // Second join — same user, same session
          final second = store.joinSession(userId: userId, joinCode: joinCode);
          expect(
            second.result,
            equals(JoinResult.alreadyJoined),
            reason: 'Duplicate join should return alreadyJoined (run $i)',
          );
          expect(
            second.playerCount,
            equals(1),
            reason: 'Player count must not increase on duplicate join (run $i)',
          );
        }
      },
    );
  });

  // ── Property 9: Invalid join code returns error ───────────────────────────

  group('Property 9 — Invalid join code returns error', () {
    // Validates: Requirements 5.2

    test(
      'submitting a code that does not match any active session returns notFound',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          // Create a session with a known code
          final realCode = randomJoinCode(rng);
          store.addLobbySession(realCode);
          final userId = store.addUser();

          // Submit a different code
          final badCode = randomDifferentCode(rng, realCode);

          final (:result, :playerCount, :sessionId) = store.joinSession(
            userId: userId,
            joinCode: badCode,
          );

          expect(
            result,
            equals(JoinResult.notFound),
            reason: 'Invalid join code "$badCode" should return notFound (run $i)',
          );
          expect(
            sessionId,
            isNull,
            reason: 'No session_id should be returned for invalid code (run $i)',
          );
        }
      },
    );

    test(
      'invalid join code does not modify session state',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final realCode = randomJoinCode(rng);
          final session = store.addLobbySession(realCode);
          final userId = store.addUser();

          final badCode = randomDifferentCode(rng, realCode);

          store.joinSession(userId: userId, joinCode: badCode);

          // Player must NOT be in the session
          expect(
            store.isPlayerInSession(session.id, userId),
            isFalse,
            reason: 'Player must not appear in session after invalid join (run $i)',
          );

          // Attendance count must remain 0
          expect(
            store.getAttendanceCount(userId),
            equals(0),
            reason: 'attendance_count must not change after invalid join (run $i)',
          );
        }
      },
    );

    test(
      'empty string join code returns notFound',
      () {
        final store = JoinSessionStore();
        store.addLobbySession('ABC123');
        final userId = store.addUser();

        final (:result, playerCount: _, sessionId: _) = store.joinSession(
          userId: userId,
          joinCode: '',
        );
        expect(result, equals(JoinResult.notFound));
      },
    );

    test(
      'join code for ended session returns notFound',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final code = randomJoinCode(rng);
          // Add an ended session (not lobby)
          store._sessions.add(GameSession(
            id: 'ended-session-$i',
            joinCode: code,
            status: SessionStatus.ended,
          ));
          final userId = store.addUser();

          final (:result, playerCount: _, sessionId: _) = store.joinSession(
            userId: userId,
            joinCode: code,
          );

          expect(
            result,
            equals(JoinResult.notFound),
            reason: 'Ended session code should return notFound (run $i)',
          );
        }
      },
    );

    test(
      'join code for live (non-lobby) session returns notFound',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final code = randomJoinCode(rng);
          store._sessions.add(GameSession(
            id: 'live-session-$i',
            joinCode: code,
            status: SessionStatus.live,
          ));
          final userId = store.addUser();

          final (:result, playerCount: _, sessionId: _) = store.joinSession(
            userId: userId,
            joinCode: code,
          );

          expect(
            result,
            equals(JoinResult.notFound),
            reason: 'Live session code should return notFound (run $i)',
          );
        }
      },
    );
  });

  // ── Property 10: Joining a session records attendance ─────────────────────

  group('Property 10 — Joining a session records attendance', () {
    // Validates: Requirements 5.4, 13.1, 13.2

    test(
      'attendance_count increments by exactly 1 when a player joins',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final joinCode = randomJoinCode(rng);
          store.addLobbySession(joinCode);
          final userId = store.addUser();

          final before = store.getAttendanceCount(userId);

          final (:result, playerCount: _, sessionId: _) = store.joinSession(
            userId: userId,
            joinCode: joinCode,
          );

          expect(result, equals(JoinResult.ok),
              reason: 'Join should succeed (run $i)');

          final after = store.getAttendanceCount(userId);
          expect(
            after - before,
            equals(1),
            reason:
                'attendance_count should increment by exactly 1 (was $before, now $after) (run $i)',
          );
        }
      },
    );

    test(
      'participation record is created with session_id, user_id, and join timestamp',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final joinCode = randomJoinCode(rng);
          final session = store.addLobbySession(joinCode);
          final userId = store.addUser();

          final before = DateTime.now();
          store.joinSession(userId: userId, joinCode: joinCode);
          final after = DateTime.now();

          final record = store.getParticipationRecord(session.id, userId);

          expect(
            record,
            isNotNull,
            reason: 'Participation record must be created on join (run $i)',
          );
          expect(
            record!.sessionId,
            equals(session.id),
            reason: 'Record must contain correct session_id (run $i)',
          );
          expect(
            record.userId,
            equals(userId),
            reason: 'Record must contain correct user_id (run $i)',
          );
          expect(
            record.joinedAt.isAfter(before.subtract(const Duration(seconds: 1))) &&
                record.joinedAt.isBefore(after.add(const Duration(seconds: 1))),
            isTrue,
            reason: 'Record must contain a valid join timestamp (run $i)',
          );
        }
      },
    );

    test(
      'attendance_count does not increment on duplicate join',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final joinCode = randomJoinCode(rng);
          store.addLobbySession(joinCode);
          final userId = store.addUser();

          // First join
          store.joinSession(userId: userId, joinCode: joinCode);
          final afterFirst = store.getAttendanceCount(userId);
          expect(afterFirst, equals(1));

          // Second join (duplicate)
          store.joinSession(userId: userId, joinCode: joinCode);
          final afterSecond = store.getAttendanceCount(userId);

          expect(
            afterSecond,
            equals(1),
            reason:
                'attendance_count must not increment on duplicate join (run $i)',
          );
        }
      },
    );

    test(
      'attendance_count does not increment on failed join (invalid code)',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final realCode = randomJoinCode(rng);
          store.addLobbySession(realCode);
          final userId = store.addUser();

          final badCode = randomDifferentCode(rng, realCode);
          store.joinSession(userId: userId, joinCode: badCode);

          expect(
            store.getAttendanceCount(userId),
            equals(0),
            reason:
                'attendance_count must not increment on failed join (run $i)',
          );
        }
      },
    );

    test(
      'each session join increments attendance_count independently',
      () {
        final store = JoinSessionStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final numSessions = 1 + rng.nextInt(5); // 1..5 sessions
          final userId = store.addUser();

          for (var s = 0; s < numSessions; s++) {
            final code = randomJoinCode(rng);
            // Ensure unique codes across sessions in this run
            while (store._sessions.any((sess) => sess.joinCode == code)) {
              continue;
            }
            store.addLobbySession(code);
            store.joinSession(userId: userId, joinCode: code);
          }

          expect(
            store.getAttendanceCount(userId),
            equals(numSessions),
            reason:
                'attendance_count should equal number of sessions joined ($numSessions) (run $i)',
          );
        }
      },
    );
  });
}
