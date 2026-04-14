import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Alphanumeric charset: uppercase A-Z and 0-9 (36 chars)
const JOIN_CODE_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const JOIN_CODE_LENGTH = 6;
const MAX_RETRIES = 5;

/** Generates a random 6-character uppercase alphanumeric join code. */
function generateJoinCode(): string {
  const bytes = new Uint8Array(JOIN_CODE_LENGTH);
  crypto.getRandomValues(bytes);
  return Array.from(bytes)
    .map((b) => JOIN_CODE_CHARS[b % JOIN_CODE_CHARS.length])
    .join('');
}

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

  // Parse optional request body
  let questionSetId: string | null = null;
  try {
    const body = await req.json();
    questionSetId = body?.question_set_id ?? null;
  } catch {
    // Body is optional — ignore parse errors
  }

  // Use service-role client for DB operations (bypasses RLS)
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Task 5.2: Collision check — retry up to MAX_RETRIES times
  let joinCode: string | null = null;

  for (let attempt = 0; attempt < MAX_RETRIES; attempt++) {
    const candidate = generateJoinCode();

    // Check if this code is already used by an active (non-ended) session
    const { data: existing, error: lookupError } = await serviceClient
      .from('game_sessions')
      .select('id')
      .eq('join_code', candidate)
      .neq('status', 'ended')
      .maybeSingle();

    if (lookupError) {
      return new Response(JSON.stringify({ error: 'Database error during join code check' }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    if (!existing) {
      // No active session uses this code — it's unique
      joinCode = candidate;
      break;
    }
  }

  if (!joinCode) {
    return new Response(
      JSON.stringify({ error: 'Unable to generate a unique join code after maximum retries' }),
      { status: 500, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Insert new game session row
  const { data: session, error: insertError } = await serviceClient
    .from('game_sessions')
    .insert({
      host_id: user.id,
      join_code: joinCode,
      status: 'lobby',
      current_question_index: -1,
      question_set_id: questionSetId,
    })
    .select('id, join_code')
    .single();

  if (insertError) {
    // Handle race-condition: another session grabbed the same code between check and insert
    if (insertError.code === '23505') {
      return new Response(
        JSON.stringify({ error: 'Join code collision — please retry' }),
        { status: 409, headers: { 'Content-Type': 'application/json' } },
      );
    }
    return new Response(JSON.stringify({ error: 'Failed to create session' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(
    JSON.stringify({ session_id: session.id, join_code: session.join_code }),
    { status: 201, headers: { 'Content-Type': 'application/json' } },
  );
});
