import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../design_system.dart';
import 'home_screen.dart';

class UsernameSetupScreen extends StatefulWidget {
  const UsernameSetupScreen({super.key});

  @override
  State<UsernameSetupScreen> createState() => _UsernameSetupScreenState();
}

class _UsernameSetupScreenState extends State<UsernameSetupScreen> {
  static final _usernameRegex = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  static const List<_AvatarOption> _avatars = [
    _AvatarOption(id: 'avatar_1', emoji: '🦊', label: 'Fox'),
    _AvatarOption(id: 'avatar_2', emoji: '🐺', label: 'Wolf'),
    _AvatarOption(id: 'avatar_3', emoji: '🦁', label: 'Lion'),
    _AvatarOption(id: 'avatar_4', emoji: '🐉', label: 'Dragon'),
    _AvatarOption(id: 'avatar_5', emoji: '🦅', label: 'Eagle'),
    _AvatarOption(id: 'avatar_6', emoji: '🐬', label: 'Dolphin'),
  ];

  final _usernameController = TextEditingController();

  int _step = 0; // 0 = username, 1 = avatar
  String? _usernameError;
  String? _selectedAvatar;
  bool _loading = false;
  String? _submitError;

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  String? _validateUsername(String value) {
    if (value.isEmpty) return null;
    if (value.length < 3) return 'Username must be at least 3 characters';
    if (value.length > 20) return 'Username must be at most 20 characters';
    if (!_usernameRegex.hasMatch(value)) {
      return 'Only letters, numbers, and underscores allowed';
    }
    return null;
  }

  void _onUsernameChanged(String value) {
    setState(() => _usernameError = _validateUsername(value));
  }

  void _proceedToAvatarStep() {
    final username = _usernameController.text.trim();
    final error = _validateUsername(username);
    if (error != null || username.isEmpty) {
      setState(() => _usernameError = error ?? 'Please enter a username');
      return;
    }
    setState(() {
      _usernameError = null;
      _submitError = null;
      _step = 1;
    });
  }

  Future<void> _submit({required bool skip}) async {
    setState(() {
      _loading = true;
      _submitError = null;
    });

    final username = _usernameController.text.trim();
    final avatar = skip ? 'default' : (_selectedAvatar ?? 'default');

    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        setState(() {
          _submitError = 'Session expired. Please log in again.';
          _loading = false;
        });
        return;
      }

      final response = await Supabase.instance.client.functions.invoke(
        'register_user',
        body: {'username': username, 'avatar': avatar},
      );

      final statusCode = response.status;

      if (statusCode == 201) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
        return;
      }

      String errorMsg = 'Registration failed. Please try again.';
      try {
        final body = response.data is String
            ? jsonDecode(response.data as String) as Map<String, dynamic>
            : response.data as Map<String, dynamic>;
        errorMsg = (body['error'] as String?) ?? errorMsg;
      } catch (_) {}

      if (statusCode == 409) {
        setState(() {
          _step = 0;
          _submitError = 'That username is already taken.';
          _loading = false;
        });
      } else {
        setState(() {
          _submitError = errorMsg;
          _loading = false;
        });
      }
    } on FunctionException catch (e) {
      setState(() {
        _submitError = e.details?.toString() ?? 'Registration failed. Please try again.';
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _submitError = 'Registration failed. Please try again.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HutBackground(
        child: SafeArea(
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
                    child: const Icon(Icons.bolt_rounded, color: HutTheme.white, size: 32),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _step == 0 ? 'USERNAME' : 'CHOOSE AVATAR',
                    style: HutTheme.headerStyle(fontSize: 32),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _step == 0 ? 'Pick your unique name for the leaderboard' : 'How should you look in the lobby?',
                    style: const TextStyle(color: Colors.white38, fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  
                  // Glass Setup Card
                  Container(
                    padding: const EdgeInsets.all(32),
                    decoration: HutTheme.glassDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _step == 0 ? _buildUsernameStep() : _buildAvatarStep(),
                        if (_submitError != null) _buildError(_submitError!),
                      ],
                    ),
                  ),
                  if (_step == 1) ...[
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => setState(() => _step = 0),
                      child: const Text('Back to username', style: TextStyle(color: Colors.white24)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUsernameStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'YOUR HANDLE',
          style: TextStyle(color: HutTheme.accentBlue, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _usernameController,
          autofocus: true,
          maxLength: 20,
          style: const TextStyle(color: HutTheme.white),
          onChanged: _onUsernameChanged,
          decoration: _inputDecoration('e.g. trivia_king').copyWith(
            counterStyle: const TextStyle(color: Colors.white10),
            errorText: _usernameError,
          ),
        ),
        const SizedBox(height: 24),
        _buildPrimaryButton(
          label: 'CONTINUE',
          onPressed: _loading ? null : _proceedToAvatarStep,
        ),
      ],
    );
  }

  Widget _buildAvatarStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          children: _avatars.map((a) => _buildAvatarTile(a)).toList(),
        ),
        const SizedBox(height: 32),
        _buildPrimaryButton(
          label: _selectedAvatar == null ? 'SKIP' : 'CONFIRM',
          onPressed: _loading ? null : () => _submit(skip: _selectedAvatar == null),
        ),
      ],
    );
  }

  Widget _buildAvatarTile(_AvatarOption avatar) {
    final selected = _selectedAvatar == avatar.id;
    return GestureDetector(
      onTap: () => setState(() => _selectedAvatar = avatar.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: selected ? HutTheme.accentBlue.withOpacity(0.2) : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? HutTheme.accentBlue : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(avatar.emoji, style: const TextStyle(fontSize: 32)),
            const SizedBox(height: 4),
            Text(
              avatar.label,
              style: TextStyle(
                color: selected ? HutTheme.accentBlue : Colors.white38,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildPrimaryButton({required String label, required VoidCallback? onPressed}) {
    return SizedBox(
      height: 60,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: HutTheme.accentBlue,
          foregroundColor: HutTheme.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 0,
        ),
        child: _loading
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: HutTheme.white, strokeWidth: 2))
            : Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2)),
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

class _AvatarOption {
  final String id;
  final String emoji;
  final String label;
  const _AvatarOption({required this.id, required this.emoji, required this.label});
}