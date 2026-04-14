import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Daily Challenge screen — solo mode, no timer, fixed scoring.
///
/// Shows 3-5 questions one at a time with A/B/C/D multiple-choice buttons.
/// After each answer, shows correct/incorrect feedback.
/// On completion, shows total score and a "Back to Home" button.
///
/// Requirements: 14.1, 14.2, 14.3, 14.4, 14.5
class DailyChallengeScreen extends StatefulWidget {
  const DailyChallengeScreen({super.key});

  static const Color deepBlue = Color(0xFF0B1F3B);
  static const Color white = Color(0xFFFFFFFF);

  @override
  State<DailyChallengeScreen> createState() => _DailyChallengeScreenState();
}

class _DailyChallengeScreenState extends State<DailyChallengeScreen> {
  // ── State ──────────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _questions = [];
  int _currentIndex = 0;
  String? _selectedAnswer;
  bool _answered = false;
  bool? _isCorrect;
  int _totalScore = 0;
  bool _completed = false;
  bool _loading = true;
  String? _errorMessage;

  // Per-question points awarded (for display)
  int _lastPointsAwarded = 0;

  @override
  void initState() {
    super.initState();
    _startChallenge();
  }

  // ── API calls ──────────────────────────────────────────────────────────────

  Future<void> _startChallenge() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        setState(() {
          _errorMessage = 'Not authenticated. Please log in.';
          _loading = false;
        });
        return;
      }

      final response = await Supabase.instance.client.functions.invoke(
        'start_daily_challenge',
        method: HttpMethod.post,
      );

      if (response.status == 409) {
        setState(() {
          _errorMessage = 'You have already completed today\'s daily challenge. Come back tomorrow!';
          _loading = false;
        });
        return;
      }

      if (response.status != 200) {
        final data = response.data as Map<String, dynamic>?;
        setState(() {
          _errorMessage = data?['error'] as String? ?? 'Failed to start daily challenge.';
          _loading = false;
        });
        return;
      }

      final data = response.data as Map<String, dynamic>;
      final questions = (data['questions'] as List<dynamic>)
          .cast<Map<String, dynamic>>();

      setState(() {
        _questions = questions;
        _currentIndex = 0;
        _totalScore = 0;
        _completed = false;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'An error occurred. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> _submitAnswer(String selectedAnswer) async {
    if (_answered) return;

    setState(() {
      _selectedAnswer = selectedAnswer;
      _answered = true;
    });

    try {
      final question = _questions[_currentIndex];
      final response = await Supabase.instance.client.functions.invoke(
        'submit_daily_answer',
        method: HttpMethod.post,
        body: {
          'question_id': question['id'],
          'selected_answer': selectedAnswer,
        },
      );

      if (response.status == 200) {
        final data = response.data as Map<String, dynamic>;
        final isCorrect = data['is_correct'] as bool;
        final pointsAwarded = data['points_awarded'] as int;

        setState(() {
          _isCorrect = isCorrect;
          _lastPointsAwarded = pointsAwarded;
          _totalScore += pointsAwarded;
        });
      }
    } catch (e) {
      debugPrint('submit_daily_answer error: $e');
    }
  }

  Future<void> _nextQuestion() async {
    if (_currentIndex + 1 >= _questions.length) {
      await _completeChallenge();
    } else {
      setState(() {
        _currentIndex++;
        _selectedAnswer = null;
        _answered = false;
        _isCorrect = null;
        _lastPointsAwarded = 0;
      });
    }
  }

  Future<void> _completeChallenge() async {
    try {
      await Supabase.instance.client.functions.invoke(
        'complete_daily_challenge',
        method: HttpMethod.post,
        body: {'total_score': _totalScore},
      );
    } catch (e) {
      debugPrint('complete_daily_challenge error: $e');
    }

    setState(() => _completed = true);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DailyChallengeScreen.deepBlue,
      appBar: AppBar(
        backgroundColor: DailyChallengeScreen.deepBlue,
        foregroundColor: DailyChallengeScreen.white,
        elevation: 0,
        title: const Text('Daily Challenge'),
      ),
      body: SafeArea(
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: DailyChallengeScreen.white),
      );
    }

    if (_errorMessage != null) {
      return _buildError();
    }

    if (_completed) {
      return _buildCompletion();
    }

    if (_questions.isEmpty) {
      return _buildError();
    }

    return _buildQuestion();
  }

  // ── Error state ────────────────────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline, color: DailyChallengeScreen.white, size: 48),
            const SizedBox(height: 16),
            Text(
              _errorMessage ?? 'Something went wrong.',
              style: const TextStyle(
                color: DailyChallengeScreen.white,
                fontSize: 18,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: DailyChallengeScreen.white,
                foregroundColor: DailyChallengeScreen.deepBlue,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Back to Home', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // ── Completion screen ──────────────────────────────────────────────────────

  Widget _buildCompletion() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.emoji_events, color: Colors.amber, size: 72),
            const SizedBox(height: 24),
            const Text(
              'Challenge Complete!',
              style: TextStyle(
                color: DailyChallengeScreen.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Your score: $_totalScore pts',
              style: const TextStyle(
                color: DailyChallengeScreen.white,
                fontSize: 22,
              ),
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: DailyChallengeScreen.white,
                foregroundColor: DailyChallengeScreen.deepBlue,
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'Back to Home',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Question layout ────────────────────────────────────────────────────────

  Widget _buildQuestion() {
    final q = _questions[_currentIndex];
    final questionText = q['question_text'] as String? ?? '';
    final options = {
      'A': q['option_a'] as String? ?? '',
      'B': q['option_b'] as String? ?? '',
      'C': q['option_c'] as String? ?? '',
      'D': q['option_d'] as String? ?? '',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Progress indicator
          Text(
            'Question ${_currentIndex + 1} of ${_questions.length}',
            style: const TextStyle(color: Colors.white54, fontSize: 14),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // Question text
          Text(
            questionText,
            style: const TextStyle(
              color: DailyChallengeScreen.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Answer options
          ...options.entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _buildOptionButton(entry.key, entry.value),
            ),
          ),

          // Feedback + Next button (shown after answering)
          if (_answered) ...[
            const SizedBox(height: 8),
            _buildFeedback(),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _nextQuestion,
              style: ElevatedButton.styleFrom(
                backgroundColor: DailyChallengeScreen.white,
                foregroundColor: DailyChallengeScreen.deepBlue,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                _currentIndex + 1 >= _questions.length ? 'Finish' : 'Next Question',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Feedback banner ────────────────────────────────────────────────────────

  Widget _buildFeedback() {
    final correct = _isCorrect ?? false;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: correct ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: correct ? Colors.greenAccent : Colors.redAccent,
        ),
      ),
      child: Row(
        children: [
          Icon(
            correct ? Icons.check_circle : Icons.cancel,
            color: correct ? Colors.greenAccent : Colors.redAccent,
          ),
          const SizedBox(width: 10),
          Text(
            correct
                ? 'Correct! +$_lastPointsAwarded pts'
                : 'Incorrect. 0 pts',
            style: TextStyle(
              color: correct ? Colors.greenAccent : Colors.redAccent,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  // ── Option button ──────────────────────────────────────────────────────────

  Widget _buildOptionButton(String label, String text) {
    final isSelected = _selectedAnswer == label;
    final isDisabled = _answered;

    Color bgColor;
    if (isSelected) {
      bgColor = Colors.white24;
    } else if (isDisabled) {
      bgColor = Colors.white10;
    } else {
      bgColor = Colors.white12;
    }

    return GestureDetector(
      onTap: isDisabled ? null : () => _submitAnswer(label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? DailyChallengeScreen.white
                : isDisabled
                    ? Colors.white24
                    : Colors.white38,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isDisabled ? Colors.white24 : DailyChallengeScreen.white,
                shape: BoxShape.circle,
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: isDisabled ? Colors.white54 : DailyChallengeScreen.deepBlue,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: isDisabled ? Colors.white54 : DailyChallengeScreen.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: DailyChallengeScreen.white, size: 22),
          ],
        ),
      ),
    );
  }
}
