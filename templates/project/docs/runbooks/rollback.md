# Rollback

Use this when a release broke something in production. A person does every step: agents never deploy and never push to `prod`.

Roll back first, then find the cause. Do not try to fix forward while users are hurt.

## Choose a way

1. **Redeploy the previous tag** (fastest, when the hosting can deploy a chosen version). Find the tag before this release: `git describe --tags --abbrev=0 <this release's tag>^`. Deploy that tag the way the project's `CLAUDE.md` Production line says, for example by re-running the deploy job of that tag's release, or the platform's own rollback (Cloudflare: `wrangler rollback` to the version that tag deployed).
2. **A revert pull request into `prod`** (when redeploying a tag is not possible). Make a branch from `prod`, run `git revert -m 1 <the release's merge commit>`, open a pull request into `prod`, let the checks pass and merge it. The push to `prod` deploys the revert.

Then bring `main` level with `prod`: a pull request into `main` that reverts the same change, so the next release does not bring it back.

## A migration was part of the release

Follow the undo step the release checklist recorded for that migration (its `migrations/undo/` file), only after the backup from the release is confirmed. Under expand then contract, the code before the release still works with the expanded schema, so rolling back the code usually needs no database change. Never drop data to roll back without the owner's yes.

## After

- Check the site is back: the uptime check is green and the error tracker is quiet.
- Note the rollback in the release's evidence note: what was rolled back, how, by whom, at what time.
- Follow `docs/runbooks/incident.md` for the write-up and the bug.

## Rehearsal

Rehearse once on a test project before the first real release, and note the date here: <<DATE OF THE REHEARSAL AND WHO DID IT>>.
