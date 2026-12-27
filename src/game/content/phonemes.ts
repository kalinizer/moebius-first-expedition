import type { Rng } from "@/game/rng";

type SyllableSet = { onset: string[]; vowel: string[]; coda: string[] };

const SETS: Record<string, SyllableSet> = {
  ash: {
    onset: ["k", "v", "s", "m", "r", "t", "n", "l"],
    vowel: ["a", "e", "i", "o", "au", "ei", "ou", "y"],
    coda: ["n", "r", "th", "l", "s", "m", "sh", ""],
  },
  nord: {
    onset: ["br", "sk", "h", "f", "g", "dr", "v", "j"],
    vowel: ["a", "o", "u", "ei", "au", "i", "y", "ae"],
    coda: ["rn", "ld", "k", "g", "n", "r", "st", ""],
  },
  river: {
    onset: ["l", "n", "s", "m", "y", "sh", "w", "p"],
    vowel: ["a", "e", "i", "oi", "ae", "u", "ia", "o"],
    coda: ["n", "l", "r", "s", "th", "m", "nn", ""],
  },
  sand: {
    onset: ["q", "z", "s", "k", "h", "t", "b", "d"],
    vowel: ["a", "i", "u", "aa", "e", "o", "ai", "ou"],
    coda: ["r", "n", "sh", "d", "l", "m", "z", ""],
  },
  veil: {
    onset: ["th", "v", "s", "n", "l", "m", "r", "f"],
    vowel: ["e", "i", "ae", "y", "a", "ei", "o", "u"],
    coda: ["n", "th", "l", "s", "r", "m", "ss", ""],
  },
  iron: {
    onset: ["k", "g", "t", "d", "b", "p", "r", "st"],
    vowel: ["a", "o", "e", "u", "i", "au", "oe", "y"],
    coda: ["n", "k", "r", "d", "m", "l", "t", ""],
  },
};

export const PHONEME_KEYS: string[] = Object.keys(SETS);

function setFor(key: string): SyllableSet {
  return SETS[key] ?? SETS.ash!;
}

function cap(word: string): string {
  if (!word) return word;
  return word.charAt(0).toUpperCase() + word.slice(1);
}

function syllable(rng: Rng, set: SyllableSet): string {
  return `${rng.pick(set.onset)}${rng.pick(set.vowel)}${rng.pick(set.coda)}`;
}

function word(rng: Rng, set: SyllableSet, chunks: number): string {
  let out = "";
  for (let i = 0; i < chunks; i++) out += syllable(rng, set);
  return cap(out);
}

export function composeName(rng: Rng, key: string): string {
  const set = setFor(key);
  const first = word(rng, set, rng.chance(0.45) ? 2 : 1);
  const family = word(rng, set, 2);
  return `${first} ${family}`;
}

const WORLD_SUFFIX = ["Reach", "Hall", "Mere", "Spire", "Waste", "Fen", "March", "Vault"];

export function composeWorld(rng: Rng, key: string): string {
  const set = setFor(key);
  const stem = word(rng, set, 2);
  return rng.chance(0.55) ? `${stem} ${rng.pick(WORLD_SUFFIX)}` : stem;
}
