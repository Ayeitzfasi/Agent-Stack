// The template's sample app, a stand-in until the project has its own. `npm start` runs it, and
// the Playwright tests in tests/e2e/ open it (playwright.config.ts starts it on localhost).
//
// It serves the made-up seed data that scripts/seed/2026-12-12-load.sh copies into
// $SEED_DATA_DIR (default .local/seed):
//   /             the list of items, each a link to its own page
//   /items/<id>   one item, with its owner's name and its status
//   /health       {"status":"ok"}, for scripts/smoke.sh
//
// A project replaces this file with its real app and points the "start" script in package.json
// at it. Keep the same contract: listen on $PORT, answer /health, read the seed data.
// Node's own modules only, so the template still ships no runtime dependency.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import path from "node:path";
import process from "node:process";

const port = Number(process.env.PORT ?? "3000");
const seedFile = path.join(
  process.env.SEED_DATA_DIR ?? ".local/seed",
  "2026-12-12-sample-data.json",
);

const escapeHtml = (value) =>
  String(value).replace(
    /[&<>"']/g,
    (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c],
  );

const page = (title, body) =>
  `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>${escapeHtml(title)}</title>
  </head>
  <body>
    <main>
${body}
    </main>
  </body>
</html>
`;

const send = (res, status, type, text) => {
  res.writeHead(status, { "Content-Type": `${type}; charset=utf-8` });
  res.end(text);
};

const notFound = (res) =>
  send(res, 404, "text/html", page("Not found", "      <h1>Not found</h1>"));

async function handle(req, res) {
  const { pathname } = new globalThis.URL(req.url ?? "/", "http://localhost");

  if (pathname === "/health") {
    send(res, 200, "application/json", JSON.stringify({ status: "ok" }));
    return;
  }

  let seed;
  try {
    seed = JSON.parse(await readFile(seedFile, "utf8"));
  } catch {
    send(
      res,
      500,
      "text/plain",
      `No seed data at ${seedFile}. Run bash scripts/seed/2026-12-12-load.sh first.`,
    );
    return;
  }
  const people = new Map((seed.people ?? []).map((p) => [p.id, p]));
  const items = seed.items ?? [];

  if (pathname === "/") {
    const rows = items
      .map(
        (item) =>
          `        <li><a href="/items/${encodeURIComponent(item.id)}">${escapeHtml(item.title)}</a> (${escapeHtml(item.status)})</li>`,
      )
      .join("\n");
    send(
      res,
      200,
      "text/html",
      page("Items", `      <h1>Items</h1>\n      <ul>\n${rows}\n      </ul>`),
    );
    return;
  }

  const match = /^\/items\/([^/]+)$/.exec(pathname);
  const item = match && items.find((i) => i.id === decodeURIComponent(match[1]));
  if (!item) {
    notFound(res);
    return;
  }
  const owner = people.get(item.ownerId);
  send(
    res,
    200,
    "text/html",
    page(
      item.title,
      [
        `      <h1>${escapeHtml(item.title)}</h1>`,
        `      <p>Owner: ${escapeHtml(owner ? owner.name : "nobody")}</p>`,
        `      <p>Status: ${escapeHtml(item.status)}</p>`,
        `      <p><a href="/">All items</a></p>`,
      ].join("\n"),
    ),
  );
}

const server = createServer((req, res) => {
  handle(req, res).catch(() => send(res, 500, "text/plain", "Something went wrong."));
});
// PORT=0 picks a free port; the line below names the one it got.
server.listen(port, "127.0.0.1", () => {
  process.stdout.write(`Sample app on http://127.0.0.1:${server.address().port}\n`);
});
