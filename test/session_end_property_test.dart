// Feature: the-hut, Property 20: Session winner is highest scorer
// Feature: the-hut, Property 21: Session end updates player stats
// Feature: the-hut, Property 22: Session score added to total_points on end
//
// **Validates: Requirements 11.2, 11.3, 11.4, 12.2**

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Represents a row in `players_in_session`.
class PlayerInSession {
  final String userId;
  final int score; // final session score

  const PlayerInSession({required this.userId, required this.score});
}

/// Represents a user row from `users` before session end.
class UserStats {
  final String id;
  final int totalPoints;
  final int gamesPlayed;
  final int wins;

  const UserStats({
    required this.id,
    required this.totalPoints,
    required this.gamesPlayed,
    required this.wins,
  });
}

/// Represents the result of ending a session.
class SessionEndResult {
  final String? winnerId;
  final Map<String, UserStats> updatedStats; // userId -> updated stats

  const SessionEndResult({
    required this.winnerId,
    required this.updatedStats,
  });
}

// ── Session end logic (mirrors end_session Edge Function) ─────────────────────

/// Determines the winner from a list of players.
/// Winner = player with max score; tie-break = lowest user_id alphabetically.
String? determineWinner(List<PlayerInSession> players) {
  if (players.isEmpty) return null;

  String? winnerId;
  int maxScore = -1;

  for (final player in players) {
    if (player.score > maxScore ||
        (player.score == maxScore &&
            winnerId != null &&
            player.userId.compareTo(winnerId) < 0)) {
      maxScore = player.score;
      winnerId = player.userId;
    }
  }

  return winnerId;
}

/// Applies session-end stat updates to a map of user stats.
/// - Increments games_played for all players
/// - Increments wins for the winner only
/// - Adds session score to total_points for each player
SessionEndResult applySessionEnd(
  List<PlayerInSession> players,
  Map<String, UserStats> beforeStats,
) {
  final winnerId = determineWinner(players);
  final updatedStats = <String, UserStats>{};

  for (final player in players) {
    final before = beforeStats[player.userId] ??
        UserStats(
          id: player.userId,
          totalPoints: 0,
          gamesPlayed: 0,
          wins: 0,
        );

    final isWinner = player.userId == winnerId;

    updatedStats[player.userId] = UserStats(
      id: player.userId,
      totalPoints: before.totalPoints + player.score,
      gamesPlayed: before.gamesPlayed + 1,
      wins: before.wins + (isWinner ? 1 : 0),
    );
  }

  return SessionEndResult(winnerId: winnerId, updatedStats: updatedStats);
}

// ── Generators ────────────────────────────────────────────────────────────────

const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';

String _randomId(Random rng) =>
    List.generate(8, (_) => _chars[rng.nextInt(_chars.length)]).join();

/// Generates [count] players with random session scores in [0, maxScore].
List<PlayerInSession> _randomPlayers(
  Random rng,
  int count, {
  int maxScore = 1500,
}) {
  return List.generate(count, (i) {
    return PlayerInSession(
      userId: 'user-$i-${_randomId(rng)}',
      score: rng.nextInt(maxScore + 1),
    );
  });
}

