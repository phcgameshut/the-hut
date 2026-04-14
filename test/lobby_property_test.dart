// Feature: the-hut, Property 11: Lobby player list reflects all joined players
//
// **Validates: Requirements 6.1, 6.2, 6.3, 6.4**
//
// Property 11: For any session in "lobby" status, querying the player list
// should return exactly the set of users who have joined that session via
// players_in_session — no more, no less.

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

enum SessionStatus { lobby, live, ended }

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

class PlayerInSession {
  final String sessionId;
  final String userId;
  final String username;
  final DateTime joinedAt;

  const PlayerInSession({
    required this.sessionId,
    required this.userId,
    required this.username,
    required this.joinedAt,
  });
}

// ── In-memory lobby store ─────────────────────────────────────────────────────

/// Simulates the `players_in_session` table and the lobby query logic.
/// The lobby player list is defined as: all rows in `players_in_session`
/// whose `session_id` matches the lobby session.
class LobbyStore {
  final _sessions = <GameSession>[];
  final _players = <PlayerInSession>[];
  int _sessionCounter = 0;
  int _userCounter = 0;

  // ── Setup helpers ──────────────────────────────────────────────────────────

  GameSession addSession(String joinCode, SessionStatus status) {
    final session = GameSession(
      id: 'session-${++_sessionCounter}',
      joinCode: joinCode,
      status: status,
    );
    _sessions.add(session);
    return session;
  }

  /// Adds a player to a session and returns the username used.
  String addPlayerToSession(String sessionId) {
    final userId = 'user-${++_userCounter}';
    final username = 'player$_userCounter';
    _players.add(PlayerInSession(
      sessionId: sessionId,
      userId: userId,
      username: username,
      joinedAt: DateTime.now(),
    ));
    return username;
  }

  // ── Lobby query (mirrors the Flutter screen's _fetchPlayers logic) ─────────

  /// Returns the list of usernames for all players in [sessionId].
  /// This is the pure query that the lobby screen executes.
  List<String> getLobbyPlayerList(String sessionId) {
    return _players
        .where((p) => p.sessionId == sessionId)
        .map((p) => p.username)
        .toList();
  }

  /// Returns the set of user IDs that have joined [sessionId].
  Set<String> getJoinedUserIds(String sessionId) {
    return _players
        .where((p) => p.sessionId == sessionId)
        .map((p) => p.userId)
        .toSet();
  }

  void clear() {
    _sessions.clear();
    _players.clear();
    _sessionCounter = 0;
    _userCounter = 0;
  }
}

// ── Generators ────────────────────────────────────────────────────────────────

const _joinCodeChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

String randomJoinCode(Random rng) =>
    List.generate(6, (_) => _joinCodeChars[rng.nextInt(_joinCodeChars.length)])
        .join();

// ── Property tests ────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 11: Lobby player list reflects all joined players ────────────

  group('Property 11 — Lobby player list reflects all joined players', () {
    // Validates: Requirements 6.1, 6.2, 6.3, 6.4

    test(
      'player list contains exactly the players who joined — no more, no less',
      () {
        final store = LobbyStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final code = randomJoinCode(rng);
          final session = store.addSession(code, SessionStatus.lobby);

          // Randomise the number of players joining (0..15)
          final numPlayers = rng.nextInt(16);
          final joinedUsernames = <String>{};

          for (var p = 0; p < numPlayers; p++) {
            final username = store.addPlayerToSession(session.id);
            joinedUsernames.add(username);
          }

          final lobbyList = store.getLobbyPlayerList(session.id);

          // The lobby list must contain exactly the joined players.
          expect(
            lobbyList.toSet(),
            equals(joinedUsernames),
            reason:
                'Lobby list must equal the set of joined players (run $i, '
                'expected $numPlayers players)',
          );

          // No duplicates in the list.
          expect(
            lobbyList.length,
            equals(lobbyList.toSet().length),
            reason: 'Lobby list must not contain duplicate entries (run $i)',
          );

          // Count must match.
          expect(
            lobbyList.length,
            equals(numPlayers),
            reason:
                'Lobby list length (${lobbyList.length}) must equal number of '
                'joined players ($numPlayers) (run $i)',
          );
        }
      },
    );

    test(
      'empty session has an empty player list',
      () {
        final store = LobbyStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final code = randomJoinCode(rng);
          final session = store.addSession(code, SessionStatus.lobby);

          final lobbyList = store.getLobbyPlayerList(session.id);

          expect(
            lobbyList,
            isEmpty,
            reason: 'Empty session must return an empty player list (run $i)',
          );
        }
      },
    );

    test(
      'players from other sessions do not appear in the lobby list',
      () {
        final store = LobbyStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final codeA = randomJoinCode(rng);
          String codeB;
          do {
            codeB = randomJoinCode(rng);
          } while (codeB == codeA);

          final sessionA = store.addSession(codeA, SessionStatus.lobby);
          final sessionB = store.addSession(codeB, SessionStatus.lobby);

          // Add players to session A
          final numA = 1 + rng.nextInt(5);
          final usernamesA = <String>{};
          for (var p = 0; p < numA; p++) {
            usernamesA.add(store.addPlayerToSession(sessionA.id));
          }

          // Add players to session B
          final numB = 1 + rng.nextInt(5);
          for (var p = 0; p < numB; p++) {
            store.addPlayerToSession(sessionB.id);
          }

          final lobbyListA = store.getLobbyPlayerList(sessionA.id);

          // Session A's list must only contain session A's players.
          expect(
            lobbyListA.toSet(),
            equals(usernamesA),
            reason:
                'Session A lobby list must not include players from session B '
                '(run $i)',
          );
          expect(
            lobbyListA.length,
            equals(numA),
            reason:
                'Session A lobby list length must equal $numA (run $i)',
          );
        }
      },
    );

    test(
      'adding a player is immediately reflected in the lobby list',
      () {
        final store = LobbyStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final code = randomJoinCode(rng);
          final session = store.addSession(code, SessionStatus.lobby);

          final numPlayers = rng.nextInt(10);
          for (var p = 0; p < numPlayers; p++) {
            store.addPlayerToSession(session.id);
            final list = store.getLobbyPlayerList(session.id);
            expect(
              list.length,
              equals(p + 1),
              reason:
                  'After adding player ${p + 1}, lobby list should have '
                  '${p + 1} entries (run $i)',
            );
          }
        }
      },
    );

    test(
      'lobby list is stable across multiple queries (no phantom entries)',
      () {
        final store = LobbyStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final code = randomJoinCode(rng);
          final session = store.addSession(code, SessionStatus.lobby);

          final numPlayers = rng.nextInt(8);
          for (var p = 0; p < numPlayers; p++) {
            store.addPlayerToSession(session.id);
          }

          // Query twice — result must be identical.
          final first = store.getLobbyPlayerList(session.id);
          final second = store.getLobbyPlayerList(session.id);

          expect(
            first.toSet(),
            equals(second.toSet()),
            reason:
                'Repeated queries must return the same player set (run $i)',
          );
        }
      },
    );
  });
}
