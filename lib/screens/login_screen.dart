import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../design_system.dart';
import 'username_setup_screen.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();

  bool _otpSent = false;
  bool _loading = false;
  String? _errorMessage;
  String _email = '';

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  // ── Step 1: Send OTP ──────────────────────────────

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _errorMessage = 'Please enter your email.');
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await Supabase.instance.client.auth.signInWithOtp(email: email);
      setState(() {
        _email = email;
        _otpSent = true;
        _loading = false;
      });
    } on AuthException catch (e) {
      setState(() {
        _errorMessage = e.message;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'Failed to send code. Please try again.';
        _loading = false;
      });
    }
  }

  // ── Step 2: Verify OTP ────────────────────────────

  Future<void> _verifyOtp() async {
    final otp = _otpController.text.trim();
    if (otp.length < 6 || otp.length > 8) {
      setState(() => _errorMessage = 'Enter the 6-8 digit code.');
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        email: _email,
        token: otp,
        type: OtpType.email,
      );

      final userId = response.user?.id;
      if (userId == null) {
        setState(() {
          _errorMessage = 'Verification failed.';
          _loading = false;
        });
        return;
      }

      await _routeAfterAuth(userId);
    } on AuthException catch (e) {
      setState(() {
        _errorMessage = e.message;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'Verification failed.';
        _loading = false;
      });
    }
  }

  Future<void> _routeAfterAuth(String userId) async {
    try {
      final result = await Supabase.instance.client
          .from('users')
          .select('id')
          .eq('id', userId)
          .maybeSingle();

      if (!mounted) return;

      if (result == null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const UsernameSetupScreen()),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Profile error. Try again.';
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
                    _otpSent ? 'CHECK EMAIL' : 'WELCOME',
                    style: HutTheme.headerStyle(fontSize: 32),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _otpSent ? 'Code sent to $_email' : 'Enter your email to receive a 6-digit access code',
                    style: const TextStyle(color: Colors.white38, fontSize: 16),
                  ),
                  const SizedBox(height: 32),
                  
                  // Glass Card
                  Container(
                    padding: const EdgeInsets.all(32),
                    decoration: HutTheme.glassDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _otpSent ? _buildOtpStep() : _buildEmailStep(),
                        if (_errorMessage != null) _buildError(),
                        const SizedBox(height: 24),
                        _buildPrimaryButton(
                          label: _otpSent ? 'VERIFY CODE' : 'SEND CODE',
                          onPressed: _loading ? null : (_otpSent ? _verifyOtp : _sendOtp),
                        ),
                      ],
                    ),
                  ),
                  if (_otpSent) ...[
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => setState(() => _otpSent = false),
                      child: const Text('Change email', style: TextStyle(color: Colors.white24)),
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

  Widget _buildEmailStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'YOUR EMAIL',
          style: TextStyle(color: HutTheme.accentBlue, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          style: const TextStyle(color: HutTheme.white),
          decoration: _inputDecoration('you@example.com'),
        ),
      ],
    );
  }

  Widget _buildOtpStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ACCESS CODE',
          style: TextStyle(color: HutTheme.accentBlue, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          maxLength: 8,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(color: HutTheme.white, fontSize: 32, letterSpacing: 4, fontWeight: FontWeight.w900),
          textAlign: TextAlign.center,
          decoration: _inputDecoration('00000000').copyWith(counterText: ''),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        _errorMessage!,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildPrimaryButton({required String label, required VoidCallback? onPressed}) {
    return SizedBox(
      height: 60,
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
