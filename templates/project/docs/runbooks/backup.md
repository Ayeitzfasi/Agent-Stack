# Backups and the restore rehearsal

Use this to keep a copy of the project's data and to prove the copy can be brought back. A person runs every step that touches production: agents never run a command against the real database.

A backup counts only once it has been restored. So every release ends with a restore rehearsal (`docs/release-checklist.md`).

## What is backed up

- **The production database.** All of it, schema and data.
- **Uploaded files**, if the project stores any (for example in a storage bucket). <<WHERE THIS PROJECT KEEPS UPLOADED FILES, OR "none">>
- **The secrets list, by name only.** `docs/2026-12-12-secrets.md` lists each secret and where it lives. Never copy a secret's value into a backup. If a secret is lost, it is made again where it lives, not restored.

A backup holds the same data as production. Keep it only where production data may sit, encrypted, and never in this repo.

## Default stack: Cloudflare D1

Read from Cloudflare's docs on 13 Dec 2026:

- Time Travel: developers.cloudflare.com/d1/reference/time-travel/
- Import and export: developers.cloudflare.com/d1/best-practices/import-export-data/
- Wrangler's D1 commands: developers.cloudflare.com/workers/wrangler/commands/d1/
- Limits: developers.cloudflare.com/d1/platform/limits/
- Pricing: developers.cloudflare.com/d1/platform/pricing/

Read them again before relying on a limit below. They change.

### 1. Time Travel: the platform's own restore (always on, free)

D1 keeps the database's history by itself. You can bring it back to any minute in the last **7 days on the Workers Free plan**, or **30 days on Workers Paid**. It is always on and costs nothing extra. It needs Wrangler 3.4.0 or later, and the database must show `version: production` in `npx wrangler d1 info <db>`.

- See where the database is now: `npx wrangler d1 time-travel info <db>`. Note the bookmark it prints.
- See a past minute: `npx wrangler d1 time-travel info <db> --timestamp=<unix seconds or RFC3339 time>`.
- Restore: `npx wrangler d1 time-travel restore <db> --timestamp=<time>` (or `--bookmark=<bookmark>`).

Be careful: a restore **overwrites the database in place** and cancels queries in flight. It cannot restore into a different database. It prints the bookmark from before the restore: to undo, restore to that bookmark. A restore of production is an incident step (`docs/runbooks/incident.md`), done by a person, never a rehearsal.

Time Travel lives on the same platform as the database. If the account is lost or locked, it goes with it. That is why step 2 exists.

### 2. A daily export kept off Cloudflare (free by default)

At least once a day, export the whole database to a file and keep it somewhere that is not Cloudflare:

```sh
npx wrangler d1 export <db> --remote --output=<db>-<YYYY-MM-DD>.sql
```

- Check the file is not empty, and that it ends with the last table's data.
- Encrypt it, then move it to the off-Cloudflare place below. Delete the plain copy.
- Keep at least the last 7 daily files, so a bad day can be skipped.
- Note the date of the newest file in `docs/releases/` at each release (the release checklist asks for it).

Where it goes, for free: storage the owner already has and may hold this data, such as an encrypted folder on a Mac the owner controls. <<WHERE THIS PROJECT'S DAILY EXPORT IS KEPT>>

How it runs: a person runs the command, or a scheduled job on a machine the owner trusts runs it. The job needs a Cloudflare API token with D1 rights. The token is a secret: name it in `docs/2026-12-12-secrets.md`, keep its value where that file says, never in this repo.

Limits to know:

- "A running export will block other database requests." Run it at the quietest hour.
- Export does not work on a database with virtual tables (for example full-text search, FTS5). Drop them, export, then make them again, or ask the owner.
- An export reads every row, so it likely counts toward rows read (5 million a day on Workers Free). Cloudflare's pages do not say this for export in words; it is our reading of the pricing page.

**Costs money: the owner says yes first (decision 12).** Paid cloud storage for the exports (a bucket at another provider), a paid backup service, or Workers Paid for 30 days of Time Travel. The default above costs nothing.

## The restore rehearsal

Do this once per release, after the merge, and before the project first holds client data. It proves the newest export can be read back. It never touches the production database.

1. **Take the newest export.** It must be less than a day old. Decrypt it on the machine you work on.
2. **Make a throwaway database:** `npx wrangler d1 create <db>-restore-<YYYYMMDD>`. Workers Free allows 10 databases per account, so delete old throwaways first.
3. **Load the export into it:** `npx wrangler d1 execute <db>-restore-<YYYYMMDD> --remote --file=<db>-<YYYY-MM-DD>.sql`. Files up to 5 GB load this way.
4. **Check the app reads it (the smoke check).** Count the rows of the main tables in both, for example `npx wrangler d1 execute <db>-restore-<YYYYMMDD> --remote --command="SELECT COUNT(*) FROM <main table>"`. The counts match the export's day. Then point a preview or local copy of the app at the throwaway database and run `bash scripts/smoke.sh <its address>` against it, or open the main path by hand.
5. **Delete the throwaway database:** `npx wrangler d1 delete <db>-restore-<YYYYMMDD>`. Delete the decrypted file too.
6. **Record it.** Pass the result to the release notes script: `--restore "<YYYY-MM-DD> passed"` (or `failed: <why>`). The evidence note then shows a "Restore rehearsal" line. Without it the line says "not recorded".

If the rehearsal fails, the backup is not trusted. Fix the export first, and tell the owner the same day.

## Another stack

Write this file again for that stack, with the same headings. Name the platform's own point-in-time restore and how long it keeps history, the export command and where its copy lives off that platform, how often it runs, what it costs, and how to load a copy into a throwaway database for the rehearsal. Ground every command and limit in the platform's current docs, and write the page and the date you read it.
