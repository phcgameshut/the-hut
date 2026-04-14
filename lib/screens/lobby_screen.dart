import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../design_system.dart';

class LobbyScreen extends StatefulWidget {
  final String sessionId;
  final String joinCode;
  final int playerCount;

  const LobbyScreen({
    super.key,
    required this.sessionId,
    required this.joinCode,
    required this.playerCount,
  });

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  List<String> _playerUsernames = [];
  bool _loading = true;
  String? _error;

  RealtimeChannel? _playersChannel;
  RealtimeChannel? _sessionChannel;

  @override
  void initState() {
    super.initState();
    _fetchPlayers();
    _subscribeToPlayers();
    _subscribeToSession();
  }

  @override
  void dispose() {
    _playersChannel?.unsubscribe();
    _sessionChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _fetchPlayers() async {
    try {
      final rows = await Supabase.instance.client
          .from('players_in_session')
          .select('users(username)')
          .eq('session_id', widget.sessionId);

      final usernames = (rows as List<dynamic>)
          .map((row) {
            final user = row['users'] as Map<String, dynamic>?;
            return user?['username'] as String? ?? '';
          })
          .where((u) => u.isNotEmpty)
          .toList();

      if (mounted) {
        setState(() {
          _playerUsernames = usernames;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Connection lost. Retrying...';
          _loading = false;
        });
      }
    }
  }

  void _subscribeToPlayers() {
    _playersChannel = Supabase.instance.client
        .channel('lobby-players-${widget.sessionId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'players_in_session',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'session_id',
            value: widget.sessionId,
          ),
          callback: (payload) => _fetchPlayers(),
        )
        .subscribe();
  }

  void _subscribeToSession() {
    _sessionChannel = Supabase.instance.client
        .channel('lobby-session-${widget.sessionId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'game_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.sessionId,
          ),
          callback: (payload) {
            final newRecord = payload.newRecord;
            final status = newRecord['status'] as String?;
            if (status == 'live' && mounted) {
              Navigator.of(context).pushReplacementNamed(
                '/game',
                arguments: {'session_id': widget.sessionId},
              );
            }
          },
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HutBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Custom Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('WAITING ROOM', style: TextStyle(color: HutTheme.accentBlue, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 2)),
                        const SizedBox(height: 4),
                        Text(widget.joinCode.toUpperCase(), style: HutTheme.headerStyle(fontSize: 40)),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.share_rounded, color: HutTheme.white, size: 20),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  padding: const EdgeInsets.all(24),
                  decoration: HutTheme.glassDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _buildPulsingDot(),
                          const SizedBox(width: 12),
                          const Text(
                            'WAITING FOR HOST',
                            style: TextStyle(color: HutTheme.white, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1),
                          ),
                          const Spacer(),
                          Text(
                            '${_playerUsernames.length} PLAYERS',
                            style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const Divider(color: Colors.white12),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _buildPlayerList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPulsingDot() {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: HutTheme.accentBlue,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: HutTheme.accentBlue.withOpacity(0.5),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: HutTheme.accentBlue));
    }

    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold)),
      );
    }

    if (_playerUsernames.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.people_outline_rounded, color: Colors.white10, size: 48),
          SizedBox(height: 16),
          Text(
            'Lobby is empty...',
            style: TextStyle(color: Colors.white10, fontSize: 16, fontWeight: FontWeight.w900),
          ),
        ],
      );
    }

    return ListView.builder(
      itemCount: _playerUsernames.length,
      itemBuilder: (context, index) {
        final username = _playerUsernames[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: HutTheme.accentBlue.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_rounded, color: HutTheme.accentBlue, size: 18),
              ),
              const SizedBox(width: 16),
              Text(
                username.toUpperCase(),
                style: const TextStyle(color: HutTheme.white, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1),
              ),
              const Spacer(),
              const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 16),
            ],
          ),
        );
      },
    );
  }
}
