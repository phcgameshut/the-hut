import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const USERNAME_REGEX = /^[a-zA-Z0-9_]{3,20}$/;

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
  let body: { username?: string; avatar?: string };
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const { username, avatar } = body;

  // Validate username presence
  if (!username || typeof username !== 'string') {
    return new Response(JSON.stringify({ error: 'username is required' }), {
      status: 422,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Validate username format: 3–20 chars, alphanumeric + underscore only
  if (!USERNAME_REGEX.test(username)) {
    return new Response(
      JSON.stringify({
        error: 'Username must be 3–20 characters and contain only letters, numbers, and underscores',
      }),
      { status: 422, headers: { 'Content-Type': 'application/json' } },
    );
  }

  // Use service-role client for DB operations (bypasses RLS for uniqueness check + insert)
  const serviceClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Check username uniqueness
  const { data: existing, error: lookupError } = await serviceClient
    .from('users')
    .select('id')
    .eq('username', username)
    .maybeSingle();

  if (lookupError) {
    return new Response(JSON.stringify({ error: 'Database error during uniqueness check' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (existing) {
    return new Response(JSON.stringify({ error: 'Username already taken' }), {
      status: 409,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Resolve phone from auth user metadata
  const phone: string = user.phone ?? '';

  // Insert new user row
  const { error: insertError } = await serviceClient.from('users').insert({
    id: user.id,
    phone,
    username,
    avatar: avatar ?? 'default',
  });

  if (insertError) {
    // Handle race-condition uniqueness violation from DB constraint
    if (insertError.code === '23505') {
      return new Response(JSON.stringify({ error: 'Username already taken' }), {
        status: 409,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    return new Response(JSON.stringify({ error: 'Failed to create user profile' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify({ message: 'User registered successfully' }), {
    status: 201,
    headers: { 'Content-Type': 'application/json' },
  });
});
