import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/leaderboard_service.dart';

/// Live leaderboard screen — shown after each question round ends.
///
/// Displays the top 20 players for the current session in descending score
/// order. The host sees a "Next Question" button; players see a waiting
/// indicator that auto-advances when the host triggers the next question.
///
/// Requirements: 10.1, 10.2, 10.3
class LeaderboardScreen extends StatefulWidget {
  final String sessionId;
  final bool isHost;

  const LeaderboardScreen({
    super.key,
    required this.sessionId,
    required this.isHost,
  });

  static const Color deepBlue = Color(0xFF0B1F3B);
  static const Color white = Color(0xFFFFFFFF);

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final LeaderboardService _service = LeaderboardService();
  List<LeaderboardEntry> _entries = [];
  bool _loading = true;
  String? _error;

  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
    _subscribeToChannel();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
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

  /// Subscribe to the session channel so players auto-navigate when the host
  /// broadcasts the next question.
  void _subscribeToChannel() {
    _channel = Supabase.instance.client
        .channel('session:${widget.sessionId}')
        .onBroadcast(
          event: 'next_question',
          callback: (payload) {
            if (mounted) {
              // Navigate back to game screen with the new question payload
              Navigator.of(context).pushReplacementNamed(
                '/game',
                arguments: {
                  'session_id': widget.sessionId,
                  'is_host': widget.isHost,
                },
              );
            }
          },
        )
        .subscribe();
  }

  /// Host taps "Next Question" — calls the next_question Edge Function.
  Future<void> _onNextQuestion() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      final session = await Supabase.instance.client.auth.currentSession;
      final jwt = session?.accessToken ?? '';

      await Supabase.instance.client.functions.invoke(
        'next_question',
        body: {'session_id': widget.sessionId},
        headers: {'Authorization': 'Bearer $jwt'},
      );
      // Navigation is handled by the broadcast listener above
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to advance to next question')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LeaderboardScreen.deepBlue,
      appBar: AppBar(
        backgroundColor: LeaderboardScreen.deepBlue,
        foregroundColor: LeaderboardScreen.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          'Leaderboard',
          style: TextStyle(
            color: LeaderboardScreen.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: LeaderboardScreen.white),
            onPressed: _loadLeaderboard,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildBody()),
            if (widget.isHost) _buildNextQuestionButton(),
            if (!widget.isHost) _buildWaitingIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: LeaderboardScreen.white),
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
          'No scores yet',
          style: TextStyle(color: LeaderboardScreen.white, fontSize: 20),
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
    final isTopThree = entry.rank <= 3;
    final rankColors = {1: Colors.amber, 2: Colors.grey[400]!, 3: Colors.brown[300]!};
    final rankColor = rankColors[entry.rank] ?? LeaderboardScreen.white;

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
          // Rank badge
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
          // Username
          Expanded(
            child: Text(
              entry.username,
              style: const TextStyle(
                color: LeaderboardScreen.white,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Score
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

  Widget _buildNextQuestionButton() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _onNextQuestion,
          style: ElevatedButton.styleFrom(
            backgroundColor: LeaderboardScreen.white,
            foregroundColor: LeaderboardScreen.deepBlue,
            padding: const EdgeInsets.symmetric(vertical: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Next Question',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget _buildWaitingIndicator() {
    return const Padding(
      padding: EdgeInsets.all(20),
      child: Text(
        'Waiting for host...',
        style: TextStyle(
          color: Colors.white54,
          fontSize: 16,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
