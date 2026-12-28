#!/usr/bin/env node
/**
 * scripts/e2e-game.mjs — Playwright full-loop E2E for the Moebius web prototype.
 *
 * Usage:
 *   node scripts/e2e-game.mjs [--base-url http://127.0.0.1:8080] [--out screenshots/e2e] [--seed e2e-seed]
 *
 * --base-url falls back to $BASE_URL, then http://127.0.0.1:8080.
 * The script never starts or stops a server. It runs the loop on a desktop
 * (1440x900) and a mobile (390x844, isMobile + hasTouch) viewport:
 *
 *   goto -> localStorage.clear -> reload -> boot visible -> fill seed ->
 *   Open the client -> telemetry "Day 1" -> dismiss Iselle card ->
 *   open/close every bottom-rail overlay -> Shift -> Tower -> Deploy ->
 *   combat HUD (Realtime + CE) -> debrief (up to 120 s) -> Return to citadel ->
 *   citadel "Shift" button visible.
 *
 * Console errors and pageerrors are collected and fail the run. Step
 * screenshots are written to --out. Exactly one JSON verdict is printed to
 * stdout: { ok, viewports, errors, steps }. Exit code 0 only when ok.
 */
import { mkdirSync } from "node:fs";
import path from "node:path";
import { chromium } from "playwright";

const VIEWPORTS = [
  { name: "desktop", width: 1440, height: 900, isMobile: false, hasTouch: false },
  { name: "mobile", width: 390, height: 844, isMobile: true, hasTouch: true },
];

// Bottom-rail overlays in dock order. `closeWith` alternates so both the close
// button and the Escape handler are exercised; the other path is the fallback.
const OVERLAYS = [
  { label: "Summon", title: /summon/i, closeWith: "button" },
  { label: "Tower", title: /tower/i, closeWith: "escape" },
  { label: "Craft", title: /workshop/i, closeWith: "button" },
  { label: "Bonds", title: /bonds/i, closeWith: "escape" },
  { label: "Codex", title: /codex/i, closeWith: "button" },
  { label: "Memorial", title: /memorial/i, closeWith: "escape" },
  { label: "Synthesis", title: /synthesis/i, closeWith: "button" },
  { label: "Promotion", title: /promotion/i, closeWith: "escape" },
  { label: "Smithy", title: /smithy/i, closeWith: "button" },
  { label: "Gift", title: /gift/i, closeWith: "escape" },
];

const COMBAT_TIMEOUT_MS = 15_000;
const DEBRIEF_TIMEOUT_MS = 120_000;
const DEFAULT_TIMEOUT_MS = 8_000;
const ABORT = Symbol("abort-viewport");

