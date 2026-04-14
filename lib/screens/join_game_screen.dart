import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../design_system.dart';
import 'lobby_screen.dart';

class JoinGameScreen extends StatefulWidget {
  const JoinGameScreen({super.key});

  @override
  State<JoinGameScreen> createState() => _JoinGameScreenState();
}

class _JoinGameScreenState extends State<JoinGameScreen> {
  final _codeController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _joinSession() async {
    final code = _codeController.text.trim().toUpperCase();

    if (code.length < 6 || code.length > 8) {
      setState(() => _error = 'Please enter a 6-8 character code');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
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

      final response = await Supabase.instance.client.functions.invoke(
        'join_session',
        body: {'join_code': code},
      );

      final statusCode = response.status;
      final data = response.data as Map<String, dynamic>?;

      if (statusCode == 200 && data != null) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => LobbyScreen(
              sessionId: data['session_id'] as String,
              joinCode: data['join_code'] as String,
              playerCount: (data['player_count'] as num?)?.toInt() ?? 0,
            ),
          ),
        );
        return;
      }

      if (statusCode == 404) {
        setState(() {
          _error = 'Game not found. Check the code.';
          _loading = false;
        });
        return;
      }

      if (statusCode == 429) {
        setState(() {
          _error = 'Room is currently full';
          _loading = false;
        });
        return;
      }

      setState(() {
        _error = data?['error'] as String? ?? 'Failed to join game';
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Connection lost. Try again.';
        _loading = false;
      });
    }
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
                  ],
                ),
              ),
              
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.group_add_rounded, color: HutTheme.white, size: 32),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'JOIN GAME',
                          style: HutTheme.headerStyle(fontSize: 32),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Enter the 6-character code from your host',
                          style: TextStyle(color: Colors.white38, fontSize: 16),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 40),
                        
                        // Glass Card
                        Container(
                          padding: const EdgeInsets.all(32),
                          decoration: HutTheme.glassDecoration(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'SESSION CODE',
                                style: TextStyle(color: HutTheme.accentBlue, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 24),
                              TextField(
                                controller: _codeController,
                                textCapitalization: TextCapitalization.characters,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                                  LengthLimitingTextInputFormatter(8),
                                  _UpperCaseTextFormatter(),
                                ],
                                style: const TextStyle(
                                  color: HutTheme.white, 
                                  fontSize: 48, 
                                  letterSpacing: 12, 
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'monospace',
                                ),
                                textAlign: TextAlign.center,
                                decoration: InputDecoration(
                                  hintText: '--------',
                                  hintStyle: const TextStyle(color: Colors.white10),
                                  filled: true,
                                  fillColor: Colors.white.withOpacity(0.05),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20), 
                                    borderSide: const BorderSide(color: HutTheme.accentBlue, width: 2),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(vertical: 24),
                                  counterText: '',
                                ),
                              ),
                              if (_error != null) _buildError(),
                              const SizedBox(height: 32),
                              _buildPrimaryButton(
                                label: 'ENTER ROOM',
                                onPressed: _loading ? null : _joinSession,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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

  Widget _buildPrimaryButton({required String label, required VoidCallback? onPressed}) {
    return SizedBox(
      height: 64,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: HutTheme.accentBlue,
          foregroundColor: HutTheme.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          elevation: 0,
        ),
        child: _loading
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: HutTheme.white, strokeWidth: 2))
            : Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 2)),
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
