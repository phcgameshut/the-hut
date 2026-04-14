import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../design_system.dart';
import 'leaderboard_screen.dart';
import '../services/reconnection_service.dart';

class GameScreen extends StatefulWidget {
  final String sessionId;
  final bool isHost;

  const GameScreen({super.key, required this.sessionId, this.isHost = false});

  static const int bufferSeconds = 1;
  static const int timerSeconds = 15;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Map<String, dynamic>? _currentQuestion;
  String? _selectedAnswer;
  bool _answersLocked = false;
  bool _inBuffer = false;

  int _secondsRemaining = GameScreen.timerSeconds;
  Timer? _bufferTimer;
  Timer? _countdownTimer;

  DateTime? _countdownStartedAt;
  RealtimeChannel? _channel;

  final ReconnectionService _reconnectionService = ReconnectionService();

  @override
  void initState() {
    super.initState();
    _subscribeToChannel();
  }

  @override
  void dispose() {
    _bufferTimer?.cancel();
    _countdownTimer?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }

  void _subscribeToChannel() {
    _channel = Supabase.instance.client
        .channel('session:${widget.sessionId}')
        .onBroadcast(
          event: 'next_question',
          callback: (payload) {
            if (mounted) _onQuestionReceived(payload);
          },
        )
        .onBroadcast(
          event: 'round_end',
          callback: (payload) {
            if (mounted && !widget.isHost) {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => LeaderboardScreen(
                    sessionId: widget.sessionId,
                    isHost: false,
                  ),
                ),
              );
            }
          },
        )
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.channelError && mounted) {
            _handleReconnect();
          }
        });
  }

  Future<void> _handleReconnect() async {
    try {
      final result = await _reconnectionService.reconnect(
        widget.sessionId,
        onChannelReady: (newChannel) {
          _channel?.unsubscribe();
          _channel = newChannel;
          _channel!
              .onBroadcast(event: 'next_question', callback: (payload) {
                if (mounted) _onQuestionReceived(payload);
              })
              .onBroadcast(event: 'round_end', callback: (payload) {
                if (mounted && !widget.isHost) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => LeaderboardScreen(sessionId: widget.sessionId, isHost: false),
                    ),
                  );
                }
              });
        },
      );

      if (!mounted) return;

      if (result.sessionStatus == 'ended') {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => LeaderboardScreen(sessionId: widget.sessionId, isHost: widget.isHost)),
        );
        return;
      }

      if (result.currentQuestion != null) {
        _bufferTimer?.cancel();
        _countdownTimer?.cancel();
        final remaining = result.estimatedTimeRemaining ?? GameScreen.timerSeconds;
        setState(() {
          _currentQuestion = result.currentQuestion;
          _selectedAnswer = null;
          _answersLocked = remaining <= 0;
          _inBuffer = false;
          _secondsRemaining = remaining;
        });
        if (remaining > 0) {
          _countdownStartedAt = DateTime.now().subtract(Duration(seconds: GameScreen.timerSeconds - remaining));
          _startCountdown();
        }
      }
    } catch (_) {}
  }

  void _onQuestionReceived(Map<String, dynamic> payload) {
    _bufferTimer?.cancel();
    _countdownTimer?.cancel();

    setState(() {
      _currentQuestion = payload;
      _selectedAnswer = null;
      _answersLocked = false;
      _inBuffer = true;
      _secondsRemaining = GameScreen.timerSeconds;
    });

    _bufferTimer = Timer(const Duration(seconds: GameScreen.bufferSeconds), _startCountdown);
  }

  void _startCountdown() {
    if (!mounted) return;
    _countdownStartedAt = DateTime.now();
    setState(() => _inBuffer = false);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_secondsRemaining > 0) _secondsRemaining--;
        if (_secondsRemaining == 0) {
          _answersLocked = true;
          timer.cancel();
          _onRoundEnd();
        }
      });
    });
  }

  Future<void> _onRoundEnd() async {
    if (!mounted) return;
    if (widget.isHost) {
      try {
        await _channel?.sendBroadcastMessage(event: 'round_end', payload: {'session_id': widget.sessionId});
      } catch (_) {}
    }
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => LeaderboardScreen(sessionId: widget.sessionId, isHost: widget.isHost)),
      );
    }
  }

  void _selectAnswer(String label) {
    if (_answersLocked || _selectedAnswer != null || _inBuffer) return;
    setState(() => _selectedAnswer = label);
    _submitAnswer(label);
  }

  Future<void> _submitAnswer(String selectedAnswer) async {
    final q = _currentQuestion;
    if (q == null) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final questionId = q['question_id'] as String?;
    if (questionId == null) return;

    final startedAt = _countdownStartedAt;
    final timeTaken = startedAt != null ? DateTime.now().difference(startedAt).inMilliseconds / 1000.0 : 0.0;
    final clampedTimeTaken = timeTaken.clamp(0.0, 15.0);

    try {
      await Supabase.instance.client.from('answers').insert({
        'session_id': widget.sessionId,
        'user_id': user.id,
        'question_id': questionId,
        'selected_answer': selectedAnswer,
        'time_taken': clampedTimeTaken,
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HutBackground(
        child: SafeArea(
          child: _currentQuestion == null ? _buildWaiting() : _buildQuestionLayout(),
        ),
      ),
    );
  }

  Widget _buildWaiting() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, color: HutTheme.accentBlue, size: 64),
          const SizedBox(height: 24),
          Text('SYNCING...', style: HutTheme.headerStyle(fontSize: 48)),
          const SizedBox(height: 12),
          const Text('Waiting for the host to push a question', style: TextStyle(color: Colors.white24, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildQuestionLayout() {
    final q = _currentQuestion!;
    final options = {
      'A': q['option_a'] as String? ?? '',
      'B': q['option_b'] as String? ?? '',
      'C': q['option_c'] as String? ?? '',
      'D': q['option_d'] as String? ?? '',
    };

    return Column(
      children: [
        // Top Information Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Row(
            children: [
              _buildStatChip(Icons.numbers_rounded, 'Q#${q['question_id']?.toString().substring(0, 4)}'),
              const Spacer(),
              _buildTimerCircle(),
            ],
          ),
        ),

        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                // Question Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(32),
                  decoration: HutTheme.glassDecoration(),
                  child: Text(
                    q['question_text'] as String? ?? '',
                    style: const TextStyle(color: HutTheme.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.3),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 32),

                // Answer Options
                ...options.entries.map((entry) => _buildOptionButton(entry.key, entry.value)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white38, size: 16),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1)),
        ],
      ),
    );
  }

  Widget _buildTimerCircle() {
    final isWarning = _secondsRemaining <= 5 && !_answersLocked;
    final color = _answersLocked ? Colors.redAccent : (isWarning ? Colors.orangeAccent : HutTheme.accentBlue);
    
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withOpacity(0.1),
        border: Border.all(color: color.withOpacity(0.3), width: 3),
      ),
      child: Center(
        child: Text(
          _inBuffer ? '...' : '$_secondsRemaining',
          style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  Widget _buildOptionButton(String label, String text) {
    final isSelected = _selectedAnswer == label;
    final isDisabled = _answersLocked || _inBuffer;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: isDisabled ? null : () => _selectAnswer(label),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          decoration: BoxDecoration(
            color: isSelected ? HutTheme.accentBlue : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: isSelected ? HutTheme.accentBlue : Colors.white10, width: 2),
            boxShadow: isSelected ? [BoxShadow(color: HutTheme.accentBlue.withOpacity(0.3), blurRadius: 20, spreadRadius: 2)] : [],
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white24 : Colors.white.withOpacity(0.05),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(label, style: TextStyle(color: isSelected ? HutTheme.white : Colors.white38, fontSize: 18, fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Text(text, style: TextStyle(color: isSelected ? HutTheme.white : Colors.white70, fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              if (isSelected) const Icon(Icons.check_circle_rounded, color: HutTheme.white, size: 24),
            ],
          ),
        ),
      ),
    );
  }
}
