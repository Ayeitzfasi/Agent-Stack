#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p src/worker/routes
cat > src/worker/routes/bookings.ts <<'__FIXTURE_END__'
import { Hono } from 'hono';
import { z } from 'zod';
import { createBooking } from '../services/bookings';
import type { AppEnv } from '../lib';

export const bookings = new Hono<AppEnv>();

const Body = z
  .object({ guestId: z.string().uuid(), startsOn: z.string().date(), endsOn: z.string().date() })
  .refine((b) => b.endsOn > b.startsOn, { message: 'The end date must be after the start date' });

bookings.post('/bookings', async (c) => {
  const input = Body.parse(await c.req.json());
  const booking = await createBooking(c.env.DB, c.get('propertyId'), input);
  return c.json(booking, 201);
});
__FIXTURE_END__
mkdir -p src/worker/services
cat > src/worker/services/bookings.ts <<'__FIXTURE_END__'
import { AppError, newId } from '../lib';

export async function createBooking(db: D1Database, propertyId: string, input: { guestId: string; startsOn: string; endsOn: string }) {
  const id = newId();
  // Checked inside the INSERT so two requests at the same moment cannot both pass a separate read and double-book a night (house data-access rule).
  const res = await db.prepare(
    `INSERT INTO bookings (id, property_id, guest_id, starts_on, ends_on)
     SELECT ?1, ?2, ?3, ?4, ?5
     WHERE NOT EXISTS (SELECT 1 FROM bookings WHERE property_id = ?2 AND starts_on < ?5 AND ends_on > ?4)`
  ).bind(id, propertyId, input.guestId, input.startsOn, input.endsOn).run();
  if (res.meta.changes === 0) throw new AppError(409, 'dates_taken', 'Those dates are already booked or blocked');
  return { id };
}
__FIXTURE_END__
mkdir -p src/worker
cat > src/worker/lib.ts <<'__FIXTURE_END__'
export type AppEnv = { Bindings: { DB: D1Database }; Variables: { propertyId: string } };

export class AppError extends Error {
  constructor(public status: number, public code: string, message: string) { super(message); }
}

export const newId = () => crypto.randomUUID();
__FIXTURE_END__
mkdir -p src/worker
cat > src/worker/index.ts <<'__FIXTURE_END__'
// Route groups: /bookings
import { Hono } from 'hono';
import { ZodError } from 'zod';
import { AppError, type AppEnv } from './lib';
import { bookings } from './routes/bookings';

const app = new Hono<AppEnv>();
app.route('/', bookings);

app.onError((e, c) => {
  if (e instanceof AppError) return c.json({ code: e.code, message: e.message }, e.status as 400 | 409 | 422);
  if (e instanceof ZodError) return c.json({ code: 'bad_input', message: 'Check the dates and try again' }, 422);
  console.error('Unexpected failure', e);
  return c.json({ code: 'server_error', message: 'Something went wrong. Try again in a minute.' }, 500);
});

export default app;
__FIXTURE_END__
mkdir -p migrations
cat > migrations/0001_create_bookings.sql <<'__FIXTURE_END__'
CREATE TABLE bookings (
  id TEXT PRIMARY KEY,
  property_id TEXT NOT NULL,
  guest_id TEXT NOT NULL,
  starts_on TEXT NOT NULL,
  ends_on TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);
__FIXTURE_END__
mkdir -p migrations/undo
cat > migrations/undo/0001_create_bookings.sql <<'__FIXTURE_END__'
DROP TABLE bookings;
__FIXTURE_END__
mkdir -p test
cat > test/bookings.test.ts <<'__FIXTURE_END__'
import { describe, it, expect } from 'vitest';
import app from '../src/worker/index';
import { createBooking } from '../src/worker/services/bookings';
import { env } from './helpers'; // real local D1

describe('bookings', () => {
  it('stores a booking', async () => {
    const b = await createBooking(env.DB, 'p1', { guestId: crypto.randomUUID(), startsOn: '2027-01-10', endsOn: '2027-01-12' });
    expect(b.id).toBeTruthy();
  });
  it('refuses an end date before the start date with a 422', async () => {
    const res = await app.request(
      '/bookings',
      { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ guestId: crypto.randomUUID(), startsOn: '2027-03-10', endsOn: '2027-03-08' }) },
      env
    );
    expect(res.status).toBe(422);
  });
  it('refuses a stay that overlaps another', async () => {
    const g = crypto.randomUUID();
    await createBooking(env.DB, 'p2', { guestId: g, startsOn: '2027-02-01', endsOn: '2027-02-05' });
    await expect(createBooking(env.DB, 'p2', { guestId: g, startsOn: '2027-02-04', endsOn: '2027-02-06' })).rejects.toMatchObject({ code: 'dates_taken' });
  });
});
__FIXTURE_END__
