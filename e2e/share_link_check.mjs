// Real-browser check of the share link: open <origin>/#<code> in a clean
// browser and confirm the level imports, passes the proof gate and plays to
// a win (spec section 9), including when the tab already runs Sokode.
//
// Why a browser and not a widget test: Flutter web's hash URL strategy reads
// the fragment as an initial route name and rewrites the address bar to "/"
// once the Navigator starts. Whether the app still sees the code depends on
// when it reads Uri.base, and only a real build in a real browser shows that.
//
// Usage (after `flutter build web --release` in app/):
//   npm ci && npx playwright install chromium-headless-shell
//   node share_link_check.mjs [path/to/build/web]
// BROWSER_CHANNEL=msedge (or chrome) uses an installed browser instead.

import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const here = fileURLToPath(new URL('.', import.meta.url));
const buildDir = resolve(process.argv[2] ?? join(here, '..', 'app', 'build', 'web'));

// Codes are self-contained and versioned, so these stay valid regardless of
// what the shipped sample catalog looks like.
const VALID = {
  code: 'U0sBAQEGBhERERAAIRAAARABARAAAREREQAZAQAOAAcTFHgt750',
  title: 'Eager Spiral',
  moves: ['up', 'right', 'up', 'left', 'up', 'right', 'right'],
};
// The same board with a well-formed but false one-move "proof": the checksum
// is fine, so only the replay verifier can refuse it.
const FAKE_PROOF = 'U0sBAQEGBhERERAAIRAAARABARAAAREREQAZAQAOAAEA96ipIg';

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.css': 'text/css',
};

function serve(root) {
  const server = createServer(async (req, res) => {
    const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    const file = resolve(root, `.${path.endsWith('/') ? `${path}index.html` : path}`);
    if (file !== root && !file.startsWith(root + sep)) {
      res.writeHead(403).end();
      return;
    }
    try {
      const body = await readFile(file);
      res.writeHead(200, { 'content-type': MIME[extname(file)] ?? 'application/octet-stream' });
      res.end(body);
    } catch {
      res.writeHead(404).end();
    }
  });
  return new Promise((ok) => server.listen(0, '127.0.0.1', () => ok(server)));
}

const keyFor = { up: 'ArrowUp', down: 'ArrowDown', left: 'ArrowLeft', right: 'ArrowRight' };

// Opens <url> in a fresh context (no storage, no history), turns on
// Flutter's semantics tree so the UI is queryable, and gets past the
// first-run walkthrough. Wide enough that the maker's whole brush palette
// is on screen.
async function open(browser, url, contextOptions = {}) {
  const context = await browser.newContext({
    viewport: { width: 1700, height: 1000 },
    ...contextOptions,
  });
  const page = await context.newPage();
  await page.goto(url);
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
  await page.getByRole('button', { name: 'Start playing' }).click({ timeout: 30000 });
  return { context, page };
}

// From the library, opens the one imported level and plays [moves] to the
// win dialog. [title], when given, must be the row's title.
async function playImported(page, moves, title) {
  await page.getByRole('tab', { name: /Imported/ }).click();
  // Wait out the tab slide until the only panel on screen is a one-row list
  // (Samples, which it slides away from, has many rows).
  await page.waitForFunction(() => {
    const panels = document.querySelectorAll('flt-semantics[role="tabpanel"]');
    return panels.length === 1 && panels[0].querySelectorAll('[role="button"]').length === 1;
  }, null, { timeout: 15000 });
  const row = page.getByRole('tabpanel').getByRole('button');
  if (title !== undefined && (await row.innerText()).trim() !== title) {
    throw new Error(`imported row is "${await row.innerText()}", expected "${title}"`);
  }
  await row.click();
  // The player shows its move counter; the board takes keyboard focus.
  await page.getByText('0', { exact: true }).waitFor({ timeout: 15000 });
  for (const move of moves) {
    await page.keyboard.press(keyFor[move]);
    await page.waitForTimeout(100);
  }
  await page.getByText(`Solved in ${moves.length} moves.`).waitFor({ timeout: 15000 });
}

