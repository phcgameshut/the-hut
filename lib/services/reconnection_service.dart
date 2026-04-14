import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ── ReconnectResult ───────────────────────────────────────────────────────────

/// The result returned by [ReconnectionService.reconnect].
class ReconnectResult {
  /// Current status of the game session: 'lobby', 'live', or 'ended'.
  final String sessionStatus;

  /// The current question payload (same shape as the Broadcast `next_question`
  /// event), or null if no question is in progress.
  final Map<String, dynamic>? currentQuestion;

  /// Estimated seconds remaining on the current question's timer, or null if
  /// no question is in progress.
  final int? estimatedTimeRemaining;

  const ReconnectResult({
    required this.sessionStatus,
    this.currentQuestion,
    this.estimatedTimeRemaining,
  });
}

// ── ReconnectionService ───────────────────────────────────────────────────────

/// Handles client-side reconnection to a live game session.
///
/// On reconnect the client must:
///   1. Re-subscribe to the Supabase Realtime Broadcast channel for the session.
///   2. Fetch the current session state (status, current_question_index) from DB.
///   3. If a question is in progress, fetch the question and estimate remaining time.
///
/// Task 15.3 — DB is authoritative for answers:
///   Players who disconnect mid-question do NOT lose their submitted answer.
///   The `answers` table unique constraint on (session_id, user_id, question_id)
///   preserves the first answer across disconnects. This service intentionally
///   does NOT re-submit answers on reconnect.
///
/// Requirements: 15.1, 15.2, 15.3
class ReconnectionService {
  final SupabaseClient _client;

  static const int _totalQuestionSeconds = 15;

  ReconnectionService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  /// Reconnects the client to [sessionId].
  ///
  /// 1. Re-subscribes to the Realtime Broadcast channel `session:<sessionId>`.
  /// 2. Fetches current session state from `game_sessions`.
  /// 3. If live with a question in progress, fetches the question and estimates
  ///    remaining time.
  Future<ReconnectResult> reconnect(
    String sessionId, {
    void Function(RealtimeChannel channel)? onChannelReady,
  }) async {
    // Step 1 — Re-subscribe (task 15.1)
    final channel = _client.channel('session:$sessionId').subscribe();
    onChannelReady?.call(channel);

    // Step 2 — Fetch session state (task 15.1)
    final sessionRow = await _fetchSessionState(sessionId);
    if (sessionRow == null) {
      return const ReconnectResult(sessionStatus: 'ended');
    }

    final status = sessionRow['status'] as String? ?? 'ended';
    final questionIndex = sessionRow['current_question_index'] as int? ?? -1;
    final questionSetId = sessionRow['question_set_id'] as String?;

    // Step 3 — Restore in-progress question (task 15.2)
    if (status == 'live' && questionIndex >= 0 && questionSetId != null) {
      final questionData = await _fetchCurrentQuestion(
        questionSetId: questionSetId,
        questionIndex: questionIndex,
      );

      if (questionData != null) {
        final broadcastTime = await _estimateBroadcastTime(
          sessionId: sessionId,
          questionId: questionData['id'] as String,
        );

        final remaining = broadcastTime != null
            ? estimateTimeRemaining(broadcastTime, _totalQuestionSeconds)
            : _totalQuestionSeconds;

        return ReconnectResult(
          sessionStatus: status,
          currentQuestion: questionData,
          estimatedTimeRemaining: remaining,
        );
      }
    }

    return ReconnectResult(sessionStatus: status);
  }

  /// Calculates estimated seconds remaining on a question timer.
  int estimateTimeRemaining(DateTime questionBroadcastTime, int totalSeconds) {
    final elapsed = DateTime.now().difference(questionBroadcastTime).inSeconds;
    return (totalSeconds - elapsed).clamp(0, totalSeconds);
  }

  Future<Map<String, dynamic>?> _fetchSessionState(String sessionId) async {
    try {
      final rows = await _client
          .from('game_sessions')
          .select('status, current_question_index, question_set_id')
          .eq('id', sessionId)
          .limit(1);
      if (rows is List && rows.isNotEmpty) {
        return rows.first as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('ReconnectionService: failed to fetch session state: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetchCurrentQuestion({
    required String questionSetId,
    required int questionIndex,
  }) async {
    try {
      final rows = await _client
          .from('question_set_items')
          .select('questions(id, question_text, option_a, option_b, option_c, option_d)')
          .eq('question_set_id', questionSetId)
          .eq('position', questionIndex)
          .limit(1);
      if (rows is List && rows.isNotEmpty) {
        return (rows.first as Map<String, dynamic>)['questions'] as Map<String, dynamic>?;
      }
      return null;
    } catch (e) {
      debugPrint('ReconnectionService: failed to fetch current question: $e');
      return null;
    }
  }

  Future<DateTime?> _estimateBroadcastTime({
    required String sessionId,
    required String questionId,
  }) async {
    try {
      final rows = await _client
          .from('answers')
          .select('submitted_at')
          .eq('session_id', sessionId)
          .eq('question_id', questionId)
          .order('submitted_at', ascending: true)
          .limit(1);
      if (rows is List && rows.isNotEmpty) {
        final submittedAt = (rows.first as Map<String, dynamic>)['submitted_at'];
        if (submittedAt is String) return DateTime.tryParse(submittedAt);
      }
      return null;
    } catch (e) {
      debugPrint('ReconnectionService: failed to estimate broadcast time: $e');
      return null;
    }
  }
}
