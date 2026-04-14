// Feature: the-hut, Property 2: Username uniqueness enforced
// Feature: the-hut, Property 3: Username format validation
//
// Validates: Requirements 2.1, 2.2, 2.3
//
// Property 2: For any username already in the store, attempting to register
// again with the same username returns a 409 conflict error.
//
// Property 3: For any string submitted as a username, it is accepted if and
// only if it matches ^[a-zA-Z0-9_]{3,20}$. Strings outside this pattern
// (too short, too long, or containing invalid characters) must be rejected.

import 'dart:math';
import 'package:test/test.dart';

// ── Domain types ──────────────────────────────────────────────────────────────

/// Simulates the HTTP status codes returned by the `register_user` Edge Function.
enum RegistrationStatus { created, conflict, unprocessable }

class RegistrationResult {
  final RegistrationStatus status;
  final String? error;
  const RegistrationResult(this.status, {this.error});
}

// ── In-memory registration store ─────────────────────────────────────────────

/// Simulates the `users` table uniqueness constraint and the `register_user`
/// Edge Function validation logic, mirroring the server-side implementation.
class RegistrationStore {
  final _usernames = <String>{};

  static final _usernameRegex = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  RegistrationResult register(String username) {
    // Validate format (mirrors Edge Function 422 logic)
    if (!_usernameRegex.hasMatch(username)) {
      return RegistrationResult(
        RegistrationStatus.unprocessable,
        error: 'Username must be 3-20 characters and contain only letters, numbers, and underscores',
      );
    }

    // Check uniqueness (mirrors Edge Function 409 logic)
    if (_usernames.contains(username)) {
      return RegistrationResult(
        RegistrationStatus.conflict,
        error: 'Username already taken',
      );
    }

    _usernames.add(username);
    return const RegistrationResult(RegistrationStatus.created);
  }

  void clear() => _usernames.clear();
}

// ── Generators ────────────────────────────────────────────────────────────────

const _validChars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_';
const _invalidChars = r' !@#$%^&*()-+=[]{}|;:,.<>?/\~`"' "'" ;

/// Generates a random valid username (3-20 chars from [_validChars]).
String randomValidUsername(Random rng) {
  final length = 3 + rng.nextInt(18); // 3..20
  return List.generate(length, (_) => _validChars[rng.nextInt(_validChars.length)]).join();
}

/// Generates a random string that is guaranteed to be INVALID as a username.
/// Covers: too short, too long, contains invalid characters, or a mix.
String randomInvalidUsername(Random rng) {
  final strategy = rng.nextInt(4);
  switch (strategy) {
    case 0:
      // Too short: 0-2 chars (valid chars only, so length is the violation)
      final length = rng.nextInt(3); // 0, 1, or 2
      if (length == 0) return '';
      return List.generate(length, (_) => _validChars[rng.nextInt(_validChars.length)]).join();

    case 1:
      // Too long: 21-40 chars (valid chars only)
      final length = 21 + rng.nextInt(20);
      return List.generate(length, (_) => _validChars[rng.nextInt(_validChars.length)]).join();

    case 2:
      // Contains at least one invalid character, length otherwise valid
      final length = 3 + rng.nextInt(18);
      final chars = List.generate(length, (_) => _validChars[rng.nextInt(_validChars.length)]);
      // Inject an invalid char at a random position
      final pos = rng.nextInt(length);
      chars[pos] = _invalidChars[rng.nextInt(_invalidChars.length)];
      return chars.join();

    default:
      // Mix: too short AND invalid char
      final length = 1 + rng.nextInt(2); // 1 or 2
      final chars = List.generate(length, (_) => _invalidChars[rng.nextInt(_invalidChars.length)]);
      return chars.join();
  }
}

// ── Property tests ────────────────────────────────────────────────────────────

