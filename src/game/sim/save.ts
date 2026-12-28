import { FACILITY_META, HOUSING_CAP, SAVE_KEY } from "@/game/balance";
import { ENGRAVINGS } from "@/game/content/engravings";
import { mixHash } from "@/game/rng";
import type {
  Aptitudes,
  Archetype,
  Bag,
  Banner,
  CombatState,
  CombatUnit,
  Debrief,
  Difficulty,
  Dimension,
  FacilityId,
  FacilityState,
  Faction,
  GameSnapshot,
  Hero,
  LogLine,
  LogTone,
  MemorialRelic,
  PromoTrial,
  Relation,
  Screen,
  StarRank,
  Station,
  SummonFlash,
} from "@/game/types";

type UnknownRecord = Record<string, unknown>;

const DIFFICULTIES = ["standard", "hardcore", "unmeasurable"] as const satisfies readonly Difficulty[];
const FACTIONS = ["Loyalist", "Rebel", "Exile"] as const satisfies readonly Faction[];
const ARCHETYPES = ["melee", "ranged", "magic", "support"] as const satisfies readonly Archetype[];
const STATIONS = ["idle", "training", "smithy", "mess", "alchemy", "tactics", "infirmary"] as const satisfies readonly Station[];
const SCREENS = ["boot", "citadel", "combat", "debrief"] as const satisfies readonly Screen[];
const LOG_TONES = ["info", "gold", "good", "bad", "violet"] as const satisfies readonly LogTone[];
const RELATION_KINDS = ["pact", "rift", "jealous", "kin"] as const satisfies readonly Relation["kind"][];
const BANNERS = ["normal", "advanced"] as const satisfies readonly Banner[];
const OVERLAYS = [
  "dossier",
  "summon",
  "synthesis",
  "promotion",
  "smithy",
  "memorial",
  "gift",
  "codex",
  "tower",
  "craft",
  "relations",
] as const;
const UNIT_ANIMS = ["idle", "walk", "attack", "block", "hit", "death", "weapon_swing"] as const;
const COMBAT_STATUSES = ["live", "victory", "defeat", "extract"] as const satisfies readonly CombatState["status"][];
const UNIT_ARCHETYPES = ["melee", "ranged", "magic", "support", "beast"] as const satisfies readonly CombatUnit["archetype"][];

const DEFAULT_PALETTE: Hero["palette"] = ["#c4a484", "#4a3b32", "#6b7280", "#d6d3d1"];
const DEFAULT_APTITUDES: Aptitudes = { smith: 20, wood: 20, alchemy: 20, cook: 20, tactics: 20 };
const DEFAULT_ENGRAVING = ENGRAVINGS[0]?.name ?? "Wind Arrow";

function clamp(n: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, n));
}

function isRecord(value: unknown): value is UnknownRecord {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function asRecord(value: unknown): UnknownRecord {
  return isRecord(value) ? value : {};
}

function str(value: unknown, fallback = ""): string {
  return typeof value === "string" ? value : fallback;
}

function bool(value: unknown, fallback = false): boolean {
  return typeof value === "boolean" ? value : fallback;
}

function num(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) ? value : fallback;
}

function int(value: unknown, fallback: number, min?: number, max?: number): number {
  let n = Math.floor(num(value, fallback));
  if (min !== undefined) n = Math.max(min, n);
  if (max !== undefined) n = Math.min(max, n);
  return n;
}

function clamped(value: unknown, fallback: number, min: number, max: number): number {
  return clamp(num(value, fallback), min, max);
}

function oneOf<T extends string>(value: unknown, allowed: readonly T[], fallback: T): T {
  return typeof value === "string" && (allowed as readonly string[]).includes(value) ? (value as T) : fallback;
}

function strArray(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((entry): entry is string => typeof entry === "string") : [];
}

