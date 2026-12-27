export interface RecipeDef {
  id: string;
  name: string;
  station: "alchemy" | "smithy" | "yard" | "altar";
  gold: number;
  scrap: number;
  timber: number;
  reagent: number;
  essence: number;
  blurb: string;
}

export const RECIPES: RecipeDef[] = [
  {
    id: "field_tonic",
    name: "Field Tonic",
    station: "alchemy",
    gold: 40,
    scrap: 0,
    timber: 0,
    reagent: 2,
    essence: 0,
    blurb: "One tonic charge. In a raid it knits the weakest living hero.",
  },
  {
    id: "mess_stew",
    name: "Mess Stew",
    station: "alchemy",
    gold: 60,
    scrap: 0,
    timber: 1,
    reagent: 1,
    essence: 0,
    blurb: "Every living hero loses 8 stress and gains 2 loyalty.",
  },
  {
    id: "tower_buckler",
    name: "Tower Buckler",
    station: "smithy",
    gold: 80,
    scrap: 4,
    timber: 1,
    reagent: 0,
    essence: 0,
    blurb: "Selected hero: +3 stamina, Shield +2.",
  },
  {
    id: "ash_shaft",
    name: "Ash Shaft",
    station: "yard",
    gold: 80,
    scrap: 1,
    timber: 4,
    reagent: 0,
    essence: 0,
    blurb: "Selected hero: +3 dexterity, Bow +2.",
  },
  {
    id: "mend_kit",
    name: "Mend Kit",
    station: "alchemy",
    gold: 30,
    scrap: 1,
    reagent: 1,
    timber: 0,
    essence: 0,
    blurb: "Clears one injury on the selected hero.",
  },
  {
    id: "stone_wash",
    name: "Stone Wash",
    station: "altar",
    gold: 200,
    scrap: 0,
    timber: 0,
    reagent: 0,
    essence: 2,
    blurb: "80% chance of an Attribute Stone. The rest is slag.",
  },
  {
    id: "page_bind",
    name: "Bound Page",
    station: "altar",
    gold: 100,
    scrap: 0,
    timber: 1,
    reagent: 0,
    essence: 1,
    blurb: "Adds a library page. Buy skill books with pages plus gems.",
  },
];

export interface BookDef {
  id: string;
  name: string;
  gems: number;
  pages: number;
  skill: string;
  amount: number;
  blurb: string;
}

export const BOOKS: BookDef[] = [
  { id: "horse", name: "Field Riding", gems: 40, pages: 1, skill: "breath", amount: 2, blurb: "Breath rises. Riders keep their nerve." },
  { id: "lower_magic", name: "Lower Magic", gems: 80, pages: 1, skill: "mana", amount: 3, blurb: "A thin circuit of mana. Enough to start a formula." },
  { id: "pain_manual", name: "Pain Manual", gems: 60, pages: 1, skill: "pain", amount: 3, blurb: "The body learns what it can survive." },
  { id: "quiet_step", name: "Quiet Step", gems: 70, pages: 1, skill: "stealth", amount: 3, blurb: "Footwork for infiltration floors." },
  { id: "spear_drill", name: "Spear Drill", gems: 50, pages: 1, skill: "spear", amount: 2, blurb: "A yard manual. The point goes where the breath goes." },
];
