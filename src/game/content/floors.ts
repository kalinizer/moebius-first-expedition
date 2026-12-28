import { FLOOR_TIME } from "@/game/balance";

export interface FloorDef {
  floor: number;
  title: string;
  objective: string;
  time: number;
  gold: number;
  spawns: { id: string; x: number; y: number }[];
}

export const FLOORS: FloorDef[] = [
  {
    floor: 1,
    title: "Mud Trench",
    objective: "annihilation",
    time: FLOOR_TIME[1],
    gold: 180,
    spawns: [
      { id: "goblin_scrapper", x: 72, y: 26 },
      { id: "goblin_scrapper", x: 70, y: 42 },
      { id: "goblin_scrapper", x: 73, y: 58 },
      { id: "goblin_scrapper", x: 71, y: 74 },
      { id: "goblin_slinger", x: 86, y: 48 },
    ],
  },
  {
    floor: 2,
    title: "Palisade Road",
    objective: "annihilation",
    time: FLOOR_TIME[2],
    gold: 260,
    spawns: [
      { id: "goblin_scrapper", x: 70, y: 30 },
      { id: "goblin_scrapper", x: 74, y: 50 },
      { id: "goblin_scrapper", x: 72, y: 70 },
      { id: "goblin_slinger", x: 84, y: 36 },
      { id: "goblin_slinger", x: 86, y: 64 },
      { id: "goblin_shaman", x: 88, y: 50 },
    ],
  },
  {
    floor: 3,
    title: "Chieftain's Stake",
    objective: "subjugation",
    time: FLOOR_TIME[3],
    gold: 480,
    spawns: [
      { id: "hob_chieftain", x: 78, y: 50 },
      { id: "hob_brute", x: 72, y: 34 },
      { id: "hob_brute", x: 72, y: 66 },
      { id: "goblin_shaman", x: 86, y: 50 },
    ],
  },
];
