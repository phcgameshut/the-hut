import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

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

  // Create a user-scoped client to verify the JWT
  const userClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    { global: { headers: { Authorization: `Bearer ${jwt}` } } },
  );

  const { data: { user }, error: authError } = await userClient.auth.getUser();
  if (authError || !user) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Parse request body
  let sessionId: string;
  try {
    const body = await req.json();
    sessionId = body?.session_id;
    if (!sessionId || typeof sessionId !== 'string') {
      return new Response(JSON.stringify({ error: 'session_id is required' }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      });
    }
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Use service-role client for DB operations
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Fetch the session and verify the caller is the host
  const { data: session, error: sessionError } = await serviceClient
    .from('game_sessions')
    .select('id, host_id, status, current_question_index, question_set_id')
    .eq('id', sessionId)
    .maybeSingle();

  if (sessionError) {
    return new Response(JSON.stringify({ error: 'Database error fetching session' }), {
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

  // Host-only guard
  if (session.host_id !== user.id) {
    return new Response(JSON.stringify({ error: 'Forbidden: only the host can advance questions' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (session.status === 'ended') {
    return new Response(JSON.stringify({ error: 'Session has already ended' }), {
      status: 409,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!session.question_set_id) {
    return new Response(JSON.stringify({ error: 'Session has no question set assigned' }), {
      status: 409,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const nextIndex = (session.current_question_index as number) + 1;

  // Fetch the question at nextIndex from question_set_items joined with questions
  const { data: item, error: itemError } = await serviceClient
    .from('question_set_items')
    .select('position, question_id, questions(id, question_text, option_a, option_b, option_c, option_d)')
    .eq('question_set_id', session.question_set_id)
    .eq('position', nextIndex)
    .maybeSingle();

  if (itemError) {
    return new Response(JSON.stringify({ error: 'Database error fetching question' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!item) {
    return new Response(JSON.stringify({ error: 'No more questions in this set' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const question = item.questions as {
    id: string;
    question_text: string;
    option_a: string;
    option_b: string;
    option_c: string;
    option_d: string;
  };

  // Advance current_question_index and set status to 'live' if still in lobby
  const updatePayload: Record<string, unknown> = { current_question_index: nextIndex };
  if (session.status === 'lobby') {
    updatePayload.status = 'live';
  }

  const { error: updateError } = await serviceClient
    .from('game_sessions')
    .update(updatePayload)
    .eq('id', sessionId);

  if (updateError) {
    return new Response(JSON.stringify({ error: 'Failed to advance question index' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Build the broadcast payload — correct_answer is intentionally omitted
  const broadcastPayload = {
    question_index: nextIndex,
    question_id: question.id,
    question_text: question.question_text,
    option_a: question.option_a,
    option_b: question.option_b,
    option_c: question.option_c,
    option_d: question.option_d,
  };

  // Broadcast to the session channel via Supabase Realtime Broadcast
  const broadcastUrl = `${Deno.env.get('SUPABASE_URL')}/realtime/v1/api/broadcast`;
  const broadcastRes = await fetch(broadcastUrl, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`,
      'apikey': Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
    },
    body: JSON.stringify({
      messages: [
        {
          topic: `session:${sessionId}`,
          event: 'next_question',
          payload: broadcastPayload,
        },
      ],
    }),
  });

  if (!broadcastRes.ok) {
    // Log but don't fail — DB state is already updated
    console.error('Broadcast failed:', await broadcastRes.text());
  }

  return new Response(
    JSON.stringify({ success: true, question_index: nextIndex, question_id: question.id }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
