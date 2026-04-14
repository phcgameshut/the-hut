import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/leaderboard_service.dart';

/// Event leaderboard screen — shown when session status changes to 'ended'.
///
/// Displays the final ranked list of all players by session score (descending).
/// Highlights the winner (rank 1) prominently.
/// Provides a "Back to Home" button.
///
/// Requirements: 11.1, 11.2
class EventLeaderboardScreen extends StatefulWidget {
  final String sessionId;

  const EventLeaderboardScreen({
    super.key,
    required this.sessionId,
  });

  static const Color deepBlue = Color(0xFF0B1F3B);
  static const Color white = Color(0xFFFFFFFF);

  @override
  State<EventLeaderboardScreen> createState() => _EventLeaderboardScreenState();
}

class _EventLeaderboardScreenState extends State<EventLeaderboardScreen> {
  final LeaderboardService _service = LeaderboardService();
  List<LeaderboardEntry> _entries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
  }

  Future<void> _loadLeaderboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await _service.getSessionLeaderboard(widget.sessionId);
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

  void _onBackToHome() {
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EventLeaderboardScreen.deepBlue,
      appBar: AppBar(
        backgroundColor: EventLeaderboardScreen.deepBlue,
        foregroundColor: EventLeaderboardScreen.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          'Final Results',
          style: TextStyle(
            color: EventLeaderboardScreen.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: EventLeaderboardScreen.white),
            onPressed: _loadLeaderboard,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildBody()),
            _buildBackToHomeButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: EventLeaderboardScreen.white),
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
          'No results available',
          style: TextStyle(color: EventLeaderboardScreen.white, fontSize: 20),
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
    final isWinner = entry.rank == 1;
    final isTopThree = entry.rank <= 3;
    final rankColors = {
      1: Colors.amber,
      2: Colors.grey[400]!,
      3: Colors.brown[300]!,
    };
    final rankColor = rankColors[entry.rank] ?? EventLeaderboardScreen.white;

    if (isWinner) {
      return _buildWinnerCard(entry);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(12),
        border: isTopThree
            ? Border.all(color: rankColor.withOpacity(0.6), width: 1.5)
            : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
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
          Expanded(
            child: Text(
              entry.username,
              style: const TextStyle(
                color: EventLeaderboardScreen.white,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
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

  /// Prominent winner card for rank 1.
  Widget _buildWinnerCard(LeaderboardEntry entry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFD700), Color(0xFFFFA500)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withOpacity(0.4),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          const Text(
            '🏆 WINNER',
            style: TextStyle(
              color: EventLeaderboardScreen.deepBlue,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            entry.username,
            style: const TextStyle(
              color: EventLeaderboardScreen.deepBlue,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '${entry.score} pts',
            style: const TextStyle(
              color: EventLeaderboardScreen.deepBlue,
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackToHomeButton() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _onBackToHome,
          style: ElevatedButton.styleFrom(
            backgroundColor: EventLeaderboardScreen.white,
            foregroundColor: EventLeaderboardScreen.deepBlue,
            padding: const EdgeInsets.symmetric(vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Back to Home',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
