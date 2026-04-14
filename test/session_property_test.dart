// Feature: the-hut, Property 6: Join code format and uniqueness
// Feature: the-hut, Property 7: New session status is lobby
//
// Validates: Requirements 4.1, 4.2, 4.4
//
// Property 6: For any newly created session, the generated join code is exactly
// 6 alphanumeric characters (matches ^[A-Z0-9]{6}$) and does not match the
// join code of any other currently active (non-ended) session.
//
// Property 7: For any session created by the Session Manager, the initial
// status is "lobby".

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Mirrors the status values allowed by the `game_sessions` table constraint.
enum SessionStatus { lobby, live, ended }

class GameSession {
  final String id;
  final String joinCode;
  final SessionStatus status;
  final int currentQuestionIndex;
  final String? questionSetId;

  const GameSession({
    required this.id,
    required this.joinCode,
    required this.status,
    required this.currentQuestionIndex,
    this.questionSetId,
  });
}

// ── In-memory session store ───────────────────────────────────────────────────

/// Simulates the `game_sessions` table and the `create_session` Edge Function
/// logic, mirroring the server-side implementation.
class SessionStore {
  final _sessions = <GameSession>[];
  int _idCounter = 0;

  static final _joinCodeRegex = RegExp(r'^[A-Z0-9]{6}$');
  static const _joinCodeChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  static const _joinCodeLength = 6;
  static const _maxRetries = 5;

  final Random _rng;

  SessionStore(this._rng);

  /// Generates a random 6-character uppercase alphanumeric join code.
  String _generateCode() {
    return List.generate(
      _joinCodeLength,
      (_) => _joinCodeChars[_rng.nextInt(_joinCodeChars.length)],
    ).join();
  }

  /// Returns true if [code] is already used by an active (non-ended) session.
  bool _codeIsActive(String code) {
    return _sessions.any(
      (s) => s.joinCode == code && s.status != SessionStatus.ended,
    );
  }

  /// Creates a new session, mirroring the Edge Function logic:
  /// - Retries up to [_maxRetries] times on collision.
  /// - Returns null if a unique code cannot be generated.
  GameSession? createSession({String? questionSetId}) {
    String? joinCode;

    for (var attempt = 0; attempt < _maxRetries; attempt++) {
      final candidate = _generateCode();
      if (!_codeIsActive(candidate)) {
        joinCode = candidate;
        break;
      }
    }

    if (joinCode == null) return null; // 500 — could not generate unique code

    final session = GameSession(
      id: 'session-${++_idCounter}',
      joinCode: joinCode,
      status: SessionStatus.lobby,
      currentQuestionIndex: -1,
      questionSetId: questionSetId,
    );
    _sessions.add(session);
    return session;
  }

  /// Ends a session (sets status to ended), freeing its join code.
  void endSession(String id) {
    final idx = _sessions.indexWhere((s) => s.id == id);
    if (idx == -1) return;
    final s = _sessions[idx];
    _sessions[idx] = GameSession(
      id: s.id,
      joinCode: s.joinCode,
      status: SessionStatus.ended,
      currentQuestionIndex: s.currentQuestionIndex,
      questionSetId: s.questionSetId,
    );
  }

  List<GameSession> get activeSessions =>
      _sessions.where((s) => s.status != SessionStatus.ended).toList();

  void clear() => _sessions.clear();
}