function uniqueStrings(value: unknown): string[] {
  const out: string[] = [];
  const seen = new Set<string>();
  for (const entry of strArray(value)) {
    const trimmed = entry.trim();
    if (!trimmed || seen.has(trimmed)) continue;
    seen.add(trimmed);
    out.push(trimmed);
  }
  return out;
}

function repairSkills(value: unknown): Record<string, number> {
  const out: Record<string, number> = {};
  if (!isRecord(value)) return out;
  for (const [key, raw] of Object.entries(value)) {
    if (typeof raw === "number" && Number.isFinite(raw) && raw >= 0) out[key] = raw;
  }
  return out;
}

function repairAptitudes(value: unknown): Aptitudes {
  const raw = asRecord(value);
  return {
    smith: clamped(raw.smith, DEFAULT_APTITUDES.smith, 0, 100),
    wood: clamped(raw.wood, DEFAULT_APTITUDES.wood, 0, 100),
    alchemy: clamped(raw.alchemy, DEFAULT_APTITUDES.alchemy, 0, 100),
    cook: clamped(raw.cook, DEFAULT_APTITUDES.cook, 0, 100),
    tactics: clamped(raw.tactics, DEFAULT_APTITUDES.tactics, 0, 100),
  };
}

function repairPalette(value: unknown): Hero["palette"] {
  const raw = Array.isArray(value) ? value : [];
  const colors = [0, 1, 2, 3].map((index) => {
    const entry = raw[index];
    return typeof entry === "string" && entry.trim() ? entry : DEFAULT_PALETTE[index]!;
  });
  return [colors[0]!, colors[1]!, colors[2]!, colors[3]!];
}

function repairHero(raw: unknown, index: number, dimensions: Dimension[], usedIds: Set<string>): Hero | null {
  if (!isRecord(raw)) return null;
  let id = str(raw.id, "").trim();
  if (!id || usedIds.has(id)) {
    let n = index + 1;
    while (usedIds.has(`H${n}`)) n += 1;
    id = `H${n}`;
  }
  usedIds.add(id);

  const star = int(raw.star, 1, 1, 7) as StarRank;
  const look = asRecord(raw.look);
  const bonded = str(raw.bondedWith, "").trim();
  const enemy = str(raw.swornEnemy, "").trim();
  const fallbackWorld = dimensions[0]?.name ?? "Unknown World";
  const profession = str(raw.profession, "Recruit");
  const engraving = str(raw.engraving, DEFAULT_ENGRAVING).trim() || DEFAULT_ENGRAVING;

  const hero: Hero = {
    ...(raw as unknown as Hero),
    id,
    name: str(raw.name, "").trim() || `Recruit ${id}`,
    epithet: str(raw.epithet, profession),
    homeDimensionId: int(raw.homeDimensionId, dimensions[0]?.id ?? 0, 0),
    homeWorld: str(raw.homeWorld, fallbackWorld) || fallbackWorld,
    faction: oneOf(raw.faction, FACTIONS, "Exile"),
    profession,
    archetype: oneOf(raw.archetype, ARCHETYPES, "melee"),
    star,
    growthCeiling: int(raw.growthCeiling, star, 1, 7) as StarRank,
    level: int(raw.level, 1, 1, 99),
    xp: clamped(raw.xp, 0, 0, 1_000_000_000),
    isAnomaly: bool(raw.isAnomaly, false),
    strength: clamped(raw.strength, 10, 0, 10_000),
    dexterity: clamped(raw.dexterity, 10, 0, 10_000),
    intelligence: clamped(raw.intelligence, 10, 0, 10_000),
    stamina: clamped(raw.stamina, 10, 0, 10_000),
    loyalty: clamped(raw.loyalty, 50, 0, 100),
    stress: clamped(raw.stress, 0, 0, 100),
    composure: clamped(raw.composure, 50, 0, 100),
    sanity: clamped(raw.sanity, 100, 0, 100),
    originMemory: clamped(raw.originMemory, 0, 0, 1),
    injuries: uniqueStrings(raw.injuries).slice(0, 3),
    traits: uniqueStrings(raw.traits),
    engraving,
    engravingAwake: bool(raw.engravingAwake, false),
    lineage: str(raw.lineage, ""),
    aptitudes: repairAptitudes(raw.aptitudes),
    skills: repairSkills(raw.skills),
    weapon: str(raw.weapon, "Unknown Weapon") || "Unknown Weapon",
    weaponDurability: clamped(raw.weaponDurability, 100, 0, 100),
    weaponMaker: str(raw.weaponMaker, "Unknown") || "Unknown",
    terrace: raw.terrace === 2 || raw.terrace === 3 ? raw.terrace : 1,
    station: oneOf(raw.station, STATIONS, "idle"),
    bondedWith: bonded && bonded !== id ? bonded : null,
    swornEnemy: enemy && enemy !== id ? enemy : null,
    className: str(raw.className, ""),
    palette: repairPalette(raw.palette),
    look: {
      body: int(look.body, 0, 0, 4),
      hair: int(look.hair, 0, 0, 4),
      mark: int(look.mark, 0, 0, 4),
    },
    bio: str(raw.bio, ""),
    alive: bool(raw.alive, true),
  };
  return hero;
}

