import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const MAX_PLAYERS = 300;

serve(async (req: Request) => {
  // Only accept POST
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

  // Create a Supabase client scoped to the authenticated user
  const supabase = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    { global: { headers: { Authorization: `Bearer ${jwt}` } } },
  );

  // Verify the JWT and get the authenticated user
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Parse request body
  let joinCode: string;
  try {
    const body = await req.json();
    joinCode = body?.join_code;
    if (!joinCode || typeof joinCode !== 'string') {
      return new Response(JSON.stringify({ error: 'join_code is required' }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    joinCode = joinCode.toUpperCase().trim();
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Use service-role client for DB operations (bypasses RLS)
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Look up active session by join_code (status = 'lobby')
  const { data: session, error: sessionError } = await serviceClient
    .from('game_sessions')
    .select('id, join_code, status')
    .eq('join_code', joinCode)
    .eq('status', 'lobby')
    .maybeSingle();

  if (sessionError) {
    return new Response(JSON.stringify({ error: 'Database error looking up session' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!session) {
    return new Response(JSON.stringify({ error: 'Session not found' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const sessionId = session.id;

  // Check if player is already in the session (handle duplicate join gracefully)
  const { data: existing, error: existingError } = await serviceClient
    .from('players_in_session')
    .select('id')
    .eq('session_id', sessionId)
    .eq('user_id', user.id)
    .maybeSingle();

  if (existingError) {
    return new Response(JSON.stringify({ error: 'Database error checking existing player' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (existing) {
    // Player already joined — return 200 with current state
    const { count } = await serviceClient
      .from('players_in_session')
      .select('id', { count: 'exact', head: true })
      .eq('session_id', sessionId);

    return new Response(
      JSON.stringify({ session_id: sessionId, join_code: joinCode, player_count: count ?? 0 }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Count current players in session
  const { count: playerCount, error: countError } = await serviceClient
    .from('players_in_session')
    .select('id', { count: 'exact', head: true })
    .eq('session_id', sessionId);

  if (countError) {
    return new Response(JSON.stringify({ error: 'Database error counting players' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if ((playerCount ?? 0) >= MAX_PLAYERS) {
    return new Response(JSON.stringify({ error: 'Session is full' }), {
      status: 429,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Insert player into session (Task 6.1)
  // joined_at serves as the participation record timestamp (Task 7.2)
  const { error: insertError } = await serviceClient
    .from('players_in_session')
    .insert({
      session_id: sessionId,
      user_id: user.id,
      score: 0,
    });

  if (insertError) {
    // Handle race-condition duplicate insert
    if (insertError.code === '23505') {
      const { count } = await serviceClient
        .from('players_in_session')
        .select('id', { count: 'exact', head: true })
        .eq('session_id', sessionId);

      return new Response(
        JSON.stringify({ session_id: sessionId, join_code: joinCode, player_count: count ?? 0 }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    }
    return new Response(JSON.stringify({ error: 'Failed to join session' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Task 7.1: Increment attendance_count on the users table
  // Use a read-then-write to safely increment the counter
  const { data: userData } = await serviceClient
    .from('users')
    .select('attendance_count')
    .eq('id', user.id)
    .single();

  if (userData) {
    await serviceClient
      .from('users')
      .update({ attendance_count: (userData.attendance_count as number) + 1 })
      .eq('id', user.id);
  }

  // Get updated player count
  const { count: newCount } = await serviceClient
    .from('players_in_session')
    .select('id', { count: 'exact', head: true })
    .eq('session_id', sessionId);

  return new Response(
    JSON.stringify({ session_id: sessionId, join_code: joinCode, player_count: newCount ?? 0 }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
