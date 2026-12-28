#!/usr/bin/env node
/**
 * T8 — Web UI responsive + accessibility audit (Playwright/Chromium).
 *
 * Flow (desktop 1440×900 + mobile 390×844, isMobile/hasTouch):
 *   goto → localStorage.clear() → reload → boot → fill seed "audit-seed" →
 *   "Open the client" → dismiss Iselle → citadel → each bottom-rail overlay
 *   (Summon, Tower, Craft, Bonds, Codex, Memorial, Synthesis, Promotion,
 *   Smithy, Gift) → close.
 *
 * For the citadel and every overlay opened, report:
 *   1. document horizontal overflow (documentElement.scrollWidth > innerWidth + 1)
 *   2. visible buttons smaller than 44×44 px
 *   3. visible interactive controls without an accessible name
 *      (text, aria-label, aria-labelledby, or a native <label>)
 *   4. icon-only (textless) buttons missing aria-label / aria-labelledby
 *   5. Escape closes the open overlay (exercised on Summon)
 *   6. visible focus indicator (:focus-visible outline or box-shadow) on the
 *      first 5 tab stops, measured after real Tab key presses
 *   7. console errors / pageerrors, attributed to the state during which they fired
 *
 * Overlay states audit controls inside the open dialog (that is what the user
 * can see); citadel audits the whole document. Focus checks always follow the
 * real tab order, starting from the top of the audited scope.
 *
 * CLI:
 *   node scripts/ui-audit.mjs [--base-url http://127.0.0.1:8080] [--out result.json]
 *   BASE_URL env is honoured when --base-url is absent.
 *
 * Output: compact human table on stderr, JSON {ok, viewports:{desktop,mobile}}
 * on stdout (and written to --out when given). Exit code 1 if any issue.
 * The script never starts or stops the dev server.
 */
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import { pathToFileURL } from "node:url";
import { chromium } from "playwright";

const SEED = "audit-seed";
const MIN_TARGET = 44;
const FOCUS_STOPS = 5;
const DEFAULT_BASE_URL = process.env.BASE_URL || "http://127.0.0.1:8080";

const VIEWPORTS = [
  { name: "desktop", width: 1440, height: 900, isMobile: false, hasTouch: false },
  { name: "mobile", width: 390, height: 844, isMobile: true, hasTouch: true },
];

// Dock trigger label (accessible name prefix), overlay key, expected dialog title.
const OVERLAYS = [
  { key: "summon", label: "Summon", title: "Summoning Plaza" },
  { key: "tower", label: "Tower", title: "Expedition Tower" },
  { key: "craft", label: "Craft", title: "Workshops" },
  { key: "bonds", label: "Bonds", title: "Bonds & Comfort" },
  { key: "codex", label: "Codex", title: "Codex" },
  { key: "memorial", label: "Memorial", title: "Memorial Archive" },
  { key: "synthesis", label: "Synthesis", title: "Synthesis Chamber" },
  { key: "promotion", label: "Promotion", title: "Promotion Chamber" },
  { key: "smithy", label: "Smithy", title: "Smithy" },
  { key: "gift", label: "Gift", title: "Gifting Pavilion" },
];

function parseArgs(argv) {
  const out = { baseUrl: DEFAULT_BASE_URL, out: null, help: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      out.help = true;
    } else if (arg === "--base-url") {
      out.baseUrl = argv[++i];
      if (!out.baseUrl) throw new Error("--base-url requires a value");
    } else if (arg.startsWith("--base-url=")) {
      out.baseUrl = arg.slice("--base-url=".length);
    } else if (arg === "--out") {
      out.out = argv[++i];
      if (!out.out) throw new Error("--out requires a file path");
    } else if (arg.startsWith("--out=")) {
      out.out = arg.slice("--out=".length);
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }
  let parsed;
  try {
    parsed = new URL(out.baseUrl);
  } catch {
    throw new Error(`Invalid --base-url: ${out.baseUrl}`);
  }
  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
    throw new Error(`--base-url must be http(s): ${out.baseUrl}`);
  }
  return out;
}

/* ------------------------------------------------------------------ */
/* In-page collectors (passed to page.evaluate; must be self-contained) */
/* ------------------------------------------------------------------ */

