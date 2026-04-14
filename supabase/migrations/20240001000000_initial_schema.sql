-- =============================================================================
-- The Hut: Initial Schema Migration
-- Tasks 1.1 – 1.7: All tables, constraints, indexes, and RLS policies
-- =============================================================================

-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =============================================================================
-- Task 1.1: users table
-- =============================================================================
CREATE TABLE users (
  id               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  phone            TEXT        UNIQUE NOT NULL,
  username         TEXT        UNIQUE NOT NULL
                               CHECK (
                                 length(username) BETWEEN 3 AND 20
                                 AND username ~ '^[a-zA-Z0-9_]+$'
                               ),
  avatar           TEXT        NOT NULL DEFAULT 'default',
  total_points     INTEGER     NOT NULL DEFAULT 0,
  games_played     INTEGER     NOT NULL DEFAULT 0,
  wins             INTEGER     NOT NULL DEFAULT 0,
  attendance_count INTEGER     NOT NULL DEFAULT 0,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =============================================================================
-- Task 1.4 (partial): question_sets table — must exist before game_sessions FK
-- =============================================================================
CREATE TABLE question_sets (
  id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  name       TEXT        NOT NULL,
  created_by UUID        REFERENCES users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =============================================================================
-- Task 1.2: game_sessions table
-- =============================================================================
CREATE TABLE game_sessions (
  id                     UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  host_id                UUID        NOT NULL REFERENCES users(id),
  join_code              CHAR(6)     UNIQUE NOT NULL,
  status                 TEXT        NOT NULL DEFAULT 'lobby'
                                     CHECK (status IN ('lobby', 'live', 'ended')),
  current_question_index INTEGER     NOT NULL DEFAULT -1,
  question_set_id        UUID        REFERENCES question_sets(id),
  created_at             TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Partial index: fast lookup of join_code for active (non-ended) sessions
CREATE INDEX idx_game_sessions_join_code_active
  ON game_sessions(join_code)
  WHERE status != 'ended';

-- =============================================================================
-- Task 1.3: players_in_session table
-- =============================================================================
CREATE TABLE players_in_session (
  id         UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id UUID        NOT NULL REFERENCES game_sessions(id),
  user_id    UUID        NOT NULL REFERENCES users(id),
  score      INTEGER     NOT NULL DEFAULT 0,
  joined_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (session_id, user_id)
);

-- =============================================================================
-- Task 1.4 (continued): questions and question_set_items tables
-- =============================================================================
CREATE TABLE questions (
  id             UUID    PRIMARY KEY DEFAULT gen_random_uuid(),
  question_text  TEXT    NOT NULL,
  option_a       TEXT    NOT NULL,
  option_b       TEXT    NOT NULL,
  option_c       TEXT    NOT NULL,
  option_d       TEXT    NOT NULL,
  correct_answer CHAR(1) NOT NULL CHECK (correct_answer IN ('A', 'B', 'C', 'D'))
);

CREATE TABLE question_set_items (
  question_set_id UUID    NOT NULL REFERENCES question_sets(id),
  question_id     UUID    NOT NULL REFERENCES questions(id),
  position        INTEGER NOT NULL,
  PRIMARY KEY (question_set_id, question_id)
);

-- =============================================================================
-- Task 1.5: answers table
-- =============================================================================
CREATE TABLE answers (
  id              UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id      UUID         NOT NULL REFERENCES game_sessions(id),
  user_id         UUID         NOT NULL REFERENCES users(id),
  question_id     UUID         NOT NULL REFERENCES questions(id),
  selected_answer CHAR(1)      NOT NULL CHECK (selected_answer IN ('A', 'B', 'C', 'D')),
  is_correct      BOOLEAN      NOT NULL DEFAULT false,
  time_taken      NUMERIC(5,2) NOT NULL,  -- seconds, max 15.00
  points_awarded  INTEGER      NOT NULL DEFAULT 0,
  submitted_at    TIMESTAMPTZ  NOT NULL DEFAULT now(),
  UNIQUE (session_id, user_id, question_id)
);

-- =============================================================================
-- Task 1.6: daily_challenge_completions table
-- =============================================================================
CREATE TABLE daily_challenge_completions (
  id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID        NOT NULL REFERENCES users(id),
  challenge_date DATE        NOT NULL DEFAULT CURRENT_DATE,
  score          INTEGER     NOT NULL DEFAULT 0,
  completed_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, challenge_date)
);

-- =============================================================================
-- Task 1.7: Row Level Security policies
-- =============================================================================

-- Enable RLS on all tables
ALTER TABLE users                     ENABLE ROW LEVEL SECURITY;
ALTER TABLE game_sessions             ENABLE ROW LEVEL SECURITY;
ALTER TABLE players_in_session        ENABLE ROW LEVEL SECURITY;
ALTER TABLE questions                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE question_sets             ENABLE ROW LEVEL SECURITY;
ALTER TABLE question_set_items        ENABLE ROW LEVEL SECURITY;
ALTER TABLE answers                   ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_challenge_completions ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- users policies
-- ---------------------------------------------------------------------------
-- Any authenticated user can read all user profiles
CREATE POLICY "users: authenticated read all"
  ON users FOR SELECT
  TO authenticated
  USING (true);

-- Users can only update their own row
CREATE POLICY "users: update own row"
  ON users FOR UPDATE
  TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- ---------------------------------------------------------------------------
-- game_sessions policies
-- ---------------------------------------------------------------------------
-- Authenticated users can read all active (non-ended) sessions
CREATE POLICY "game_sessions: authenticated read active"
  ON game_sessions FOR SELECT
  TO authenticated
  USING (status != 'ended');

-- Hosts can insert their own sessions
CREATE POLICY "game_sessions: host insert"
  ON game_sessions FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = host_id);

-- Hosts can update their own sessions
CREATE POLICY "game_sessions: host update own"
  ON game_sessions FOR UPDATE
  TO authenticated
  USING (auth.uid() = host_id)
  WITH CHECK (auth.uid() = host_id);

-- ---------------------------------------------------------------------------
-- players_in_session policies
-- ---------------------------------------------------------------------------
-- Authenticated users can read all player-session records
CREATE POLICY "players_in_session: authenticated read all"
  ON players_in_session FOR SELECT
  TO authenticated
  USING (true);

-- Players can insert their own row (join a session)
CREATE POLICY "players_in_session: insert own"
  ON players_in_session FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

-- Updates are handled by Edge Functions (service role); no direct client update policy

-- ---------------------------------------------------------------------------
-- questions policies
-- ---------------------------------------------------------------------------
-- Authenticated users can read all questions
CREATE POLICY "questions: authenticated read all"
  ON questions FOR SELECT
  TO authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- question_sets policies
-- ---------------------------------------------------------------------------
-- Authenticated users can read all question sets
CREATE POLICY "question_sets: authenticated read all"
  ON question_sets FOR SELECT
  TO authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- question_set_items policies
-- ---------------------------------------------------------------------------
-- Authenticated users can read all question set items
CREATE POLICY "question_set_items: authenticated read all"
  ON question_set_items FOR SELECT
  TO authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- answers policies
-- ---------------------------------------------------------------------------
-- Users can insert their own answers
CREATE POLICY "answers: insert own"
  ON answers FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

-- Users can read all answers in sessions they participate in
CREATE POLICY "answers: read in own sessions"
  ON answers FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM players_in_session pis
      WHERE pis.session_id = answers.session_id
        AND pis.user_id = auth.uid()
    )
  );

-- ---------------------------------------------------------------------------
-- daily_challenge_completions policies
-- ---------------------------------------------------------------------------
-- Users can read only their own completion records
CREATE POLICY "daily_challenge_completions: read own"
  ON daily_challenge_completions FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

-- Users can insert only their own completion records
CREATE POLICY "daily_challenge_completions: insert own"
  ON daily_challenge_completions FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);
