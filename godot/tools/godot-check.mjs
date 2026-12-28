#!/usr/bin/env node
// godot-check.mjs — two-phase headless Godot validation wrapper (Node ESM, no deps).
//
// Protocol (godot/AGENTS.md §1):
//   1. <godot> --headless --path <project> --import                 (timeout 120 s)
//   2. <godot> --headless --path <project> --script res://tests/HeadlessSuite.gd
//                                                                  (timeout 300 s / --timeout)
//
// Raw Godot output is streamed to stderr unless --quiet is passed, so stdout is
// always exactly one JSON document:
//   {ok, godot, project, import:{exit, errors, ms}, suite:{exit, passed, failed,
//    suites, errors, ms, result}, tail}
// Exit code 0 only when both phases exit 0 and neither emitted SCRIPT ERROR / ERROR: lines.

import { spawn } from 'node:child_process';
import { accessSync, constants as fsConstants, existsSync, statSync } from 'node:fs';
import path from 'node:path';
import process from 'node:process';

const IMPORT_TIMEOUT_SEC = 120;
const DEFAULT_SUITE_TIMEOUT_SEC = 300;
const DEFAULT_PROJECT = 'godot';
const SUITE_SCRIPT = 'res://tests/HeadlessSuite.gd';
const FALLBACK_BIN = '/tmp/opencode/bin/godot';
const TAIL_LINES = 30;

const USAGE = `Usage: node godot/tools/godot-check.mjs [options]

Runs Godot's two-phase headless validation and prints a JSON verdict on stdout.

Options:
  --godot <path>      Godot binary (default: $GODOT_BIN, ${FALLBACK_BIN}, or "godot" on PATH)
  --project <dir>     Godot project directory (default: ${DEFAULT_PROJECT})
  --timeout <sec>     Suite timeout in seconds (default: ${DEFAULT_SUITE_TIMEOUT_SEC})
  --quiet             Suppress raw Godot output streaming to stderr
  --help, -h          Show this help

Exit codes: 0 only when both phases exit 0 with zero SCRIPT ERROR / ERROR: lines;
1 when any check fails or the binary is missing; 2 on invalid usage.`;

