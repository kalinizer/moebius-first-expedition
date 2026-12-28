// Resolve hook for the headless game test runner.
// Maps the `@/...` alias to `<repo>/src/...` (adding `.ts`/`.tsx` or `/index.ts`)
// and falls back to Node's default resolver for everything else.
import { statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const EXTENSIONS = [".ts", ".tsx", ".mts", ".js", ".mjs"];

function isFile(candidate) {
  try {
    return statSync(candidate).isFile();
  } catch {
    return false;
  }
}

function resolveFile(base) {
  if (isFile(base)) return base;
  for (const ext of EXTENSIONS) {
    if (isFile(base + ext)) return base + ext;
  }
  for (const ext of EXTENSIONS) {
    const index = path.join(base, "index" + ext);
    if (isFile(index)) return index;
  }
  return null;
}

function fileFromUrl(url) {
  try {
    return fileURLToPath(url);
  } catch {
    return null;
  }
}

function resolveRelative(specifier, context) {
  if (!specifier.startsWith("./") && !specifier.startsWith("../")) return null;
  const parent = context.parentURL ? fileFromUrl(context.parentURL) : null;
  if (!parent) return null;
  return resolveFile(path.resolve(path.dirname(parent), specifier));
}

export function resolve(specifier, context, nextResolve) {
  if (specifier.startsWith("@/")) {
    const hit = resolveFile(path.join(repoRoot, "src", specifier.slice(2)));
    if (hit) return { url: pathToFileURL(hit).href, shortCircuit: true };
  }
  try {
    return nextResolve(specifier, context);
  } catch (error) {
    const hit = resolveRelative(specifier, context);
    if (hit) return { url: pathToFileURL(hit).href, shortCircuit: true };
    throw error;
  }
}
