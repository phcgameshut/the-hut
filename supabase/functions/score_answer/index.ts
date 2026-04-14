import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Scoring formula:
//   points_awarded = is_correct ? 100 + floor((15.0 - time_taken) / 15.0 * 50) : 0
// Range for correct answers: [100, 150] inclusive.

const MAX_TIME = 15.0;

function calculatePoints(isCorrect: boolean, timeTaken: number): number {
  if (!isCorrect) return 0;
  const clamped = Math.max(0, Math.min(MAX_TIME, timeTaken));
  return 100 + Math.floor(((MAX_TIME - clamped) / MAX_TIME) * 50);
}

serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Parse request body
  let body: {
    session_id: string;
    user_id: string;
    question_id: string;
    selected_answer: string;
    time_taken: number;
  };

  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const { session_id, user_id, question_id, selected_answer, time_taken } = body;

  // Validate required fields
  if (!session_id || !user_id || !question_id || !selected_answer) {
    return new Response(
      JSON.stringify({ error: 'session_id, user_id, question_id, and selected_answer are required' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Task 10.4 — Reject submissions where time_taken > 15.0 seconds
  if (typeof time_taken !== 'number' || time_taken > MAX_TIME) {
    return new Response(
      JSON.stringify({ error: 'Answer window has closed: time_taken exceeds 15.0 seconds' }),
      { status: 410, headers: { 'Content-Type': 'application/json' } },
    );
  }

  if (time_taken < 0) {
    return new Response(
      JSON.stringify({ error: 'time_taken must be non-negative' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Use service-role client for all DB operations (scoring is authoritative)
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Look up the correct_answer for the question
  const { data: question, error: questionError } = await serviceClient
    .from('questions')
    .select('correct_answer')
    .eq('id', question_id)
    .maybeSingle();

  if (questionError) {
    return new Response(JSON.stringify({ error: 'Database error fetching question' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!question) {
    return new Response(JSON.stringify({ error: 'Question not found' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const isCorrect = question.correct_answer === selected_answer;
  const pointsAwarded = calculatePoints(isCorrect, time_taken);

  // Update the answers row with is_correct and points_awarded
  const { error: updateAnswerError } = await serviceClient
    .from('answers')
    .update({ is_correct: isCorrect, points_awarded: pointsAwarded })
    .eq('session_id', session_id)
    .eq('user_id', user_id)
    .eq('question_id', question_id);

  if (updateAnswerError) {
    return new Response(JSON.stringify({ error: 'Failed to update answer record' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Update players_in_session.score += points_awarded
  if (pointsAwarded > 0) {
    // Fetch current score first, then increment (Supabase JS v2 doesn't support
    // server-side increment directly without RPC, so we use a raw RPC call).
    const { error: rpcError } = await serviceClient.rpc('increment_player_score', {
      p_session_id: session_id,
      p_user_id: user_id,
      p_points: pointsAwarded,
    });

    if (rpcError) {
      // Fallback: fetch and update manually
      const { data: playerRow, error: fetchError } = await serviceClient
        .from('players_in_session')
        .select('score')
        .eq('session_id', session_id)
        .eq('user_id', user_id)
        .maybeSingle();

      if (!fetchError && playerRow) {
        await serviceClient
          .from('players_in_session')
          .update({ score: (playerRow.score as number) + pointsAwarded })
          .eq('session_id', session_id)
          .eq('user_id', user_id);
      }
    }
  }

  return new Response(
    JSON.stringify({ success: true, is_correct: isCorrect, points_awarded: pointsAwarded }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
