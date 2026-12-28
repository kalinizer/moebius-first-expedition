export interface MonsterDef {
  id: string;
  name: string;
  hp: number;
  atk: number;
  def: number;
  speed: number;
  range: number;
  star: number;
  boss?: boolean;
}

export const MONSTERS: Record<string, MonsterDef> = {
  goblin_scrapper: {
    id: "goblin_scrapper",
    name: "Goblin Scrapper",
    hp: 860,
    atk: 5,
    def: 2,
    speed: 10,
    range: 7,
    star: 1,
  },
  goblin_slinger: {
    id: "goblin_slinger",
    name: "Goblin Slinger",
    hp: 620,
    atk: 6,
    def: 1,
    speed: 9,
    range: 20,
    star: 1,
  },
  goblin_shaman: {
    id: "goblin_shaman",
    name: "Goblin Shaman",
    hp: 570,
    atk: 6,
    def: 2,
    speed: 8,
    range: 16,
    star: 2,
  },
  hob_brute: {
    id: "hob_brute",
    name: "Hobgoblin Brute",
    hp: 1020,
    atk: 7,
    def: 4,
    speed: 8,
    range: 7,
    star: 2,
  },
  hob_chieftain: {
    id: "hob_chieftain",
    name: "Hobgoblin Chieftain",
    hp: 3720,
    atk: 12,
    def: 7,
    speed: 9.5,
    range: 8,
    star: 3,
    boss: true,
  },
};