function repairHeroes(value: unknown, dimensions: Dimension[]): Hero[] {
  if (!Array.isArray(value)) return [];
  const used = new Set<string>();
  const out: Hero[] = [];
  for (let i = 0; i < value.length; i++) {
    const hero = repairHero(value[i], i, dimensions, used);
    if (hero) out.push(hero);
  }
  return out;
}

function repairRelics(value: unknown): MemorialRelic[] {
  if (!Array.isArray(value)) return [];
  const seen = new Set<string>();
  const out: MemorialRelic[] = [];
  for (const entry of value) {
    if (!isRecord(entry)) continue;
    const heroId = str(entry.heroId, "").trim() || str(entry.id, "").trim();
    if (!heroId || seen.has(heroId)) continue;
    seen.add(heroId);
    out.push({
      id: str(entry.id, `R${heroId}`).trim() || `R${heroId}`,
      heroId,
      heroName: str(entry.heroName, "Unknown"),
      weapon: str(entry.weapon, "Unknown Weapon"),
      maker: str(entry.maker, "Unknown"),
      homeWorld: str(entry.homeWorld, "Unknown World"),
      floor: int(entry.floor, 0, 0, 100),
      killer: str(entry.killer, "Unknown"),
      enshrined: bool(entry.enshrined, false),
      epitaph: str(entry.epitaph, ""),
    });
  }
  return out;
}

function repairFacilities(value: unknown): FacilityState[] {
  const levels = new Map<FacilityId, number>();
  const validIds = new Set<string>(FACILITY_META.map((facility) => facility.id));
  if (Array.isArray(value)) {
    for (const entry of value) {
      if (!isRecord(entry)) continue;
      if (typeof entry.id !== "string" || !validIds.has(entry.id)) continue;
      const id = entry.id as FacilityId;
      const level = int(entry.level, 1, 1, 5);
      levels.set(id, Math.max(levels.get(id) ?? 1, level));
    }
  }
  return FACILITY_META.map((facility) => ({ id: facility.id, level: levels.get(facility.id) ?? 1 }));
}

function repairDimensions(value: unknown): Dimension[] {
  if (!Array.isArray(value)) return [];
  const out: Dimension[] = [];
  for (const entry of value) {
    if (!isRecord(entry)) continue;
    out.push({
      id: int(entry.id, 0, 0),
      name: str(entry.name, `World ${out.length + 1}`),
      magic: str(entry.magic, "Unknown Magic"),
      catastrophe: str(entry.catastrophe, "Unknown Catastrophe"),
      collapseTicks: int(entry.collapseTicks, 80, 0),
      phonemeKey: str(entry.phonemeKey, "ash"),
      pigment: str(entry.pigment, "ash"),
      factionBias: oneOf(entry.factionBias, FACTIONS, "Exile"),
    });
  }
  return out;
}

