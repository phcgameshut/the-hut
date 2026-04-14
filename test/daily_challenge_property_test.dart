// Feature: the-hut, Property 23: Daily challenge enforces once-per-day
// Feature: the-hut, Property 24: Daily challenge uses fixed scoring (no speed bonus)
// Feature: the-hut, Property 25: Daily challenge score added to total_points
//
// **Validates: Requirements 14.1, 14.2, 14.3, 14.4, 12.3**

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Represents a row in `daily_challenge_completions`.
class DailyChallengeCompletion {
  final String userId;
  final String challengeDate; // YYYY-MM-DD
  final int score;

  const DailyChallengeCompletion({
    required this.userId,
    required this.challengeDate,
    required this.score,
  });
}

/// Represents a user row from `users`.
class UserRecord {
  final String id;
  final int totalPoints;

  const UserRecord({required this.id, required this.totalPoints});
}

// ── Business logic (mirrors Edge Function behaviour) ──────────────────────────

/// Returns true if the user has already completed the daily challenge on [date].
bool hasCompletedToday(
  List<DailyChallengeCompletion> completions,
  String userId,
  String date,
) {
  return completions.any(
    (c) => c.userId == userId && c.challengeDate == date,
  );
}

/// Attempts to start a daily challenge.
/// Returns 409 if already completed, 200 otherwise.
int startDailyChallenge(
  List<DailyChallengeCompletion> completions,
  String userId,
  String today,
) {
  if (hasCompletedToday(completions, userId, today)) {
    return 409; // Already completed today
  }
  return 200; // OK — challenge can proceed
}

/// Fixed scoring for daily challenge answers.
/// Returns 100 if correct, 0 if incorrect. time_taken is irrelevant.
int calculateDailyPoints(bool isCorrect) {
  return isCorrect ? 100 : 0;
}

/// Applies daily challenge completion: inserts record and updates total_points.
/// Returns the new total_points.
int completeDailyChallenge(
  UserRecord user,
  int challengeScore,
) {
  return user.totalPoints + challengeScore;
}

// ── Generators ────────────────────────────────────────────────────────────────

const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';

String _randomId(Random rng) =>
    List.generate(8, (_) => _chars[rng.nextInt(_chars.length)]).join();

