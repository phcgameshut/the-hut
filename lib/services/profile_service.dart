import 'package:supabase_flutter/supabase_flutter.dart';

// ── Title thresholds ──────────────────────────────────────────────────────────

/// Ordered from highest to lowest so the first match wins.
const List<({String title, int minPoints})> kTitleThresholds = [
  (title: 'Champion', minPoints: 6000),
  (title: 'Elite', minPoints: 3000),
  (title: 'Challenger', minPoints: 1500),
  (title: 'Contender', minPoints: 500),
  (title: 'Rookie', minPoints: 0),
];

/// Returns the highest-threshold title whose [minPoints] does not exceed
/// [totalPoints]. Always returns a non-null string (minimum: 'Rookie').
String getTitle(int totalPoints) {
  for (final threshold in kTitleThresholds) {
    if (totalPoints >= threshold.minPoints) {
      return threshold.title;
    }
  }
  return 'Rookie'; // fallback — unreachable for non-negative inputs
}

// ── Player profile model ──────────────────────────────────────────────────────

class PlayerProfile {
  final String username;
  final int totalPoints;
  final int gamesPlayed;
  final int wins;
  final int attendanceCount;
  final int globalRank;
  final String title;

  const PlayerProfile({
    required this.username,
    required this.totalPoints,
    required this.gamesPlayed,
    required this.wins,
    required this.attendanceCount,
    required this.globalRank,
    required this.title,
  });

  factory PlayerProfile.fromMap(Map<String, dynamic> row, int globalRank) {
    final totalPoints = (row['total_points'] as int?) ?? 0;
    return PlayerProfile(
      username: row['username'] as String,
      totalPoints: totalPoints,
      gamesPlayed: (row['games_played'] as int?) ?? 0,
      wins: (row['wins'] as int?) ?? 0,
      attendanceCount: (row['attendance_count'] as int?) ?? 0,
      globalRank: globalRank,
      title: getTitle(totalPoints),
    );
  }
}

// ── Profile service ───────────────────────────────────────────────────────────

class ProfileService {
  final SupabaseClient _client;

  ProfileService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  /// Fetches the [PlayerProfile] for [userId].
  ///
  /// Global rank is computed as:
  ///   COUNT(*) + 1 WHERE total_points > this user's total_points
  /// (i.e. rank 1 = highest scorer).
  Future<PlayerProfile> getProfile(String userId) async {
    // 1. Fetch the user row.
    final userRow = await _client
        .from('users')
        .select('username, total_points, games_played, wins, attendance_count')
        .eq('id', userId)
        .single();

    final totalPoints = (userRow['total_points'] as int?) ?? 0;

    // 2. Compute global rank: number of users with strictly more points + 1.
    final response = await _client
        .from('users')
        .select('*', const FetchOptions(count: CountOption.exact, head: true))
        .gt('total_points', totalPoints) as PostgrestResponse;

    final rank = (response.count ?? 0) + 1;

    return PlayerProfile.fromMap(userRow, rank);
  }
}
