/** Ten original biomes. Ten floors each. Boss on every 10th, elite on every 5th. */

export interface ZoneDef {
  id: string;
  name: string;
  from: number;
  to: number;
  tint: string;
  trash: { id: string; name: string; hp: number; atk: number; def: number; speed: number; range: number; star: number }[];
  elite: { id: string; name: string; hp: number; atk: number; def: number; speed: number; range: number; star: number };
  boss: { id: string; name: string; hp: number; atk: number; def: number; speed: number; range: number; star: number };
}

export const ZONES: ZoneDef[] = [
  {
    id: "mud",
    name: "Mud Trench",
    from: 1,
    to: 10,
    tint: "#1c1612",
    trash: [
      { id: "goblin_scrapper", name: "Goblin Scrapper", hp: 46, atk: 7, def: 2, speed: 10, range: 7, star: 1 },
      { id: "goblin_slinger", name: "Goblin Slinger", hp: 34, atk: 8, def: 1, speed: 9, range: 20, star: 1 },
    ],
    elite: { id: "goblin_shaman", name: "Goblin Shaman", hp: 70, atk: 11, def: 2, speed: 8, range: 16, star: 2 },
    boss: { id: "hob_chieftain", name: "Hobgoblin Chieftain", hp: 260, atk: 16, def: 7, speed: 7, range: 8, star: 3 },
  },
  {
    id: "palisade",
    name: "Palisade Wilds",
    from: 11,
    to: 20,
    tint: "#1a2218",
    trash: [
      { id: "briar_runner", name: "Briar Runner", hp: 70, atk: 12, def: 3, speed: 12, range: 7, star: 2 },
      { id: "root_lobber", name: "Root Lobber", hp: 54, atk: 13, def: 2, speed: 8, range: 20, star: 2 },
    ],
    elite: { id: "warden_oak", name: "Warden Oak", hp: 140, atk: 16, def: 6, speed: 6, range: 8, star: 3 },
    boss: { id: "ash_drake", name: "Ash Drake Warden", hp: 520, atk: 24, def: 10, speed: 8, range: 9, star: 4 },
  },
  {
    id: "kiln",
    name: "Cinder Kiln",
    from: 21,
    to: 30,
    tint: "#2a1612",
    trash: [
      { id: "cinder_imp", name: "Cinder Imp", hp: 80, atk: 16, def: 3, speed: 11, range: 8, star: 2 },
      { id: "slag_sling", name: "Slag Slinger", hp: 64, atk: 18, def: 2, speed: 8, range: 18, star: 2 },
    ],
    elite: { id: "kiln_priest", name: "Kiln Priest", hp: 160, atk: 20, def: 5, speed: 7, range: 16, star: 3 },
    boss: { id: "furnace_saint", name: "Furnace Saint", hp: 780, atk: 30, def: 12, speed: 6, range: 10, star: 4 },
  },
  {
    id: "fen",
    name: "Glass Fen",
    from: 31,
    to: 40,
    tint: "#101820",
    trash: [
      { id: "fen_drowner", name: "Fen Drowner", hp: 96, atk: 18, def: 4, speed: 8, range: 7, star: 2 },
      { id: "mire_witch", name: "Mire Witch", hp: 72, atk: 22, def: 2, speed: 7, range: 18, star: 3 },
    ],
    elite: { id: "glass_pike", name: "Glass Pike", hp: 190, atk: 24, def: 7, speed: 9, range: 9, star: 3 },
    boss: { id: "mere_regent", name: "Mere Regent", hp: 980, atk: 34, def: 14, speed: 7, range: 12, star: 4 },
  },
  {
    id: "choir",
    name: "Iron Choir",
    from: 41,
    to: 50,
    tint: "#16181f",
    trash: [
      { id: "cog_serf", name: "Cog Serf", hp: 110, atk: 20, def: 6, speed: 7, range: 7, star: 3 },
      { id: "bell_archer", name: "Bell Archer", hp: 84, atk: 24, def: 3, speed: 8, range: 20, star: 3 },
    ],
    elite: { id: "metronome", name: "Metronome Knight", hp: 230, atk: 28, def: 10, speed: 8, range: 8, star: 4 },
    boss: { id: "choir_engine", name: "Choir Engine", hp: 1280, atk: 38, def: 16, speed: 5, range: 14, star: 5 },
  },
  {
    id: "abbey",
    name: "Salt Abbey",
    from: 51,
    to: 60,
    tint: "#1c1a16",
    trash: [
      { id: "salt_penitent", name: "Salt Penitent", hp: 130, atk: 24, def: 6, speed: 8, range: 7, star: 3 },
      { id: "hymn_caster", name: "Hymn Caster", hp: 96, atk: 28, def: 3, speed: 7, range: 18, star: 3 },
    ],
    elite: { id: "relic_bearer", name: "Relic Bearer", hp: 280, atk: 30, def: 12, speed: 6, range: 8, star: 4 },
    boss: { id: "abbess_void", name: "Abbess of the Void", hp: 1500, atk: 42, def: 16, speed: 6, range: 16, star: 5 },
  },
  {
    id: "vein",
    name: "Vein Market",
    from: 61,
    to: 70,
    tint: "#241818",
    trash: [
      { id: "debt_knife", name: "Debt Knife", hp: 120, atk: 30, def: 4, speed: 13, range: 7, star: 3 },
      { id: "ledger_shot", name: "Ledger Shot", hp: 100, atk: 28, def: 3, speed: 9, range: 20, star: 3 },
    ],
    elite: { id: "auctioneer", name: "Auctioneer", hp: 260, atk: 34, def: 8, speed: 8, range: 16, star: 4 },
    boss: { id: "market_king", name: "Market King", hp: 1760, atk: 46, def: 14, speed: 8, range: 10, star: 5 },
  },
  {
    id: "spire",
    name: "Storm Spire",
    from: 71,
    to: 80,
    tint: "#121826",
    trash: [
      { id: "gale_harpy", name: "Gale Harpy", hp: 140, atk: 32, def: 4, speed: 14, range: 8, star: 3 },
      { id: "bolt_acolyte", name: "Bolt Acolyte", hp: 110, atk: 36, def: 3, speed: 8, range: 18, star: 4 },
    ],
    elite: { id: "spire_guard", name: "Spire Guard", hp: 340, atk: 38, def: 14, speed: 7, range: 8, star: 4 },
    boss: { id: "storm_crown", name: "Storm Crown", hp: 2100, atk: 52, def: 18, speed: 9, range: 14, star: 5 },
  },
  {
    id: "orchard",
    name: "Black Orchard",
    from: 81,
    to: 90,
    tint: "#14120f",
    trash: [
      { id: "blight_hand", name: "Blight Hand", hp: 160, atk: 36, def: 6, speed: 9, range: 7, star: 4 },
      { id: "pollen_witch", name: "Pollen Witch", hp: 120, atk: 40, def: 4, speed: 8, range: 18, star: 4 },
    ],
    elite: { id: "orchard_knight", name: "Orchard Knight", hp: 400, atk: 42, def: 16, speed: 7, range: 8, star: 5 },
    boss: { id: "root_empress", name: "Root Empress", hp: 2500, atk: 58, def: 20, speed: 6, range: 12, star: 5 },
  },
  {
    id: "gate",
    name: "Reverse Gate",
    from: 91,
    to: 100,
    tint: "#100818",
    trash: [
      { id: "gate_seraph", name: "Gate Seraph", hp: 190, atk: 42, def: 8, speed: 10, range: 8, star: 4 },
      { id: "oath_mage", name: "Oath Mage", hp: 150, atk: 48, def: 5, speed: 7, range: 18, star: 5 },
    ],
    elite: { id: "reverse_knight", name: "Reverse Knight", hp: 480, atk: 50, def: 18, speed: 8, range: 8, star: 5 },
    boss: { id: "gate_witness", name: "Witness of the Gate", hp: 3200, atk: 66, def: 22, speed: 7, range: 12, star: 6 },
  },
];

export function zoneFor(floor: number): ZoneDef {
  return ZONES.find((zone) => floor >= zone.from && floor <= zone.to) ?? ZONES[0]!;
}

const ROTATION = ["annihilation", "siege", "escort", "infiltrate"] as const;

export function objectiveFor(floor: number): (typeof ROTATION)[number] | "subjugation" {
  const safe = Math.max(1, Math.floor(floor));
  if (safe % 10 === 0) return "subjugation";
  return ROTATION[(safe - 1) % ROTATION.length] ?? "annihilation";
}