export function collectDomAudit(scopeMode) {
  const MIN = 44;
  const norm = (s) => (s || "").replace(/\s+/g, " ").trim();
  const dialog = scopeMode === "dialog" ? document.querySelector('[role="dialog"]') : null;
  const root = dialog || document.body;
  const htmlSnippet = (el) =>
    norm(el.outerHTML.replace(/<svg[\s\S]*?<\/svg>/gi, "<svg/>")).slice(0, 220);

  const isVisible = (el) => {
    if (!(el instanceof Element)) return false;
    if (el.closest("[hidden]")) return false;
    const cs = getComputedStyle(el);
    if (cs.display === "none" || cs.visibility === "hidden" || cs.visibility === "collapse") return false;
    if (parseFloat(cs.opacity) === 0) return false;
    if (typeof el.checkVisibility === "function") {
      try {
        if (!el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) return false;
      } catch {
        /* older engines */
      }
    }
    if (el.getClientRects().length === 0) return false;
    const r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0;
  };

  const textOf = (el) => norm(el.innerText || el.textContent || "");
  const labelledByText = (el) => {
    const ids = (el.getAttribute("aria-labelledby") || "").split(/\s+/).filter(Boolean);
    if (!ids.length) return "";
    return norm(
      ids
        .map((id) => {
          const n = document.getElementById(id);
          return n ? `${n.getAttribute("aria-label") || ""} ${n.innerText || n.textContent || ""}` : "";
        })
        .join(" "),
    );
  };
  const accessibleName = (el) => {
    const lb = labelledByText(el);
    if (lb) return lb;
    const aria = norm(el.getAttribute("aria-label"));
    if (aria) return aria;
    if (el instanceof HTMLInputElement || el instanceof HTMLSelectElement || el instanceof HTMLTextAreaElement) {
      if (el.labels && el.labels.length) {
        const t = norm([...el.labels].map((l) => l.innerText || l.textContent || "").join(" "));
        if (t) return t;
      }
      if (el instanceof HTMLInputElement) {
        if (["button", "submit", "reset"].includes(el.type) && norm(el.value)) return norm(el.value);
        const alt = norm(el.getAttribute("alt"));
        if (alt) return alt;
      }
    }
    const text = textOf(el);
    if (text) return text;
    const img = el.querySelector("img[alt]");
    if (img && norm(img.getAttribute("alt"))) return norm(img.getAttribute("alt"));
    return "";
  };
  const descriptor = (el) => {
    const r = el.getBoundingClientRect();
    return {
      tag: el.tagName.toLowerCase(),
      role: el.getAttribute("role") || "",
      label: accessibleName(el) || norm(el.getAttribute("title")) || "(no accessible name)",
      width: Math.round(r.width * 10) / 10,
      height: Math.round(r.height * 10) / 10,
      html: htmlSnippet(el),
    };
  };

  const doc = document.documentElement;
  const overflow = {
    scrollWidth: doc.scrollWidth,
    innerWidth: window.innerWidth,
    clientWidth: doc.clientWidth,
    hasOverflow: doc.scrollWidth > window.innerWidth + 1,
  };

  const buttons = [...root.querySelectorAll('button, [role="button"]')].filter(isVisible);
  const smallButtons = [];
  for (const el of buttons) {
    const r = el.getBoundingClientRect();
    if (r.width < MIN || r.height < MIN) smallButtons.push(descriptor(el));
  }

  const controlSelector = [
    "a[href]",
    "button",
    'input:not([type="hidden"])',
    "select",
    "textarea",
    '[role="button"]',
    '[role="link"]',
    '[role="tab"]',
    '[role="switch"]',
    '[role="checkbox"]',
    '[role="radio"]',
    '[role="slider"]',
    '[role="combobox"]',
    '[role="menuitem"]',
    '[role="option"]',
    '[tabindex]:not([tabindex="-1"])',
  ].join(", ");
  const controls = [...new Set([...root.querySelectorAll(controlSelector)])].filter(isVisible);
  const unnamedControls = [];
  for (const el of controls) {
    if (!accessibleName(el)) {
      unnamedControls.push({
        tag: el.tagName.toLowerCase(),
        role: el.getAttribute("role") || "",
        html: htmlSnippet(el),
      });
    }
  }

  const iconOnlyButtonsMissingAriaLabel = [];
  for (const el of buttons) {
    const text = textOf(el);
    if (text) continue;
    const aria = norm(el.getAttribute("aria-label"));
    const lb = labelledByText(el);
    if (aria || lb) continue;
    const hasIcon = !!el.querySelector('svg, img, picture, i, [class*="icon"], [data-icon]');
    iconOnlyButtonsMissingAriaLabel.push({
      tag: el.tagName.toLowerCase(),
      role: el.getAttribute("role") || "",
      hasIcon,
      title: norm(el.getAttribute("title")),
      html: htmlSnippet(el),
    });
  }

  return {
    scope: dialog ? "dialog" : "document",
    dialogTitle: dialog ? dialog.getAttribute("aria-label") || "" : "",
    overflow,
    counts: { visibleButtons: buttons.length, visibleControls: controls.length },
    smallButtons,
    unnamedControls,
    iconOnlyButtonsMissingAriaLabel,
  };
}

