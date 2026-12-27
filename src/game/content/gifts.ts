/** Gifting Pavilion catalog. Gold gifts stay in 200–800; one high-grade gift costs gems. */

export interface GiftDef {
  id: string;
  name: string;
  cost: number;
  currency: "gold" | "gems";
  loyalty: number;
  stress: number;
  blurb: string;
}

export const GIFTS: GiftDef[] = [
  {
    id: "ration_cask",
    name: "Warm Ration Cask",
    cost: 200,
    currency: "gold",
    loyalty: 4,
    stress: 8,
    blurb:
      "Glutton. A sealed mess cask of hot stew. Cheap favor, and the first real rest of the day.",
  },
  {
    id: "drill_oil",
    name: "Yard Drill Oil",
    cost: 450,
    currency: "gold",
    loyalty: 8,
    stress: 6,
    blurb:
      "Martial. Fine oil and a whetstone for the practice yard. Hands stay steady under orders.",
  },
  {
    id: "ledger_kit",
    name: "Archive Ledger Kit",
    cost: 800,
    currency: "gold",
    loyalty: 12,
    stress: 10,
    blurb:
      "Scholarly. Bound paper, ink, and a quiet lamp. The mind unclenches when the record is theirs.",
  },
  {
    id: "field_clasp",
    name: "Vanguard Field Clasp",
    cost: 80,
    currency: "gems",
    loyalty: 16,
    stress: 14,
    blurb:
      "Pragmatic. A cut gem set in a field clasp. High-grade trust, bought once and worn into the tower.",
  },
];
