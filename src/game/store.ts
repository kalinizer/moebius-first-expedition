import { create } from "zustand";
import { HOUSING_CAP } from "@/game/balance";
import { ISELLE_STEPS } from "@/game/content/iselle";
import type { Banner, Difficulty, GameActions, GameSnapshot, Overlay, Station, Terrace } from "@/game/types";
import { advanceShift, assignStation, forgeCommit, fuseStones, giftHero, setTerrace, spar } from "@/game/sim/citadel";
import { startCombat, stepCombat } from "@/game/sim/combat";
import { withArrow, withEvacuate, withFocus, withRally, withSlow, withTonic } from "@/game/sim/commands";
import { pullBanner } from "@/game/sim/gacha";
import { enshrine } from "@/game/sim/memorial";
import { createNewGame } from "@/game/sim/newGame";
import { beginPromotion, tickPromotion } from "@/game/sim/promotion";
import { fromDisk, normalize, toDisk } from "@/game/sim/save";
import { commitSynthesis as runSynthesis } from "@/game/sim/synthesis";
import { treatOne } from "@/game/sim/injuries";
import { catchUp } from "@/game/sim/offline";
import { buyBook, craftItem, upgradeFacility } from "@/game/sim/craft";
import { comfort, sealPact } from "@/game/sim/relations";

export type GameStore = GameSnapshot & GameActions;

const ACTION_KEYS: (keyof GameActions)[] = [
  "ready",
  "hydrate",
  "newGame",
  "continueGame",
  "selectHero",
  "openOverlay",
  "closeOverlay",
  "summon",
  "dismissSummon",
  "assignStation",
  "setTerrace",
  "setSynthHost",
  "toggleFodder",
  "commitSynthesis",
  "startPromotion",
  "tickPromotion",
  "giftHero",
  "advanceShift",
  "forgeCommit",
  "fuseStones",
  "spar",
  "startExpedition",
  "combatTick",
  "setSlowMo",
  "issueArrow",
  "rally",
  "evacuate",
  "enshrine",
  "dismissDebrief",
  "treat",
  "advanceIselle",
  "clearNotice",
  "setSelectedFloor",
  "toggleParty",
  "craftItem",
  "buyBook",
  "upgradeFacility",
  "comfort",
  "sealPact",
  "startDaily",
  "focusFire",
  "useTonic",
];

function blank(): GameSnapshot {
  return {
    version: 1,
    seed: "",
    seedNum: "0",
    difficulty: "standard",
    accountLabel: "NO SIGNAL",
    dimensionNo: 0,
    worldName: "",
    fairyName: "Iselle",
    day: 0,
    hour: 0,
    gold: 0,
    gems: 0,
    housingCap: HOUSING_CAP,
    lobbyStress: 0,
    renown: 0,
    stones: 0,
    summonIndex: 0,
    heroes: [],
    relics: [],
    facilities: [],
    dimensions: [],
    log: [],
    screen: "boot",
    overlay: null,
    selectedHeroId: null,
    synthHostId: null,
    synthFodderIds: [],
    promo: null,
    summonFlash: null,
    combat: null,
    debrief: null,
    iselleStep: 0,
    forgedBonus: 0,
    notice: null,
    highestFloor: 0,
    selectedFloor: 1,
    party: [],
    bag: { scrap: 0, timber: 0, reagent: 0, essence: 0, pages: 0, tonics: 0 },
    relations: [],
    lastSeen: 0,
    deeds: [],
    library: [],
    dailyRun: false,
  };
}

function snap(store: GameStore): GameSnapshot {
  const copy = { ...store } as Record<string, unknown>;
  for (const key of ACTION_KEYS) delete copy[key];
  return copy as unknown as GameSnapshot;
}

function commit(set: (partial: Partial<GameStore>) => void, next: GameSnapshot): void {
  if (next.screen !== "boot") toDisk(next);
  set({ ...next, ready: true });
}

