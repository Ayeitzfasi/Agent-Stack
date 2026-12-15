-- One of these databases per customer.
create table sources (
  id text primary key,
  kind text not null,              -- call, voice_note, email, slack, confluence, jira, github, crm
  title text not null,
  url text,
  occurred_at text,
  ingested_at text not null default (datetime('now')),
  unique (kind, url)
);

create table people (
  id text primary key,
  name text not null,
  organisation text,
  role text,
  cares_about text
);

-- Every way one person shows up: email address, Slack handle, name in a transcript.
create table identities (
  id text primary key,
  person_id text not null references people(id),
  kind text not null,              -- email, slack, transcript_name
  value text not null,
  unique (kind, value)
);

create table interactions (
  id text primary key,
  source_id text not null references sources(id),
  kind text not null,
  occurred_at text,
  summary text not null
);

create table requirements (
  id text primary key,
  title text not null,
  detail text,
  status text not null default 'captured',   -- captured, confirmed, in_prd, building, shipped, dropped
  prd_url text,
  source_id text not null references sources(id),
  provenance text not null check (provenance in ('stated', 'inferred')),
  confirmed integer not null default 0,
  valid_from text not null default (datetime('now')),
  superseded_by text references requirements(id)
);

create table decisions (
  id text primary key,
  decision text not null,
  decided_by text references people(id),
  reason text,
  source_id text not null references sources(id),
  provenance text not null check (provenance in ('stated', 'inferred')),
  confirmed integer not null default 0,
  valid_from text not null default (datetime('now')),
  superseded_by text references decisions(id)
);

create table commitments (
  id text primary key,
  owner text references people(id),
  commitment text not null,
  due_on text,
  status text not null default 'open',       -- open, done, dropped
  source_id text not null references sources(id),
  provenance text not null check (provenance in ('stated', 'inferred')),
  confirmed integer not null default 0
);

create table environment (
  id text primary key,
  system text not null,
  fact text not null,
  category text not null default 'system',   -- system, integration, data, limit, compliance
  secret_location text,                      -- pointer only, never the secret
  source_id text not null references sources(id),
  provenance text not null check (provenance in ('stated', 'inferred')),
  confirmed integer not null default 0,
  valid_from text not null default (datetime('now')),
  superseded_by text references environment(id)
);

create table risks (
  id text primary key,
  kind text not null default 'risk',         -- risk, blocker, question, conflict
  description text not null,
  status text not null default 'open',
  source_id text not null references sources(id),
  provenance text not null check (provenance in ('stated', 'inferred')),
  confirmed integer not null default 0
);

create table builds (
  id text primary key,
  requirement_id text references requirements(id),
  repo text not null,
  prd_url text,
  pull_request_url text,
  status text not null default 'planned'     -- planned, building, in_review, merged
);

-- Raw text for search. The matching vector lives in Vectorize under the same id.
create table chunks (
  id text primary key,
  source_id text not null references sources(id) on delete cascade,
  position integer not null,
  content text not null
);

-- The graph: how any two records relate.
create table links (
  id text primary key,
  from_type text not null,         -- table name of the first record
  from_id text not null,
  relation text not null,          -- raised_in, decided_in, made_by, replaces, delivers, mentions, blocks
  to_type text not null,
  to_id text not null,
  source_id text references sources(id),
  created_at text not null default (datetime('now')),
  unique (from_type, from_id, relation, to_type, to_id)
);
create index links_from on links (from_type, from_id);
create index links_to on links (to_type, to_id);