export function collectFocusInfo() {
  const norm = (s) => (s || "").replace(/\s+/g, " ").trim();
  const htmlSnippet = (el) =>
    norm(el.outerHTML.replace(/<svg[\s\S]*?<\/svg>/gi, "<svg/>")).slice(0, 180);
  const el = document.activeElement;
  const dialog = document.querySelector('[role="dialog"]');
  if (!el || el === document.body || el === document.documentElement) {
    return {
      focused: false,
      tag: "body",
      role: "",
      label: "",
      focusVisible: false,
      outlineStyle: "none",
      outlineWidth: 0,
      outlineColor: "",
      outlineVisible: false,
      boxShadow: "none",
      boxShadowVisible: false,
      passed: false,
      reason: "no focusable element received focus",
      inDialog: false,
      html: "",
    };
  }
  const cs = getComputedStyle(el);
  let focusVisible = false;
  try {
    focusVisible = el.matches(":focus-visible");
  } catch {
    /* ignore */
  }
  const alphaOf = (color) => {
    if (!color) return 0;
    if (color === "transparent") return 0;
    const m = color.match(/rgba?\(([^)]+)\)/i);
    if (m) {
      const parts = m[1].split(/[,\s/]+/).filter(Boolean);
      return parts.length >= 4 ? parseFloat(parts[3]) : 1;
    }
    if (/^color\(/i.test(color)) {
      const slash = color.match(/\/\s*([\d.]+)(%?)\s*\)/);
      if (slash) return slash[2] === "%" ? parseFloat(slash[1]) / 100 : parseFloat(slash[1]);
      return 1;
    }
    return 1;
  };
  const outlineStyle = cs.outlineStyle || "none";
  const outlineWidth = parseFloat(cs.outlineWidth) || 0;
  const outlineColor = cs.outlineColor || "";
  const outlineVisible = outlineStyle !== "none" && outlineWidth > 0 && alphaOf(outlineColor) > 0;
  const boxShadow = cs.boxShadow && cs.boxShadow !== "none" ? cs.boxShadow : "none";
  const boxShadowVisible = boxShadow !== "none" && boxShadow.trim() !== "";
  const label =
    norm(el.getAttribute("aria-label")) ||
    norm(el.innerText || el.textContent || "") ||
    norm(el.getAttribute("title")) ||
    norm(el.getAttribute("id")) ||
    "";
  const indicatorVisible = outlineVisible || boxShadowVisible;
  return {
    focused: true,
    tag: el.tagName.toLowerCase(),
    role: el.getAttribute("role") || "",
    label: label.slice(0, 80),
    focusVisible,
    outlineStyle,
    outlineWidth,
    outlineColor,
    outlineVisible,
    boxShadow,
    boxShadowVisible,
    passed: focusVisible && indicatorVisible,
    reason: !focusVisible
      ? "active element does not match :focus-visible"
      : indicatorVisible
        ? "visible focus indicator"
        : "focus-visible but outline and box-shadow are none",
    inDialog: !!dialog && dialog.contains(el),
    html: htmlSnippet(el),
  };
}

/* ------------------------------------------------------------------ */
/* Per-state + per-viewport audit                                      */
/* ------------------------------------------------------------------ */

