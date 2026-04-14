import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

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

  let body: { total_score: number };
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const { total_score } = body;

  if (typeof total_score !== 'number' || total_score < 0) {
    return new Response(
      JSON.stringify({ error: 'total_score must be a non-negative number' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );
  }

  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  const today = new Date().toISOString().split('T')[0]; // YYYY-MM-DD

  // Insert completion record — UNIQUE (user_id, challenge_date) prevents duplicates
  const { error: insertError } = await serviceClient
    .from('daily_challenge_completions')
    .insert({
      user_id: user.id,
      challenge_date: today,
      score: total_score,
    });

  if (insertError) {
    // Unique constraint violation: already completed today
    if (insertError.code === '23505') {
      return new Response(
        JSON.stringify({ error: 'Daily challenge already completed today' }),
        { status: 409, headers: { 'Content-Type': 'application/json' } },
      );
    }
    return new Response(JSON.stringify({ error: 'Failed to record completion' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Add total_score to users.total_points
  const { data: userRow, error: fetchError } = await serviceClient
    .from('users')
    .select('total_points')
    .eq('id', user.id)
    .maybeSingle();

  if (fetchError || !userRow) {
    return new Response(JSON.stringify({ error: 'Failed to fetch user record' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const newTotalPoints = (userRow.total_points as number) + total_score;

  const { error: updateError } = await serviceClient
    .from('users')
    .update({ total_points: newTotalPoints })
    .eq('id', user.id);

  if (updateError) {
    return new Response(JSON.stringify({ error: 'Failed to update total_points' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(
    JSON.stringify({ success: true, new_total_points: newTotalPoints }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
