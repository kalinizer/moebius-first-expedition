import type { FacilityId } from "@/game/types";

/** Click pads on the 960×540 citadel. Bands: terrace 3 y 36–168, 2 y 188–330, 1 y 350–520. */
export interface Pad {
  id: string;
  label: string;
  x: number;
  y: number;
  w: number;
  h: number;
  terrace: 1 | 2 | 3;
}

type CitadelPad = Pad & { id: FacilityId | "expedition" };

export const PADS: Pad[] = [
  {
    id: "plaza",
    label: "Summoning Plaza",
    x: 160,
    y: 364,
    w: 200,
    h: 60,
    terrace: 1,
  },
  {
    id: "yard",
    label: "Training Yard",
    x: 380,
    y: 364,
    w: 200,
    h: 60,
    terrace: 1,
  },
  {
    id: "archive",
    label: "Memorial Archive",
    x: 600,
    y: 364,
    w: 200,
    h: 60,
    terrace: 1,
  },
  {
    id: "mess",
    label: "Mess Hall",
    x: 36,
    y: 214,
    w: 280,
    h: 88,
    terrace: 2,
  },
  {
    id: "smithy",
    label: "Smithy",
    x: 340,
    y: 214,
    w: 280,
    h: 88,
    terrace: 2,
  },
  {
    id: "synthesis",
    label: "Synthesis Chamber",
    x: 644,
    y: 214,
    w: 280,
    h: 88,
    terrace: 2,
  },
  {
    id: "quarters",
    label: "Vanguard Quarters",
    x: 220,
    y: 62,
    w: 220,
    h: 80,
    terrace: 3,
  },
  {
    id: "promotion",
    label: "Promotion Chamber",
    x: 520,
    y: 62,
    w: 220,
    h: 80,
    terrace: 3,
  },
  {
    id: "expedition",
    label: "Expedition Gate",
    x: 48,
    y: 444,
    w: 864,
    h: 64,
    terrace: 1,
  },
] satisfies CitadelPad[];
