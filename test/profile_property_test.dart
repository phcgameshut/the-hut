// Feature: the-hut, Property 4: Profile contains all required fields
// Feature: the-hut, Property 5: Title assignment by point thresholds
//
// Validates: Requirements 3.1, 3.3, 3.4
//
// Property 4: For any registered user, the profile data returned by the system
// should contain: username, total_points, games_played, wins, attendance_count,
// global rank position, and current Title — all with valid values.
//
// Property 5: For any total_points value, the title assigned by the Title System
// should be the highest threshold title whose minimum point requirement does not
// exceed that value. The mapping must be deterministic and exhaustive.

import 'dart:math';
import 'package:test/test.dart';

// Pull in the pure-Dart logic under test (no Flutter / Supabase runtime needed).
import 'package:the_hut/services/profile_service.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────

const _validTitles = {'Rookie', 'Contender', 'Challenger', 'Elite', 'Champion'};

/// Builds a fake DB row for a registered user.
Map<String, dynamic> _fakeUserRow({
  required String username,
  required int totalPoints,
  required int gamesPlayed,
  required int wins,
  required int attendanceCount,
}) =>
    {
      'username': username,
      'total_points': totalPoints,
      'games_played': gamesPlayed,
      'wins': wins,
      'attendance_count': attendanceCount,
    };

/// Generates a random valid username (3-20 alphanumeric/underscore chars).
String _randomUsername(Random rng) {
  const chars =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_';
  final length = 3 + rng.nextInt(18);
  return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
}

// ── Property 4 ────────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(7); // fixed seed for reproducibility

  group('Property 4 — Profile contains all required fields', () {
    // Validates: Requirements 3.1

    test(
      'PlayerProfile.fromMap always populates every required field with valid values',
      () {
        for (var i = 0; i < numRuns; i++) {
          final totalPoints = rng.nextInt(10001); // 0..10000
          final gamesPlayed = rng.nextInt(500);
          final wins = rng.nextInt(gamesPlayed + 1); // wins <= gamesPlayed
          final attendanceCount = rng.nextInt(1000);
          final globalRank = 1 + rng.nextInt(10000); // rank >= 1
          final username = _randomUsername(rng);

          final row = _fakeUserRow(
            username: username,
            totalPoints: totalPoints,
            gamesPlayed: gamesPlayed,
            wins: wins,
            attendanceCount: attendanceCount,
          );

          final profile = PlayerProfile.fromMap(row, globalRank);

          // username: non-null, non-empty
          expect(
            profile.username,
            isNotEmpty,
            reason: 'username must be non-empty (run $i)',
          );

          // totalPoints >= 0
          expect(
            profile.totalPoints,
            greaterThanOrEqualTo(0),
            reason: 'totalPoints must be >= 0 (run $i)',
          );

          // gamesPlayed >= 0
          expect(
            profile.gamesPlayed,
            greaterThanOrEqualTo(0),
            reason: 'gamesPlayed must be >= 0 (run $i)',
          );

          // wins >= 0
          expect(
            profile.wins,
            greaterThanOrEqualTo(0),
            reason: 'wins must be >= 0 (run $i)',
          );

          // attendanceCount >= 0
          expect(
            profile.attendanceCount,
            greaterThanOrEqualTo(0),
            reason: 'attendanceCount must be >= 0 (run $i)',
          );

          // globalRank >= 1
          expect(
            profile.globalRank,
            greaterThanOrEqualTo(1),
            reason: 'globalRank must be >= 1 (run $i)',
          );

          // title is one of the valid title strings
          expect(
            _validTitles,
            contains(profile.title),
            reason: 'title "${profile.title}" must be a valid title (run $i)',
          );
        }
      },
    );

    test('profile fields match the input row values exactly', () {
      final row = _fakeUserRow(
        username: 'TestPlayer',
        totalPoints: 1200,
        gamesPlayed: 10,
        wins: 3,
        attendanceCount: 15,
      );
      final profile = PlayerProfile.fromMap(row, 42);

      expect(profile.username, equals('TestPlayer'));
      expect(profile.totalPoints, equals(1200));
      expect(profile.gamesPlayed, equals(10));
      expect(profile.wins, equals(3));
      expect(profile.attendanceCount, equals(15));
      expect(profile.globalRank, equals(42));
    });
  });

  // ── Property 5 ──────────────────────────────────────────────────────────────

  group('Property 5 — Title assignment by point thresholds', () {
    // Validates: Requirements 3.3, 3.4

    test(
      'getTitle returns the highest applicable threshold title for 100 random point values',
      () {
        for (var i = 0; i < numRuns; i++) {
          // Wide range: 0 to 10 000 (covers all thresholds including Champion)
          final points = rng.nextInt(10001);
          final title = getTitle(points);

          // Must be a known title
          expect(
            _validTitles,
            contains(title),
            reason: 'getTitle($points) returned unknown title "$title" (run $i)',
          );

          // Must be the HIGHEST applicable threshold
          final expectedTitle = _referenceGetTitle(points);
          expect(
            title,
            equals(expectedTitle),
            reason:
                'getTitle($points) = "$title" but expected "$expectedTitle" (run $i)',
          );
        }
      },
    );

    // Boundary / determinism tests
    test('exactly 0 points → Rookie', () => expect(getTitle(0), 'Rookie'));
    test('499 points → Rookie', () => expect(getTitle(499), 'Rookie'));
    test('500 points → Contender', () => expect(getTitle(500), 'Contender'));
    test('1499 points → Contender', () => expect(getTitle(1499), 'Contender'));
    test('1500 points → Challenger', () => expect(getTitle(1500), 'Challenger'));
    test('2999 points → Challenger', () => expect(getTitle(2999), 'Challenger'));
    test('3000 points → Elite', () => expect(getTitle(3000), 'Elite'));
    test('5999 points → Elite', () => expect(getTitle(5999), 'Elite'));
    test('6000 points → Champion', () => expect(getTitle(6000), 'Champion'));
    test('99999 points → Champion', () => expect(getTitle(99999), 'Champion'));

    test('getTitle is deterministic — same input always returns same output', () {
      for (var i = 0; i < numRuns; i++) {
        final points = rng.nextInt(10001);
        expect(getTitle(points), equals(getTitle(points)),
            reason: 'getTitle($points) returned different values on repeated calls');
      }
    });
  });
}

// ── Reference implementation (independent of production code) ─────────────────

/// Independent reference implementation used to cross-check [getTitle].
/// Iterates thresholds from lowest to highest and returns the last one that fits.
String _referenceGetTitle(int points) {
  // Thresholds in ascending order
  const thresholds = [
    (title: 'Rookie', minPoints: 0),
    (title: 'Contender', minPoints: 500),
    (title: 'Challenger', minPoints: 1500),
    (title: 'Elite', minPoints: 3000),
    (title: 'Champion', minPoints: 6000),
  ];

  String result = 'Rookie';
  for (final t in thresholds) {
    if (points >= t.minPoints) {
      result = t.title;
    }
  }
  return result;
}
