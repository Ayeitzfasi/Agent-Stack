# Claude usage footer

An Orca plugin that puts every Claude account's usage in Orca's status bar, all the time.

Orca's own usage chip shows only the active account, and its "Usage format" setting has
placeholders for that one account. This item shows them all side by side:

```
Home 5/83/22 · Work account 51/42/–
```

- Each account shows three numbers, always in this order: the **5-hour** window, the
  **weekly** (7-day) window and the **Fable** weekly window, each as the percentage used.
  So `Home 5/83/22` means Home has used 5% of its 5-hour window, 83% of its week and 22% of
  its Fable week. A dash (–) means Orca has no such window for that account.
- Orca allows at most 64 characters in a status bar item. If the names make it longer, they are
  shortened: first to their first word (`Hello`), then to initials (`HZ`). If it is still too
  long, the last accounts are left out and `+2` (for example) says how many. Numbers are never cut.
- Hover over the item to see each account's full line, with every window's percentage and when
  it resets. The first line of the hover repeats the order of the numbers. Click the item to read
  again at once.
- It reads again every minute. If a reading fails, the item says
  `Claude usage unknown (reading failed)`, and the hover says why. If an account's numbers are
  older than 15 minutes, that account says `unknown` instead of showing old numbers as current.
- The colour turns to warning when a number is unknown or a window is at 75% or more, and to
  danger at 90% or more.

## Where the numbers come from

Orca has no plugin method that returns account usage. So the plugin runs one fixed command,
`orca account list --json`, once a minute. It is the same reading Orca's own account menu uses.
It runs without a shell, with fixed arguments and a 20-second timeout. It runs only Orca's own
copy, `/Applications/Orca.app/Contents/Resources/bin/orca`, never one from `/usr/local/bin` or
the path. If that copy is missing, the item says the usage is unknown and the hover says why.

From the answer it keeps only account IDs and each window's percentage and reset time. It never
reads, keeps or logs a sign-in token, a keychain item, a credentials file, an email address or
the command's raw output. A failed reading is logged by its kind only, such as "timed out". If
Orca refuses to update the item, the log says "Orca refused the footer update:" and the first
line of Orca's answer, at most 120 characters.

## Account names

Three settings under the plugin in Orca's Settings → Plugins:

| Setting | Default | What it does |
| --- | --- | --- |
| Name for System default | `Home` | The name for Orca's System default account, the sign-in in your own Claude folder. |
| Name for other accounts | `Work account` | The name for a managed account that Account names does not name. If there are several, a number is added. |
| Account names | empty | Optional lines of `account-id=Name`, using the IDs `orca account list` shows. At most 2,000 characters in all; a line over 200 characters is ignored. |

With one home account and one managed account, the defaults are enough.

## Access it asks for

- **Runs code on this Mac (`trusted-worker`).** Orca marks this as full access. It is needed to
  run the `orca account list --json` command.
- **`settings:own`**: reads its own three settings.
- Its status bar item needs no extra permission.

It uses no network, no storage, no secrets and no terminals.

## Install (owner step)

1. In Orca, check plugins are on: Settings → Plugins, and click "Turn on plugins" if it shows.
2. In a terminal, from the root of this repo, run the install once without approving:

   ```sh
   orca plugin install plugins/2026-12-07-usage-footer
   ```

   Orca stops with `approval_required` and prints the access list and a fingerprint (a short
   code that stands for exactly this version and its access). Check the list matches "Access it
   asks for" above.
3. Then run it again with that fingerprint:

   ```sh
   orca plugin install plugins/2026-12-07-usage-footer --approve <fingerprint>
   ```

   To update from an older version, do the same: version 0.1.1 asks for approval again.
4. Turn it on: Settings → Plugins → Claude usage footer → Enable.
5. The item appears in the status bar within a minute. Change the names under the plugin's
   settings if you want.

To remove it: Settings → Plugins → Claude usage footer → Uninstall.

## Files

- `orca-plugin.json`: what the plugin adds and the access it asks for.
- `src/main.mjs`: the worker that runs the command once a minute and updates the item.
- `src/usage.mjs`: turns one reading into the item's text, tooltip and colour.
- `src/*.test.ts`: tests with made-up numbers. Run `orca plugin test plugins/2026-12-07-usage-footer` from the repo root. The tests use Orca’s mock host and never read real account data.