async function captureState(page, stateName, mode) {
  // Put sequential focus at the top of the audited scope so that the first
  // Tab lands on the scope's first tab stop.
  if (mode === "dialog") {
    await page.evaluate(() => {
      const d = document.querySelector('[role="dialog"]');
      if (!d) return false;
      if (!d.hasAttribute("tabindex")) d.setAttribute("tabindex", "-1");
      d.focus({ preventScroll: true });
      return document.activeElement === d;
    });
  } else {
    await page.evaluate(() => {
      const a = document.activeElement;
      if (a && typeof a.blur === "function") a.blur();
    });
  }

  const dom = await page.evaluate(collectDomAudit, mode);
  const stops = [];
  const outOfPageGaps = [];
  let tabPresses = 0;
  // Collect FOCUS_STOPS real in-page tab stops. A Tab press can leave the web
  // content for browser chrome (activeElement falls back to <body>); that is
  // not a page tab stop and has no computed focus style, so keep pressing
  // until five real stops have been evaluated (bounded to avoid stalling).
  const MAX_TAB_PRESSES = 30;
  while (stops.length < FOCUS_STOPS && tabPresses < MAX_TAB_PRESSES) {
    tabPresses += 1;
    await page.keyboard.press("Tab");
    await page.waitForTimeout(40);
    const info = await page.evaluate(collectFocusInfo);
    if (!info.focused) {
      outOfPageGaps.push({ afterStops: stops.length, press: tabPresses, reason: info.reason });
      continue;
    }
    stops.push({ stop: stops.length + 1, press: tabPresses, ...info });
  }
  const shortfall = FOCUS_STOPS - stops.length;
  for (let i = 0; i < shortfall; i++) {
    stops.push({
      stop: stops.length + 1,
      press: null,
      focused: false,
      tag: "none",
      role: "",
      label: "",
      focusVisible: false,
      outlineStyle: "none",
      outlineWidth: 0,
      outlineColor: "",
      outlineVisible: false,
      boxShadow: "none",
      boxShadowVisible: false,
      passed: false,
      reason: `only ${stops.length} in-page tab stop(s) reachable in ${tabPresses} Tab presses`,
      inDialog: false,
      html: "",
    });
  }
  const passed = stops.filter((s) => s.passed).length;
  return {
    state: stateName,
    scope: dom.scope,
    dialogTitle: dom.dialogTitle,
    counts: dom.counts,
    overflow: dom.overflow,
    smallButtons: dom.smallButtons,
    unnamedControls: dom.unnamedControls,
    iconOnlyButtonsMissingAriaLabel: dom.iconOnlyButtonsMissingAriaLabel,
    focusIndicator: {
      stops,
      passed,
      total: stops.length,
      allPassed: passed === stops.length,
      insideDialog: stops.filter((s) => s.inDialog).length,
      dialogScope: mode === "dialog",
      tabPresses,
      outOfPageGaps,
    },
  };
}

function buildViewportResult(vp, states, runtimeErrors, flowErrors, flow, escapeClose, durationMs) {
  const issues = {
    overflow: [],
    smallButtons: [],
    unnamedControls: [],
    iconOnlyButtonsMissingAriaLabel: [],
    escapeClose: [],
    focusIndicator: [],
    consoleErrors: [],
    pageErrors: [],
    flow: [...flowErrors],
  };
  for (const [stateName, s] of Object.entries(states)) {
    if (s.overflow.hasOverflow) {
      issues.overflow.push({
        state: stateName,
        scrollWidth: s.overflow.scrollWidth,
        innerWidth: s.overflow.innerWidth,
      });
    }
    for (const b of s.smallButtons) issues.smallButtons.push({ state: stateName, ...b });
    for (const u of s.unnamedControls) issues.unnamedControls.push({ state: stateName, ...u });
    for (const b of s.iconOnlyButtonsMissingAriaLabel) {
      issues.iconOnlyButtonsMissingAriaLabel.push({ state: stateName, ...b });
    }
    for (const stop of s.focusIndicator.stops) {
      if (stop.passed) continue;
      issues.focusIndicator.push({
        state: stateName,
        stop: stop.stop,
        tag: stop.tag,
        role: stop.role,
        label: stop.label,
        focusVisible: stop.focusVisible,
        outlineStyle: stop.outlineStyle,
        outlineWidth: stop.outlineWidth,
        outlineColor: stop.outlineColor,
        boxShadow: stop.boxShadow,
        reason: stop.reason,
        html: stop.html,
      });
    }
  }
  if (escapeClose.tested && !escapeClose.passed) issues.escapeClose.push({ ...escapeClose });
  for (const e of runtimeErrors) {
    if (e.kind === "console") issues.consoleErrors.push({ state: e.state, text: e.text, url: e.url });
    else issues.pageErrors.push({ state: e.state, text: e.text });
  }
  const issueCount = Object.values(issues).reduce((n, arr) => n + arr.length, 0);
  const allStatesPresent = ["citadel", ...OVERLAYS.map((o) => o.key)].every((k) => Boolean(states[k]));
  const ok = issueCount === 0 && allStatesPresent && escapeClose.tested && escapeClose.passed && flowErrors.length === 0;

  // Non-failing observations (outside the seven audited criteria).
  const notes = [];
  for (const [stateName, s] of Object.entries(states)) {
    if (s.focusIndicator.dialogScope && s.focusIndicator.insideDialog < s.focusIndicator.total) {
      notes.push({
        state: stateName,
        kind: "focus-leaves-dialog",
        detail: `Tab focus left the open dialog after its own controls: ${s.focusIndicator.insideDialog}/${s.focusIndicator.total} audited tab stops stayed inside the dialog (aria-modal dialog has no focus trap; background controls remain in the tab order).`,
      });
    }
  }

  return {
    width: vp.width,
    height: vp.height,
    isMobile: vp.isMobile,
    hasTouch: vp.hasTouch,
    ok,
    issueCount,
    durationMs,
    escapeClose,
    notes,
    states,
    issues,
    flow,
  };
}