function parseArgs(argv) {
  const opts = {
    godot: null,
    project: DEFAULT_PROJECT,
    timeout: DEFAULT_SUITE_TIMEOUT_SEC,
    quiet: false,
    help: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--quiet' || arg === '-q') {
      opts.quiet = true;
    } else if (arg === '--help' || arg === '-h') {
      opts.help = true;
    } else if (arg === '--godot' || arg === '--project' || arg === '--timeout') {
      const value = argv[++i];
      if (value === undefined || value === '') {
        throw new Error(`missing value for ${arg}`);
      }
      assignOption(opts, arg, value);
    } else if (arg.startsWith('--godot=') || arg.startsWith('--project=') || arg.startsWith('--timeout=')) {
      const eq = arg.indexOf('=');
      const name = arg.slice(0, eq);
      const value = arg.slice(eq + 1);
      if (value === '') throw new Error(`missing value for ${name}`);
      assignOption(opts, name, value);
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  return opts;
}

function assignOption(opts, name, value) {
  if (name === '--godot') {
    opts.godot = value;
  } else if (name === '--project') {
    opts.project = value;
  } else if (name === '--timeout') {
    const seconds = Number(value);
    if (!Number.isFinite(seconds) || seconds <= 0) {
      throw new Error(`--timeout must be a positive number of seconds, got: ${value}`);
    }
    opts.timeout = seconds;
  }
}

function isExecutableFile(file) {
  try {
    if (!statSync(file).isFile()) return false;
    accessSync(file, fsConstants.X_OK);
    return true;
  } catch {
    return false;
  }
}

function findOnPath(name) {
  const pathEnv = process.env.PATH || '';
  for (const dir of pathEnv.split(path.delimiter)) {
    if (!dir) continue;
    const candidate = path.join(dir, name);
    if (isExecutableFile(candidate)) return candidate;
  }
  return null;
}

function locateGodot(explicit) {
  if (explicit) {
    const resolved = path.resolve(explicit);
    if (isExecutableFile(resolved)) return { bin: resolved, source: '--godot' };
    return { bin: null, source: '--godot', error: `--godot path is not an executable file: ${resolved}` };
  }
  const fromEnv = process.env.GODOT_BIN;
  if (fromEnv) {
    const resolved = path.resolve(fromEnv);
    if (isExecutableFile(resolved)) return { bin: resolved, source: 'GODOT_BIN' };
    return { bin: null, source: 'GODOT_BIN', error: `GODOT_BIN is not an executable file: ${resolved}` };
  }
  const fallback = path.resolve(FALLBACK_BIN);
  if (isExecutableFile(fallback)) return { bin: fallback, source: 'fallback' };
  const onPath = findOnPath('godot');
  if (onPath) return { bin: onPath, source: 'PATH' };
  return {
    bin: null,
    source: 'none',
    error: `Godot binary not found (checked --godot, GODOT_BIN, ${FALLBACK_BIN}, and "godot" on PATH)`,
  };
}

function countErrorLines(text) {
  let errors = 0;
  for (const line of text.split(/\r?\n/)) {
    if (/SCRIPT ERROR/.test(line) || /ERROR:/.test(line)) errors++;
  }
  return errors;
}

function runProcess(bin, args, timeoutSec, stream) {
  return new Promise((resolve) => {
    const startedAt = process.hrtime.bigint();
    let stdout = '';
    let stderr = '';
    let combined = '';
    let timedOut = false;
    let settled = false;
    let killTimer = null;
    let timeoutTimer = null;

    let child;
    try {
      child = spawn(bin, args, {
        stdio: ['ignore', 'pipe', 'pipe'],
        env: process.env,
        // Own process group on POSIX so timeouts can kill grandchildren too.
        detached: process.platform !== 'win32',
      });
    } catch (err) {
      const ms = Number(process.hrtime.bigint() - startedAt) / 1e6;
      resolve({
        exit: null,
        stdout: '',
        stderr: String(err && err.message ? err.message : err),
        combined: String(err && err.message ? err.message : err),
        ms: Math.round(ms),
        timedOut: false,
        spawnError: String(err && err.message ? err.message : err),
      });
      return;
    }

    const finish = (code, signal, spawnError) => {
      if (settled) return;
      settled = true;
      clearTimeout(timeoutTimer);
      if (killTimer) clearTimeout(killTimer);
      const ms = Math.round(Number(process.hrtime.bigint() - startedAt) / 1e6);
      let exit = code;
      if (exit === null || exit === undefined) {
        if (timedOut) exit = 124;
        else if (signal) exit = 128 + (typeof signal === 'number' ? signal : 0);
        else exit = 1;
      }
      resolve({
        exit,
        stdout,
        stderr,
        combined,
        ms,
        timedOut,
        ...(spawnError ? { spawnError } : {}),
      });
    };

    const killTree = (signal) => {
      if (process.platform !== 'win32' && child.pid) {
        try {
          process.kill(-child.pid, signal);
          return;
        } catch {
          /* fall through to direct kill */
        }
      }
      try {
        child.kill(signal);
      } catch {
        /* ignore */
      }
    };

    timeoutTimer = setTimeout(() => {
      timedOut = true;
      killTree('SIGTERM');
      killTimer = setTimeout(() => killTree('SIGKILL'), 3000);
      killTimer.unref?.();
    }, Math.max(1, Math.round(timeoutSec * 1000)));
    timeoutTimer.unref?.();

    const handleChunk = (which, chunk) => {
      const text = chunk.toString('utf8');
      if (which === 'stdout') stdout += text;
      else stderr += text;
      combined += text;
      if (!stream) return;
      try {
        // Stream raw output to stderr so stdout stays pure JSON.
        process.stderr.write(text);
      } catch {
        /* ignore EPIPE */
      }
    };

    child.stdout?.on('data', (chunk) => handleChunk('stdout', chunk));
    child.stderr?.on('data', (chunk) => handleChunk('stderr', chunk));
    child.on('error', (err) => {
      const msg = String(err && err.message ? err.message : err);
      finish(null, null, msg);
    });
    child.on('close', (code, signal) => finish(code, signal, null));
  });
}

function parseResultLine(text) {
  const re = /=== RESULT:\s*(\d+)\s+passed,\s*(\d+)\s+failed\s+across\s+(\d+)\s+suites(?:\s*\((\d+)\s+skipped\))?\s*===/g;
  let match;
  let last = null;
  while ((match = re.exec(text)) !== null) {
    last = {
      passed: Number(match[1]),
      failed: Number(match[2]),
      suites: Number(match[3]),
      skipped: match[4] !== undefined ? Number(match[4]) : 0,
    };
  }
  return last;
}

function parseSuiteSummaries(text) {
  const re = /^\[suite summary\]\s+(.+?):\s+(\d+)\s+passed,\s+(\d+)\s+failed\s*$/gm;
  const summaries = [];
  let match;
  while ((match = re.exec(text)) !== null) {
    summaries.push({
      file: match[1].trim(),
      passed: Number(match[2]),
      failed: Number(match[3]),
    });
  }
  return summaries;
}

function parseSuiteMarker(text) {
  const re = /^HEADLESS SUITE\s+(PASSED|FAILED)\b.*$/gm;
  let match;
  let last = null;
  while ((match = re.exec(text)) !== null) {
    last = { result: match[1], line: match[0].trim() };
  }
  return last;
}

function tailOf(text) {
  const lines = text.replace(/\r\n/g, '\n').split('\n');
  while (lines.length > 0 && lines[lines.length - 1].trim() === '') lines.pop();
  return lines.slice(-TAIL_LINES).join('\n');
}

async function main() {
  let opts;
  try {
    opts = parseArgs(process.argv.slice(2));
  } catch (err) {
    process.stderr.write(`godot-check: ${err.message}\n\n${USAGE}\n`);
    process.exit(2);
  }

  if (opts.help) {
    process.stdout.write(`${USAGE}\n`);
    process.exit(0);
  }

  const project = path.resolve(opts.project);
  const located = locateGodot(opts.godot);
  const result = {
    ok: false,
    godot: located.bin,
    project,
    import: { exit: null, errors: 0, ms: 0 },
    suite: {
      exit: null,
      passed: 0,
      failed: 0,
      suites: 0,
      errors: 0,
      ms: 0,
      result: null,
    },
    tail: '',
  };

  if (!located.bin) {
    result.tail = located.error || 'Godot binary not found';
    if (located.error) process.stderr.write(`godot-check: ${located.error}\n`);
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    process.exit(1);
  }

  if (!existsSync(project) || !statSync(project).isDirectory()) {
    const message = `Godot project directory not found: ${project}`;
    result.tail = message;
    process.stderr.write(`godot-check: ${message}\n`);
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    process.exit(1);
  }

  const stream = !opts.quiet;
  if (stream) {
    process.stderr.write(`[godot-check] godot: ${located.bin} (${located.source})\n`);
    process.stderr.write(`[godot-check] project: ${project}\n`);
    process.stderr.write(`[godot-check] phase 1/2: --headless --path <project> --import (timeout ${IMPORT_TIMEOUT_SEC}s)\n`);
  }

  let combinedAll = '';
  const importRun = await runProcess(
    located.bin,
    ['--headless', '--path', project, '--import'],
    IMPORT_TIMEOUT_SEC,
    stream
  );
  combinedAll += importRun.combined;
  result.import = {
    exit: importRun.exit,
    errors: countErrorLines(importRun.combined),
    ms: importRun.ms,
  };
  if (importRun.timedOut) result.import.timed_out = true;
  if (importRun.spawnError) result.import.spawn_error = importRun.spawnError;

  if (stream) {
    process.stderr.write(
      `\n[godot-check] phase 2/2: --headless --path <project> --script ${SUITE_SCRIPT} (timeout ${opts.timeout}s)\n`
    );
  }

  const suiteRun = await runProcess(
    located.bin,
    ['--headless', '--path', project, '--script', SUITE_SCRIPT],
    opts.timeout,
    stream
  );
  combinedAll += suiteRun.combined;

  const parsed = parseResultLine(suiteRun.combined);
  const summaries = parseSuiteSummaries(suiteRun.combined);
  const marker = parseSuiteMarker(suiteRun.combined);

  let passed = parsed ? parsed.passed : 0;
  let failed = parsed ? parsed.failed : 0;
  let suites = parsed ? parsed.suites : 0;
  if (!parsed && summaries.length > 0) {
    passed = summaries.reduce((sum, s) => sum + s.passed, 0);
    failed = summaries.reduce((sum, s) => sum + s.failed, 0);
    suites = summaries.length;
  }

  result.suite = {
    exit: suiteRun.exit,
    passed,
    failed,
    suites,
    errors: countErrorLines(suiteRun.combined),
    ms: suiteRun.ms,
    result: marker ? marker.result : null,
  };
  if (marker && marker.line && marker.result === 'FAILED' && /no suites executed/.test(marker.line)) {
    result.suite.result_detail = marker.line;
  }
  if (parsed && parsed.skipped > 0) result.suite.skipped = parsed.skipped;
  if (summaries.length > 0) result.suite.summaries = summaries;
  if (suiteRun.timedOut) result.suite.timed_out = true;
  if (suiteRun.spawnError) result.suite.spawn_error = suiteRun.spawnError;

  if (importRun.timedOut) combinedAll += '\n[godot-check] import timed out\n';
  if (suiteRun.timedOut) combinedAll += '\n[godot-check] suite timed out\n';
  result.tail = tailOf(combinedAll);

  result.ok =
    result.import.exit === 0 &&
    result.suite.exit === 0 &&
    result.import.errors === 0 &&
    result.suite.errors === 0 &&
    !importRun.timedOut &&
    !suiteRun.timedOut &&
    !importRun.spawnError &&
    !suiteRun.spawnError;

  if (stream) {
    process.stderr.write(`\n[godot-check] ok=${result.ok}\n`);
  }
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  process.exit(result.ok ? 0 : 1);
}

main().catch((err) => {
  process.stderr.write(`godot-check: unexpected error: ${err && err.stack ? err.stack : err}\n`);
  process.exit(1);
});
