-- One shared database per side (Zeroe, personal).
create table accounts (
  id text primary key,
  name text not null unique,
  database_name text not null unique,   -- the customer's own D1 database
  vertical text,
  stage text,
  created_at text not null default (datetime('now'))
);

create table learnings (
  id text primary key,
  account_id text references accounts(id),   -- null when it applies to every customer
  topic text not null,
  learning text not null,
  raised_by text,
  times_seen integer not null default 1,
  created_at text not null default (datetime('now'))
);

create table events (
  id integer primary key autoincrement,
  occurred_at text not null default (datetime('now')),
  engineer text not null,
  host text,
  project text not null,
  prd_url text,
  task text,
  step text not null,
  actor text not null,
  outcome text,                         -- started, passed, failed, blocked, escalated
  round integer,
  link text,
  detail text                           -- JSON
);
create index events_project on events (project, occurred_at desc);
create index events_engineer on events (engineer, occurred_at desc);
