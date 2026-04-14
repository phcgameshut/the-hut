// Feature: the-hut, Property 14: One answer per player per question (idempotence)
// Feature: the-hut, Property 15: Answer record completeness
// Feature: the-hut, Property 16: Correct answer scoring formula and invariant
// Feature: the-hut, Property 17: Incorrect answer scores zero
//
// **Validates: Requirements 8.1, 8.2, 8.3, 9.1, 9.2, 9.3, 9.4, 9.5**

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Represents a submitted answer record as stored in the `answers` table.
class AnswerRecord {
  final String sessionId;
  final String userId;
  final String questionId;
  final String selectedAnswer;
  final double timeTaken;
  final bool isCorrect;
  final int pointsAwarded;

  const AnswerRecord({
    required this.sessionId,
    required this.userId,
    required this.questionId,
    required this.selectedAnswer,
    required this.timeTaken,
    required this.isCorrect,
    required this.pointsAwarded,
  });
}

/// Result of an answer submission attempt.
enum SubmitResult { accepted, rejected }

// ── Scoring logic (mirrors the Edge Function formula) ─────────────────────────

const double _maxTime = 15.0;

/// Computes points_awarded using the canonical scoring formula.
///
///   points_awarded = is_correct ? 100 + floor((15.0 - time_taken) / 15.0 * 50) : 0
int calculatePoints(bool isCorrect, double timeTaken) {
  if (!isCorrect) return 0;
  final clamped = timeTaken.clamp(0.0, _maxTime);
  return 100 + (((_maxTime - clamped) / _maxTime) * 50).floor();
}

// ── In-memory answer store (simulates DB unique constraint) ───────────────────

/// Simulates the `answers` table with a unique constraint on
/// (session_id, user_id, question_id).
class AnswerStore {
  final _records = <String, AnswerRecord>{};

  String _key(String sessionId, String userId, String questionId) =>
      '$sessionId|$userId|$questionId';

  /// Attempts to insert an answer. Returns [SubmitResult.rejected] if a record
  /// for the same (session_id, user_id, question_id) triple already exists
  /// (mirrors the 23505 unique constraint violation).
  SubmitResult insert(AnswerRecord record) {
    final key = _key(record.sessionId, record.userId, record.questionId);
    if (_records.containsKey(key)) {
      return SubmitResult.rejected;
    }
    _records[key] = record;
    return SubmitResult.accepted;
  }

  AnswerRecord? get(String sessionId, String userId, String questionId) =>
      _records[_key(sessionId, userId, questionId)];

  int get count => _records.length;

  void clear() => _records.clear();
}

// ── Generators ────────────────────────────────────────────────────────────────

const _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';

String _randomId(Random rng) =>
    List.generate(8, (_) => _chars[rng.nextInt(_chars.length)]).join();

const _labels = ['A', 'B', 'C', 'D'];

String _randomLabel(Random rng) => _labels[rng.nextInt(4)];

/// Generates a time_taken value in [0.0, 15.0].
double _randomTimeTaken(Random rng) => rng.nextDouble() * _maxTime;

/// Generates a time_taken value strictly greater than 15.0.
double _expiredTimeTaken(Random rng) => _maxTime + rng.nextDouble() * 30.0 + 0.001;

