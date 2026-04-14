import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../design_system.dart';

class CreateSessionScreen extends StatefulWidget {
  const CreateSessionScreen({super.key});

  @override
  State<CreateSessionScreen> createState() => _CreateSessionScreenState();
}

class _CreateSessionScreenState extends State<CreateSessionScreen> {
  final _questionSetController = TextEditingController();

  bool _loading = false;
  String? _error;

  String? _joinCode;
  String? _sessionId;

  final int _playerCount = 0;

  @override
  void dispose() {
    _questionSetController.dispose();
    super.dispose();
  }

  Future<void> _copyToClipboard() async {
    if (_joinCode != null) {
      await Clipboard.setData(ClipboardData(text: _joinCode!));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Code copied to clipboard!', style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: HutTheme.accentBlue,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _createSession() async {
    setState(() {
      _loading = true;
      _error = null;
      _joinCode = null;
      _sessionId = null;
    });

    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        setState(() {
          _error = 'Session expired. Please login again.';
          _loading = false;
        });
        return;
      }

      final questionSetId = _questionSetController.text.trim();

      final response = await Supabase.instance.client.functions.invoke(
        'create_session',
        body: {
          if (questionSetId.isNotEmpty) 'question_set_id': questionSetId,
        },
      );

      final data = response.data as Map<String, dynamic>?;

      if (data == null || data['join_code'] == null) {
        setState(() {
          _error = 'Server returned an invalid response';
          _loading = false;
        });
        return;
      }

      setState(() {
        _joinCode = data['join_code'] as String;
        _sessionId = data['session_id'] as String?;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Connection failure. Please try again.';
        _loading = false;
      });
    }
  }

  void _onStartGame() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Broadcast Start — Syncing with players...', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.amber[700],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: HutTheme.white, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          const Text('HOST MODE', style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: _joinCode == null ? _buildSetupView() : _buildLobbyView(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSetupView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.settings_suggest_rounded, color: HutTheme.white, size: 32),
        ),
        const SizedBox(height: 24),
        Text('NEW SESSION', style: HutTheme.headerStyle(fontSize: 32)),
        const SizedBox(height: 8),
        const Text(
          'Configure your live trivia room',
          style: TextStyle(color: Colors.white38, fontSize: 16),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 40),

        // Glass Setup Card
        Container(
          padding: const EdgeInsets.all(32),
          decoration: HutTheme.glassDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'QUESTION SET ID (OPTIONAL)',
                style: TextStyle(color: HutTheme.accentBlue, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _questionSetController,
                style: const TextStyle(color: HutTheme.white),
                decoration: _inputDecoration('UUID from database'),
              ),
              if (_error != null) _buildError(),
              const SizedBox(height: 32),
              _buildPrimaryButton(
                label: 'INITIALIZE LOBBY',
                onPressed: _loading ? null : _createSession,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLobbyView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.amber.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.sensors_rounded, color: Colors.amber, size: 32),
        ),
        const SizedBox(height: 24),
        Text('LOBBY ACTIVE', style: HutTheme.headerStyle(fontSize: 32)),
        const SizedBox(height: 8),
        const Text(
          'Players can join using the code below',
          style: TextStyle(color: Colors.white38, fontSize: 16),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 40),

        // Prominent Join Code Card
        Container(
          padding: const EdgeInsets.all(32),
          decoration: HutTheme.glassDecoration(),
          child: Column(
            children: [
              const Text(
                'JOIN CODE',
                style: TextStyle(color: HutTheme.accentBlue, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: _copyToClipboard,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _joinCode!,
                        style: const TextStyle(
                          color: HutTheme.white,
                          fontSize: 48,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 8,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Icon(Icons.copy_rounded, color: Colors.white24, size: 20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.people_alt_rounded, color: Colors.white38, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    '$_playerCount WAITING',
                    style: const TextStyle(color: Colors.white38, fontWeight: FontWeight.w900, letterSpacing: 1),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              _buildPrimaryButton(
                label: 'START GAME',
                color: Colors.amber[400]!,
                onPressed: _onStartGame,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Text(
        _error!,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.redAccent, fontSize: 14, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildPrimaryButton({
    required String label, 
    required VoidCallback? onPressed,
    Color color = HutTheme.accentBlue,
  }) {
    return SizedBox(
      height: 64,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: color == HutTheme.accentBlue ? HutTheme.white : Colors.black87,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          elevation: 0,
        ),
        child: _loading
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: HutTheme.white, strokeWidth: 2))
            : Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 2)),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white24),
      filled: true,
      fillColor: Colors.white.withOpacity(0.05),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: HutTheme.accentBlue, width: 2)),
      contentPadding: const EdgeInsets.all(20),
    );
  }
}
