import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/leaderboard_service.dart';

/// Global leaderboard screen — shows all players ranked by total_points.
///
/// Accessible to all authenticated players at any time from the home/profile
/// screen. Highlights the current user's row.
///
/// Requirements: 12.1, 12.4
class GlobalLeaderboardScreen extends StatefulWidget {
  const GlobalLeaderboardScreen({super.key});

  static const Color deepBlue = Color(0xFF0B1F3B);
  static const Color white = Color(0xFFFFFFFF);

  @override
  State<GlobalLeaderboardScreen> createState() => _GlobalLeaderboardScreenState();
}

class _GlobalLeaderboardScreenState extends State<GlobalLeaderboardScreen> {
  final LeaderboardService _service = LeaderboardService();
  List<LeaderboardEntry> _entries = [];
  bool _loading = true;
  String? _error;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _currentUserId = Supabase.instance.client.auth.currentUser?.id;
    _loadLeaderboard();
  }

  Future<void> _loadLeaderboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await _service.getGlobalLeaderboard();
      if (mounted) {
        setState(() {
          _entries = entries;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load leaderboard';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GlobalLeaderboardScreen.deepBlue,
      appBar: AppBar(
        backgroundColor: GlobalLeaderboardScreen.deepBlue,
        foregroundColor: GlobalLeaderboardScreen.white,
        elevation: 0,
        title: const Text(
          'Global Leaderboard',
          style: TextStyle(
            color: GlobalLeaderboardScreen.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: GlobalLeaderboardScreen.white),
            onPressed: _loadLeaderboard,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: GlobalLeaderboardScreen.white),
      );
    }
    if (_error != null) {
      return Center(
        child: Text(
          _error!,
          style: const TextStyle(color: Colors.redAccent, fontSize: 18),
        ),
      );
    }
    if (_entries.isEmpty) {
      return const Center(
        child: Text(
          'No players yet',
          style: TextStyle(color: GlobalLeaderboardScreen.white, fontSize: 20),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _entries.length,
      itemBuilder: (context, index) => _buildEntryRow(_entries[index]),
    );
  }

  Widget _buildEntryRow(LeaderboardEntry entry) {
    final isCurrentUser = entry.userId == _currentUserId;
    final isTopThree = entry.rank <= 3;
    final rankColors = {
      1: Colors.amber,
      2: Colors.grey[400]!,
      3: Colors.brown[300]!,
    };
    final rankColor = rankColors[entry.rank] ?? GlobalLeaderboardScreen.white;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        // Highlight current user's row with a distinct background
        color: isCurrentUser ? Colors.white24 : Colors.white10,
        borderRadius: BorderRadius.circular(12),
        border: isCurrentUser
            ? Border.all(color: GlobalLeaderboardScreen.white, width: 2)
            : isTopThree
                ? Border.all(color: rankColor.withOpacity(0.6), width: 1.5)
                : null,
      ),
      child: Row(
        children: [
          // Rank badge
          SizedBox(
            width: 44,
            child: Text(
              '#${entry.rank}',
              style: TextStyle(
                color: rankColor,
                fontSize: isTopThree ? 20 : 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Username (with "You" indicator for current user)
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    entry.username,
                    style: TextStyle(
                      color: GlobalLeaderboardScreen.white,
                      fontSize: 18,
                      fontWeight: isCurrentUser ? FontWeight.bold : FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isCurrentUser) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: GlobalLeaderboardScreen.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'You',
                      style: TextStyle(
                        color: GlobalLeaderboardScreen.deepBlue,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Total points
          Text(
            '${entry.score}',
            style: TextStyle(
              color: rankColor,
              fontSize: isTopThree ? 22 : 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