/// Generates a map of UserStats for the given player IDs with random existing stats.
Map<String, UserStats> _randomBeforeStats(
  Random rng,
  List<PlayerInSession> players,
) {
  return {
    for (final p in players)
      p.userId: UserStats(
        id: p.userId,
        totalPoints: rng.nextInt(5000),
        gamesPlayed: rng.nextInt(50),
        wins: rng.nextInt(20),
      ),
  };
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 20: Session winner is highest scorer ─────────────────────────

  group('Property 20 — Session winner is highest scorer', () {
    // **Validates: Requirements 11.2**

    test(
      'winner has the maximum session score among all players',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(9); // 2–10 players
          final players = _randomPlayers(rng, count);

          final winnerId = determineWinner(players);
          expect(winnerId, isNotNull, reason: 'winner must be determined — run $i');

          final winnerScore =
              players.firstWhere((p) => p.userId == winnerId).score;
          final maxScore = players.map((p) => p.score).reduce((a, b) => a > b ? a : b);

          expect(
            winnerScore,
            equals(maxScore),
            reason:
                'winner score ($winnerScore) must equal max score ($maxScore) — run $i',
          );
        }
      },
    );

    test(
      'exactly one winner is designated even when there is a tie',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(8); // 2–9 players
          // Force a tie: all players get the same score
          final tiedScore = 100 + rng.nextInt(1000);
          final players = List.generate(
            count,
            (j) => PlayerInSession(
              userId: 'user-$j-${_randomId(rng)}',
              score: tiedScore,
            ),
          );

          final winnerId = determineWinner(players);
          expect(winnerId, isNotNull, reason: 'exactly one winner must be designated on tie — run $i');

          // Verify only one winner exists (the function returns a single id)
          final winnerCount = players.where((p) => p.userId == winnerId).length;
          expect(
            winnerCount,
            equals(1),
            reason: 'exactly one player should be designated winner — run $i',
          );
        }
      },
    );

    test(
      'tie-break selects the player with the lowest user_id alphabetically',
      () {
        for (var i = 0; i < numRuns; i++) {
          final tiedScore = 500 + rng.nextInt(500);
          final players = [
            PlayerInSession(userId: 'user-b', score: tiedScore),
            PlayerInSession(userId: 'user-a', score: tiedScore),
            PlayerInSession(userId: 'user-c', score: tiedScore),
          ];

          final winnerId = determineWinner(players);
          expect(
            winnerId,
            equals('user-a'),
            reason: 'tie-break must select lowest user_id alphabetically — run $i',
          );
        }
      },
    );

    test(
      'winner has score >= all other players',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 1 + rng.nextInt(10);
          final players = _randomPlayers(rng, count);

          final winnerId = determineWinner(players);
          final winnerScore =
              players.firstWhere((p) => p.userId == winnerId).score;

          for (final player in players) {
            expect(
              winnerScore >= player.score,
              isTrue,
              reason:
                  'winner score ($winnerScore) must be >= all other scores '
                  '(${player.score}) — run $i',
            );
          }
        }
      },
    );

    test(
      'single player is always the winner',
      () {
        for (var i = 0; i < numRuns; i++) {
          final player = PlayerInSession(
            userId: 'solo-${_randomId(rng)}',
            score: rng.nextInt(1500),
          );
          final winnerId = determineWinner([player]);
          expect(
            winnerId,
            equals(player.userId),
            reason: 'single player must always be the winner — run $i',
          );
        }
      },
    );
  });

  // ── Property 21: Session end updates player stats ─────────────────────────

  group('Property 21 — Session end updates player stats', () {
    // **Validates: Requirements 11.3, 11.4**

    test(
      'games_played incremented by 1 for every participating player',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(9);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          for (final player in players) {
            final beforeGames = before[player.userId]!.gamesPlayed;
            final afterGames = result.updatedStats[player.userId]!.gamesPlayed;
            expect(
              afterGames,
              equals(beforeGames + 1),
              reason:
                  'games_played for ${player.userId} must increment by 1 '
                  '($beforeGames -> $afterGames) — run $i',
            );
          }
        }
      },
    );

    test(
      'wins incremented by 1 only for the winner',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(9);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);
          final winnerId = result.winnerId;

          for (final player in players) {
            final beforeWins = before[player.userId]!.wins;
            final afterWins = result.updatedStats[player.userId]!.wins;
            final isWinner = player.userId == winnerId;

            if (isWinner) {
              expect(
                afterWins,
                equals(beforeWins + 1),
                reason:
                    'winner ${player.userId} wins must increment by 1 '
                    '($beforeWins -> $afterWins) — run $i',
              );
            } else {
              expect(
                afterWins,
                equals(beforeWins),
                reason:
                    'non-winner ${player.userId} wins must not change '
                    '($beforeWins -> $afterWins) — run $i',
              );
            }
          }
        }
      },
    );

    test(
      'total wins increment across all players is exactly 1',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(9);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          final totalWinsBefore =
              players.fold<int>(0, (sum, p) => sum + before[p.userId]!.wins);
          final totalWinsAfter = result.updatedStats.values
              .fold<int>(0, (sum, s) => sum + s.wins);

          expect(
            totalWinsAfter - totalWinsBefore,
            equals(1),
            reason:
                'total wins across all players must increase by exactly 1 — run $i',
          );
        }
      },
    );

    test(
      'total games_played increment equals number of participating players',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 1 + rng.nextInt(10);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          final totalGamesBefore =
              players.fold<int>(0, (sum, p) => sum + before[p.userId]!.gamesPlayed);
          final totalGamesAfter = result.updatedStats.values
              .fold<int>(0, (sum, s) => sum + s.gamesPlayed);

          expect(
            totalGamesAfter - totalGamesBefore,
            equals(count),
            reason:
                'total games_played increment must equal player count ($count) — run $i',
          );
        }
      },
    );
  });

  // ── Property 22: Session score added to total_points on end ───────────────

  group('Property 22 — Session score added to total_points on end', () {
    // **Validates: Requirements 12.2**

    test(
      'each player\'s total_points increases by exactly their session score',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(9);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          for (final player in players) {
            final beforePoints = before[player.userId]!.totalPoints;
            final afterPoints = result.updatedStats[player.userId]!.totalPoints;
            final sessionScore = player.score;

            expect(
              afterPoints,
              equals(beforePoints + sessionScore),
              reason:
                  'total_points for ${player.userId} must increase by session score '
                  '($sessionScore): $beforePoints -> $afterPoints — run $i',
            );
          }
        }
      },
    );

    test(
      'player with zero session score has total_points unchanged',
      () {
        for (var i = 0; i < numRuns; i++) {
          final zeroScorePlayer = PlayerInSession(
            userId: 'zero-${_randomId(rng)}',
            score: 0,
          );
          final otherPlayer = PlayerInSession(
            userId: 'other-${_randomId(rng)}',
            score: 100 + rng.nextInt(1000),
          );
          final players = [zeroScorePlayer, otherPlayer];
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          final beforePoints = before[zeroScorePlayer.userId]!.totalPoints;
          final afterPoints =
              result.updatedStats[zeroScorePlayer.userId]!.totalPoints;

          expect(
            afterPoints,
            equals(beforePoints),
            reason:
                'player with 0 session score must have total_points unchanged '
                '($beforePoints -> $afterPoints) — run $i',
          );
        }
      },
    );

    test(
      'total_points never decreases after session end',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 1 + rng.nextInt(10);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          for (final player in players) {
            final beforePoints = before[player.userId]!.totalPoints;
            final afterPoints = result.updatedStats[player.userId]!.totalPoints;

            expect(
              afterPoints >= beforePoints,
              isTrue,
              reason:
                  'total_points must never decrease after session end '
                  '($beforePoints -> $afterPoints) — run $i',
            );
          }
        }
      },
    );

    test(
      'sum of all total_points increases equals sum of all session scores',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(9);
          final players = _randomPlayers(rng, count);
          final before = _randomBeforeStats(rng, players);

          final result = applySessionEnd(players, before);

          final totalSessionScores =
              players.fold<int>(0, (sum, p) => sum + p.score);
          final totalPointsBefore =
              players.fold<int>(0, (sum, p) => sum + before[p.userId]!.totalPoints);
          final totalPointsAfter = result.updatedStats.values
              .fold<int>(0, (sum, s) => sum + s.totalPoints);

          expect(
            totalPointsAfter - totalPointsBefore,
            equals(totalSessionScores),
            reason:
                'sum of total_points increase must equal sum of session scores '
                '($totalSessionScores) — run $i',
          );
        }
      },
    );
  });
}
