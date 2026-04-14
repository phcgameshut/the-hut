import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const MIN_QUESTIONS = 3;
const MAX_QUESTIONS = 5;

serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Require Authorization header
  const authHeader = req.headers.get('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return new Response(JSON.stringify({ error: 'Missing or invalid Authorization header' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const jwt = authHeader.replace('Bearer ', '');

  // Authenticated client to verify caller identity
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

  // Service-role client for DB operations
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Check if the user has already completed today's daily challenge
  const today = new Date().toISOString().split('T')[0]; // YYYY-MM-DD

  const { data: existing, error: checkError } = await serviceClient
    .from('daily_challenge_completions')
    .select('id')
    .eq('user_id', user.id)
    .eq('challenge_date', today)
    .maybeSingle();

  if (checkError) {
    return new Response(JSON.stringify({ error: 'Database error checking completion' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (existing) {
    return new Response(
      JSON.stringify({ error: 'Daily challenge already completed today' }),
      { status: 409, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Fetch 3-5 random questions from the questions table
  const { data: questions, error: questionsError } = await serviceClient
    .from('questions')
    .select('id, question_text, option_a, option_b, option_c, option_d')
    .limit(50); // fetch a pool, then pick randomly

  if (questionsError) {
    return new Response(JSON.stringify({ error: 'Database error fetching questions' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!questions || questions.length < MIN_QUESTIONS) {
    return new Response(
      JSON.stringify({ error: 'Not enough questions available for daily challenge' }),
      { status: 503, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Shuffle and pick 3-5 questions
  const shuffled = [...questions].sort(() => Math.random() - 0.5);
  const count = MIN_QUESTIONS + Math.floor(Math.random() * (MAX_QUESTIONS - MIN_QUESTIONS + 1));
  const selected = shuffled.slice(0, Math.min(count, shuffled.length));

  return new Response(
    JSON.stringify({ questions: selected, challenge_date: today }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