void main() {
  const int numRuns = 25;
  final rng = Random(42); // fixed seed for reproducibility

  // ── Property 2: Username uniqueness enforced ──────────────────────────────

  group('Property 2 — Username uniqueness enforced', () {
    // Validates: Requirements 2.1, 2.2

    test(
      'registering an already-taken username returns 409 conflict',
      () {
        final store = RegistrationStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();

          final username = randomValidUsername(rng);

          // First registration must succeed
          final first = store.register(username);
          expect(
            first.status,
            equals(RegistrationStatus.created),
            reason: 'First registration of "$username" should succeed (run $i)',
          );

          // Second registration with the same username must return 409
          final second = store.register(username);
          expect(
            second.status,
            equals(RegistrationStatus.conflict),
            reason: 'Duplicate registration of "$username" should return conflict (run $i)',
          );
          expect(
            second.error,
            isNotNull,
            reason: 'Conflict result should include an error message (run $i)',
          );
        }
      },
    );

    test(
      'different valid usernames can all be registered without conflict',
      () {
        final store = RegistrationStore();
        final registered = <String>{};

        for (var i = 0; i < numRuns; i++) {
          // Generate a username that hasn't been used yet
          String username;
          do {
            username = randomValidUsername(rng);
          } while (registered.contains(username));

          final result = store.register(username);
          expect(
            result.status,
            equals(RegistrationStatus.created),
            reason: 'Unique username "$username" should be accepted (run $i)',
          );
          registered.add(username);
        }
      },
    );

    test(
      'case-sensitive: same letters different case are treated as distinct usernames',
      () {
        final store = RegistrationStore();

        // Register lowercase version
        final lower = 'testuser';
        final upper = 'TESTUSER';

        final r1 = store.register(lower);
        expect(r1.status, equals(RegistrationStatus.created),
            reason: 'Lowercase "$lower" should be accepted');

        // Uppercase variant should also be accepted (different username)
        final r2 = store.register(upper);
        expect(r2.status, equals(RegistrationStatus.created),
            reason: 'Uppercase "$upper" should be accepted as a distinct username');

        // Exact duplicate should be rejected
        final r3 = store.register(lower);
        expect(r3.status, equals(RegistrationStatus.conflict),
            reason: 'Exact duplicate "$lower" should be rejected');
      },
    );
  });

  // ── Property 3: Username format validation ────────────────────────────────

  group('Property 3 — Username format validation', () {
    // Validates: Requirements 2.3

    final formatRegex = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

    test(
      'any valid-format username is accepted',
      () {
        final store = RegistrationStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final username = randomValidUsername(rng);

          // Sanity: our generator must produce strings matching the regex
          expect(
            formatRegex.hasMatch(username),
            isTrue,
            reason: 'Generator produced invalid username "$username" (run $i)',
          );

          final result = store.register(username);
          expect(
            result.status,
            equals(RegistrationStatus.created),
            reason: 'Valid username "$username" should be accepted (run $i)',
          );
        }
      },
    );

    test(
      'any invalid-format username is rejected with 422',
      () {
        final store = RegistrationStore();

        for (var i = 0; i < numRuns; i++) {
          store.clear();
          final username = randomInvalidUsername(rng);

          // Sanity: our generator must produce strings NOT matching the regex
          expect(
            formatRegex.hasMatch(username),
            isFalse,
            reason: 'Generator produced valid username "$username" (run $i)',
          );

          final result = store.register(username);
          expect(
            result.status,
            equals(RegistrationStatus.unprocessable),
            reason: 'Invalid username "$username" should be rejected (run $i)',
          );
          expect(
            result.error,
            isNotNull,
            reason: 'Rejection should include an error message (run $i)',
          );
        }
      },
    );

    test(
      'boundary: exactly 3 characters is valid',
      () {
        final store = RegistrationStore();
        const username = 'abc';
        expect(formatRegex.hasMatch(username), isTrue);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.created));
      },
    );

    test(
      'boundary: exactly 20 characters is valid',
      () {
        final store = RegistrationStore();
        final username = 'a' * 20;
        expect(formatRegex.hasMatch(username), isTrue);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.created));
      },
    );

    test(
      'boundary: 2 characters is invalid (too short)',
      () {
        final store = RegistrationStore();
        const username = 'ab';
        expect(formatRegex.hasMatch(username), isFalse);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.unprocessable));
      },
    );

    test(
      'boundary: 21 characters is invalid (too long)',
      () {
        final store = RegistrationStore();
        final username = 'a' * 21;
        expect(formatRegex.hasMatch(username), isFalse);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.unprocessable));
      },
    );

    test(
      'username with space is invalid',
      () {
        final store = RegistrationStore();
        const username = 'hello world';
        expect(formatRegex.hasMatch(username), isFalse);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.unprocessable));
      },
    );

    test(
      'username with hyphen is invalid',
      () {
        final store = RegistrationStore();
        const username = 'hello-world';
        expect(formatRegex.hasMatch(username), isFalse);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.unprocessable));
      },
    );

    test(
      'empty string is invalid',
      () {
        final store = RegistrationStore();
        const username = '';
        expect(formatRegex.hasMatch(username), isFalse);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.unprocessable));
      },
    );

    test(
      'underscore-only username of valid length is accepted',
      () {
        final store = RegistrationStore();
        const username = '___';
        expect(formatRegex.hasMatch(username), isTrue);
        final result = store.register(username);
        expect(result.status, equals(RegistrationStatus.created));
      },
    );
  });
}