async function runViewport(browser, vp, cfg) {
  const started = Date.now();
  const context = await browser.newContext({
    viewport: { width: vp.width, height: vp.height },
    isMobile: vp.isMobile,
    hasTouch: vp.hasTouch,
    deviceScaleFactor: 1,
  });
  const page = await context.newPage();
  page.setDefaultTimeout(15000);
  page.setDefaultNavigationTimeout(45000);

  let currentState = "boot";
  const runtimeErrors = [];
  page.on("console", (msg) => {
    if (msg.type() !== "error") return;
    const loc = msg.location();
    runtimeErrors.push({ state: currentState, kind: "console", text: msg.text(), url: loc?.url || "" });
  });
  page.on("pageerror", (err) => {
    runtimeErrors.push({
      state: currentState,
      kind: "pageerror",
      text: String(err?.message || err),
      stack: String(err?.stack || "").slice(0, 600),
    });
  });

  const flowErrors = [];
  const flow = [];
  const states = {};
  const escapeClose = { state: "summon", tested: false, passed: false, dialogOpenBefore: false, dialogOpenAfter: null };
  const mark = (step, extra = {}) => flow.push({ step, atMs: Date.now() - started, ...extra });
  const fail = (step, err) => {
    const message = String(err?.message || err);
    flowErrors.push({ state: currentState, step, message });
    mark(step, { error: message });
  };

  try {
    // 1. Boot → new game
    const resp = await page.goto(cfg.baseUrl, { waitUntil: "domcontentloaded" });
    mark("goto", { status: resp?.status() ?? 0 });
    await page.evaluate(() => {
      try {
        localStorage.clear();
      } catch {
        /* ignore */
      }
    });
    await page.reload({ waitUntil: "domcontentloaded" });
    const seedInput = page.locator("#account-seed");
    await seedInput.waitFor({ state: "visible", timeout: 30000 });
    mark("boot-visible");
    await seedInput.fill(SEED);
    await page.getByRole("button", { name: /Open the client/i }).click();
    mark("open-client");
    await page.getByRole("button", { name: /^Shift\b/i }).waitFor({ state: "visible", timeout: 20000 });
    const dayOne = /Day\s*1\b/.test(await page.locator("body").innerText().catch(() => ""));
    mark("citadel-visible", { dayOne });

    // 2. Dismiss Iselle (Next… → Dismiss Iselle)
    let iselleClicks = 0;
    for (let i = 0; i < 12; i++) {
      const guide = page.locator('section[aria-label="Guide fairy Iselle"]');
      if ((await guide.count()) === 0) break;
      const next = guide.getByRole("button", { name: /^(Next|Dismiss Iselle)$/i });
      if ((await next.count()) === 0) break;
      await next.first().click();
      iselleClicks += 1;
      await page.waitForTimeout(140);
    }
    if ((await page.locator('section[aria-label="Guide fairy Iselle"]').count()) > 0) {
      throw new Error("Iselle guide card did not dismiss");
    }
    mark("iselle-dismissed", { clicks: iselleClicks });

    // 3. Citadel
    currentState = "citadel";
    await page.waitForTimeout(250);
    states.citadel = await captureState(page, "citadel", "document");
    mark("audited-citadel");

    // 4. Overlays
    for (const ov of OVERLAYS) {
      currentState = ov.key;
      const step = `overlay:${ov.key}`;
      try {
        // Safety net: never let a stale dialog block the next trigger.
        if ((await page.locator('[role="dialog"]').count()) > 0) {
          await page.keyboard.press("Escape");
          await page
            .waitForFunction(() => !document.querySelector('[role="dialog"]'), { timeout: 2500 })
            .catch(() => {});
        }
        const trigger = page.getByRole("button", { name: new RegExp(`^${ov.label}\\b`, "i") });
        await trigger.first().waitFor({ state: "visible", timeout: 8000 });
        await trigger.first().click({ timeout: 8000 });
        const dialog = page.locator('[role="dialog"]');
        await dialog.first().waitFor({ state: "visible", timeout: 8000 });
        const openedTitle = (await dialog.first().getAttribute("aria-label")) || "";
        await page.waitForTimeout(350); // let the open animation settle before measuring
        const stateResult = await captureState(page, ov.key, "dialog");
        stateResult.expectedTitle = ov.title;
        stateResult.openedTitle = openedTitle;
        states[ov.key] = stateResult;
        mark(step, { openedTitle, titleMatches: openedTitle === ov.title });

        // 5. Close. Escape is exercised on Summon; the others use their close button.
        if (ov.key === "summon") {
          escapeClose.tested = true;
          escapeClose.dialogOpenBefore = (await page.locator('[role="dialog"]').count()) > 0;
          await page.keyboard.press("Escape");
          const closed = await page
            .waitForFunction(() => !document.querySelector('[role="dialog"]'), { timeout: 2500 })
            .then(() => true)
            .catch(() => false);
          escapeClose.dialogOpenAfter = !closed;
          escapeClose.passed = escapeClose.dialogOpenBefore && closed;
          mark("escape-summon", { passed: escapeClose.passed });
          if (!closed) {
            flowErrors.push({ state: "summon", step: "escape-close", message: "Dialog remained open after Escape" });
          }
        } else {
          const closeBtn = dialog.first().getByRole("button", { name: /^Close\b/i }).first();
          if ((await closeBtn.count()) > 0) {
            await closeBtn.click({ timeout: 5000 }).catch((e) => fail(`${step}:close-click`, e));
          } else {
            fail(`${step}:close-button`, new Error("No close button named /^Close/ inside dialog"));
          }
          let closed = await page
            .waitForFunction(() => !document.querySelector('[role="dialog"]'), { timeout: 2500 })
            .then(() => true)
            .catch(() => false);
          if (!closed) {
            await page.keyboard.press("Escape");
            closed = await page
              .waitForFunction(() => !document.querySelector('[role="dialog"]'), { timeout: 2500 })
              .then(() => true)
              .catch(() => false);
            if (!closed) fail(`${step}:close`, new Error("Dialog did not close via close button or Escape"));
          }
        }
      } catch (err) {
        fail(step, err);
        try {
          if ((await page.locator('[role="dialog"]').count()) > 0) {
            await page.keyboard.press("Escape");
            await page
              .waitForFunction(() => !document.querySelector('[role="dialog"]'), { timeout: 2500 })
              .catch(() => {});
          }
        } catch {
          /* ignore recovery errors */
        }
      }
    }

    currentState = "post-flow";
    await page.waitForTimeout(300);
    mark("complete");
  } catch (err) {
    fail("flow", err);
  }

  await page.waitForTimeout(150);
  await context.close().catch(() => {});

  return buildViewportResult(vp, states, runtimeErrors, flowErrors, flow, escapeClose, Date.now() - started);
}

