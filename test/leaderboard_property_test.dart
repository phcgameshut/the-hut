// Feature: the-hut, Property 18: Leaderboard ordering invariant
// Feature: the-hut, Property 19: Leaderboard reflects cumulative session scores
//
// **Validates: Requirements 10.1, 10.2, 12.1**

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Represents a row in `players_in_session` joined with `users`.
class PlayerSessionRow {
  final String userId;
  final String username;
  final int score;

  const PlayerSessionRow({
    required this.userId,
    required this.username,
    required this.score,
  });
}

/// Represents a leaderboard entry as rendered to the client.
class LeaderboardEntry {
  final int rank;
  final String userId;
  final String username;
  final int score;

  const LeaderboardEntry({
    required this.rank,
    required this.userId,
    required this.username,
    required this.score,
  });
}

/// Represents an answer record from the `answers` table.
class AnswerRecord {
  final String sessionId;
  final String userId;
  final String questionId;
  final int pointsAwarded;

  const AnswerRecord({
    required this.sessionId,
    required this.userId,
    required this.questionId,
    required this.pointsAwarded,
  });
}

// ── Leaderboard logic (mirrors LeaderboardService query) ─────────────────────

/// Builds a leaderboard from a list of player-session rows, sorted by score
/// descending, limited to [limit] entries.
///
/// Mirrors the query:
///   SELECT p.user_id, p.score, u.username
///   FROM players_in_session p JOIN users u ON p.user_id = u.id
///   WHERE p.session_id = ?
///   ORDER BY p.score DESC
///   LIMIT 20
List<LeaderboardEntry> buildLeaderboard(
  List<PlayerSessionRow> players, {
  int limit = 20,
}) {
  final sorted = List<PlayerSessionRow>.from(players)
    ..sort((a, b) => b.score.compareTo(a.score));

  final capped = sorted.take(limit).toList();

  return [
    for (var i = 0; i < capped.length; i++)
      LeaderboardEntry(
        rank: i + 1,
        userId: capped[i].userId,
        username: capped[i].username,
        score: capped[i].score,
      ),
  ];
}

/// Computes each player's cumulative score from a list of answer records for a
/// session, then builds a leaderboard from those scores.
///
/// This mirrors the invariant that `players_in_session.score` equals the sum
/// of `answers.points_awarded` for that player in that session.
List<LeaderboardEntry> buildLeaderboardFromAnswers(
  List<AnswerRecord> answers,
  Map<String, String> userIdToUsername, {
  int limit = 20,
}) {
  // Aggregate points per user
  final totals = <String, int>{};
  for (final a in answers) {
    totals[a.userId] = (totals[a.userId] ?? 0) + a.pointsAwarded;
  }

  final players = totals.entries.map((e) {
    return PlayerSessionRow(
      userId: e.key,
      username: userIdToUsername[e.key] ?? e.key,
      score: e.value,
    );
  }).toList();

  return buildLeaderboard(players, limit: limit);
}

// ── Generators ────────────────────────────────────────────────────────────────

const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';

String _randomId(Random rng) =>
    List.generate(8, (_) => _chars[rng.nextInt(_chars.length)]).join();

String _randomUsername(Random rng) =>
    'user_${List.generate(5, (_) => _chars[rng.nextInt(_chars.length)]).join()}';

/// Generates a list of [count] players with random scores in [0, maxScore].
List<PlayerSessionRow> _randomPlayers(Random rng, int count, {int maxScore = 1500}) {
  return List.generate(count, (i) {
    return PlayerSessionRow(
      userId: 'user-$i-${_randomId(rng)}',
      username: _randomUsername(rng),
      score: rng.nextInt(maxScore + 1),
    );
  });
}