function parseArgs(argv) {
  const args = {
    baseUrl: process.env.BASE_URL || "http://127.0.0.1:8080",
    out: "screenshots/e2e",
    seed: "e2e-seed",
    help: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const raw = argv[i];
    if (!raw.startsWith("--")) throw new Error(`unexpected argument: ${raw}`);
    let flag = raw;
    let inline;
    const eq = raw.indexOf("=");
    if (eq !== -1) {
      flag = raw.slice(0, eq);
      inline = raw.slice(eq + 1);
    }
    const nextValue = () => {
      if (inline !== undefined) return inline;
      const value = argv[i + 1];
      if (value === undefined || value.startsWith("--")) throw new Error(`missing value for ${flag}`);
      i += 1;
      return value;
    };
    switch (flag) {
      case "--base-url":
        args.baseUrl = nextValue();
        break;
      case "--out":
        args.out = nextValue();
        break;
      case "--seed":
        args.seed = nextValue();
        break;
      case "--help":
      case "-h":
        args.help = true;
        break;
      default:
        throw new Error(`unknown option: ${flag}`);
    }
  }
  args.baseUrl = String(args.baseUrl).trim().replace(/\/+$/, "");
  if (!/^https?:\/\//i.test(args.baseUrl)) throw new Error(`--base-url must be an http(s) URL: ${args.baseUrl}`);
  if (!args.seed) throw new Error("--seed must not be empty");
  if (!args.out) throw new Error("--out must not be empty");
  return args;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const esc = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

function errorMessage(err) {
  const raw = String(err?.message ?? err ?? "unknown error");
  return raw.split("\n")[0].slice(0, 600);
}

/** Poll `fn` until it returns a truthy value or `timeout` elapses. */
async function poll(fn, { timeout = DEFAULT_TIMEOUT_MS, interval = 120 } = {}) {
  const started = Date.now();
  let lastError;
  for (;;) {
    try {
      const value = await fn();
      if (value) return { ok: true, value, elapsedMs: Date.now() - started };
    } catch (err) {
      lastError = err;
    }
    if (Date.now() - started >= timeout) {
      return { ok: false, elapsedMs: Date.now() - started, error: lastError ? errorMessage(lastError) : undefined };
    }
    await sleep(interval);
  }
}

/** Only elements Playwright considers visible (non-empty box, not hidden). */
function visible(locator) {
  return locator.filter({ visible: true });
}

/** Bottom-rail / dock button by its leading label ("Tower" matches "Tower Deploy"). */
function railButton(page, label) {
  return visible(page.getByRole("button", { name: new RegExp(`^${esc(label)}\\b`, "i") })).first();
}

function visibleDialogs(page) {
  return visible(page.getByRole("dialog"));
}

/** Telemetry clock text, e.g. "Day 1 · 08:00" (exact element, not a container). */
async function readClock(page) {
  const matches = page.getByText(/Day\s+\d+\s*·\s*\d{1,2}:\d{2}/).filter({ visible: true });
  const count = await matches.count().catch(() => 0);
  for (let i = 0; i < count; i += 1) {
    const text = await matches
      .nth(i)
      .innerText()
      .catch(() => "");
    const normalized = text.trim().replace(/\s+/g, " ");
    if (/^Day\s+\d+\s*·\s*\d{1,2}:\d{2}$/.test(normalized)) return normalized;
  }
  return null;
}

/** Add an error to the verdict, collapsing exact repeats into a count. */
function recordError(allErrors, entry) {
  const existing = allErrors.find(
    (item) =>
      item.viewport === entry.viewport &&
      item.type === entry.type &&
      item.step === entry.step &&
      item.message === entry.message,
  );
  if (existing) {
    existing.count = (existing.count ?? 1) + 1;
    return;
  }
  allErrors.push({ ...entry });
}

function bodyPreview(page, limit = 180) {
  return page
    .locator("body")
    .innerText()
    .then((text) => text.replace(/\s+/g, " ").trim().slice(0, limit))
    .catch(() => "");
}

async function runViewport(browser, args, vp, allErrors, allSteps) {
  const vpStarted = Date.now();
  const outDir = path.resolve(args.out);
  const context = await browser.newContext({
    viewport: { width: vp.width, height: vp.height },
    isMobile: vp.isMobile,
    hasTouch: vp.hasTouch,
    deviceScaleFactor: 1,
  });
  const page = await context.newPage();
  page.setDefaultTimeout(DEFAULT_TIMEOUT_MS);
  page.setDefaultNavigationTimeout(30_000);

  page.on("console", (msg) => {
    if (msg.type() !== "error") return;
    let location = "";
    try {
      const loc = msg.location();
      if (loc?.url) location = ` (${loc.url}${loc.lineNumber != null ? `:${loc.lineNumber}` : ""})`;
    } catch {
      /* location is best-effort */
    }
    recordError(allErrors, {
      viewport: vp.name,
      type: "console",
      message: `${msg.text()}${location}`.slice(0, 1200),
    });
  });
  page.on("pageerror", (err) => {
    recordError(allErrors, {
      viewport: vp.name,
      type: "pageerror",
      message: String(err?.stack || err?.message || err).slice(0, 1600),
    });
  });

  let stepNo = 0;
  let abortedAt = null;
  const localSteps = [];

  async function shot(label) {
    const file = path.join(args.out, `${vp.name}-${String(stepNo).padStart(2, "0")}-${label}.png`);
    await page.screenshot({ path: path.resolve(file), fullPage: false });
    return file;
  }

  async function runStep(name, fn, { critical = false } = {}) {
    stepNo += 1;
    const started = Date.now();
    let result;
    try {
      result = await fn();
      if (result === undefined || result === null) result = { ok: true };
      else if (typeof result === "boolean") result = { ok: result };
      else if (typeof result === "string") result = { ok: true, detail: result };
    } catch (err) {
      result = { ok: false, detail: errorMessage(err) };
    }
    const entry = { viewport: vp.name, step: name, ok: Boolean(result.ok), ms: Date.now() - started };
    if (result.detail !== undefined) entry.detail = String(result.detail).slice(0, 700);
    if (result.skipped) entry.skipped = true;
    if (result.screenshot) entry.screenshot = result.screenshot;
    if (!entry.ok) {
      try {
        const file = path.join(args.out, `${vp.name}-${String(stepNo).padStart(2, "0")}-FAIL-${name.replace(/[^a-z0-9-]+/gi, "_")}.png`);
        await page.screenshot({ path: path.resolve(file), fullPage: false, timeout: 5000 });
        entry.failureScreenshot = file;
      } catch {
        /* page may already be closed or navigating */
      }
      recordError(allErrors, {
        viewport: vp.name,
        type: "step",
        step: name,
        message: (entry.detail || "step failed").slice(0, 700),
      });
      if (critical) abortedAt = name;
    }
    localSteps.push(entry);
    allSteps.push(entry);
    return result;
  }

  async function criticalStep(name, fn) {
    const result = await runStep(name, fn, { critical: true });
    if (!result.ok) throw ABORT;
    return result;
  }

  try {
    // --- Boot -----------------------------------------------------------------
    await criticalStep("goto", async () => {
      const resp = await page.goto(args.baseUrl, { waitUntil: "domcontentloaded", timeout: 30_000 });
      if (!resp) return { ok: false, detail: `no HTTP response from ${args.baseUrl}` };
      const status = resp.status();
      if (status >= 400) return { ok: false, detail: `HTTP ${status} from ${args.baseUrl}` };
      return { ok: true, detail: `HTTP ${status} ${args.baseUrl}` };
    });

    await criticalStep("clear-local-storage", async () => {
      await page.evaluate(() => window.localStorage.clear());
      return { ok: true, detail: "localStorage.clear()" };
    });

    await criticalStep("reload", async () => {
      await page.reload({ waitUntil: "domcontentloaded", timeout: 30_000 });
      return { ok: true };
    });

    await criticalStep("boot-visible", async () => {
      const res = await poll(
        async () => {
          const heading = await visible(page.getByRole("heading", { level: 1, name: /moebius/i })).count();
          const open = await visible(page.getByRole("button", { name: /open the client/i })).count();
          const proto = await visible(page.getByText(/prototype\s*0\.1/i)).count();
          return heading > 0 && open > 0 && proto > 0;
        },
        { timeout: 20_000 },
      );
      if (!res.ok) return { ok: false, detail: `boot screen not visible within 20s; body: "${await bodyPreview(page)}"` };
      await sleep(150);
      return {
        ok: true,
        detail: "Moebius heading, Prototype 0.1 text and Open the client button visible",
        screenshot: await shot("boot"),
      };
    });

    await criticalStep("fill-seed", async () => {
      const input = visible(page.getByLabel(/account seed/i)).first();
      const found = await poll(async () => (await input.count()) > 0, { timeout: 5000 });
      if (!found.ok) return { ok: false, detail: "account seed input not found" };
      await input.fill(args.seed);
      const value = await input.inputValue();
      if (value !== args.seed) return { ok: false, detail: `seed input holds "${value}", expected "${args.seed}"` };
      return { ok: true, detail: `seed="${value}"` };
    });

    await criticalStep("open-client", async () => {
      const button = visible(page.getByRole("button", { name: /open the client/i })).first();
      const found = await poll(async () => (await button.count()) > 0, { timeout: 3000 });
      if (!found.ok) return { ok: false, detail: '"Open the client" button not found' };
      await button.click({ timeout: 5000 });
      return { ok: true };
    });

    await criticalStep("telemetry-day-1", async () => {
      const res = await poll(
        async () => {
          const clock = await readClock(page);
          return clock && /^Day\s+1\b/.test(clock) ? clock : null;
        },
        { timeout: 25_000, interval: 150 },
      );
      if (!res.ok) {
        return { ok: false, detail: `telemetry "Day 1" not visible within 25s; body: "${await bodyPreview(page)}"` };
      }
      const bootGone = await poll(
        async () => (await visible(page.getByRole("button", { name: /open the client/i })).count()) === 0,
        { timeout: 3000 },
      );
      await sleep(150);
      return {
        ok: true,
        detail: `clock="${res.value}"${bootGone.ok ? "" : "; boot button still present"}`,
        screenshot: await shot("citadel"),
      };
    });

    // --- Iselle guide card ----------------------------------------------------
    await runStep("dismiss-iselle", async () => {
      const card = page
        .getByRole("region", { name: /iselle/i })
        .or(page.locator('section[aria-label*="Iselle" i]'))
        .filter({ visible: true })
        .first();
      const button = card.getByRole("button", { name: /^(next|dismiss iselle|dismiss|close|got it|continue)\b/i }).first();
      let clicks = 0;
      let cardShot = null;
      if ((await card.count()) > 0) {
        await sleep(200);
        cardShot = await shot("iselle");
      }
      while (clicks < 10 && (await card.count()) > 0 && (await button.count()) > 0) {
        await button.click({ timeout: 4000 });
        clicks += 1;
        await sleep(160);
      }
      const gone = await poll(async () => (await card.count()) === 0, { timeout: 2000 });
      if (clicks === 0 && gone.ok) {
        return { ok: true, skipped: true, detail: "no Iselle guide card present" };
      }
      if (!gone.ok) return { ok: false, detail: `Iselle card still visible after ${clicks} click(s)` };
      return {
        ok: true,
        detail: `dismissed in ${clicks} click(s)`,
        screenshot: cardShot ?? (await shot("iselle-dismissed")),
      };
    });

    // --- Every existing bottom-rail overlay: open, verify dialog, close --------
    for (const ov of OVERLAYS) {
      const result = await runStep(`overlay:${ov.label}`, async () => {
        const rail = railButton(page, ov.label);
        const exists = await poll(async () => (await rail.count()) > 0, { timeout: 1500 });
        if (!exists.ok) return { ok: true, skipped: true, detail: `rail button "${ov.label}" not present` };
        await rail.click({ timeout: 5000 });

        const dialogs = visibleDialogs(page);
        const opened = await poll(async () => (await dialogs.count()) > 0, { timeout: 3500 });
        if (!opened.ok) return { ok: false, detail: `no dialog opened after clicking "${ov.label}"` };

        const dialog = dialogs.first();
        const label = await dialog.getAttribute("aria-label").catch(() => null);
        const titleMatched = label ? ov.title.test(label) : true;
        await sleep(180);
        const screenshot = await shot(`overlay-${ov.label.toLowerCase()}`);

        const isOpen = async () => (await visibleDialogs(page).count()) > 0;
        const tryCloseButton = async () => {
          const close = visible(dialog.getByRole("button", { name: /^close\b/i })).first();
          if ((await close.count()) === 0) return false;
          await close.click({ timeout: 4000 });
          return (await poll(async () => !(await isOpen()), { timeout: 1500 })).ok;
        };
        const tryEscape = async () => {
          await page.keyboard.press("Escape");
          return (await poll(async () => !(await isOpen()), { timeout: 1500 })).ok;
        };
        const attempts =
          ov.closeWith === "button"
            ? [["close-button", tryCloseButton], ["escape", tryEscape]]
            : [["escape", tryEscape], ["close-button", tryCloseButton]];

        let method = null;
        for (const [name, attempt] of attempts) {
          if (!(await isOpen())) break;
          let closed = false;
          try {
            closed = await attempt();
          } catch {
            closed = false;
          }
          if (closed || !(await isOpen())) {
            method = name;
            break;
          }
        }
        const closed = await poll(async () => !(await isOpen()), { timeout: 1000 });
        if (!closed.ok) {
          return { ok: false, detail: `dialog "${label ?? ov.label}" stayed open after close-button + Escape`, screenshot };
        }
        const notes = [`opened dialog "${label ?? "(unlabelled)"}"`, `closed via ${method ?? "unknown"}`];
        if (!titleMatched) notes.push(`label did not match expected ${ov.title}`);
        if (label === null) notes.push("dialog has no aria-label");
        return { ok: true, detail: notes.join("; "), screenshot };
      });

      if (!result.ok) {
        // If the overlay is still stuck open, later rail clicks cannot land.
        const stillOpen = (await visibleDialogs(page).count().catch(() => 0)) > 0;
        if (stillOpen) {
          await page.keyboard.press("Escape").catch(() => {});
          await sleep(300);
          if ((await visibleDialogs(page).count().catch(() => 0)) > 0) {
            abortedAt = `overlay:${ov.label}`;
            break;
          }
        }
      }
    }
    if (abortedAt) throw ABORT;

    // --- Shift -----------------------------------------------------------------
    await criticalStep("shift", async () => {
      const before = await readClock(page);
      const button = railButton(page, "Shift");
      const found = await poll(async () => (await button.count()) > 0, { timeout: 2000 });
      if (!found.ok) return { ok: false, detail: 'rail button "Shift" not found' };
      await button.click({ timeout: 5000 });
      const changed = await poll(
        async () => {
          const now = await readClock(page);
          return now && now !== before ? now : null;
        },
        { timeout: 5000 },
      );
      if (!changed.ok) return { ok: false, detail: `clock did not change after Shift (still ${before ?? "not found"})` };
      await sleep(150);
      return {
        ok: true,
        detail: `clock ${before ?? "?"} -> ${changed.value}`,
        screenshot: await shot("after-shift"),
      };
    });

    // --- Tower -> Deploy -------------------------------------------------------
    await criticalStep("open-tower", async () => {
      const button = railButton(page, "Tower");
      const found = await poll(async () => (await button.count()) > 0, { timeout: 2000 });
      if (!found.ok) return { ok: false, detail: 'rail button "Tower" not found' };
      await button.click({ timeout: 5000 });
      const opened = await poll(async () => (await visibleDialogs(page).count()) > 0, { timeout: 4000 });
      if (!opened.ok) return { ok: false, detail: "Expedition Tower dialog did not open" };
      const label = await visibleDialogs(page)
        .first()
        .getAttribute("aria-label")
        .catch(() => null);
      await sleep(200);
      return { ok: true, detail: `dialog "${label ?? "(unlabelled)"}"`, screenshot: await shot("tower-open") };
    });

    await criticalStep("deploy", async () => {
      const dialog = visibleDialogs(page).first();
      const button = visible(dialog.getByRole("button", { name: /^deploy\b/i })).first();
      const ready = await poll(
        async () => (await button.count()) > 0 && (await button.isEnabled()),
        { timeout: 6000 },
      );
      if (!ready.ok) {
        if ((await button.count()) > 0) {
          const title = await button.getAttribute("title");
          return { ok: false, detail: `Deploy button disabled (title: ${title ?? "none"})` };
        }
        return { ok: false, detail: "Deploy button not found in the Tower dialog" };
      }
      const title = await button.getAttribute("title");
      const text = (await button.innerText()).replace(/\s+/g, " ").trim();
      await shot("tower-deploy");
      await button.click({ timeout: 5000 });
      return { ok: true, detail: `clicked "${text}" (title: ${title ?? "none"})` };
    });

    // --- Combat HUD ------------------------------------------------------------
    await criticalStep("combat-visible", async () => {
      const realtime = visible(page.getByText(/Realtime/i)).first();
      const ce = visible(page.getByText(/\bCE\b/)).first();
      const returnButton = visible(page.getByRole("button", { name: /return to citadel/i })).first();
      const res = await poll(
        async () => {
          const hasRealtime = (await realtime.count()) > 0;
          const hasCe = (await ce.count()) > 0;
          if (hasRealtime && hasCe) return { hasRealtime, hasCe };
          if ((await returnButton.count()) > 0) return { debrief: true };
          return null;
        },
        { timeout: COMBAT_TIMEOUT_MS, interval: 100 },
      );
      if (!res.ok) {
        return {
          ok: false,
          detail: `combat text (Realtime + CE) not visible within ${COMBAT_TIMEOUT_MS / 1000}s; body: "${await bodyPreview(page)}"`,
        };
      }
      if (res.value?.debrief) {
        return { ok: true, skipped: true, detail: "debrief appeared before the combat HUD could be sampled" };
      }
      await sleep(150);
      return {
        ok: true,
        detail: "Realtime indicator and CE gauge visible",
        screenshot: await shot("combat"),
      };
    });

    // --- Debrief ---------------------------------------------------------------
    await criticalStep("wait-debrief", async () => {
      const returnButton = visible(page.getByRole("button", { name: /return to citadel/i })).first();
      const afterDialog = visible(page.getByRole("dialog", { name: /after action/i })).first();
      const afterText = visible(page.getByText(/after action/i)).first();
      const res = await poll(
        async () => {
          if ((await returnButton.count()) > 0) return "return-button";
          if ((await afterDialog.count()) > 0) return "after-action-dialog";
          if ((await afterText.count()) > 0) return "after-action-text";
          return null;
        },
        { timeout: DEBRIEF_TIMEOUT_MS, interval: 250 },
      );
      if (!res.ok) {
        return {
          ok: false,
          detail: `debrief not visible within ${DEBRIEF_TIMEOUT_MS / 1000}s; body: "${await bodyPreview(page, 240)}"`,
        };
      }
      await sleep(250);
      let heading = "";
      try {
        heading = (await visibleDialogs(page)
          .first()
          .innerText())
          .split("\n")
          .map((line) => line.trim())
          .filter(Boolean)
          .slice(0, 4)
          .join(" / ")
          .slice(0, 140);
      } catch {
        /* heading is informational only */
      }
      return {
        ok: true,
        detail: `matched ${res.value}${heading ? `; heading: ${heading}` : ""}`,
        screenshot: await shot("debrief"),
      };
    });

    await criticalStep("return-to-citadel", async () => {
      const button = visible(page.getByRole("button", { name: /return to citadel/i })).first();
      const found = await poll(async () => (await button.count()) > 0, { timeout: 4000 });
      if (!found.ok) return { ok: false, detail: '"Return to citadel" button not found' };
      await button.click({ timeout: 5000 });
      const shift = railButton(page, "Shift");
      const back = await poll(
        async () =>
          (await visible(page.getByRole("button", { name: /return to citadel/i })).count()) === 0 &&
          (await visibleDialogs(page).count()) === 0 &&
          (await shift.count()) > 0,
        { timeout: 10_000 },
      );
      if (!back.ok) {
        return { ok: false, detail: 'citadel did not return: debrief still open or "Shift" rail button not visible' };
      }
      await sleep(250);
      return {
        ok: true,
        detail: 'debrief dismissed; citadel "Shift" rail button visible',
        screenshot: await shot("citadel-after"),
      };
    });
  } catch (err) {
    if (err !== ABORT) {
      const message = errorMessage(err);
      const entry = { viewport: vp.name, step: "viewport-error", ok: false, ms: 0, detail: message };
      localSteps.push(entry);
      allSteps.push(entry);
      recordError(allErrors, { viewport: vp.name, type: "step", step: "viewport-error", message });
      if (!abortedAt) abortedAt = "viewport-error";
    }
  } finally {
    await context.close().catch(() => {});
  }

  const vpErrors = allErrors.filter((entry) => entry.viewport === vp.name);
  const failedSteps = localSteps.filter((entry) => !entry.ok).length;
  const skippedSteps = localSteps.filter((entry) => entry.ok && entry.skipped).length;
  return {
    name: vp.name,
    width: vp.width,
    height: vp.height,
    isMobile: vp.isMobile,
    hasTouch: vp.hasTouch,
    ok: failedSteps === 0 && vpErrors.length === 0 && !abortedAt,
    steps: localSteps.length,
    failedSteps,
    skippedSteps,
    abortedAt,
    errors: vpErrors.length,
    durationMs: Date.now() - vpStarted,
  };
}

async function main() {
  const startedAt = Date.now();
  let args;
  try {
    args = parseArgs(process.argv.slice(2));
  } catch (err) {
    const verdict = {
      ok: false,
      viewports: [],
      errors: [{ viewport: null, type: "fatal", message: errorMessage(err) }],
      steps: [],
    };
    process.stdout.write(`${JSON.stringify(verdict, null, 2)}\n`);
    process.exitCode = 1;
    return;
  }
  if (args.help) {
    process.stderr.write(
      "Usage: node scripts/e2e-game.mjs [--base-url URL] [--out DIR] [--seed SEED]\n" +
        "Env: BASE_URL (used when --base-url is omitted). Prints one JSON verdict to stdout.\n",
    );
    return;
  }

  mkdirSync(path.resolve(args.out), { recursive: true });

  const viewports = [];
  const allErrors = [];
  const allSteps = [];
  let browser = null;
  try {
    browser = await chromium.launch({ headless: true, args: ["--no-sandbox", "--disable-dev-shm-usage"] });
    for (const vp of VIEWPORTS) {
      // One heavy browser process at a time; viewports run sequentially.
      const summary = await runViewport(browser, args, vp, allErrors, allSteps);
      viewports.push(summary);
    }
  } catch (err) {
    recordError(allErrors, { viewport: null, type: "fatal", message: errorMessage(err) });
  } finally {
    await browser?.close().catch(() => {});
  }

  const ok = viewports.length === VIEWPORTS.length && viewports.every((vp) => vp.ok) && allErrors.length === 0;
  const verdict = {
    ok,
    baseUrl: args.baseUrl,
    seed: args.seed,
    out: args.out,
    durationMs: Date.now() - startedAt,
    viewports,
    errors: allErrors,
    steps: allSteps,
  };
  process.stdout.write(`${JSON.stringify(verdict, null, 2)}\n`);
  process.exitCode = ok ? 0 : 1;
}

main().catch((err) => {
  const verdict = {
    ok: false,
    viewports: [],
    errors: [{ viewport: null, type: "fatal", message: errorMessage(err) }],
    steps: [],
  };
  process.stdout.write(`${JSON.stringify(verdict, null, 2)}\n`);
  process.exitCode = 1;
});