/* ------------------------------------------------------------------ */
/* Reporting                                                           */
/* ------------------------------------------------------------------ */

function printTable(result) {
  const pad = (v, n) => String(v).padEnd(n);
  const lines = [];
  lines.push(`${pad("viewport", 8)}  ${pad("state", 10)}  ${pad("overflow", 8)}  ${pad("small", 5)}  ${pad("unnamed", 7)}  ${pad("icon", 4)}  ${pad("focus", 5)}  ${pad("errs", 4)}  flow`);
  lines.push(`${"-".repeat(8)}  ${"-".repeat(10)}  ${"-".repeat(8)}  ${"-".repeat(5)}  ${"-".repeat(7)}  ${"-".repeat(4)}  ${"-".repeat(5)}  ${"-".repeat(4)}  ----`);
  for (const [name, vp] of Object.entries(result.viewports)) {
    const stateNames = Object.keys(vp.states);
    if (!stateNames.length) {
      lines.push(`${pad(name, 8)}  (no states audited)`);
      continue;
    }
    for (const sName of stateNames) {
      const s = vp.states[sName];
      const errs =
        vp.issues.consoleErrors.filter((e) => e.state === sName).length +
        vp.issues.pageErrors.filter((e) => e.state === sName).length;
      const ov = s.overflow.hasOverflow ? `+${s.overflow.scrollWidth - s.overflow.innerWidth}px` : "ok";
      const flowCount = vp.issues.flow.filter((e) => e.state === sName).length;
      lines.push(
        [
          pad(name, 8),
          pad(sName, 10),
          pad(ov, 8),
          pad(s.smallButtons.length, 5),
          pad(s.unnamedControls.length, 7),
          pad(s.iconOnlyButtonsMissingAriaLabel.length, 4),
          pad(`${s.focusIndicator.passed}/${s.focusIndicator.total}`, 5),
          pad(errs, 4),
          String(flowCount),
        ].join("  "),
      );
    }
  }
  lines.push("");
  for (const [name, vp] of Object.entries(result.viewports)) {
    const esc = vp.escapeClose.tested ? (vp.escapeClose.passed ? "PASS" : "FAIL") : "NOT TESTED";
    lines.push(`escape(${name})=${esc}  issues=${vp.issueCount}  notes=${vp.notes.length}  ok=${vp.ok}`);
    for (const note of vp.notes) lines.push(`  note[${name}/${note.state}] ${note.kind}: ${note.detail}`);
  }
  lines.push(`RESULT ok=${result.ok} totalIssues=${result.totalIssues}`);
  console.error(lines.join("\n"));
}

