/** Base proficiencies and the fusions they awaken at 8/8. */

export const SKILLS: { id: string; name: string }[] = [
  { id: "sword", name: "Sword" },
  { id: "shield", name: "Shield" },
  { id: "bow", name: "Bow" },
  { id: "dagger", name: "Dagger" },
  { id: "spear", name: "Spear" },
  { id: "fire", name: "Fire" },
  { id: "mana", name: "Mana" },
  { id: "pain", name: "Pain" },
  { id: "composure", name: "Composure" },
  { id: "stealth", name: "Stealth" },
  { id: "breath", name: "Breath" },
];

export const FUSIONS: {
  id: string;
  name: string;
  a: string;
  b: string;
  needA: number;
  needB: number;
  blurb: string;
}[] = [
  {
    id: "sword_shield",
    name: "Sword-Shield Technique",
    a: "sword",
    b: "shield",
    needA: 8,
    needB: 8,
    blurb: "Blade and guard lock into a counter-slash.",
  },
  {
    id: "gale",
    name: "Gale Sniping",
    a: "bow",
    b: "breath",
    needA: 8,
    needB: 8,
    blurb: "A held breath sends a wind-cut arrow through the line.",
  },
  {
    id: "formula",
    name: "Advanced Formula",
    a: "fire",
    b: "mana",
    needA: 8,
    needB: 8,
    blurb: "Fire and mana circulate as one dual chant.",
  },
  {
    id: "pierce",
    name: "Pierce-Point",
    a: "spear",
    b: "breath",
    needA: 8,
    needB: 8,
    blurb: "A focused thrust that bites through armor.",
  },
  {
    id: "indomitable",
    name: "Indomitability",
    a: "pain",
    b: "composure",
    needA: 8,
    needB: 8,
    blurb: "Pain is noted. The stance does not break.",
  },
];
