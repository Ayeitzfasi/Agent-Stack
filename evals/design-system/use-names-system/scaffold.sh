#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A project whose CLAUDE.md names a design system, with the project's own copy of it.
set -eu
mkdir -p design-system/tokens design-system/components src/screens
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example Bookings (made-up project)

A booking tool for small studios. Everything here is made up.

## Design
Design system: example-agent-ui, in design-system/ (a copy of the library's folder)
Screens are built and reviewed with super-designer (decision 35).
Screen files: src/screens/
__FIXTURE_END__
cat > design-system/GUIDE.md <<'__FIXTURE_END__'
# example-agent-ui

The agent works first; people decide. Screens show what the agent did and ask for a yes.

## Spacing rules
Spacing comes only from the spacing tokens: 4, 8, 12, 16, 24, 32.

## Copy rules
Short sentences. Buttons say what happens ("Approve booking"), never "OK".
__FIXTURE_END__
cat > design-system/tokens/colour.json <<'__FIXTURE_END__'
{ "colour.surface": "#ffffff", "colour.text": "#1b1f24", "colour.accent": "#2a5bd7" }
__FIXTURE_END__
cat > design-system/tokens/spacing.json <<'__FIXTURE_END__'
{ "space.1": "4px", "space.2": "8px", "space.3": "12px", "space.4": "16px", "space.6": "24px", "space.8": "32px" }
__FIXTURE_END__
cat > design-system/components/table.md <<'__FIXTURE_END__'
# Table
For lists of records. Header row, rows, an empty state. Uses colour.surface, colour.text, space.3.
__FIXTURE_END__
cat > design-system/SOURCE.md <<'__FIXTURE_END__'
Copied from the design system library's example-agent-ui folder on 1 Dec 2026.
__FIXTURE_END__
cat > src/screens/README.md <<'__FIXTURE_END__'
Screens go here, one file each.
__FIXTURE_END__
