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

  let sessionId: string;
  try {
    const body = await req.json();
    sessionId = body?.session_id;
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!sessionId) {
    return new Response(JSON.stringify({ error: 'session_id is required' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Service-role client for all DB writes
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Task 12.1 — Verify caller is the session's host
  const { data: session, error: sessionError } = await serviceClient
    .from('game_sessions')
    .select('id, host_id, status')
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

  if (session.host_id !== user.id) {
    return new Response(JSON.stringify({ error: 'Forbidden: only the host can end the session' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (session.status === 'ended') {
    return new Response(JSON.stringify({ error: 'Session is already ended' }), {
      status: 409,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Task 12.1 — Set game_sessions.status = 'ended'
  const { error: updateSessionError } = await serviceClient
    .from('game_sessions')
    .update({ status: 'ended' })
    .eq('id', sessionId);

  if (updateSessionError) {
    return new Response(JSON.stringify({ error: 'Failed to end session' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Task 12.1 — Final score aggregation: sum points_awarded from answers per player
  const { data: answerAggregates, error: aggError } = await serviceClient
    .from('answers')
    .select('user_id, points_awarded')
    .eq('session_id', sessionId);

  if (aggError) {
    return new Response(JSON.stringify({ error: 'Failed to aggregate scores' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Compute per-player totals from answers
  const scoreTotals: Record<string, number> = {};
  for (const row of (answerAggregates ?? [])) {
    scoreTotals[row.user_id] = (scoreTotals[row.user_id] ?? 0) + (row.points_awarded ?? 0);
  }

  // Fetch all players in session
  const { data: players, error: playersError } = await serviceClient
    .from('players_in_session')
    .select('id, user_id, score')
    .eq('session_id', sessionId);

  if (playersError) {
    return new Response(JSON.stringify({ error: 'Failed to fetch players' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const playerList = players ?? [];

  // Update players_in_session.score with final aggregated score
  for (const player of playerList) {
    const finalScore = scoreTotals[player.user_id] ?? 0;
    await serviceClient
      .from('players_in_session')
      .update({ score: finalScore })
      .eq('id', player.id);
  }

  // Task 12.2 — Determine winner: max score; tie-break by lowest user_id alphabetically
  let winnerId: string | null = null;
  let maxScore = -1;

  for (const player of playerList) {
    const score = scoreTotals[player.user_id] ?? 0;
    if (
      score > maxScore ||
      (score === maxScore && winnerId !== null && player.user_id < winnerId)
    ) {
      maxScore = score;
      winnerId = player.user_id;
    }
  }

  // Task 12.2 — Increment wins for winner
  if (winnerId) {
    const { error: winsError } = await serviceClient.rpc('increment_user_wins', {
      p_user_id: winnerId,
    });

    if (winsError) {
      // Fallback: manual fetch + update
      const { data: winnerRow } = await serviceClient
        .from('users')
        .select('wins')
        .eq('id', winnerId)
        .maybeSingle();
      if (winnerRow) {
        await serviceClient
          .from('users')
          .update({ wins: (winnerRow.wins as number) + 1 })
          .eq('id', winnerId);
      }
    }
  }

  // Task 12.3 — Increment games_played for ALL participating players
  // Task 12.4 — Add session score to total_points for each player
  for (const player of playerList) {
    const sessionScore = scoreTotals[player.user_id] ?? 0;

    const { error: statsRpcError } = await serviceClient.rpc('increment_player_stats', {
      p_user_id: player.user_id,
      p_points: sessionScore,
    });

    if (statsRpcError) {
      // Fallback: manual fetch + update
      const { data: userRow } = await serviceClient
        .from('users')
        .select('games_played, total_points')
        .eq('id', player.user_id)
        .maybeSingle();
      if (userRow) {
        await serviceClient
          .from('users')
          .update({
            games_played: (userRow.games_played as number) + 1,
            total_points: (userRow.total_points as number) + sessionScore,
          })
          .eq('id', player.user_id);
      }
    }
  }

  // Build final leaderboard (ranked list of players with scores, descending)
  const leaderboard = playerList
    .map((p) => ({
      user_id: p.user_id,
      score: scoreTotals[p.user_id] ?? 0,
      is_winner: p.user_id === winnerId,
    }))
    .sort((a, b) => {
      if (b.score !== a.score) return b.score - a.score;
      return a.user_id < b.user_id ? -1 : 1;
    })
    .map((p, i) => ({ ...p, rank: i + 1 }));

  return new Response(
    JSON.stringify({ success: true, winner_id: winnerId, leaderboard }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
