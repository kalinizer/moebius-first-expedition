/** SplitMix64. Streams are isolated: hero pulls never advance dungeon rolls. */

export function splitmix64(seed: bigint): () => bigint {
  let x = seed & 0xffffffffffffffffn;
  return () => {
    x = (x + 0x9e3779b97f4a7c15n) & 0xffffffffffffffffn;
    let z = x;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & 0xffffffffffffffffn;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & 0xffffffffffffffffn;
    return (z ^ (z >> 31n)) & 0xffffffffffffffffn;
  };
}

export function mixHash(parts: (string | number | bigint)[]): bigint {
  let h = 0x6a09e667f3bcc909n;
  const enc = new TextEncoder();
  for (const part of parts) {
    const bytes = enc.encode(String(part));
    for (const b of bytes) {
      h = (h ^ BigInt(b)) * 0x100000001b3n;
      h &= 0xffffffffffffffffn;
    }
    h = (h ^ 0x9e3779b97f4a7c15n) & 0xffffffffffffffffn;
  }
  return h;
}

export interface Rng {
  next: () => number;
  int: (max: number) => number;
  pick: <T>(arr: readonly T[]) => T;
  chance: (p: number) => boolean;
  range: (min: number, max: number) => number;
  fork: (tag: string, index: number) => Rng;
}

export function makeRng(seed: bigint): Rng {
  const nextU = splitmix64(seed || 1n);
  const api: Rng = {
    next: () => Number(nextU() & 0xffffffn) / 0x1000000,
    int: (max: number) => Math.floor(api.next() * max),
    pick: (arr) => arr[Math.max(0, api.int(arr.length))] as (typeof arr)[number],
    chance: (p: number) => api.next() < p,
    range: (min: number, max: number) => min + api.next() * (max - min),
    fork: (tag: string, index: number) => makeRng(mixHash([seed.toString(), tag, index])),
  };
  return api;
}

export function rngFromMaster(masterSeed: string, tag: string, index: number): Rng {
  return makeRng(mixHash([masterSeed, tag, index]));
}

export function rollWeighted(rng: Rng, weights: number[]): number {
  const total = weights.reduce((a, b) => a + b, 0);
  let t = rng.next() * total;
  for (let i = 0; i < weights.length; i++) {
    t -= weights[i]!;
    if (t <= 0) return i;
  }
  return weights.length - 1;
}
