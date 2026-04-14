import 'package:supabase_flutter/supabase_flutter.dart';

// ── Leaderboard entry model ───────────────────────────────────────────────────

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

  factory LeaderboardEntry.fromMap(Map<String, dynamic> row, int rank) {
    return LeaderboardEntry(
      rank: rank,
      userId: row['user_id'] as String,
      username: (row['users'] as Map<String, dynamic>?)?['username'] as String? ?? '',
      score: (row['score'] as int?) ?? 0,
    );
  }

  factory LeaderboardEntry.fromGlobalMap(Map<String, dynamic> row, int rank) {
    return LeaderboardEntry(
      rank: rank,
      userId: row['id'] as String,
      username: row['username'] as String? ?? '',
      score: (row['total_points'] as int?) ?? 0,
    );
  }
}

// ── Leaderboard service ───────────────────────────────────────────────────────

/// Provides leaderboard queries for live session leaderboards.
///
/// The live leaderboard reads from `players_in_session` (which has the running
/// `score` column updated by the `score_answer` Edge Function) joined with
/// `users` for usernames.
///
/// Query equivalent:
///   SELECT p.user_id, p.score, u.username
///   FROM players_in_session p
///   JOIN users u ON p.user_id = u.id
///   WHERE p.session_id = ?
///   ORDER BY p.score DESC
///   LIMIT 20
class LeaderboardService {
  final SupabaseClient _client;

  LeaderboardService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  /// Fetches the live leaderboard for [sessionId].
  ///
  /// Returns up to 20 entries ordered by score descending.
  /// Each entry includes rank (1-based), userId, username, and score.
  Future<List<LeaderboardEntry>> getSessionLeaderboard(String sessionId) async {
    final rows = await _client
        .from('players_in_session')
        .select('user_id, score, users(username)')
        .eq('session_id', sessionId)
        .order('score', ascending: false)
        .limit(20);

    final entries = <LeaderboardEntry>[];
    for (var i = 0; i < rows.length; i++) {
      entries.add(LeaderboardEntry.fromMap(rows[i] as Map<String, dynamic>, i + 1));
    }
    return entries;
  }

  /// Fetches the global leaderboard ordered by total_points descending.
  ///
  /// Returns up to [limit] entries (default 100) from the `users` table.
  /// Accessible to all authenticated players (Requirement 12.4).
  ///
  /// Query equivalent:
  ///   SELECT id, username, total_points FROM users
  ///   ORDER BY total_points DESC
  ///   LIMIT 100
  Future<List<LeaderboardEntry>> getGlobalLeaderboard({int limit = 100}) async {
    final rows = await _client
        .from('users')
        .select('id, username, total_points')
        .order('total_points', ascending: false)
        .limit(limit);

    final entries = <LeaderboardEntry>[];
    for (var i = 0; i < rows.length; i++) {
      entries.add(
        LeaderboardEntry.fromGlobalMap(rows[i] as Map<String, dynamic>, i + 1),
      );
    }
    return entries;
  }
}
