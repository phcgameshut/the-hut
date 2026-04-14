import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Daily challenge uses FIXED scoring — no speed bonus.
// Correct answer = 100 points, incorrect = 0 points.
const POINTS_CORRECT = 100;
const POINTS_INCORRECT = 0;

/** Fixed scoring: 100 if correct, 0 if incorrect. time_taken is irrelevant. */
function calculateDailyPoints(isCorrect: boolean): number {
  return isCorrect ? POINTS_CORRECT : POINTS_INCORRECT;
}

serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const authHeader = req.headers.get('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return new Response(JSON.stringify({ error: 'Missing or invalid Authorization header' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const jwt = authHeader.replace('Bearer ', '');

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    { global: { headers: { Authorization: `Bearer ${jwt}` } } },
  );

  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  let body: { question_id: string; selected_answer: string };
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const { question_id, selected_answer } = body;

  if (!question_id || !selected_answer) {
    return new Response(
      JSON.stringify({ error: 'question_id and selected_answer are required' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );
  }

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
  // Fixed scoring — time_taken is NOT used (no speed bonus)
  const pointsAwarded = calculateDailyPoints(isCorrect);

  return new Response(
    JSON.stringify({ is_correct: isCorrect, points_awarded: pointsAwarded }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