/// Builds a complete [AnswerRecord] with computed scoring.
AnswerRecord _buildRecord({
  required Random rng,
  String? sessionId,
  String? userId,
  String? questionId,
  String? selectedAnswer,
  String? correctAnswer,
  double? timeTaken,
}) {
  final sa = selectedAnswer ?? _randomLabel(rng);
  final ca = correctAnswer ?? _randomLabel(rng);
  final tt = timeTaken ?? _randomTimeTaken(rng);
  final isCorrect = sa == ca;
  return AnswerRecord(
    sessionId: sessionId ?? _randomId(rng),
    userId: userId ?? _randomId(rng),
    questionId: questionId ?? _randomId(rng),
    selectedAnswer: sa,
    timeTaken: tt,
    isCorrect: isCorrect,
    pointsAwarded: calculatePoints(isCorrect, tt),
  );
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 14: One answer per player per question ───────────────────────

  group('Property 14 — One answer per player per question', () {
    // **Validates: Requirements 8.1, 8.3**

    test(
      'first submission for a (session, user, question) triple is accepted',
      () {
        final store = AnswerStore();
        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final record = _buildRecord(rng: rng);
          final result = store.insert(record);
          expect(
            result,
            equals(SubmitResult.accepted),
            reason: 'first submission must be accepted (run $i)',
          );
        }
      },
    );

    test(
      'second submission for the same triple is rejected',
      () {
        final store = AnswerStore();
        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final sessionId = _randomId(rng);
          final userId = _randomId(rng);
          final questionId = _randomId(rng);

          final first = _buildRecord(
            rng: rng,
            sessionId: sessionId,
            userId: userId,
            questionId: questionId,
          );
          final second = _buildRecord(
            rng: rng,
            sessionId: sessionId,
            userId: userId,
            questionId: questionId,
          );

          store.insert(first);
          final result = store.insert(second);

          expect(
            result,
            equals(SubmitResult.rejected),
            reason: 'duplicate submission must be rejected (run $i)',
          );
        }
      },
    );

    test(
      'original answer is unchanged after duplicate submission attempt',
      () {
        final store = AnswerStore();
        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final sessionId = _randomId(rng);
          final userId = _randomId(rng);
          final questionId = _randomId(rng);

          final first = _buildRecord(
            rng: rng,
            sessionId: sessionId,
            userId: userId,
            questionId: questionId,
            selectedAnswer: 'A',
          );
          final second = _buildRecord(
            rng: rng,
            sessionId: sessionId,
            userId: userId,
            questionId: questionId,
            selectedAnswer: 'B',
          );

          store.insert(first);
          store.insert(second); // rejected

          final stored = store.get(sessionId, userId, questionId);
          expect(
            stored?.selectedAnswer,
            equals('A'),
            reason: 'original answer must be preserved after duplicate attempt (run $i)',
          );
        }
      },
    );

    test(
      'different players can each submit one answer for the same question',
      () {
        final store = AnswerStore();
        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final sessionId = _randomId(rng);
          final questionId = _randomId(rng);
          final playerCount = 2 + rng.nextInt(9); // 2–10 players

          for (var p = 0; p < playerCount; p++) {
            final record = _buildRecord(
              rng: rng,
              sessionId: sessionId,
              userId: 'user-$p-$i',
              questionId: questionId,
            );
            final result = store.insert(record);
            expect(
              result,
              equals(SubmitResult.accepted),
              reason: 'player $p answer must be accepted (run $i)',
            );
          }

          expect(
            store.count,
            equals(playerCount),
            reason: 'store must contain one record per player (run $i)',
          );
        }
      },
    );

    test(
      'same player can submit answers for different questions',
      () {
        final store = AnswerStore();
        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final sessionId = _randomId(rng);
          final userId = _randomId(rng);
          final questionCount = 2 + rng.nextInt(9); // 2–10 questions

          for (var q = 0; q < questionCount; q++) {
            final record = _buildRecord(
              rng: rng,
              sessionId: sessionId,
              userId: userId,
              questionId: 'question-$q-$i',
            );
            final result = store.insert(record);
            expect(
              result,
              equals(SubmitResult.accepted),
              reason: 'answer for question $q must be accepted (run $i)',
            );
          }

          expect(
            store.count,
            equals(questionCount),
            reason: 'store must contain one record per question (run $i)',
          );
        }
      },
    );
  });

  // ── Property 15: Answer record completeness ───────────────────────────────

  group('Property 15 — Answer record completeness', () {
    // **Validates: Requirements 8.2, 9.4**

    test(
      'every accepted answer record contains selected_answer',
      () {
        for (var i = 0; i < numRuns; i++) {
          final record = _buildRecord(rng: rng);
          expect(
            record.selectedAnswer,
            isNotEmpty,
            reason: 'selected_answer must be present (run $i)',
          );
          expect(
            _labels.contains(record.selectedAnswer),
            isTrue,
            reason: 'selected_answer must be A/B/C/D (run $i)',
          );
        }
      },
    );

    test(
      'every accepted answer record contains time_taken',
      () {
        for (var i = 0; i < numRuns; i++) {
          final record = _buildRecord(rng: rng);
          expect(
            record.timeTaken,
            isA<double>(),
            reason: 'time_taken must be a number (run $i)',
          );
          expect(
            record.timeTaken,
            greaterThanOrEqualTo(0.0),
            reason: 'time_taken must be non-negative (run $i)',
          );
        }
      },
    );

    test(
      'every accepted answer record contains is_correct',
      () {
        for (var i = 0; i < numRuns; i++) {
          final record = _buildRecord(rng: rng);
          // is_correct is a bool — just verify it's accessible and is a bool
          expect(
            record.isCorrect,
            isA<bool>(),
            reason: 'is_correct must be a boolean (run $i)',
          );
        }
      },
    );

    test(
      'every accepted answer record contains points_awarded',
      () {
        for (var i = 0; i < numRuns; i++) {
          final record = _buildRecord(rng: rng);
          expect(
            record.pointsAwarded,
            isA<int>(),
            reason: 'points_awarded must be an integer (run $i)',
          );
          expect(
            record.pointsAwarded,
            greaterThanOrEqualTo(0),
            reason: 'points_awarded must be non-negative (run $i)',
          );
        }
      },
    );

    test(
      'all four required fields are present on every accepted record',
      () {
        for (var i = 0; i < numRuns; i++) {
          final record = _buildRecord(rng: rng);
          // Verify all four required fields are populated
          expect(record.selectedAnswer, isNotEmpty,
              reason: 'selected_answer missing (run $i)');
          expect(record.timeTaken, isA<double>(),
              reason: 'time_taken missing (run $i)');
          expect(record.isCorrect, isA<bool>(),
              reason: 'is_correct missing (run $i)');
          expect(record.pointsAwarded, isA<int>(),
              reason: 'points_awarded missing (run $i)');
        }
      },
    );
  });

  // ── Property 16: Correct answer scoring formula and invariant ─────────────

  group('Property 16 — Correct answer scoring formula and invariant', () {
    // **Validates: Requirements 9.1, 9.5**

    test(
      'points_awarded = 100 + floor((15.0 - time_taken) / 15.0 * 50) for correct answers',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _randomTimeTaken(rng);
          final points = calculatePoints(true, timeTaken);
          final expected =
              100 + (((_maxTime - timeTaken) / _maxTime) * 50).floor();
          expect(
            points,
            equals(expected),
            reason:
                'formula mismatch for time_taken=$timeTaken (run $i)',
          );
        }
      },
    );

    test(
      'points_awarded is always in [100, 150] for correct answers with time_taken in [0, 15]',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _randomTimeTaken(rng);
          final points = calculatePoints(true, timeTaken);
          expect(
            points,
            greaterThanOrEqualTo(100),
            reason:
                'points must be >= 100 for correct answer (time_taken=$timeTaken, run $i)',
          );
          expect(
            points,
            lessThanOrEqualTo(150),
            reason:
                'points must be <= 150 for correct answer (time_taken=$timeTaken, run $i)',
          );
        }
      },
    );

    test(
      'maximum points (150) awarded when time_taken = 0.0',
      () {
        final points = calculatePoints(true, 0.0);
        expect(
          points,
          equals(150),
          reason: 'time_taken=0.0 should yield maximum 150 points',
        );
      },
    );

    test(
      'minimum points (100) awarded when time_taken = 15.0',
      () {
        final points = calculatePoints(true, 15.0);
        expect(
          points,
          equals(100),
          reason: 'time_taken=15.0 should yield minimum 100 points',
        );
      },
    );

    test(
      'points decrease monotonically as time_taken increases',
      () {
        // Sample 50 pairs of increasing time values and verify ordering
        for (var i = 0; i < 50; i++) {
          final t1 = rng.nextDouble() * _maxTime;
          final t2 = t1 + rng.nextDouble() * (_maxTime - t1);
          final p1 = calculatePoints(true, t1);
          final p2 = calculatePoints(true, t2);
          expect(
            p1,
            greaterThanOrEqualTo(p2),
            reason:
                'points must not increase as time_taken increases '
                '(t1=$t1 -> p1=$p1, t2=$t2 -> p2=$p2, run $i)',
          );
        }
      },
    );

    test(
      'expired time_taken (> 15.0) is clamped and still yields 100 points',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _expiredTimeTaken(rng);
          // The formula clamps to 15.0, so result should be 100
          final points = calculatePoints(true, timeTaken);
          expect(
            points,
            equals(100),
            reason:
                'time_taken=$timeTaken clamped to 15.0 must yield 100 (run $i)',
          );
        }
      },
    );
  });

  // ── Property 17: Incorrect answer scores zero ─────────────────────────────

  group('Property 17 — Incorrect answer scores zero', () {
    // **Validates: Requirements 9.2, 9.3**

    test(
      'points_awarded is exactly 0 for any incorrect answer',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _randomTimeTaken(rng);
          final points = calculatePoints(false, timeTaken);
          expect(
            points,
            equals(0),
            reason:
                'incorrect answer must score 0 (time_taken=$timeTaken, run $i)',
          );
        }
      },
    );

    test(
      'points_awarded is exactly 0 for incorrect answer regardless of time_taken',
      () {
        // Test across the full range including expired times
        final testTimes = [
          0.0,
          0.001,
          1.0,
          7.5,
          14.999,
          15.0,
          15.001,
          30.0,
          100.0,
        ];
        for (final t in testTimes) {
          final points = calculatePoints(false, t);
          expect(
            points,
            equals(0),
            reason: 'incorrect answer at time_taken=$t must score 0',
          );
        }
      },
    );

    test(
      'incorrect answer record has points_awarded = 0',
      () {
        for (var i = 0; i < numRuns; i++) {
          // Force incorrect answer by using different selected vs correct
          final record = _buildRecord(
            rng: rng,
            selectedAnswer: 'A',
            correctAnswer: 'B', // always incorrect
          );
          expect(
            record.pointsAwarded,
            equals(0),
            reason: 'incorrect answer record must have points_awarded=0 (run $i)',
          );
          expect(
            record.isCorrect,
            isFalse,
            reason: 'is_correct must be false (run $i)',
          );
        }
      },
    );

    test(
      'unanswered question (no submission) scores zero — zero points for non-participation',
      () {
        // Simulates requirement 9.3: no submission = 0 points.
        // Represented as: if no record exists for a player/question, score = 0.
        final store = AnswerStore();
        final sessionId = _randomId(rng);
        final userId = _randomId(rng);
        final questionId = _randomId(rng);

        // No insert — player did not answer
        final record = store.get(sessionId, userId, questionId);
        final effectivePoints = record?.pointsAwarded ?? 0;

        expect(
          effectivePoints,
          equals(0),
          reason: 'unanswered question must contribute 0 points',
        );
      },
    );
  });
}
