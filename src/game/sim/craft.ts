import { BOOKS, RECIPES } from "@/game/content/recipes";
import { rngFromMaster } from "@/game/rng";
import type { GameSnapshot, Hero } from "@/game/types";
import { treatOne } from "@/game/sim/injuries";

function emptyBag(state: GameSnapshot): GameSnapshot["bag"] {
  return {
    scrap: state.bag?.scrap ?? 0,
    timber: state.bag?.timber ?? 0,
    reagent: state.bag?.reagent ?? 0,
    essence: state.bag?.essence ?? 0,
    pages: state.bag?.pages ?? 0,
    tonics: state.bag?.tonics ?? 0,
  };
}

function copy(hero: Hero): Hero {
  return { ...hero, skills: { ...hero.skills }, injuries: [...hero.injuries], traits: [...hero.traits], aptitudes: { ...hero.aptitudes } };
}

export function craftItem(state: GameSnapshot, recipeId: string): GameSnapshot {
  const recipe = RECIPES.find((entry) => entry.id === recipeId);
  if (!recipe) return { ...state, notice: "Unknown recipe." };
  const bag = emptyBag(state);
  if (state.gold < recipe.gold) return { ...state, notice: "Not enough gold." };
  if (bag.scrap < recipe.scrap || bag.timber < recipe.timber || bag.reagent < recipe.reagent || bag.essence < recipe.essence) {
    return { ...state, notice: "Missing materials." };
  }
  const hero = state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive);
  if ((recipe.id === "tower_buckler" || recipe.id === "ash_shaft" || recipe.id === "mend_kit") && !hero) {
    return { ...state, notice: "Select a hero first." };
  }
  let stones = state.stones;
  let notice: string | null = null;
  let heroes = state.heroes;
  const nextBag = {
    scrap: bag.scrap - recipe.scrap,
    timber: bag.timber - recipe.timber,
    reagent: bag.reagent - recipe.reagent,
    essence: bag.essence - recipe.essence,
    pages: bag.pages,
    tonics: bag.tonics,
  };
  if (recipe.id === "field_tonic") nextBag.tonics += 1;
  if (recipe.id === "page_bind") nextBag.pages += 1;
  if (recipe.id === "mess_stew") {
    heroes = heroes.map((entry) =>
      entry.alive ? { ...copy(entry), stress: Math.max(0, entry.stress - 8), loyalty: Math.min(100, entry.loyalty + 2) } : entry,
    );
  }
  if (recipe.id === "tower_buckler" && hero) {
    heroes = heroes.map((entry) =>
      entry.id === hero.id ? { ...copy(entry), stamina: entry.stamina + 3, skills: { ...entry.skills, shield: (entry.skills.shield ?? 0) + 2 } } : entry,
    );
  }
  if (recipe.id === "ash_shaft" && hero) {
    heroes = heroes.map((entry) =>
      entry.id === hero.id ? { ...copy(entry), dexterity: entry.dexterity + 3, skills: { ...entry.skills, bow: (entry.skills.bow ?? 0) + 2 } } : entry,
    );
  }
  if (recipe.id === "mend_kit" && hero) {
    heroes = heroes.map((entry) => (entry.id === hero.id ? treatOne(entry) : entry));
  }
  if (recipe.id === "stone_wash") {
    const rng = rngFromMaster(state.seed || "seed", "WASH", state.stones + state.day);
    if (rng.next() < 0.8) {
      stones += 1;
      notice = "The wash yields a stone.";
    } else notice = "Slag. The essence is gone.";
  }
  return {
    ...state,
    gold: state.gold - recipe.gold,
    stones,
    bag: nextBag,
    heroes,
    notice,
    log: [
      ...state.log.slice(-39),
      { id: `L${state.day}-${state.hour}-${state.log.length}`, tone: "gold", text: `Crafted ${recipe.name}.` },
    ],
  };
}

export function buyBook(state: GameSnapshot, bookId: string): GameSnapshot {
  const book = BOOKS.find((entry) => entry.id === bookId);
  if (!book) return { ...state, notice: "No such book." };
  const hero = state.heroes.find((entry) => entry.id === state.selectedHeroId && entry.alive);
  if (!hero) return { ...state, notice: "Select a hero to study." };
  const bag = emptyBag(state);
  if (state.gems < book.gems || bag.pages < book.pages) return { ...state, notice: "Need gems and a bound page." };
  if (state.library.includes(book.id + hero.id)) return { ...state, notice: "They already studied that." };
  return {
    ...state,
    gems: state.gems - book.gems,
    bag: { ...bag, pages: bag.pages - book.pages },
    library: [...state.library, book.id + hero.id],
    notice: null,
    heroes: state.heroes.map((entry) =>
      entry.id === hero.id
        ? { ...copy(entry), skills: { ...entry.skills, [book.skill]: (entry.skills[book.skill] ?? 0) + book.amount } }
        : entry,
    ),
    log: [
      ...state.log.slice(-39),
      { id: `L${state.day}-${state.hour}-${state.log.length}`, tone: "violet", text: `${hero.name} studies ${book.name}.` },
    ],
  };
}

export function upgradeFacility(state: GameSnapshot, facilityId: string): GameSnapshot {
  const facility = state.facilities.find((entry) => entry.id === facilityId);
  if (!facility) return { ...state, notice: "No such hall." };
  if (facility.level >= 5) return { ...state, notice: "That hall is at prototype cap." };
  const cost = facility.level * 450;
  if (state.gold < cost) return { ...state, notice: `Upgrade costs ${cost} gold.` };
  const level = facility.level + 1;
  const housingCap = facilityId === "barracks" ? Math.min(20, 8 + (level - 1) * 2) : state.housingCap;
  return {
    ...state,
    gold: state.gold - cost,
    housingCap,
    facilities: state.facilities.map((entry) => (entry.id === facilityId ? { ...entry, level } : entry)),
    notice: null,
    log: [
      ...state.log.slice(-39),
      {
        id: `L${state.day}-${state.hour}-${state.log.length}`,
        tone: "gold",
        text: `${facilityId} rises to level ${level}.${facilityId === "barracks" ? ` Beds: ${housingCap}.` : ""}`,
      },
    ],
  };
}