function repairLog(value: unknown, day: number, hour: number): LogLine[] {
  if (!Array.isArray(value)) return [];
  const out: LogLine[] = [];
  for (const entry of value) {
    if (!isRecord(entry)) continue;
    const text = str(entry.text, "");
    if (!text) continue;
    out.push({
      id: str(entry.id, "").trim() || `L${day}-${hour}-${out.length}`,
      tone: oneOf(entry.tone, LOG_TONES, "info"),
      text,
    });
  }
  return out.slice(-80);
}

function repairBag(value: unknown): Bag {
  const raw = asRecord(value);
  return {
    scrap: int(raw.scrap, 0, 0),
    timber: int(raw.timber, 0, 0),
    reagent: int(raw.reagent, 0, 0),
    essence: int(raw.essence, 0, 0),
    pages: int(raw.pages, 0, 0),
    tonics: int(raw.tonics, 0, 0),
  };
}

function repairRelations(value: unknown): Relation[] {
  if (!Array.isArray(value)) return [];
  const seen = new Set<string>();
  const out: Relation[] = [];
  for (const entry of value) {
    if (!isRecord(entry)) continue;
    const a = str(entry.a, "").trim();
    const b = str(entry.b, "").trim();
    if (!a || !b || a === b) continue;
    const id = str(entry.id, "").trim() || [a, b].sort().join(":");
    if (seen.has(id)) continue;
    seen.add(id);
    out.push({
      id,
      a,
      b,
      score: clamped(entry.score, 0, -1000, 1000),
      kind: oneOf(entry.kind, RELATION_KINDS, "pact"),
    });
  }
  return out;
}

function repairOrder(value: unknown): { x: number; y: number } | null {
  if (!isRecord(value)) return null;
  const x = num(value.x, NaN);
  const y = num(value.y, NaN);
  if (!Number.isFinite(x) || !Number.isFinite(y)) return null;
  return { x, y };
}

function repairTimedPoint(value: unknown): { x: number; y: number; t: number } | null {
  if (!isRecord(value)) return null;
  const x = num(value.x, NaN);
  const y = num(value.y, NaN);
  if (!Number.isFinite(x) || !Number.isFinite(y)) return null;
  return { x, y, t: Math.max(0, num(value.t, 0)) };
}

