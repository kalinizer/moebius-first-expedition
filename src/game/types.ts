/** Shared contract for Prototype 0.1. Every module imports types from here. */

export type Difficulty = "standard" | "hardcore" | "unmeasurable";

export type StarRank = 1 | 2 | 3 | 4 | 5 | 6 | 7;

export type Faction = "Loyalist" | "Rebel" | "Exile";

export type Archetype = "melee" | "ranged" | "magic" | "support";

export type Station =
  | "idle"
  | "training"
  | "smithy"
  | "mess"
  | "alchemy"
  | "tactics"
  | "infirmary";

export type Terrace = 1 | 2 | 3;

export type Screen = "boot" | "citadel" | "combat" | "debrief";

export type Overlay =
  | null
  | "dossier"
  | "summon"
  | "synthesis"
  | "promotion"
  | "smithy"
  | "memorial"
  | "gift"
  | "codex"
  | "tower"
  | "craft"
  | "relations";

export type Banner = "normal" | "advanced";

export type LogTone = "info" | "gold" | "good" | "bad" | "violet";

export type FacilityId =
  | "plaza"
  | "barracks"
  | "yard"
  | "archive"
  | "mess"
  | "smithy"
  | "alchemy"
  | "altar"
  | "synthesis"
  | "quarters"
  | "arena"
  | "tactics"
  | "promotion"
  | "gifting";

export interface LogLine {
  id: string;
  tone: LogTone;
  text: string;
}

export interface Dimension {
  id: number;
  name: string;
  magic: string;
  catastrophe: string;
  collapseTicks: number;
  phonemeKey: string;
  pigment: string;
  factionBias: Faction;
}

export interface Aptitudes {
  smith: number;
  wood: number;
  alchemy: number;
  cook: number;
  tactics: number;
}

export interface Hero {
  id: string;
  name: string;
  epithet: string;
  homeDimensionId: number;
  homeWorld: string;
  faction: Faction;
  profession: string;
  archetype: Archetype;
  star: StarRank;
  growthCeiling: StarRank;
  level: number;
  xp: number;
  isAnomaly: boolean;
  strength: number;
  dexterity: number;
  intelligence: number;
  stamina: number;
  loyalty: number;
  stress: number;
  composure: number;
  sanity: number;
  originMemory: number;
  injuries: string[];
  traits: string[];
  engraving: string;
  engravingAwake: boolean;
  lineage: string;
  aptitudes: Aptitudes;
  skills: Record<string, number>;
  weapon: string;
  weaponDurability: number;
  weaponMaker: string;
  terrace: Terrace;
  station: Station;
  bondedWith: string | null;
  swornEnemy: string | null;
  className: string;
  palette: [string, string, string, string];
  look: { body: number; hair: number; mark: number };
  bio: string;
  alive: boolean;
}

export interface MemorialRelic {
  id: string;
  heroId: string;
  heroName: string;
  weapon: string;
  maker: string;
  homeWorld: string;
  floor: number;
  killer: string;
  enshrined: boolean;
  epitaph: string;
}

export interface FacilityState {
  id: FacilityId;
  level: number;
}

export interface PromoTrial {
  heroId: string;
  elapsed: number;
  heart: number;
  mana: number;
  logs: string[];
  resolved: boolean;
  success: boolean;
}

export interface SummonFlash {
  heroId: string;
  banner: Banner;
}

export interface CombatUnit {
  id: string;
  name: string;
  side: "hero" | "enemy";
  heroId?: string;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  atk: number;
  def: number;
  speed: number;
  range: number;
  cooldown: number;
  anim: "idle" | "walk" | "attack" | "block" | "hit" | "death" | "weapon_swing";
  facing: 1 | -1;
  order: { x: number; y: number } | null;
  refusal: string | null;
  stress: number;
  loyalty: number;
  composure: number;
  sanity: number;
  star: number;
  archetype: Archetype | "beast";
  weapon: string;
  bondedWith?: string | null;
  engraving?: string;
  engravingAwake?: boolean;
  boss?: boolean;
  mimic?: boolean;
  structure?: "gate" | "cart";
  part?: string;
  flash: number;
  skillUse: Record<string, number>;
  improvised?: boolean;
  lowHpFlag?: boolean;
  baseComposure?: number;
  hitTimer?: number;
  panicked?: boolean;
}

