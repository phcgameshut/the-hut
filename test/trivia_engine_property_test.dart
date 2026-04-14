// Feature: the-hut, Property 12: Questions have exactly four options
// Feature: the-hut, Property 13: Timer expiry locks answer submission
//
// **Validates: Requirements 7.3, 7.4, 8.4**

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Represents a question as stored in the `questions` table.
class Question {
  final String id;
  final String questionText;
  final String? optionA;
  final String? optionB;
  final String? optionC;
  final String? optionD;
  final String correctAnswer; // 'A' | 'B' | 'C' | 'D'

  const Question({
    required this.id,
    required this.questionText,
    this.optionA,
    this.optionB,
    this.optionC,
    this.optionD,
    required this.correctAnswer,
  });

  /// Returns the four option values in label order [A, B, C, D].
  List<String?> get options => [optionA, optionB, optionC, optionD];

  /// Returns the option labels that are non-null.
  List<String> get presentLabels {
    final labels = <String>[];
    if (optionA != null) labels.add('A');
    if (optionB != null) labels.add('B');
    if (optionC != null) labels.add('C');
    if (optionD != null) labels.add('D');
    return labels;
  }
}

/// Result of an answer submission attempt.
enum SubmitResult { accepted, rejected }

/// Simulates the answer submission gate enforced by the Answer_System.
/// Returns [SubmitResult.rejected] when time_taken > 15.0 (timer expired).
SubmitResult submitAnswer({
  required double timeTaken,
  required bool timerExpired,
}) {
  // The timer is considered expired if either the flag is set or time_taken
  // exceeds the 15-second window (Requirements 7.4, 8.4).
  if (timerExpired || timeTaken > 15.0) {
    return SubmitResult.rejected;
  }
  return SubmitResult.accepted;
}

/// Validates that a [Question] satisfies the four-option invariant.
bool questionHasExactlyFourOptions(Question q) {
  // All four option fields must be non-null.
  if (q.optionA == null || q.optionB == null ||
      q.optionC == null || q.optionD == null) {
    return false;
  }
  // correct_answer must be one of the four labels.
  return ['A', 'B', 'C', 'D'].contains(q.correctAnswer);
}

// ── Generators ────────────────────────────────────────────────────────────────

const _chars = 'abcdefghijklmnopqrstuvwxyz';

String _randomString(Random rng, int length) =>
    List.generate(length, (_) => _chars[rng.nextInt(_chars.length)]).join();

/// Generates a valid [Question] with all four options populated.
Question _validQuestion(Random rng, int index) {
  final labels = ['A', 'B', 'C', 'D'];
  return Question(
    id: 'q-$index',
    questionText: 'Question $index: ${_randomString(rng, 20)}?',
    optionA: _randomString(rng, 8),
    optionB: _randomString(rng, 8),
    optionC: _randomString(rng, 8),
    optionD: _randomString(rng, 8),
    correctAnswer: labels[rng.nextInt(4)],
  );
}

/// Generates a time_taken value strictly within the 15-second window.
double _timeTakenWithinWindow(Random rng) =>
    rng.nextDouble() * 15.0; // [0.0, 15.0)

/// Generates a time_taken value strictly beyond the 15-second window.
double _timeTakenExpired(Random rng) =>
    15.0 + rng.nextDouble() * 30.0 + 0.001; // (15.0, 45.001)