function repairUnit(raw: unknown, index: number): CombatUnit | null {
  if (!isRecord(raw)) return null;
  const side: CombatUnit["side"] = raw.side === "enemy" ? "enemy" : "hero";
  const hp = Math.max(0, num(raw.hp, 0));
  const maxHp = Math.max(1, num(raw.maxHp, hp || 1));
  const unit: CombatUnit = {
    ...(raw as unknown as CombatUnit),
    id: str(raw.id, "").trim() || `u-${index}`,
    name: str(raw.name, side === "enemy" ? "Enemy" : "Hero"),
    side,
    x: clamped(raw.x, 50, -1000, 1000),
    y: clamped(raw.y, 50, -1000, 1000),
    hp,
    maxHp,
    atk: Math.max(0, num(raw.atk, 1)),
    def: Math.max(0, num(raw.def, 0)),
    speed: Math.max(0, num(raw.speed, 5)),
    range: Math.max(0, num(raw.range, 8)),
    cooldown: num(raw.cooldown, 0),
    anim: oneOf(raw.anim, UNIT_ANIMS, "idle"),
    facing: raw.facing === -1 ? -1 : 1,
    order: repairOrder(raw.order),
    refusal: typeof raw.refusal === "string" && raw.refusal ? raw.refusal : null,
    stress: clamped(raw.stress, 0, 0, 100),
    loyalty: clamped(raw.loyalty, 50, 0, 100),
    composure: clamped(raw.composure, 50, 0, 100),
    sanity: clamped(raw.sanity, 100, 0, 100),
    star: int(raw.star, 1, 1, 7),
    archetype: oneOf(raw.archetype, UNIT_ARCHETYPES, "melee"),
    weapon: str(raw.weapon, "Unknown Weapon"),
    flash: Math.max(0, num(raw.flash, 0)),
    skillUse: repairSkills(raw.skillUse),
  };
  if (typeof raw.heroId === "string" && raw.heroId) unit.heroId = raw.heroId;
  if (typeof raw.bondedWith === "string" || raw.bondedWith === null) unit.bondedWith = raw.bondedWith;
  if (typeof raw.engraving === "string") unit.engraving = raw.engraving;
  if (typeof raw.engravingAwake === "boolean") unit.engravingAwake = raw.engravingAwake;
  if (typeof raw.boss === "boolean") unit.boss = raw.boss;
  if (typeof raw.mimic === "boolean") unit.mimic = raw.mimic;
  if (raw.structure === "gate" || raw.structure === "cart") unit.structure = raw.structure;
  if (typeof raw.part === "string") unit.part = raw.part;
  if (raw.improvised !== undefined) unit.improvised = raw.improvised === true;
  if (raw.lowHpFlag !== undefined) unit.lowHpFlag = raw.lowHpFlag === true;
  if (raw.panicked !== undefined) unit.panicked = raw.panicked === true;
  if (raw.baseComposure !== undefined) unit.baseComposure = clamped(raw.baseComposure, unit.composure, 0, 100);
  if (raw.hitTimer !== undefined) unit.hitTimer = Math.max(0, num(raw.hitTimer, 0));
  return unit;
}

function repairDrops(
  value: unknown,
): { scrap: number; timber: number; reagent: number; essence: number; pages: number } {
  const raw = asRecord(value);
  return {
    scrap: int(raw.scrap, 0, 0),
    timber: int(raw.timber, 0, 0),
    reagent: int(raw.reagent, 0, 0),
    essence: int(raw.essence, 0, 0),
    pages: int(raw.pages, 0, 0),
  };
}

function repairCombat(value: unknown): CombatState | null {
  if (!isRecord(value)) return null;
  const units = Array.isArray(value.units)
    ? value.units.map(repairUnit).filter((unit): unit is CombatUnit => Boolean(unit))
    : [];
  const combat: CombatState = {
    ...(value as unknown as CombatState),
    floor: int(value.floor, 1, 1, 100),
    title: str(value.title, "Unknown Floor"),
    objective: str(value.objective, "annihilation"),
    timeLeft: clamped(value.timeLeft, 120, 0, 100_000),
    elapsed: clamped(value.elapsed, 0, 0, 100_000),
    ce: clamped(value.ce, 0, 0, 100),
    ceRegen: Math.max(0, num(value.ceRegen, 4)),
    slowMo: bool(value.slowMo, false),
    slowMoHold: clamped(value.slowMoHold, 0, 0, 10),
    units,
    log: strArray(value.log).slice(-40),
    status: oneOf(value.status, COMBAT_STATUSES, "defeat"),
    kills: int(value.kills, 0, 0),
    rally: repairTimedPoint(value.rally),
    portal: repairTimedPoint(value.portal),
    fusions: uniqueStrings(value.fusions),
    goldPending: Math.max(0, num(value.goldPending, 0)),
    accum: Math.max(0, num(value.accum, 0)),
    tick: int(value.tick, 0, 0),
  };
  if (combat.objectiveLabel !== undefined) {
    const label = typeof combat.objectiveLabel === "string" ? combat.objectiveLabel : "";
    combat.objectiveLabel = label || undefined;
  }
  if (combat.bossName !== undefined) {
    const bossName = typeof combat.bossName === "string" ? combat.bossName : "";
    combat.bossName = bossName || undefined;
  }
  if (combat.zone !== undefined) {
    const zone = typeof combat.zone === "string" ? combat.zone : "";
    combat.zone = zone || undefined;
  }
  if (combat.tint !== undefined) {
    const tint = typeof combat.tint === "string" ? combat.tint : "";
    combat.tint = tint || undefined;
  }
  if (combat.daily !== undefined) combat.daily = bool(combat.daily, false);
  if (combat.drops !== undefined) combat.drops = repairDrops(combat.drops);
  return combat;
}