async function main() {
  let args;
  try {
    args = parseArgs(process.argv.slice(2));
  } catch (err) {
    const failure = { ok: false, error: String(err?.message || err) };
    console.log(JSON.stringify(failure, null, 2));
    console.error(failure.error);
    process.exitCode = 1;
    return;
  }
  if (args.help) {
    console.error("Usage: node scripts/ui-audit.mjs [--base-url http://127.0.0.1:8080] [--out result.json]");
    return;
  }

  const startedAt = new Date().toISOString();
  const t0 = Date.now();
  let browser = null;
  try {
    browser = await chromium.launch({
      headless: true,
      args: ["--no-sandbox", "--disable-dev-shm-usage"],
    });

    const viewports = {};
    for (const vp of VIEWPORTS) {
      viewports[vp.name] = await runViewport(browser, vp, args);
    }

    const viewportOk = Object.values(viewports).every((v) => v.ok);
    const totalIssues = Object.values(viewports).reduce((n, v) => n + v.issueCount, 0);
    const result = {
      ok: viewportOk,
      baseUrl: args.baseUrl,
      seed: SEED,
      startedAt,
      durationMs: Date.now() - t0,
      totalIssues,
      viewports,
    };

    if (args.out) {
      mkdirSync(dirname(args.out), { recursive: true });
      writeFileSync(args.out, JSON.stringify(result, null, 2));
    }
    printTable(result);
    console.log(JSON.stringify(result, null, 2));
    process.exitCode = result.ok ? 0 : 1;
  } catch (err) {
    const failure = {
      ok: false,
      baseUrl: args.baseUrl,
      error: String(err?.message || err),
      stack: String(err?.stack || "").slice(0, 1200),
    };
    try {
      if (args.out) {
        mkdirSync(dirname(args.out), { recursive: true });
        writeFileSync(args.out, JSON.stringify(failure, null, 2));
      }
    } catch {
      /* ignore write failure */
    }
    console.log(JSON.stringify(failure, null, 2));
    console.error(`ui-audit failed: ${failure.error}`);
    process.exitCode = 1;
  } finally {
    await browser?.close().catch(() => {});
  }
}

const invokedDirectly = Boolean(process.argv[1]) && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invokedDirectly) await main();