// ── Property tests ────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 12: Questions have exactly four options ──────────────────────

  group('Property 12 — Questions have exactly four options', () {
    // Validates: Requirements 7.3

    test(
      'every valid question has exactly four non-null options (A, B, C, D)',
      () {
        for (var i = 0; i < numRuns; i++) {
          final q = _validQuestion(rng, i);

          expect(
            q.optionA,
            isNotNull,
            reason: 'option_a must not be null (run $i)',
          );
          expect(
            q.optionB,
            isNotNull,
            reason: 'option_b must not be null (run $i)',
          );
          expect(
            q.optionC,
            isNotNull,
            reason: 'option_c must not be null (run $i)',
          );
          expect(
            q.optionD,
            isNotNull,
            reason: 'option_d must not be null (run $i)',
          );
          expect(
            q.presentLabels.length,
            equals(4),
            reason: 'question must have exactly 4 option labels (run $i)',
          );
        }
      },
    );

    test(
      'correct_answer is always one of the four labels A, B, C, D',
      () {
        const validLabels = {'A', 'B', 'C', 'D'};
        for (var i = 0; i < numRuns; i++) {
          final q = _validQuestion(rng, i);
          expect(
            validLabels.contains(q.correctAnswer),
            isTrue,
            reason:
                'correct_answer "${q.correctAnswer}" must be one of A/B/C/D '
                '(run $i)',
          );
        }
      },
    );

    test(
      'questionHasExactlyFourOptions returns true for all valid questions',
      () {
        for (var i = 0; i < numRuns; i++) {
          final q = _validQuestion(rng, i);
          expect(
            questionHasExactlyFourOptions(q),
            isTrue,
            reason: 'valid question must pass the four-option invariant (run $i)',
          );
        }
      },
    );

    test(
      'question with any null option fails the four-option invariant',
      () {
        // Systematically test each missing option
        final nullCases = [
          Question(
            id: 'q-null-a',
            questionText: 'Test?',
            optionA: null,
            optionB: 'B',
            optionC: 'C',
            optionD: 'D',
            correctAnswer: 'B',
          ),
          Question(
            id: 'q-null-b',
            questionText: 'Test?',
            optionA: 'A',
            optionB: null,
            optionC: 'C',
            optionD: 'D',
            correctAnswer: 'A',
          ),
          Question(
            id: 'q-null-c',
            questionText: 'Test?',
            optionA: 'A',
            optionB: 'B',
            optionC: null,
            optionD: 'D',
            correctAnswer: 'A',
          ),
          Question(
            id: 'q-null-d',
            questionText: 'Test?',
            optionA: 'A',
            optionB: 'B',
            optionC: 'C',
            optionD: null,
            correctAnswer: 'A',
          ),
        ];

        for (final q in nullCases) {
          expect(
            questionHasExactlyFourOptions(q),
            isFalse,
            reason: 'question with a null option must fail the invariant',
          );
        }
      },
    );

    test(
      'question with invalid correct_answer label fails the invariant',
      () {
        final invalidLabels = ['E', 'a', 'b', 'c', 'd', '1', '', 'AB'];
        for (final label in invalidLabels) {
          final q = Question(
            id: 'q-bad-label',
            questionText: 'Test?',
            optionA: 'A',
            optionB: 'B',
            optionC: 'C',
            optionD: 'D',
            correctAnswer: label,
          );
          expect(
            questionHasExactlyFourOptions(q),
            isFalse,
            reason:
                'correct_answer "$label" is not a valid label — invariant must fail',
          );
        }
      },
    );
  });

  // ── Property 13: Timer expiry locks answer submission ─────────────────────

  group('Property 13 — Timer expiry locks answer submission', () {
    // Validates: Requirements 7.4, 8.4

    test(
      'answer submitted after timer expiry (time_taken > 15.0) is rejected',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _timeTakenExpired(rng);

          final result = submitAnswer(
            timeTaken: timeTaken,
            timerExpired: false, // rely solely on time_taken check
          );

          expect(
            result,
            equals(SubmitResult.rejected),
            reason:
                'time_taken=$timeTaken > 15.0 must be rejected (run $i)',
          );
        }
      },
    );

    test(
      'answer submitted within the 15-second window is accepted',
      () {
        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _timeTakenWithinWindow(rng);

          final result = submitAnswer(
            timeTaken: timeTaken,
            timerExpired: false,
          );

          expect(
            result,
            equals(SubmitResult.accepted),
            reason:
                'time_taken=$timeTaken <= 15.0 must be accepted (run $i)',
          );
        }
      },
    );

    test(
      'answer rejected when timerExpired flag is set regardless of time_taken',
      () {
        for (var i = 0; i < numRuns; i++) {
          // Use a time_taken that would normally be accepted
          final timeTaken = _timeTakenWithinWindow(rng);

          final result = submitAnswer(
            timeTaken: timeTaken,
            timerExpired: true, // flag overrides
          );

          expect(
            result,
            equals(SubmitResult.rejected),
            reason:
                'timerExpired=true must reject even with time_taken=$timeTaken '
                '(run $i)',
          );
        }
      },
    );

    test(
      'answer at exactly time_taken = 15.0 is accepted (boundary)',
      () {
        final result = submitAnswer(timeTaken: 15.0, timerExpired: false);
        expect(
          result,
          equals(SubmitResult.accepted),
          reason: 'time_taken=15.0 is the boundary — must be accepted',
        );
      },
    );

    test(
      'answer at time_taken just above 15.0 is rejected (boundary)',
      () {
        final result = submitAnswer(timeTaken: 15.001, timerExpired: false);
        expect(
          result,
          equals(SubmitResult.rejected),
          reason: 'time_taken=15.001 exceeds the window — must be rejected',
        );
      },
    );

    test(
      'no answer record is created when submission is rejected',
      () {
        // Simulate an in-memory answers store
        final answers = <Map<String, dynamic>>[];

        for (var i = 0; i < numRuns; i++) {
          final timeTaken = _timeTakenExpired(rng);
          final result = submitAnswer(
            timeTaken: timeTaken,
            timerExpired: false,
          );

          if (result == SubmitResult.accepted) {
            answers.add({'time_taken': timeTaken});
          }
          // Rejected submissions must not add to the store
        }

        expect(
          answers,
          isEmpty,
          reason:
              'No answer records should be created for expired submissions',
        );
      },
    );
  });
}
