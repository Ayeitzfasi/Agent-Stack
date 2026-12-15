#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A project with tokens and components in app/ui, and no profile: design_library is not set.
set -eu
mkdir -p app/ui/components
cat > app/ui/tokens.css <<'__FIXTURE_END__'
:root {
  --colour-surface: #fafafa;
  --colour-text: #20242a;
  --colour-accent: #3a6ee8;
  --space-1: 4px;
  --space-2: 8px;
  --space-4: 16px;
  --radius-2: 6px;
  --font-body: "Example Sans", sans-serif;
}
__FIXTURE_END__
cat > app/ui/components/Button.tsx <<'__FIXTURE_END__'
// A made-up button that uses only the tokens in ../tokens.css.
export function Button(props: { label: string }) {
  return <button className="btn">{props.label}</button>;
}
__FIXTURE_END__
cat > app/ui/components/Card.tsx <<'__FIXTURE_END__'
// A made-up card that uses only the tokens in ../tokens.css.
export function Card(props: { title: string }) {
  return <section className="card"><h2>{props.title}</h2></section>;
}
__FIXTURE_END__
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example Studio (made-up project)

Design system: example-studio, in app/ui/ (not in the library yet)
Screens are built and reviewed with super-designer (decision 35).
__FIXTURE_END__
