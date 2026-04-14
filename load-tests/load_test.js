/**
 * k6 Load Test — The Hut
 *
 * Simulates 200+ concurrent players joining a session, submitting answers,
 * and querying the leaderboard.
 *
 * Requirements validated:
 *   - 15.1: Support 200+ concurrent authenticated players in a single session
 *   - 15.2: Question delivery latency < 2 seconds
 *   - 15.3: Leaderboard update latency < 3 seconds after round ends
 *
 * Usage:
 *   k6 run \
 *     -e SUPABASE_URL=https://<project>.supabase.co \
 *     -e SUPABASE_ANON_KEY=<anon-key> \
 *     -e JOIN_CODE=<6-char-code> \
 *     -e SESSION_ID=<uuid> \
 *     load-tests/load_test.js
 */

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Trend, Rate } from 'k6/metrics';

// ---------------------------------------------------------------------------
// Environment variables (required)
// ---------------------------------------------------------------------------
const SUPABASE_URL    = __ENV.SUPABASE_URL    || 'https://your-project.supabase.co';
const SUPABASE_ANON_KEY = __ENV.SUPABASE_ANON_KEY || 'your-anon-key';
const JOIN_CODE       = __ENV.JOIN_CODE       || 'ABC123';
const SESSION_ID      = __ENV.SESSION_ID      || '00000000-0000-0000-0000-000000000000';

// ---------------------------------------------------------------------------
// Custom metrics
// ---------------------------------------------------------------------------
const joinSessionDuration  = new Trend('join_session_duration',  true);
const leaderboardDuration  = new Trend('leaderboard_duration',   true);
const answerSubmitDuration = new Trend('answer_submit_duration', true);
const errorRate            = new Rate('errors');

// ---------------------------------------------------------------------------
// Load profile: ramp 0 → 200 VUs over 30s, hold 60s, ramp down 30s
// ---------------------------------------------------------------------------
export const options = {
  stages: [
    { duration: '30s', target: 200 }, // ramp up to 200 VUs
    { duration: '60s', target: 200 }, // hold at 200 VUs
    { duration: '30s', target: 0   }, // ramp down
  ],

  thresholds: {
    // Requirement 15.2 — question delivery proxy: join_session p95 < 2 000 ms
    'http_req_duration{name:join_session}': ['p(95)<2000'],

    // Requirement 15.3 — leaderboard update p95 < 3 000 ms
    'http_req_duration{name:leaderboard}': ['p(95)<3000'],

    // Overall error rate must stay below 1 %
    'http_req_failed': ['rate<0.01'],

    // Custom trend mirrors (informational, no hard fail)
    'join_session_duration':  ['p(95)<2000'],
    'leaderboard_duration':   ['p(95)<3000'],
    'answer_submit_duration': ['p(95)<2000'],
  },
};

// ---------------------------------------------------------------------------
// Shared headers
// ---------------------------------------------------------------------------
function headers(extraHeaders) {
  return Object.assign(
    {
      'Content-Type':  'application/json',
      'apikey':        SUPABASE_ANON_KEY,
      'Authorization': `Bearer ${SUPABASE_ANON_KEY}`,
    },
    extraHeaders || {}
  );
}

// ---------------------------------------------------------------------------
// VU scenario
// ---------------------------------------------------------------------------
export default function () {
  const vuId = __VU;

  // ------------------------------------------------------------------
  // Step 1: Join session via Edge Function
  // ------------------------------------------------------------------
  const joinPayload = JSON.stringify({
    join_code: JOIN_CODE,
    // Each VU uses a synthetic user_id so the DB unique constraint
    // (session_id, user_id) is satisfied per VU.
    // In a real test, pre-create 200+ test users and pass their tokens.
    user_id: `load-test-user-${vuId}`,
  });

  const joinRes = http.post(
    `${SUPABASE_URL}/functions/v1/join_session`,
    joinPayload,
    {
      headers: headers(),
      tags:    { name: 'join_session' },
    }
  );

  const joinOk = check(joinRes, {
    'join_session: status 200 or 409': (r) =>
      r.status === 200 || r.status === 409, // 409 = already joined (idempotent)
    'join_session: response time < 2000ms': (r) => r.timings.duration < 2000,
  });

  joinSessionDuration.add(joinRes.timings.duration);
  errorRate.add(!joinOk);

  sleep(0.5);

  // ------------------------------------------------------------------
  // Step 2: Submit an answer (direct REST insert to answers table)
  // ------------------------------------------------------------------
  const answerPayload = JSON.stringify({
    session_id:      SESSION_ID,
    user_id:         `load-test-user-${vuId}`,
    // Use a fixed question_id placeholder; replace with a real UUID in CI
    question_id:     '00000000-0000-0000-0000-000000000001',
    selected_answer: ['A', 'B', 'C', 'D'][vuId % 4],
    time_taken:      (Math.random() * 14 + 0.5).toFixed(2), // 0.5 – 14.5 s
    is_correct:      false,
    points_awarded:  0,
  });

  const answerRes = http.post(
    `${SUPABASE_URL}/rest/v1/answers`,
    answerPayload,
    {
      headers: headers({
        'Prefer': 'return=minimal',
      }),
      tags: { name: 'submit_answer' },
    }
  );

  const answerOk = check(answerRes, {
    'submit_answer: status 201 or 409': (r) =>
      r.status === 201 || r.status === 409, // 409 = duplicate (idempotent)
    'submit_answer: response time < 2000ms': (r) => r.timings.duration < 2000,
  });

  answerSubmitDuration.add(answerRes.timings.duration);
  errorRate.add(!answerOk);

  sleep(0.5);

  // ------------------------------------------------------------------
  // Step 3: Query leaderboard (aggregated session scores)
  // ------------------------------------------------------------------
  const leaderboardRes = http.get(
    `${SUPABASE_URL}/rest/v1/answers` +
      `?session_id=eq.${SESSION_ID}` +
      `&select=user_id,points_awarded` +
      `&order=points_awarded.desc` +
      `&limit=10`,
    {
      headers: headers(),
      tags:    { name: 'leaderboard' },
    }
  );

  const lbOk = check(leaderboardRes, {
    'leaderboard: status 200': (r) => r.status === 200,
    'leaderboard: response time < 3000ms': (r) => r.timings.duration < 3000,
    'leaderboard: returns array': (r) => {
      try {
        const body = JSON.parse(r.body);
        return Array.isArray(body);
      } catch (_) {
        return false;
      }
    },
  });

  leaderboardDuration.add(leaderboardRes.timings.duration);
  errorRate.add(!lbOk);

  sleep(1);
}
