// Registered with `node --import ./scripts/game-test-register.mjs`.
// `module.registerHooks` is synchronous, so it needs no worker thread and emits
// no deprecation warning on Node 22.15+ / 26.
import { registerHooks } from "node:module";
import { resolve } from "./game-test-loader.mjs";

registerHooks({ resolve });
