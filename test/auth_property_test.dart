// Feature: the-hut, Property 1: Incorrect OTP always rejected
//
// Validates: Requirements 1.3
//
// Property: For any string that does not match the currently valid OTP for a
// phone number, submitting it for verification should return an authentication
// error and not produce a session token.
//
// Because real Supabase cannot be called in unit tests, we use a mock
// SupabaseAuthClient that simulates the OTP verification contract:
//   - exactly one valid OTP exists per phone number at a time
//   - any other string returns an AuthException("Invalid OTP")
//   - a valid OTP returns a non-null session token

import 'dart:math';
import 'package:test/test.dart';

// ── Minimal domain types ──────────────────────────────────────────────────────

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
  @override
  String toString() => 'AuthException: $message';
}

class Session {
  final String token;
  const Session(this.token);
}

class VerifyResult {
  final Session? session;
  final AuthException? error;
  const VerifyResult({this.session, this.error});
}

// ── Mock OTP auth client ──────────────────────────────────────────────────────

class MockOtpAuthClient {
  final Map<String, String> _validOtps = {};

  /// Simulates `supabase.auth.signInWithOtp(phone: phone)`.
  /// Stores a freshly generated 6-digit OTP for the phone number.
  String sendOtp(String phone) {
    final otp = (100000 + Random().nextInt(900000)).toString();
    _validOtps[phone] = otp;
    return otp; // returned only so tests can know the valid value
  }

  /// Simulates `supabase.auth.verifyOTP(phone, token, type: sms)`.
  /// Returns a session on success, AuthException on failure.
  VerifyResult verifyOtp(String phone, String token) {
    final valid = _validOtps[phone];
    if (valid == null) {
      return const VerifyResult(error: AuthException('No OTP requested for this number'));
    }
    if (token == valid) {
      return VerifyResult(session: Session('session_token_${phone}_$token'));
    }
    return const VerifyResult(error: AuthException('Invalid OTP'));
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Generates a random string of [length] digits that is guaranteed to differ
/// from [exclude].  Used to produce an "incorrect OTP" candidate.
String randomOtpExcluding(String exclude, Random rng) {
  String candidate;
  do {
    candidate = (100000 + rng.nextInt(900000)).toString();
  } while (candidate == exclude);
  return candidate;
}

/// Generates a random non-numeric or wrong-length string to cover edge cases.
String randomGarbageString(Random rng) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789!@#\$%';
  final length = rng.nextInt(10) + 1; // 1–10 chars
  return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
}

// ── Property test ─────────────────────────────────────────────────────────────

void main() {
  group('Property 1 — Incorrect OTP always rejected', () {
    const int numRuns = 25;
    final rng = Random(42); // fixed seed for reproducibility

    test(
      'any OTP that does not match the valid code returns an error and no session',
      () {
        final client = MockOtpAuthClient();
        const phone = '+447911123456';

        for (var i = 0; i < numRuns; i++) {
          // Issue a fresh OTP each iteration so the valid code changes
          final validOtp = client.sendOtp(phone);

          // Pick an incorrect OTP (guaranteed ≠ validOtp)
          final incorrectOtp = randomOtpExcluding(validOtp, rng);

          final result = client.verifyOtp(phone, incorrectOtp);

          // Property assertion: incorrect OTP must produce an error, never a session
          expect(
            result.session,
            isNull,
            reason: 'Incorrect OTP "$incorrectOtp" should not produce a session '
                '(valid was "$validOtp", run $i)',
          );
          expect(
            result.error,
            isNotNull,
            reason: 'Incorrect OTP "$incorrectOtp" should return an AuthException '
                '(run $i)',
          );
        }
      },
    );

    test(
      'garbage / non-numeric strings are also always rejected',
      () {
        final client = MockOtpAuthClient();
        const phone = '+447911123456';

        for (var i = 0; i < numRuns; i++) {
          client.sendOtp(phone); // issue a valid OTP (we intentionally ignore it)

          final garbage = randomGarbageString(rng);
          final result = client.verifyOtp(phone, garbage);

          expect(
            result.session,
            isNull,
            reason: 'Garbage token "$garbage" should not produce a session (run $i)',
          );
          expect(
            result.error,
            isNotNull,
            reason: 'Garbage token "$garbage" should return an AuthException (run $i)',
          );
        }
      },
    );

    test(
      'correct OTP does produce a session (sanity check for the mock)',
      () {
        final client = MockOtpAuthClient();
        const phone = '+447911123456';
        final validOtp = client.sendOtp(phone);
        final result = client.verifyOtp(phone, validOtp);

        expect(result.session, isNotNull);
        expect(result.error, isNull);
      },
    );
  });
}