const checks = [
  [
    'a shared link imports, verifies and plays to a win',
    async (browser, origin) => {
      const { context, page } = await open(browser, `${origin}/#${VALID.code}`);
      await playImported(page, VALID.moves, VALID.title);
      await context.close();
    },
  ],
  [
    "the maker's Copy link opens the level in a clean browser",
    async (browser, origin) => {
      const { context, page } = await open(browser, `${origin}/`, {
        permissions: ['clipboard-read', 'clipboard-write'],
      });
      await page.getByRole('button', { name: 'Start playing' }).waitFor({ state: 'detached' });
      await page.getByRole('tab', { name: /Samples/ }).waitFor();
      // The "new level" button is the only unlabelled button on the library.
      await page.locator('flt-semantics[role="button"]:not([aria-label])').filter({ hasText: /^$/ }).last().click();
      await page.getByRole('button', { name: 'Publish' }).waitFor({ timeout: 15000 });
      // Default 8x8 board: index 9 player, 10 crate, 11 target is a one-push
      // level (same board as test/publish_flow_test.dart). Canvas cells are
      // the buttons with no text, in row-major order.
      const cells = page.locator('flt-semantics[role="button"]').filter({ hasText: /^$/ });
      await page.waitForFunction(
        () => [...document.querySelectorAll('flt-semantics[role="button"]')].filter((e) => !e.textContent).length >= 64,
      );
      for (const [brush, cell] of [['player', 9], ['crate', 10], ['target', 11]]) {
        await page.getByRole('checkbox', { name: brush, exact: true }).click();
        await cells.nth(cell).click();
      }
      await page.getByRole('button', { name: 'Test' }).click();
      await page.getByText('0', { exact: true }).waitFor({ timeout: 15000 });
      await page.keyboard.press('ArrowRight');
      await page.getByRole('button', { name: 'Done' }).click({ timeout: 15000 });
      await page.getByRole('button', { name: 'Publish' }).click();
      await page.getByRole('button', { name: 'Copy link' }).click({ timeout: 15000 });
      const link = await page.evaluate(() => navigator.clipboard.readText());
      const [, code] = link.split('/#');
      if (`${origin}/#${code}` !== link || !/^[A-Za-z0-9_-]+$/.test(code ?? '')) {
        throw new Error(`copied link is not ${origin}/#<code>: ${link}`);
      }
      console.log(`     copied ${link}`);
      await context.close();

      // The recipient: a different, clean browser context.
      const recipient = await open(browser, link);
      await playImported(recipient.page, ['right']);
      await recipient.context.close();
    },
  ],
  [
    'a shared link opened in an already-open tab imports too',
    async (browser, origin) => {
      const { context, page } = await open(browser, `${origin}/`);
      const errors = [];
      page.on('pageerror', (error) => errors.push(error.message));
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push(message.text());
      });
      await page.getByRole('tab', { name: /Samples/ }).waitFor({ timeout: 15000 });
      // Same document, new fragment: no reload, so the app sees it only as
      // a pushed route, never through Uri.base at startup.
      await page.goto(`${origin}/#${VALID.code}`);
      await playImported(page, VALID.moves, VALID.title);
      if (errors.length) throw new Error(`console errors: ${errors.join(' | ')}`);
      await context.close();
    },
  ],
  [
    'a link with a false solution proof is refused',
    async (browser, origin) => {
      const { context, page } = await open(browser, `${origin}/#${FAKE_PROOF}`);
      // The snackbar text can also sit on a hidden announcement node, so
      // match only what is on screen.
      await page
        .getByText("That level's solution proof doesn't check out")
        .filter({ visible: true })
        .first()
        .waitFor({ timeout: 15000 });
      await page.getByRole('tab', { name: /Imported/ }).click();
      // An empty tab's message is the tab panel's accessible name.
      await page
        .getByRole('tabpanel', { name: 'Nothing here yet.' })
        .waitFor({ timeout: 15000 });
      await context.close();
    },
  ],
];

const server = await serve(buildDir);
const origin = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || undefined });
let failures = 0;
for (const [name, run] of checks) {
  try {
    await run(browser, origin);
    console.log(`ok   ${name}`);
  } catch (error) {
    failures++;
    console.log(`FAIL ${name}\n     ${error.message.split('\n')[0]}`);
  }
}
await browser.close();
server.close();
console.log(failures ? `${failures} check(s) failed` : `all ${checks.length} checks passed`);
process.exit(failures ? 1 : 0);