// ── Property tests ────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(99); // fixed seed for reproducibility

  // ── Property 6: Join code format and uniqueness ───────────────────────────

  group('Property 6 — Join code format and uniqueness', () {
    // Validates: Requirements 4.1, 4.2

    final joinCodeRegex = RegExp(r'^[A-Z0-9]{6}$');

    test(
      'every generated join code matches ^[A-Z0-9]{6}\$',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final session = store.createSession();

          expect(
            session,
            isNotNull,
            reason: 'createSession() should succeed (run $i)',
          );

          expect(
            joinCodeRegex.hasMatch(session!.joinCode),
            isTrue,
            reason:
                'Join code "${session.joinCode}" does not match ^[A-Z0-9]{6}\$ (run $i)',
          );
        }
      },
    );

    test(
      'join code is exactly 6 characters long',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final session = store.createSession();

          expect(
            session,
            isNotNull,
            reason: 'createSession() should succeed (run $i)',
          );

          expect(
            session!.joinCode.length,
            equals(6),
            reason:
                'Join code "${session.joinCode}" has length ${session.joinCode.length}, expected 6 (run $i)',
          );
        }
      },
    );

    test(
      'no two active sessions share the same join code',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          final session = store.createSession();
          expect(
            session,
            isNotNull,
            reason: 'createSession() should succeed (run $i)',
          );

          // Verify uniqueness among all active sessions
          final activeCodes =
              store.activeSessions.map((s) => s.joinCode).toList();
          final uniqueCodes = activeCodes.toSet();

          expect(
            activeCodes.length,
            equals(uniqueCodes.length),
            reason:
                'Duplicate join code detected among active sessions after run $i',
          );
        }
      },
    );

    test(
      'ended session join code can be reused by a new session',
      () {
        final store = SessionStore(rng);

        // Create a session and immediately end it
        final first = store.createSession();
        expect(first, isNotNull);
        store.endSession(first!.id);

        // Create many more sessions — the ended code is now available again
        for (var i = 0; i < 10; i++) {
          final s = store.createSession();
          expect(s, isNotNull, reason: 'Session creation should succeed (run $i)');

          // Active sessions must all have unique codes
          final activeCodes =
              store.activeSessions.map((s) => s.joinCode).toList();
          expect(
            activeCodes.length,
            equals(activeCodes.toSet().length),
            reason: 'Duplicate active join code after run $i',
          );
        }
      },
    );

    test(
      'join code contains only uppercase letters and digits',
      () {
        final store = SessionStore(rng);
        final validCharsRegex = RegExp(r'^[A-Z0-9]+$');

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final session = store.createSession();
          expect(session, isNotNull);

          expect(
            validCharsRegex.hasMatch(session!.joinCode),
            isTrue,
            reason:
                'Join code "${session.joinCode}" contains invalid characters (run $i)',
          );
        }
      },
    );
  });

  // ── Property 7: New session status is lobby ───────────────────────────────

  group('Property 7 — New session status is lobby', () {
    // Validates: Requirements 4.4

    test(
      'every newly created session has status "lobby"',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final session = store.createSession();

          expect(
            session,
            isNotNull,
            reason: 'createSession() should succeed (run $i)',
          );

          expect(
            session!.status,
            equals(SessionStatus.lobby),
            reason:
                'New session status is "${session.status}", expected lobby (run $i)',
          );
        }
      },
    );

    test(
      'session with question_set_id also starts in lobby status',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final questionSetId = 'qs-${rng.nextInt(10000)}';
          final session = store.createSession(questionSetId: questionSetId);

          expect(session, isNotNull, reason: 'createSession() should succeed (run $i)');
          expect(
            session!.status,
            equals(SessionStatus.lobby),
            reason:
                'Session with question_set_id has status "${session.status}", expected lobby (run $i)',
          );
        }
      },
    );

    test(
      'initial current_question_index is -1',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final session = store.createSession();

          expect(session, isNotNull);
          expect(
            session!.currentQuestionIndex,
            equals(-1),
            reason:
                'currentQuestionIndex is ${session.currentQuestionIndex}, expected -1 (run $i)',
          );
        }
      },
    );

    test(
      'status is lobby immediately after creation (not live or ended)',
      () {
        final store = SessionStore(rng);

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final session = store.createSession();

          expect(session, isNotNull);
          expect(
            session!.status,
            isNot(equals(SessionStatus.live)),
            reason: 'New session must not start as live (run $i)',
          );
          expect(
            session.status,
            isNot(equals(SessionStatus.ended)),
            reason: 'New session must not start as ended (run $i)',
          );
        }
      },
    );
  });
}