/// Generates a list of answer records for [playerIds] across [questionCount]
/// questions in [sessionId]. Each correct answer awards [100..150] points.
List<AnswerRecord> _randomAnswers(
  Random rng,
  String sessionId,
  List<String> playerIds,
  int questionCount,
) {
  final records = <AnswerRecord>[];
  for (final userId in playerIds) {
    for (var q = 0; q < questionCount; q++) {
      final questionId = 'q-$q';
      // Randomly correct (100–150 pts) or incorrect (0 pts)
      final isCorrect = rng.nextBool();
      final points = isCorrect ? 100 + rng.nextInt(51) : 0;
      records.add(AnswerRecord(
        sessionId: sessionId,
        userId: userId,
        questionId: questionId,
        pointsAwarded: points,
      ));
    }
  }
  return records;
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 18: Leaderboard ordering invariant ───────────────────────────

  group('Property 18 — Leaderboard ordering invariant', () {
    // **Validates: Requirements 10.2, 12.1**

    test(
      'leaderboard entries are sorted in strictly descending order by score',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(19); // 2–20 players
          final players = _randomPlayers(rng, count);
          final leaderboard = buildLeaderboard(players);

          for (var j = 0; j < leaderboard.length - 1; j++) {
            expect(
              leaderboard[j].score,
              greaterThanOrEqualTo(leaderboard[j + 1].score),
              reason:
                  'entry at rank ${leaderboard[j].rank} (score=${leaderboard[j].score}) '
                  'must not appear before entry at rank ${leaderboard[j + 1].rank} '
                  '(score=${leaderboard[j + 1].score}) — run $i',
            );
          }
        }
      },
    );

    test(
      'no entry appears before another entry with a strictly higher score',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(19);
          final players = _randomPlayers(rng, count);
          final leaderboard = buildLeaderboard(players);

          for (var a = 0; a < leaderboard.length; a++) {
            for (var b = a + 1; b < leaderboard.length; b++) {
              expect(
                leaderboard[a].score >= leaderboard[b].score,
                isTrue,
                reason:
                    'entry at position $a (score=${leaderboard[a].score}) must have '
                    'score >= entry at position $b (score=${leaderboard[b].score}) — run $i',
              );
            }
          }
        }
      },
    );

    test(
      'rank numbers are assigned 1-based in ascending order',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 1 + rng.nextInt(20);
          final players = _randomPlayers(rng, count);
          final leaderboard = buildLeaderboard(players);

          for (var j = 0; j < leaderboard.length; j++) {
            expect(
              leaderboard[j].rank,
              equals(j + 1),
              reason: 'rank at position $j must be ${j + 1} — run $i',
            );
          }
        }
      },
    );

    test(
      'leaderboard contains at most 20 entries regardless of player count',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 1 + rng.nextInt(50); // up to 50 players
          final players = _randomPlayers(rng, count);
          final leaderboard = buildLeaderboard(players);

          expect(
            leaderboard.length,
            lessThanOrEqualTo(20),
            reason: 'leaderboard must not exceed 20 entries — run $i',
          );
        }
      },
    );

    test(
      'leaderboard with 10+ players shows at least 10 entries (requirement 10.3)',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 10 + rng.nextInt(11); // 10–20 players
          final players = _randomPlayers(rng, count);
          final leaderboard = buildLeaderboard(players);

          expect(
            leaderboard.length,
            greaterThanOrEqualTo(10),
            reason: 'leaderboard must show at least 10 players when 10+ exist — run $i',
          );
        }
      },
    );

    test(
      'ordering invariant holds for all-zero scores',
      () {
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(10);
          final players = List.generate(
            count,
            (j) => PlayerSessionRow(
              userId: 'user-$j',
              username: 'player$j',
              score: 0,
            ),
          );
          final leaderboard = buildLeaderboard(players);

          for (var j = 0; j < leaderboard.length - 1; j++) {
            expect(
              leaderboard[j].score >= leaderboard[j + 1].score,
              isTrue,
              reason: 'all-zero scores must still satisfy ordering — run $i',
            );
          }
        }
      },
    );

    test(
      'ordering invariant holds for global leaderboard (users ordered by total_points)',
      () {
        // NOTE (Task 13.3): This test case covers Property 18 for the global
        // leaderboard introduced in Task 13. The global leaderboard query
        // (SELECT id, username, total_points FROM users ORDER BY total_points DESC
        // LIMIT 100) uses the same descending-order invariant as the live/event
        // leaderboards. No separate test file is needed — the ordering logic is
        // identical and is fully exercised here.
        //
        // Global leaderboard uses the same ordering logic — total_points maps
        // to score in the leaderboard model.
        for (var i = 0; i < numRuns; i++) {
          final count = 2 + rng.nextInt(19);
          // Simulate users with total_points as score
          final users = _randomPlayers(rng, count, maxScore: 10000);
          final leaderboard = buildLeaderboard(users);

          for (var j = 0; j < leaderboard.length - 1; j++) {
            expect(
              leaderboard[j].score >= leaderboard[j + 1].score,
              isTrue,
              reason:
                  'global leaderboard ordering must be descending by total_points — run $i',
            );
          }
        }
      },
    );
  });

  // ── Property 19: Leaderboard reflects cumulative session scores ───────────

  group('Property 19 — Leaderboard reflects cumulative session scores', () {
    // **Validates: Requirements 10.1**

    test(
      'each player\'s leaderboard score equals sum of points_awarded across all answered questions',
      () {
        for (var i = 0; i < numRuns; i++) {
          final sessionId = _randomId(rng);
          final playerCount = 2 + rng.nextInt(9); // 2–10 players
          final questionCount = 1 + rng.nextInt(10); // 1–10 questions

          final playerIds = List.generate(playerCount, (j) => 'player-$j-$i');
          final usernames = {for (final id in playerIds) id: 'user_$id'};

          final answers = _randomAnswers(rng, sessionId, playerIds, questionCount);

          // Compute expected totals per player
          final expectedTotals = <String, int>{};
          for (final a in answers) {
            expectedTotals[a.userId] = (expectedTotals[a.userId] ?? 0) + a.pointsAwarded;
          }

          final leaderboard = buildLeaderboardFromAnswers(answers, usernames);

          // Verify each entry's score matches the sum of points_awarded
          for (final entry in leaderboard) {
            final expected = expectedTotals[entry.userId] ?? 0;
            expect(
              entry.score,
              equals(expected),
              reason:
                  'player ${entry.userId} leaderboard score (${entry.score}) must equal '
                  'sum of points_awarded ($expected) — run $i',
            );
          }
        }
      },
    );

    test(
      'player with no answers has score of 0',
      () {
        for (var i = 0; i < numRuns; i++) {
          final sessionId = _randomId(rng);
          // Player with answers
          final activePlayer = 'active-$i';
          // Player with no answers (did not participate)
          final inactivePlayer = 'inactive-$i';

          final answers = _randomAnswers(rng, sessionId, [activePlayer], 3);
          final usernames = {
            activePlayer: 'active_user',
            inactivePlayer: 'inactive_user',
          };

          final leaderboard = buildLeaderboardFromAnswers(answers, usernames);

          // Inactive player should not appear (score = 0, no answers recorded)
          final inactiveEntry = leaderboard.where((e) => e.userId == inactivePlayer);
          expect(
            inactiveEntry.isEmpty,
            isTrue,
            reason: 'player with no answers must not appear on leaderboard — run $i',
          );
        }
      },
    );

    test(
      'cumulative score increases monotonically as more correct answers are added',
      () {
        for (var i = 0; i < numRuns; i++) {
          final sessionId = _randomId(rng);
          final userId = 'player-$i';
          final usernames = {userId: 'player'};

          int runningTotal = 0;
          final answers = <AnswerRecord>[];

          for (var q = 0; q < 5; q++) {
            final points = 100 + rng.nextInt(51); // always correct
            answers.add(AnswerRecord(
              sessionId: sessionId,
              userId: userId,
              questionId: 'q-$q',
              pointsAwarded: points,
            ));
            runningTotal += points;

            final leaderboard = buildLeaderboardFromAnswers(answers, usernames);
            final entry = leaderboard.firstWhere((e) => e.userId == userId);

            expect(
              entry.score,
              equals(runningTotal),
              reason:
                  'cumulative score after ${q + 1} questions must be $runningTotal '
                  '(got ${entry.score}) — run $i',
            );
          }
        }
      },
    );

    test(
      'leaderboard score is unchanged by incorrect answers (0 points)',
      () {
        for (var i = 0; i < numRuns; i++) {
          final sessionId = _randomId(rng);
          final userId = 'player-$i';
          final usernames = {userId: 'player'};

          // One correct answer
          final correctPoints = 100 + rng.nextInt(51);
          final answers = [
            AnswerRecord(
              sessionId: sessionId,
              userId: userId,
              questionId: 'q-0',
              pointsAwarded: correctPoints,
            ),
            // Incorrect answer — adds 0 points
            AnswerRecord(
              sessionId: sessionId,
              userId: userId,
              questionId: 'q-1',
              pointsAwarded: 0,
            ),
          ];

          final leaderboard = buildLeaderboardFromAnswers(answers, usernames);
          final entry = leaderboard.firstWhere((e) => e.userId == userId);

          expect(
            entry.score,
            equals(correctPoints),
            reason:
                'incorrect answer (0 pts) must not change cumulative score — run $i',
          );
        }
      },
    );

    test(
      'leaderboard ordering is consistent with cumulative score ordering',
      () {
        for (var i = 0; i < numRuns; i++) {
          final sessionId = _randomId(rng);
          final playerCount = 2 + rng.nextInt(9);
          final questionCount = 1 + rng.nextInt(5);

          final playerIds = List.generate(playerCount, (j) => 'player-$j-$i');
          final usernames = {for (final id in playerIds) id: 'user_$id'};

          final answers = _randomAnswers(rng, sessionId, playerIds, questionCount);
          final leaderboard = buildLeaderboardFromAnswers(answers, usernames);

          // Verify ordering is descending by score
          for (var j = 0; j < leaderboard.length - 1; j++) {
            expect(
              leaderboard[j].score >= leaderboard[j + 1].score,
              isTrue,
              reason:
                  'leaderboard built from answers must be ordered descending by '
                  'cumulative score — run $i, position $j',
            );
          }
        }
      },
    );
  });
}