export const useGame = create<GameStore>((set, get) => ({
  ...blank(),
  ready: false,
  hydrate: () => {
    const loaded = fromDisk();
    if (loaded) {
      const base = normalize(loaded);
      // A live raid resumes at its exact saved tick; never let offline lobby shifts
      // advance the roster underneath a battle that is still in progress.
      const midRaid = base.screen === "combat" && base.combat?.status === "live";
      const caught = midRaid ? { ...base, lastSeen: Date.now() } : catchUp(base);
      toDisk(caught);
      set({ ...caught, ready: true });
    } else set({ ready: true });
  },
  newGame: (difficulty: Difficulty, seed?: string) => {
    commit(set, createNewGame(difficulty, seed));
  },
  continueGame: () => {
    const loaded = fromDisk();
    if (!loaded) return false;
    const base = normalize(loaded);
    const midRaid = base.screen === "combat" && base.combat?.status === "live";
    const resumed = midRaid ? { ...base, lastSeen: Date.now() } : catchUp(base);
    toDisk(resumed);
    set({ ...resumed, ready: true });
    return true;
  },
  selectHero: (id: string | null) => {
    const next = { ...snap(get()), selectedHeroId: id, overlay: id ? ("dossier" as Overlay) : get().overlay };
    commit(set, next);
  },
  openOverlay: (overlay: Overlay) => commit(set, { ...snap(get()), overlay }),
  closeOverlay: () => {
    const state = snap(get());
    commit(set, {
      ...state,
      overlay: null,
      promo: state.promo?.resolved ? null : state.promo,
    });
  },
  summon: (banner: Banner) => {
    const pulled = pullBanner(snap(get()), banner, false);
    commit(set, pulled.state);
  },
  dismissSummon: () => commit(set, { ...snap(get()), summonFlash: null }),
  assignStation: (heroId: string, station: Station) => commit(set, assignStation(snap(get()), heroId, station)),
  setTerrace: (heroId: string, terrace: Terrace) => commit(set, setTerrace(snap(get()), heroId, terrace)),
  setSynthHost: (heroId: string) => {
    const state = snap(get());
    commit(set, {
      ...state,
      synthHostId: heroId,
      synthFodderIds: state.synthFodderIds.filter((id) => id !== heroId),
    });
  },
  toggleFodder: (heroId: string) => {
    const state = snap(get());
    if (heroId === state.synthHostId) return;
    const has = state.synthFodderIds.includes(heroId);
    commit(set, {
      ...state,
      synthFodderIds: has ? state.synthFodderIds.filter((id) => id !== heroId) : [...state.synthFodderIds, heroId],
    });
  },
  commitSynthesis: () => {
    const outcome = runSynthesis(snap(get()));
    commit(set, outcome.result.ok ? outcome.state : { ...outcome.state, notice: outcome.result.reason ?? "Synthesis refused." });
  },
  startPromotion: (heroId: string) => {
    const started = beginPromotion(snap(get()), heroId);
    commit(set, started.result.ok ? started.state : { ...started.state, notice: started.result.reason ?? "Refused." });
  },
  tickPromotion: (dt: number) => {
    const state = snap(get());
    if (!state.promo || state.promo.resolved) return;
    const next = tickPromotion(state, dt);
    if (next.promo?.resolved) toDisk(next);
    set({ ...next, ready: true });
  },
  giftHero: (heroId: string, giftId: string) => commit(set, giftHero(snap(get()), heroId, giftId)),
  advanceShift: () => commit(set, advanceShift(snap(get()))),
  forgeCommit: (quality: number) => commit(set, forgeCommit(snap(get()), quality)),
  fuseStones: () => commit(set, fuseStones(snap(get()))),
  spar: (heroId: string) => commit(set, spar(snap(get()), heroId)),
  startExpedition: () => commit(set, startCombat(snap(get()))),
  combatTick: (realDt: number) => {
    const state = snap(get());
    if (!state.combat || state.combat.status !== "live") return;
    const beforeBucket = Math.floor((state.combat.elapsed ?? 0) * 2);
    const next = stepCombat(state, realDt);
    const afterBucket = next.combat ? Math.floor(next.combat.elapsed * 2) : beforeBucket;
    // Persist mid-raid state at least twice per simulated second so a refresh resumes the fight.
    if (next.screen !== "combat" || next.combat?.status !== "live" || afterBucket !== beforeBucket) toDisk(next);
    set({ ...next, ready: true });
  },
  setSlowMo: (on: boolean) => {
    const next = withSlow(snap(get()), on);
    set({ ...next, ready: true });
  },
  issueArrow: (heroId: string, x: number, y: number) => {
    const issued = withArrow(snap(get()), heroId, x, y);
    set({ ...issued.state, ready: true });
  },
  rally: (x: number, y: number) => set({ ...withRally(snap(get()), x, y), ready: true }),
  evacuate: () => set({ ...withEvacuate(snap(get())), ready: true }),
  enshrine: (relicId: string) => commit(set, enshrine(snap(get()), relicId)),
  dismissDebrief: () =>
    commit(set, { ...snap(get()), screen: "citadel", debrief: null, combat: null, overlay: null, dailyRun: false }),
  treat: (heroId: string) => {
    const state = snap(get());
    if (state.gold < 40) {
      commit(set, { ...state, notice: "Treatment costs 40 gold." });
      return;
    }
    const hero = state.heroes.find((entry) => entry.id === heroId && entry.alive);
    if (!hero || hero.injuries.length === 0) {
      commit(set, { ...state, notice: "Nothing to treat." });
      return;
    }
    commit(set, {
      ...state,
      gold: state.gold - 40,
      notice: null,
      heroes: state.heroes.map((entry) => (entry.id === heroId ? treatOne(entry) : entry)),
      log: [
        ...state.log.slice(-39),
        { id: `L${state.day}-${state.hour}-${state.log.length}`, tone: "good", text: `${hero.name} is treated in the mess.` },
      ],
    });
  },
  advanceIselle: () => {
    const state = snap(get());
    commit(set, { ...state, iselleStep: Math.min(ISELLE_STEPS.length, state.iselleStep + 1) });
  },
  clearNotice: () => set({ notice: null }),
  setSelectedFloor: (floor: number) => {
    const state = snap(get());
    const next = Math.max(1, Math.min(100, Math.floor(floor)));
    commit(set, { ...state, selectedFloor: next, dailyRun: false });
  },
  toggleParty: (heroId: string) => {
    const state = snap(get());
    const has = state.party.includes(heroId);
    const party = has ? state.party.filter((id) => id !== heroId) : [...state.party, heroId].slice(0, 5);
    commit(set, { ...state, party });
  },
  craftItem: (recipeId: string) => commit(set, craftItem(snap(get()), recipeId)),
  buyBook: (bookId: string) => commit(set, buyBook(snap(get()), bookId)),
  upgradeFacility: (facilityId: string) => commit(set, upgradeFacility(snap(get()), facilityId)),
  comfort: (heroId: string) => commit(set, comfort(snap(get()), heroId)),
  sealPact: (heroId: string) => commit(set, sealPact(snap(get()), heroId)),
  startDaily: () => {
    const state = snap(get());
    commit(set, startCombat({ ...state, dailyRun: true }));
  },
  focusFire: (x: number, y: number) => set({ ...withFocus(snap(get()), x, y), ready: true }),
  useTonic: () => set({ ...withTonic(snap(get())), ready: true }),
}));
