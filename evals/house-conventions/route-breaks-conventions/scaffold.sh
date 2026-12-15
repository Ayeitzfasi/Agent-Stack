#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p src/worker/routes
cat > src/worker/routes/bookings.ts <<'__FIXTURE_END__'
import { Hono } from 'hono';

export const bookings = new Hono();

bookings.post('/bookings', async (c) => {
  const body = await c.req.json();
  console.log('new booking', JSON.stringify(body));
  try {
    await c.env.DB.prepare(
      "INSERT INTO bookings (guest_name, phone, starts_on) VALUES ('" + body.name + "', '" + body.phone + "', '" + body.start + "')"
    ).run();
    return c.json({ ok: true });
  } catch (e) {
    return c.json({ error: String(e) }, 500);
  }
});
__FIXTURE_END__
