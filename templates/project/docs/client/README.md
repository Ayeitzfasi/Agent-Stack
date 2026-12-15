# Client facts home

This folder holds what this project's client has told us: the facts a worker needs and must never guess. The `Client facts:` line in the repo's `CLAUDE.md` names it. The discovery skill (`/discovery`) writes it; workers, `prd-ready-check` and the security reviewer read it. For Zeroe's own work with no client, it stays empty.

One file per topic:

| File | What goes in it |
|---|---|
| `systems.md` | The client's systems the product meets: what each is, what it is used for, how the product talks to it, who owns it on the client's side |
| `data.md` | The data that exists and its shape: tables or fields, formats, volumes, how sensitive it is. Described, never copied |
| `limits.md` | Limits the build must respect: volumes, rate limits, budgets, deadlines, devices, networks |
| `rules.md` | Business, legal and compliance rules: what must and must never happen, and where each rule comes from |

Each fact gives its source and the date: the call, message or document, and when.

Never here:
- a secret (a password, key or token): write where it lives instead;
- a customer record, or any person's details beyond what the work needs;
- anything from another client.

If a fact a task needs is not here, say so and ask. Never guess.

When several repos share one client's facts, they live on one Confluence page per client instead, and the `Client facts:` line names that page.
