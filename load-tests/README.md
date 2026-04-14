# The Hut — Load Tests

Performance validation for Requirement 15 (Performance and Scalability).

---

## Running the k6 Load Test

### Prerequisites

Install k6: https://k6.io/docs/get-started/installation/

```bash
# macOS
brew install k6

# Linux (Debian/Ubuntu)
sudo gpg -k
sudo gpg --no-default-keyring --keyring /usr/share/keyrings/k6-archive-keyring.gpg \
  --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys C5AD17C747E3415A3642D57D77C6C491D6AC1D69
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" \
  | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt-get update && sudo apt-get install k6
```

### Environment Variables

| Variable           | Description                                      | Example                                      |
|--------------------|--------------------------------------------------|----------------------------------------------|
| `SUPABASE_URL`     | Your Supabase project URL                        | `https://abcdefgh.supabase.co`               |
| `SUPABASE_ANON_KEY`| Supabase anon/public key                         | `eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...`   |
| `JOIN_CODE`        | 6-char join code of a pre-created test session   | `ABC123`                                     |
| `SESSION_ID`       | UUID of the same test session                    | `550e8400-e29b-41d4-a716-446655440000`       |

### Pre-test Setup

Before running the test, create a dedicated load-test session in your Supabase project:

```sql
-- Insert a test session (run in Supabase SQL editor or via psql)
INSERT INTO game_sessions (id, host_id, join_code, status)
VALUES (
  '550e8400-e29b-41d4-a716-446655440000',
  '<your-host-user-id>',
  'LOAD01',
  'lobby'
);

-- Insert a placeholder question for answer submissions
INSERT INTO questions (id, question_text, option_a, option_b, option_c, option_d, correct_answer)
VALUES (
  '00000000-0000-0000-0000-000000000001',
  'Load test question',
  'A', 'B', 'C', 'D', 'A'
);
```

For realistic auth testing, pre-create 200+ test users and pass their JWT tokens per VU.
The script uses synthetic `user_id` values by default to avoid requiring 200 real auth tokens.

### Running the Test

```bash
k6 run \
  -e SUPABASE_URL=https://your-project.supabase.co \
  -e SUPABASE_ANON_KEY=your-anon-key \
  -e JOIN_CODE=LOAD01 \
  -e SESSION_ID=550e8400-e29b-41d4-a716-446655440000 \
  load-tests/load_test.js
```

### Thresholds

The script enforces the following pass/fail thresholds:

| Metric                                      | Threshold     | Requirement |
|---------------------------------------------|---------------|-------------|
| `http_req_duration{name:join_session}` p95  | < 2 000 ms    | 15.2        |
| `http_req_duration{name:leaderboard}` p95   | < 3 000 ms    | 15.3        |
| `http_req_failed` rate                      | < 1 %         | 15.1        |

k6 exits with a non-zero code if any threshold is breached, making it CI-friendly.

### Load Profile

```
VUs
200 |          ___________
    |         /           \
    |        /             \
  0 |_______/               \______
    0s     30s             90s    120s
```

- Ramp up: 0 → 200 VUs over 30 s
- Steady state: 200 VUs for 60 s
- Ramp down: 200 → 0 VUs over 30 s

---

## Supabase Realtime Configuration for 300-Player Sessions

### How Realtime Works in The Hut

Each player subscribes to a Supabase Realtime channel (one per session). The host broadcasts `next_question` and `end_session` events; Postgres Changes propagate lobby and leaderboard updates. At 300 players per session, each session requires ~300 persistent WebSocket connections.

### Realtime Connection Limits by Plan

| Plan       | Max Realtime connections | Recommended for The Hut |
|------------|--------------------------|-------------------------|
| Free       | 200                      | Development only         |
| Pro        | 500                      | Up to ~1 session × 300  |
| Team       | 1 000                    | Multiple concurrent sessions |
| Enterprise | Custom                   | Large-scale events       |

For 300-player sessions, the Pro plan (500 connections) is the minimum recommended tier. Each session consumes ~300 connections; the remaining ~200 cover host clients, admin dashboards, and headroom.

### Realtime Configuration (`supabase/config.toml`)

Add or update the `[realtime]` section for local development:

```toml
[realtime]
# Maximum number of concurrent WebSocket connections
# Set to at least 350 per session to allow headroom
max_connections = 500

# Increase channel message queue size for burst traffic
# (number of messages buffered per channel before dropping)
# Default is 100; raise for high-concurrency sessions
channel_message_queue_size = 500

# Heartbeat interval in seconds (default 30)
# Lower values detect dropped connections faster but increase overhead
heartbeat_interval = 30
```

For production (Supabase dashboard → Project Settings → Realtime):
- Enable **Realtime** on the `game_sessions`, `players_in_session`, and `answers` tables.
- Set **Max Connections** to match your plan limit.
- Enable **Broadcast** and **Presence** for session channels.

### Postgres Connection Pooling (Supavisor / PgBouncer)

Supabase uses **Supavisor** (the successor to PgBouncer) for connection pooling. Edge Functions and REST API calls go through the pooler, not direct Postgres connections.

#### Recommended Pooler Settings

Access via Supabase dashboard → Project Settings → Database → Connection Pooling.

| Setting              | Recommended Value | Notes                                                  |
|----------------------|-------------------|--------------------------------------------------------|
| Pool mode            | `transaction`     | Best for short-lived Edge Function calls               |
| Pool size            | 15–25             | Per-instance pool; Supabase manages multiple instances |
| Max client connections | 300+            | Match your expected concurrent API callers             |
| Statement timeout    | 10 000 ms         | Prevents long-running queries from blocking the pool   |
| Idle timeout         | 600 s             | Release idle connections after 10 minutes              |

#### Connection String

Use the **pooler connection string** (port 6543) for Edge Functions and server-side clients:

```
postgresql://postgres.[project-ref]:[password]@aws-0-[region].pooler.supabase.com:6543/postgres
```

Use the **direct connection string** (port 5432) only for migrations and long-running admin tasks.

#### Edge Function Database Access

Edge Functions already use the pooler by default via the `SUPABASE_DB_URL` environment variable. No additional configuration is needed unless you are running custom Deno server processes.

### Scaling Checklist for a 300-Player Event

- [ ] Upgrade to Supabase **Pro** plan (minimum) or **Team** plan for multiple concurrent sessions
- [ ] Enable Realtime on `game_sessions`, `players_in_session`, `answers` tables in the dashboard
- [ ] Set Realtime `max_connections` ≥ 500 (Pro) or ≥ 1 000 (Team)
- [ ] Confirm pooler mode is `transaction` and pool size is 15–25
- [ ] Pre-warm the session: create the session and have the host join 5 minutes before players
- [ ] Monitor Supabase dashboard → Realtime → Connections during the event
- [ ] Set up Supabase **Log Drains** to capture Edge Function errors in real time
- [ ] Run this k6 test against a staging environment before the live event

### Monitoring During Live Events

```sql
-- Check active Realtime subscriptions (run in Supabase SQL editor)
SELECT count(*) FROM pg_stat_activity
WHERE application_name LIKE 'realtime%';

-- Check connection pool utilization
SELECT count(*), state FROM pg_stat_activity
WHERE datname = 'postgres'
GROUP BY state;
```

Use the Supabase dashboard **Reports** tab to monitor:
- API request rate and latency
- Database CPU and connections
- Realtime message throughput