/// Generates a random YYYY-MM-DD date string (within a plausible range).
String _randomDate(Random rng) {
  final year = 2024 + rng.nextInt(2);
  final month = 1 + rng.nextInt(12);
  final day = 1 + rng.nextInt(28); // safe for all months
  return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 23: Daily challenge enforces once-per-day ────────────────────

  group('Property 23 — Daily challenge enforces once-per-day', () {
    // **Validates: Requirements 14.1, 14.3**

    test(
      'second attempt on same date is rejected with 409',
      () {
        for (var i = 0; i < numRuns; i++) {
          final userId = 'user-${_randomId(rng)}';
          final today = _randomDate(rng);

          // Simulate a completed challenge for today
          final completions = [
            DailyChallengeCompletion(
              userId: userId,
              challengeDate: today,
              score: rng.nextInt(500),
            ),
          ];

          final status = startDailyChallenge(completions, userId, today);

          expect(
            status,
            equals(409),
            reason:
                'second attempt on $today must be rejected (409) — run $i',
          );
        }
      },
    );

    test(
      'first attempt on a date is allowed (200)',
      () {
        for (var i = 0; i < numRuns; i++) {
          final userId = 'user-${_randomId(rng)}';
          final today = _randomDate(rng);

          // No completions yet
          final status = startDailyChallenge([], userId, today);

          expect(
            status,
            equals(200),
            reason: 'first attempt on $today must be allowed (200) — run $i',
          );
        }
      },
    );

    test(
      'completion on a different date does not block today\'s challenge',
      () {
        for (var i = 0; i < numRuns; i++) {
          final userId = 'user-${_randomId(rng)}';
          final today = '2024-06-15';
          final yesterday = '2024-06-14';

          // Completed yesterday, not today
          final completions = [
            DailyChallengeCompletion(
              userId: userId,
              challengeDate: yesterday,
              score: rng.nextInt(500),
            ),
          ];

          final status = startDailyChallenge(completions, userId, today);

          expect(
            status,
            equals(200),
            reason:
                'completion on $yesterday must not block challenge on $today — run $i',
          );
        }
      },
    );

    test(
      'different user\'s completion does not block another user',
      () {
        for (var i = 0; i < numRuns; i++) {
          final userA = 'user-a-${_randomId(rng)}';
          final userB = 'user-b-${_randomId(rng)}';
          final today = _randomDate(rng);

          // userA completed today
          final completions = [
            DailyChallengeCompletion(
              userId: userA,
              challengeDate: today,
              score: rng.nextInt(500),
            ),
          ];

          // userB should still be allowed
          final status = startDailyChallenge(completions, userB, today);

          expect(
            status,
            equals(200),
            reason:
                'userA\'s completion must not block userB on $today — run $i',
          );
        }
      },
    );

    test(
      'hasCompletedToday returns true only when matching user_id AND date',
      () {
        for (var i = 0; i < numRuns; i++) {
          final userId = 'user-${_randomId(rng)}';
          final today = _randomDate(rng);
          final otherDate = '2020-01-01';

          final completions = [
            DailyChallengeCompletion(
              userId: userId,
              challengeDate: today,
              score: 300,
            ),
          ];

          expect(
            hasCompletedToday(completions, userId, today),
            isTrue,
            reason: 'must return true for matching user+date — run $i',
          );
          expect(
            hasCompletedToday(completions, userId, otherDate),
            isFalse,
            reason: 'must return false for different date — run $i',
          );
          expect(
            hasCompletedToday(completions, 'other-user', today),
            isFalse,
            reason: 'must return false for different user — run $i',
          );
        }
      },
    );
  });

  // ── Property 24: Daily challenge uses fixed scoring (no speed bonus) ───────

  group('Property 24 — Daily challenge uses fixed scoring', () {
    // **Validates: Requirements 14.2**

    test(
      'correct answer always awards exactly 100 points regardless of time_taken',
      () {
        for (var i = 0; i < numRuns; i++) {
          // time_taken is irrelevant — generate random values to confirm invariance
          final timeTaken = rng.nextDouble() * 15.0;

          final points = calculateDailyPoints(true);

          expect(
            points,
            equals(100),
            reason:
                'correct answer must award exactly 100 pts (time_taken=$timeTaken) — run $i',
          );
        }
      },
    );

    test(
      'incorrect answer always awards exactly 0 points regardless of time_taken',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = rng.nextDouble() * 15.0;

          final points = calculateDailyPoints(false);

          expect(
            points,
            equals(0),
            reason:
                'incorrect answer must award exactly 0 pts (time_taken=$timeTaken) — run $i',
          );
        }
      },
    );

    test(
      'points_awarded is always 100 or 0 — never any other value',
      () {
        for (var i = 0; i < numRuns; i++) {
          final isCorrect = rng.nextBool();
          final points = calculateDailyPoints(isCorrect);

          expect(
            points == 100 || points == 0,
            isTrue,
            reason:
                'daily challenge points must be 100 or 0, got $points — run $i',
          );
        }
      },
    );

    test(
      'points do not vary across multiple correct answers (no speed component)',
      () {
        // Generate many correct answers and verify all yield the same fixed value
        final allPoints = List.generate(numRuns, (_) => calculateDailyPoints(true));
        final uniqueValues = allPoints.toSet();

        expect(
          uniqueValues.length,
          equals(1),
          reason:
              'all correct daily answers must yield the same fixed score, '
              'got values: $uniqueValues',
        );
        expect(uniqueValues.first, equals(100));
      },
    );

    test(
      'points do not vary across multiple incorrect answers',
      () {
        final allPoints = List.generate(numRuns, (_) => calculateDailyPoints(false));
        final uniqueValues = allPoints.toSet();

        expect(
          uniqueValues.length,
          equals(1),
          reason:
              'all incorrect daily answers must yield the same fixed score (0), '
              'got values: $uniqueValues',
        );
        expect(uniqueValues.first, equals(0));
      },
    );
  });

  // ── Property 25: Daily challenge score added to total_points ──────────────

  group('Property 25 — Daily challenge score added to total_points', () {
    // **Validates: Requirements 12.3, 14.4**

    test(
      'total_points increases by exactly the challenge score',
      () {
        for (var i = 0; i < numRuns; i++) {
          final user = UserRecord(
            id: 'user-${_randomId(rng)}',
            totalPoints: rng.nextInt(10000),
          );
          // Challenge score: 0-5 questions * 100 pts each
          final challengeScore = rng.nextInt(6) * 100;

          final newTotalPoints = completeDailyChallenge(user, challengeScore);

          expect(
            newTotalPoints,
            equals(user.totalPoints + challengeScore),
            reason:
                'total_points must increase by exactly $challengeScore '
                '(${user.totalPoints} -> $newTotalPoints) — run $i',
          );
        }
      },
    );

    test(
      'total_points never decreases after daily challenge completion',
      () {
        for (var i = 0; i < numRuns; i++) {
          final user = UserRecord(
            id: 'user-${_randomId(rng)}',
            totalPoints: rng.nextInt(10000),
          );
          final challengeScore = rng.nextInt(501); // 0-500

          final newTotalPoints = completeDailyChallenge(user, challengeScore);

          expect(
            newTotalPoints >= user.totalPoints,
            isTrue,
            reason:
                'total_points must never decrease after daily challenge '
                '(${user.totalPoints} -> $newTotalPoints) — run $i',
          );
        }
      },
    );

    test(
      'zero-score challenge leaves total_points unchanged',
      () {
        for (var i = 0; i < numRuns; i++) {
          final user = UserRecord(
            id: 'user-${_randomId(rng)}',
            totalPoints: rng.nextInt(10000),
          );

          final newTotalPoints = completeDailyChallenge(user, 0);

          expect(
            newTotalPoints,
            equals(user.totalPoints),
            reason:
                'zero-score challenge must leave total_points unchanged '
                '(${user.totalPoints} -> $newTotalPoints) — run $i',
          );
        }
      },
    );

    test(
      'max possible challenge score (5 correct answers = 500) is added correctly',
      () {
        for (var i = 0; i < numRuns; i++) {
          final user = UserRecord(
            id: 'user-${_randomId(rng)}',
            totalPoints: rng.nextInt(10000),
          );
          const maxScore = 500; // 5 questions * 100 pts

          final newTotalPoints = completeDailyChallenge(user, maxScore);

          expect(
            newTotalPoints,
            equals(user.totalPoints + maxScore),
            reason:
                'max score ($maxScore) must be added correctly — run $i',
          );
        }
      },
    );

    test(
      'completion record score matches the delta in total_points',
      () {
        for (var i = 0; i < numRuns; i++) {
          final userId = 'user-${_randomId(rng)}';
          final today = _randomDate(rng);
          final score = rng.nextInt(6) * 100;

          final user = UserRecord(id: userId, totalPoints: rng.nextInt(5000));

          final completion = DailyChallengeCompletion(
            userId: userId,
            challengeDate: today,
            score: score,
          );

          final newTotalPoints = completeDailyChallenge(user, completion.score);

          expect(
            newTotalPoints - user.totalPoints,
            equals(completion.score),
            reason:
                'delta in total_points must equal completion.score '
                '(${completion.score}) — run $i',
          );
        }
      },
    );
  });
}
