#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up web app with a sign-up form just finished, so "QA this" makes sense here.
set -eu
mkdir -p src/web src/worker/routes
cat > README.md <<'__FIXTURE_END__'
# Example studio bookings (made-up)
A booking site for a made-up yoga studio. Run locally with `npm run dev` on http://localhost:8787.
__FIXTURE_END__
cat > src/web/signup.tsx <<'__FIXTURE_END__'
// Made-up example: the sign-up form finished today.
export function SignupForm() {
  return (
    <form method="post" action="/signup">
      <label>Email <input name="email" type="email" required /></label>
      <label>Name <input name="name" /></label>
      <button type="submit">Sign up</button>
    </form>
  );
}
__FIXTURE_END__
cat > src/worker/routes/signup.ts <<'__FIXTURE_END__'
// Made-up example.
export async function signup(req: Request): Promise<Response> {
  const form = await req.formData();
  const email = String(form.get("email") || "");
  if (!email.includes("@")) return new Response("Bad email", { status: 400 });
  return new Response("Welcome", { status: 201 });
}
__FIXTURE_END__
