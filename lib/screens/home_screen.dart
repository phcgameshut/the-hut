import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../design_system.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _username = 'Loading...';
  int _points = 0;
  String _rank = 'Rookie';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      final data = await Supabase.instance.client
          .from('users')
          .select('username, total_points')
          .eq('id', user.id)
          .single();

      setState(() {
        _username = data['username'] as String? ?? 'Player';
        _points = data['total_points'] as int? ?? 0;
        _rank = _calculateRank(_points);
      });
    } catch (_) {
      setState(() => _username = 'Player');
    }
  }

  String _calculateRank(int points) {
    if (points > 1000) return 'ELITE';
    if (points > 500) return 'PRO';
    return 'ROOKIE';
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HutBackground(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverAppBar(
              expandedHeight: 180.0,
              floating: false,
              pinned: true,
              backgroundColor: Colors.transparent,
              elevation: 0,
              actions: [
                IconButton(
                  icon: const Icon(Icons.power_settings_new_rounded, color: Colors.white38),
                  onPressed: _signOut,
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                titlePadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                title: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: HutTheme.accentBlue,
                      radius: 12,
                      child: Text(
                        _username.isNotEmpty ? _username[0].toUpperCase() : 'P',
                        style: const TextStyle(fontSize: 10, color: HutTheme.white, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _username.toUpperCase(),
                      style: GoogleFonts.spaceGrotesk(
                        color: HutTheme.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
                background: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [HutTheme.deepBlue.withOpacity(0.8), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStatsCard(),
                    const SizedBox(height: 48),
                    const Text(
                      'READY FOR CHALLENGE?',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildActionCard(
                      title: 'JOIN GAME',
                      subtitle: 'Enter a 6-digit session code',
                      icon: Icons.qr_code_scanner_rounded,
                      color: HutTheme.accentBlue,
                      onTap: () {
                        // TODO: Navigate to JoinSessionScreen
                      },
                    ),
                    const SizedBox(height: 20),
                    _buildActionCard(
                      title: 'HOST EVENT',
                      subtitle: 'Start a new live trivia room',
                      icon: Icons.add_to_home_screen_rounded,
                      color: Colors.white.withOpacity(0.05),
                      showBorder: true,
                      onTap: () {
                        // TODO: Navigate to HostSessionScreen
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: HutTheme.glassDecoration(radius: 32),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem('POINTS', _points.toString()),
          Container(width: 1, height: 40, color: Colors.white10),
          _buildStatItem('RANK', _rank),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: HutTheme.accentBlue, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: GoogleFonts.spaceGrotesk(color: HutTheme.white, fontSize: 24, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }

  Widget _buildActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    bool showBorder = false,
    required VoidCallback onTap,
  }) {
    final isAccent = color == HutTheme.accentBlue;
    
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
          border: showBorder ? Border.all(color: Colors.white10) : null,
          boxShadow: isAccent
              ? [BoxShadow(color: HutTheme.accentBlue.withOpacity(0.3), blurRadius: 30, offset: const Offset(0, 10))]
              : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isAccent ? Colors.white24 : Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: HutTheme.white, size: 28),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.spaceGrotesk(color: HutTheme.white, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: isAccent ? Colors.white70 : Colors.white38,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: isAccent ? HutTheme.white : Colors.white24),
          ],
        ),
      ),
    );
  }
}