function repairPromo(value: unknown): PromoTrial | null {
  if (!isRecord(value)) return null;
  const heroId = str(value.heroId, "").trim();
  if (!heroId) return null;
  return {
    heroId,
    elapsed: clamped(value.elapsed, 0, 0, 100_000),
    heart: clamped(value.heart, 72, 0, 300),
    mana: clamped(value.mana, 20, 0, 200),
    logs: strArray(value.logs),
    resolved: bool(value.resolved, false),
    success: bool(value.success, false),
  };
}

function repairSummonFlash(value: unknown): SummonFlash | null {
  if (!isRecord(value)) return null;
  const heroId = str(value.heroId, "").trim();
  if (!heroId) return null;
  return { heroId, banner: oneOf(value.banner, BANNERS, "normal") };
}

function repairDebrief(value: unknown): Debrief | null {
  if (!isRecord(value)) return null;
  const deaths = Array.isArray(value.deaths)
    ? value.deaths.filter(isRecord).map((entry) => ({ name: str(entry.name, ""), weapon: str(entry.weapon, "") }))
    : [];
  const injuries = Array.isArray(value.injuries)
    ? value.injuries.filter(isRecord).map((entry) => ({ name: str(entry.name, ""), injury: str(entry.injury, "") }))
    : [];
  const debrief: Debrief = {
    ...(value as unknown as Debrief),
    floor: int(value.floor, 1, 1, 100),
    title: str(value.title, ""),
    victory: bool(value.victory, false),
    highlights: strArray(value.highlights),
    gold: Math.max(0, num(value.gold, 0)),
    renown: Math.max(0, num(value.renown, 0)),
    deaths,
    injuries,
    fusions: strArray(value.fusions),
  };
  if (debrief.xpGained !== undefined) debrief.xpGained = Math.max(0, num(debrief.xpGained, 0));
  if (debrief.extracted !== undefined) debrief.extracted = bool(debrief.extracted, false);
  return debrief;
}

function maxHeroIndex(heroes: Hero[]): number {
  let max = 0;
  for (const hero of heroes) {
    const match = /^H(\d+)$/.exec(hero.id);
    if (match) max = Math.max(max, Number(match[1]));
  }
  return max;
}

