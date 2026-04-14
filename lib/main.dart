import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'design_system.dart';
import 'screens/landing_page.dart';
import 'screens/game_screen.dart';
import 'screens/leaderboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase
  await Supabase.initialize(
    url: 'https://dvulcfjubukqepwclhjf.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2dWxjZmp1YnVrcWVwd2NsaGpmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzYwODk3MzMsImV4cCI6MjA5MTY2NTczM30.nFw2GfJT7ggkXj_keR2ChPwcmIuc7TuahDtN1atlL94', 
  );

  runApp(const TheHutApp());
}

class TheHutApp extends StatelessWidget {
  const TheHutApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Hut',
      debugShowCheckedModeBanner: false,
      theme: HutTheme.darkTheme,
      home: const LandingPage(),
      onGenerateRoute: (settings) {
        if (settings.name == '/game') {
          final args = settings.arguments as Map<String, dynamic>?;
          final sessionId = args?['session_id'] as String? ?? '';
          final isHost = args?['is_host'] as bool? ?? false;
          return MaterialPageRoute(
            builder: (_) => GameScreen(sessionId: sessionId, isHost: isHost),
          );
        }
        if (settings.name == '/leaderboard') {
          final args = settings.arguments as Map<String, dynamic>?;
          final sessionId = args?['session_id'] as String? ?? '';
          final isHost = args?['is_host'] as bool? ?? false;
          return MaterialPageRoute(
            builder: (_) => LeaderboardScreen(sessionId: sessionId, isHost: isHost),
          );
        }
        return null;
      },
    );
  }
}
