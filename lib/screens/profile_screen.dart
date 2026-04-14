import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/profile_service.dart';

/// Player Profile screen.
///
/// Displays username, title badge, total points, games played, wins,
/// attendance count, and global rank.
///
/// Subscribes to Supabase Realtime Postgres Changes on the `users` table
/// filtered to the current user's id so the UI updates live when any field
/// changes (Requirement 3.2 — within 10 seconds).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  static const Color deepBlue = Color(0xFF0B1F3B);
  static const Color white = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFFFFD700); // gold for title badge

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _service = ProfileService();
  PlayerProfile? _profile;
  bool _loading = true;
  String? _error;

  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _subscribeToChanges();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _loadProfile() async {
    final uid = _userId;
    if (uid == null) {
      setState(() {
        _error = 'Not authenticated';
        _loading = false;
      });
      return;
    }
    try {
      final profile = await _service.getProfile(uid);
      if (mounted) {
        setState(() {
          _profile = profile;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  /// Subscribes to Postgres Changes on the `users` table for the current user.
  /// On any UPDATE event, re-fetches the full profile (including recomputed rank).
  void _subscribeToChanges() {
    final uid = _userId;
    if (uid == null) return;

    _channel = Supabase.instance.client
        .channel('profile:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'users',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: uid,
          ),
          callback: (_) => _loadProfile(),
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ProfileScreen.deepBlue,
      appBar: AppBar(
        backgroundColor: ProfileScreen.deepBlue,
        foregroundColor: ProfileScreen.white,
        elevation: 0,
        title: const Text('My Profile'),
      ),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: ProfileScreen.white),
      );
    }
    if (_error != null) {
      return Center(
        child: Text(
          _error!,
          style: const TextStyle(color: Colors.redAccent),
          textAlign: TextAlign.center,
        ),
      );
    }
    final p = _profile!;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Username
          Text(
            p.username,
            style: const TextStyle(
              color: ProfileScreen.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),

          // Title badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: ProfileScreen.accent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              p.title,
              style: const TextStyle(
                color: ProfileScreen.deepBlue,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 32),

          // Stats grid
          _StatCard(label: 'Total Points', value: p.totalPoints.toString()),
          _StatCard(label: 'Global Rank', value: '#${p.globalRank}'),
          _StatCard(label: 'Games Played', value: p.gamesPlayed.toString()),
          _StatCard(label: 'Wins', value: p.wins.toString()),
          _StatCard(label: 'Attendance', value: p.attendanceCount.toString()),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;

  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: ProfileScreen.white, fontSize: 16),
          ),
          Text(
            value,
            style: const TextStyle(
              color: ProfileScreen.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