export function normalize(state: GameSnapshot): GameSnapshot {
  const raw: UnknownRecord = isRecord(state) ? state : {};
  const seed = str(raw.seed, "");
  const day = int(raw.day, 1, 1, 1_000_000);
  const hour = int(raw.hour, 6, 0, 23);
  const dimensions = repairDimensions(raw.dimensions);
  const heroes = repairHeroes(raw.heroes, dimensions);
  const heroIds = new Set(heroes.map((hero) => hero.id));
  const summonIndex = Math.max(int(raw.summonIndex, 0, 0), maxHeroIndex(heroes));
  const synthHostId = typeof raw.synthHostId === "string" && heroIds.has(raw.synthHostId) ? raw.synthHostId : null;
  const selectedHeroId =
    typeof raw.selectedHeroId === "string" && heroIds.has(raw.selectedHeroId) ? raw.selectedHeroId : null;
  const synthFodderIds = uniqueStrings(raw.synthFodderIds).filter((id) => {
    if (id === synthHostId) return false;
    const hero = heroes.find((entry) => entry.id === id);
    return Boolean(hero?.alive);
  });
  const party = uniqueStrings(raw.party)
    .filter((id) => heroIds.has(id))
    .slice(0, 5);
  const lastSeen =
    typeof raw.lastSeen === "number" && Number.isFinite(raw.lastSeen) && raw.lastSeen > 0 ? raw.lastSeen : Date.now();
  const overlay =
    typeof raw.overlay === "string" && (OVERLAYS as readonly string[]).includes(raw.overlay)
      ? (raw.overlay as GameSnapshot["overlay"])
      : null;

  const next: GameSnapshot = {
    ...(raw as unknown as GameSnapshot),
    version: 1,
    seed,
    seedNum: str(raw.seedNum, "").trim() || mixHash([seed]).toString(),
    difficulty: oneOf(raw.difficulty, DIFFICULTIES, "standard"),
    accountLabel: str(raw.accountLabel, "").trim() || (seed ? `Seed ${seed.slice(0, 8)}` : "NO SIGNAL"),
    dimensionNo: int(raw.dimensionNo, dimensions[0]?.id ?? 0, 0),
    worldName: str(raw.worldName, "") || dimensions[0]?.name || "",
    fairyName: str(raw.fairyName, "").trim() || "Iselle",
    day,
    hour,
    gold: int(raw.gold, 0, 0, 1_000_000_000),
    gems: int(raw.gems, 0, 0, 1_000_000_000),
    housingCap: int(raw.housingCap, HOUSING_CAP, 1, 100),
    lobbyStress: clamped(raw.lobbyStress, 5, 0, 100),
    renown: clamped(raw.renown, 0, 0, 1_000_000_000),
    stones: int(raw.stones, 0, 0, 1_000_000),
    summonIndex,
    heroes,
    relics: repairRelics(raw.relics),
    facilities: repairFacilities(raw.facilities),
    dimensions,
    log: repairLog(raw.log, day, hour),
    screen: oneOf(raw.screen, SCREENS, "citadel"),
    overlay,
    selectedHeroId,
    synthHostId,
    synthFodderIds,
    promo: repairPromo(raw.promo),
    summonFlash: repairSummonFlash(raw.summonFlash),
    combat: repairCombat(raw.combat),
    debrief: repairDebrief(raw.debrief),
    iselleStep: int(raw.iselleStep, 0, 0, 50),
    forgedBonus: clamped(raw.forgedBonus, 0, 0, 1),
    notice: typeof raw.notice === "string" && raw.notice ? raw.notice : null,
    highestFloor: int(raw.highestFloor, 0, 0, 100),
    selectedFloor: int(raw.selectedFloor, 1, 1, 100),
    party,
    bag: repairBag(raw.bag),
    relations: repairRelations(raw.relations),
    lastSeen,
    deeds: uniqueStrings(raw.deeds),
    library: uniqueStrings(raw.library),
    dailyRun: bool(raw.dailyRun, false),
  };
  next.stones = Math.max(0, next.stones);
  next.selectedFloor = clamp(next.selectedFloor, 1, 100);
  return next;
}

export function toDisk(state: GameSnapshot): void {
  if (typeof window === "undefined") return;
  try {
    const storage = window.localStorage;
    if (!storage) return;
    storage.setItem(SAVE_KEY, JSON.stringify(state));
  } catch {
    /* ironman write failed; keep the session */
  }
}

export function fromDisk(): GameSnapshot | null {
  if (typeof window === "undefined") return null;
  try {
    const storage = window.localStorage;
    if (!storage) return null;
    const raw = storage.getItem(SAVE_KEY);
    if (typeof raw !== "string" || raw.length === 0) return null;
    const parsed: unknown = JSON.parse(raw);
    if (!isRecord(parsed)) return null;
    if (parsed.version !== 1) return null;
    if (typeof parsed.seed !== "string" || parsed.seed.trim().length === 0) return null;
    return normalize(parsed as unknown as GameSnapshot);
  } catch {
    return null;
  }
}
