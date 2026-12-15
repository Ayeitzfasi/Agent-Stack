#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up app with a feature idea written down, so "plan this feature" makes sense
# here. It is an idea, not a PRD, and nobody asked whether it is ready.
set -eu
mkdir -p docs/ideas src/worker/services
cat > docs/ideas/class-reminders.md <<'__FIXTURE_END__'
# Idea: class reminders (made-up)
Send each booked member a reminder the evening before their class, with the time and the room. Members can turn reminders off in their settings.
__FIXTURE_END__
cat > src/worker/services/bookings.ts <<'__FIXTURE_END__'
// Made-up example: the existing booking service.
export async function bookingsFor(db: D1Database, classId: string) {
  return db.prepare("SELECT member_id FROM bookings WHERE class_id = ?").bind(classId).all();
}
__FIXTURE_END__
