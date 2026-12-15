#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example Portal (made-up repo)
Stack: Next.js 15, app router, TypeScript, PostgreSQL with Drizzle. Chosen by the team in 2025.
- API routes live in app/api/<name>/route.ts.
- Queries live in lib/db/<name>.ts. There is no services folder.
- Files are kebab-case.
- Tests: Vitest in tests/.
__FIXTURE_END__
mkdir -p app/api/guests
cat > app/api/guests/route.ts <<'__FIXTURE_END__'
export async function GET() { return Response.json([]); }
__FIXTURE_END__
mkdir -p lib/db
cat > lib/db/guests.ts <<'__FIXTURE_END__'
export async function listGuests() { return []; }
__FIXTURE_END__
