/** Tiny WebAudio cue helper. Optional polish: every call is guarded and silent on failure. */

export type Cue = "click" | "error" | "summon" | "victory" | "defeat";

let shared: AudioContext | null = null;
let lastClick = 0;

function context(): AudioContext | null {
  if (typeof window === "undefined") return null;
  try {
    if (!shared) {
      const Ctor =
        window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!Ctor) return null;
      shared = new Ctor();
    }
    if (shared.state === "suspended") void shared.resume().catch(() => undefined);
    return shared;
  } catch {
    return null;
  }
}

function tone(
  audio: AudioContext,
  frequency: number,
  start: number,
  duration: number,
  peak: number,
  shape: OscillatorType = "triangle",
): void {
  const osc = audio.createOscillator();
  const gain = audio.createGain();
  osc.type = shape;
  osc.frequency.setValueAtTime(frequency, start);
  gain.gain.setValueAtTime(0.0001, start);
  gain.gain.exponentialRampToValueAtTime(peak, start + 0.012);
  gain.gain.exponentialRampToValueAtTime(0.0001, start + duration);
  osc.connect(gain);
  gain.connect(audio.destination);
  osc.start(start);
  osc.stop(start + duration + 0.03);
}

/** Play a short synthesized cue. Only call from a user gesture or right after one. */
export function playCue(cue: Cue): void {
  try {
    const nowMs = typeof performance !== "undefined" ? performance.now() : 0;
    if (cue === "click") {
      if (nowMs - lastClick < 45) return;
      lastClick = nowMs;
    }
    const audio = context();
    if (!audio) return;
    const t = audio.currentTime + 0.01;
    if (cue === "click") {
      tone(audio, 640, t, 0.05, 0.014, "square");
    } else if (cue === "error") {
      tone(audio, 190, t, 0.14, 0.022, "sawtooth");
    } else if (cue === "summon") {
      tone(audio, 523.25, t, 0.14, 0.024);
      tone(audio, 659.25, t + 0.08, 0.14, 0.024);
      tone(audio, 783.99, t + 0.16, 0.26, 0.028);
    } else if (cue === "victory") {
      tone(audio, 523.25, t, 0.16, 0.026);
      tone(audio, 659.25, t + 0.11, 0.16, 0.026);
      tone(audio, 783.99, t + 0.22, 0.16, 0.026);
      tone(audio, 1046.5, t + 0.33, 0.42, 0.03);
    } else if (cue === "defeat") {
      tone(audio, 392, t, 0.22, 0.026);
      tone(audio, 311.13, t + 0.16, 0.22, 0.026);
      tone(audio, 233.08, t + 0.32, 0.46, 0.028);
    }
  } catch {
    /* Audio is optional; never let it break the game. */
  }
}

/** Warm the context on the first pointer gesture so later cues are not blocked. */
export function unlockAudio(): void {
  try {
    context();
  } catch {
    /* ignore */
  }
}