export interface CombatState {
  floor: number;
  title: string;
  objective: string;
  timeLeft: number;
  elapsed: number;
  ce: number;
  ceRegen: number;
  slowMo: boolean;
  slowMoHold: number;
  units: CombatUnit[];
  log: string[];
  status: "live" | "victory" | "defeat" | "extract";
  kills: number;
  rally: { x: number; y: number; t: number } | null;
  portal: { x: number; y: number; t: number } | null;
  fusions: string[];
  goldPending: number;
  bossName?: string;
  zone?: string;
  tint?: string;
  daily?: boolean;
  drops?: { scrap: number; timber: number; reagent: number; essence: number; pages: number };
  /** Fixed-step accumulator remainder (seconds). */
  accum?: number;
  /** Number of fixed simulation ticks already executed. */
  tick?: number;
  objectiveLabel?: string;
}

export interface Debrief {
  floor: number;
  title: string;
  victory: boolean;
  highlights: string[];
  gold: number;
  renown: number;
  deaths: { name: string; weapon: string }[];
  injuries: { name: string; injury: string }[];
  fusions: string[];
  xpGained?: number;
  extracted?: boolean;
}

export interface Bag {
  scrap: number;
  timber: number;
  reagent: number;
  essence: number;
  pages: number;
  tonics: number;
}

export interface Relation {
  id: string;
  a: string;
  b: string;
  score: number;
  kind: "pact" | "rift" | "jealous" | "kin";
}

export interface GameSnapshot {
  version: 1;
  seed: string;
  seedNum: string;
  difficulty: Difficulty;
  accountLabel: string;
  dimensionNo: number;
  worldName: string;
  fairyName: string;
  day: number;
  hour: number;
  gold: number;
  gems: number;
  housingCap: number;
  lobbyStress: number;
  renown: number;
  stones: number;
  summonIndex: number;
  heroes: Hero[];
  relics: MemorialRelic[];
  facilities: FacilityState[];
  dimensions: Dimension[];
  log: LogLine[];
  screen: Screen;
  overlay: Overlay;
  selectedHeroId: string | null;
  synthHostId: string | null;
  synthFodderIds: string[];
  promo: PromoTrial | null;
  summonFlash: SummonFlash | null;
  combat: CombatState | null;
  debrief: Debrief | null;
  iselleStep: number;
  forgedBonus: number;
  notice: string | null;
  highestFloor: number;
  selectedFloor: number;
  party: string[];
  bag: Bag;
  relations: Relation[];
  lastSeen: number;
  deeds: string[];
  library: string[];
  dailyRun: boolean;
}

export interface PullResult {
  ok: boolean;
  reason?: string;
  hero?: Hero;
}

export interface SynthResult {
  ok: boolean;
  reason?: string;
  summary?: string;
}

export interface PromoStart {
  ok: boolean;
  reason?: string;
}

export interface ArrowResult {
  ok: boolean;
  reason?: string;
  tag?: string;
}

/** Store methods. Snapshot fields live beside these on the zustand store. `ready` is client-only. */
export interface GameActions {
  ready: boolean;
  hydrate: () => void;
  newGame: (difficulty: Difficulty, seed?: string) => void;
  continueGame: () => boolean;
  selectHero: (id: string | null) => void;
  openOverlay: (overlay: Overlay) => void;
  closeOverlay: () => void;
  summon: (banner: Banner) => void;
  dismissSummon: () => void;
  assignStation: (heroId: string, station: Station) => void;
  setTerrace: (heroId: string, terrace: Terrace) => void;
  setSynthHost: (heroId: string) => void;
  toggleFodder: (heroId: string) => void;
  commitSynthesis: () => void;
  startPromotion: (heroId: string) => void;
  tickPromotion: (dt: number) => void;
  giftHero: (heroId: string, giftId: string) => void;
  advanceShift: () => void;
  forgeCommit: (quality: number) => void;
  fuseStones: () => void;
  spar: (heroId: string) => void;
  startExpedition: () => void;
  combatTick: (realDt: number) => void;
  setSlowMo: (on: boolean) => void;
  issueArrow: (heroId: string, x: number, y: number) => void;
  rally: (x: number, y: number) => void;
  evacuate: () => void;
  enshrine: (relicId: string) => void;
  dismissDebrief: () => void;
  treat: (heroId: string) => void;
  advanceIselle: () => void;
  clearNotice: () => void;
  setSelectedFloor: (floor: number) => void;
  toggleParty: (heroId: string) => void;
  craftItem: (recipeId: string) => void;
  buyBook: (bookId: string) => void;
  upgradeFacility: (facilityId: string) => void;
  comfort: (heroId: string) => void;
  sealPact: (heroId: string) => void;
  startDaily: () => void;
  focusFire: (x: number, y: number) => void;
  useTonic: () => void;
}

