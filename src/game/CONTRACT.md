# Prototype 0.1 file contract

Import alias `@/` → `src/`. No `.ts` extensions. Strict TypeScript. No `any`. No TODOs. No placeholders. Do not edit files you do not own. Do not invent extra exports beyond this contract. Read `src/game/types.ts`, `src/game/balance.ts`, and `src/game/rng.ts` before coding.

Pure sim functions return new objects (copy arrays/heroes you change). Never mutate arguments in place except inside a freshly copied hero object you then return.

Ids: heroes `H${summonIndex}`. Logs `L${day}-${hour}-${n}` where n is `state.log.length`. Relics `R${heroId}`.

Clamp helpers you may duplicate locally: `clamp(n, a, b)`.

Psych attributes stay in 0..100 except `originMemory` 0..1.

Difficulty combat multiplier: standard 1, hardcore 1.25, unmeasurable 1.45.

---

## FILE src/game/content/phonemes.ts

```ts
export const PHONEME_KEYS: string[]
export function composeName(rng: Rng, key: string): string
export function composeWorld(rng: Rng, key: string): string
```

Six keys: ash, nord, river, sand, veil, iron. Each has onset/vowel/coda arrays of 8+ syllables (original, not copyrighted names). `composeName` = First + " " + Family (2–3 syllables each, capitalize). `composeWorld` = one evocative world name, 2 syllables + optional suffix (Reach, Hall, Mere, Spire, Waste, Fen). Fallback key `ash` if unknown. Import `Rng` from `@/game/rng`.

## FILE src/game/content/dimensions.ts

```ts
export const CATASTROPHES: string[] // 6 from the design: Abyssal Rift, Dragon Civil War, Eternal Blizzard, Clockwork Plague, Mana Drought, Celestial Harvest
export const MAGICS: string[] // 6 paradigms
export const PIGMENTS: string[] // 6 short color words
export const FACTIONS: Faction[]
```

## FILE src/game/content/professions.ts

```ts
export interface ProfessionDef {
  name: string; starMin: number; starMax: number; archetype: Archetype;
  weapon: string; trait: string; skill: string; lineage: string;
}
export const PROFESSIONS: ProfessionDef[]
export function professionForStar(rng: Rng, star: number): ProfessionDef
```

At least 12 professions covering star bands 1–4 (farmers through archmages). `professionForStar` filters starMin<=star<=starMax then `rng.pick`.

## FILE src/game/content/skills.ts

```ts
export const SKILLS: { id: string; name: string }[]
export const FUSIONS: { id: string; name: string; a: string; b: string; needA: number; needB: number; blurb: string }[]
```

Base skill ids: sword, shield, bow, dagger, spear, fire, mana, pain, composure, stealth, breath.
Fusions (need 8/8): sword+shield → sword_shield "Sword-Shield Technique"; bow+breath → gale "Gale Sniping"; fire+mana → formula "Advanced Formula"; spear+breath → pierce "Pierce-Point"; pain+composure → indomitable "Indomitability".

## FILE src/game/content/engravings.ts

```ts
export interface EngravingDef { id: string; name: string; blurb: string }
export const ENGRAVINGS: EngravingDef[]
```

8 original engravings (wind arrow, sage tears, water king, furnace heart, glass oath, night market, kiln hand, quiet star). No copyrighted character names.

## FILE src/game/content/monsters.ts

```ts
export interface MonsterDef {
  id: string; name: string; hp: number; atk: number; def: number;
  speed: number; range: number; star: number; boss?: boolean;
}
export const MONSTERS: Record<string, MonsterDef>
```

Ids: goblin_scrapper, goblin_slinger, goblin_shaman, hob_brute, hob_chieftain.
Rough stats: scrapper 46/7/2/10/7; slinger 34/8/1/9/20; shaman 40/9/1/8/16; brute 90/12/5/8/7; chieftain 260/16/7/7/8 boss true.

## FILE src/game/content/floors.ts

```ts
export interface FloorDef {
  floor: number; title: string; objective: string; time: number; gold: number;
  spawns: { id: string; x: number; y: number }[];
}
export const FLOORS: FloorDef[]
```

Floor 1 "Mud Trench" annihilation, 150s, gold 180, four scrappers + one slinger, enemy x 70–88, y 20–80.
Floor 2 "Palisade Road" annihilation, 160s, gold 260, three scrappers, two slingers, one shaman.
Floor 3 "Chieftain's Stake" boss, 180s, gold 480, hob_chieftain at 78,50 plus two brutes and one shaman.
`time` must match `FLOOR_TIME` in balance.

## FILE src/game/content/gifts.ts

```ts
export interface GiftDef { id: string; name: string; cost: number; loyalty: number; stress: number; blurb: string }
export const GIFTS: GiftDef[]
```

4 gifts, costs 200–800 gold. One costs 80 gems: set `cost` positive and add `currency: "gold" | "gems"`.

## FILE src/game/content/iselle.ts

```ts
export interface IselleStep { title: string; body: string }
export const ISELLE_STEPS: IselleStep[]
```

6 short steps in Guide Fairy Iselle's voice: levy, summoning plaza, training shift, tower floors 1–3, synthesis warning, promotion blackout + memorial. Second person "Master".

## FILE src/game/content/facilities.ts

```ts
export interface Pad { id: string; label: string; x: number; y: number; w: number; h: number; terrace: 1 | 2 | 3 }
export const PADS: Pad[]
```

Canvas logical 960×540. Terrace bands: 3 y 36–168, 2 y 188–330, 1 y 350–520. Pads for plaza, yard, archive, mess, smithy, synthesis, quarters, promotion, and a wide expedition pad. w/h at least 96×48. Ids match FacilityId or `"expedition"`.

## FILE src/game/sim/atlas.ts

```ts
export function buildAtlas(masterSeed: string): Dimension[]
```

48 dimensions. Stream `rngFromMaster(masterSeed, "ATLAS", i)`. Ids unique 4-digit. Names via `composeWorld`. Cycle catastrophes/magics/pigments/phoneme keys. `collapseTicks` 40–120. `factionBias` from FACTIONS. Import Dimension type.

## FILE src/game/sim/heroes.ts

```ts
export function createHero(masterSeed: string, summonIndex: number, star: StarRank, dimensions: Dimension[], anomaly = false): Hero
```

Stream `HERO` + summonIndex. Id `H${summonIndex}`. Pick dimension `rng.int(dimensions.length)`. Name `composeName`. If anomaly, profession "Fallen Ranker", archetype melee, trait Appraisal Eye, isAnomaly true, growthCeiling 6, loyalty 62, composure 78. Else professionForStar. Stats: base 6+star*3 plus rng 0–6, weighted by archetype. Skills: profession.skill at star*3+2, pain and composure at 1+star. Aptitudes 8–40, smith higher if lineage mentions smith/kiln. Palette 4 CSS hex colors derived from pigment (choose from a fixed 6-color table, not random hex). look body/hair/mark 0–4. bio one sentence: profession, world, catastrophe. weaponDurability 100. weaponMaker "Unknown". terrace 1. station idle. alive true. loyalty 40+rng 20. stress rng 8. composure 35+star*8. sanity 100. originMemory star>=3 ? 0.45 : 0. Level 1. xp 0. growthCeiling: anomaly 6 else asStar(star + rng.int(3)) capped 6. engraving: rng.pick ENGRAVINGS, awake if star>=4. injuries []. bondedWith null. swornEnemy null. epithet short.

## FILE src/game/sim/gacha.ts

```ts
export function pullBanner(state: GameSnapshot, banner: Banner, free: boolean): { state: GameSnapshot; result: PullResult }
```

If !free, charge SUMMON_COST (normal gold, advanced gems). Fail reason strings if poor or living heroes >= housingCap. summonIndex+1. Roll star via rollWeighted on BANNER_RATES[difficulty][banner], star = index+1 as StarRank. Unmeasurable AND summonIndex===1: pass anomaly true. Create hero. If anomaly flag consumed only for that pull. Push hero, log, summonFlash, select hero. Link nothing else. Copy state.

## FILE src/game/sim/bonds.ts

```ts
export function linkBonds(heroes: Hero[]): Hero[]
```

Copy. For each pair sharing homeDimensionId: opposing factions → set swornEnemy to the other id if empty. Same faction and neither bonded → set bondedWith mutually.

## FILE src/game/sim/economy.ts

```ts
export function floorGold(floor: number, difficulty: Difficulty, victory: boolean): number
export function rationCost(living: number): number
```

Gold from FLOORS, ×1.15 hardcore, ×1.4 unmeasurable, ×0.35 if defeat. Round. Rations = 22 * living.

## FILE src/game/sim/clock.ts

```ts
export function clockLabel(day: number, hour: number): string
export function advanceHours(day: number, hour: number, hours: number): { day: number; hour: number }
```

Label `Day ${day} · ${hour padded}:00`. Hours wrap mod 24, extra days.

## FILE src/game/sim/fusion.ts

```ts
export function applyFusion(skills: Record<string, number>): { skills: Record<string, number>; gained: { id: string; name: string }[] }
```

Copy skills. For each FUSIONS recipe, if skills[a]>=need && skills[b]>=need && !skills[id], set skills[id]=1 and push gained.

## FILE src/game/sim/injuries.ts

```ts
export function rollInjury(rng: Rng, hero: Hero, heavy: boolean): Hero
export function treatOne(hero: Hero): Hero
```

rollInjury: if !heavy && !rng.chance(0.45) return hero unchanged copy only if you always copy — return same reference if no change is OK. If injured, push rng.pick(INJURY_POOL) if not already present (max 3). Stress + (heavy?18:10). treatOne: drop last injury, stress -14, loyalty +2. Clamp.

## FILE src/game/sim/memorial.ts

```ts
export function bury(state: GameSnapshot, hero: Hero, floor: number, killer: string): GameSnapshot
export function enshrine(state: GameSnapshot, relicId: string): GameSnapshot
```

bury: hero.alive false (caller may already), push relic if not duplicate heroId, enshrined false, epitaph one line. Do not remove hero from array (UI filters alive). enshrine: if relic found and !enshrined, mark true, lobbyStress -6 clamp 0–100, log violet. If already, notice "Already enshrined."

## FILE src/game/sim/synthesis.ts

```ts
export function commitSynthesis(state: GameSnapshot): { state: GameSnapshot; result: SynthResult }
```

Host = synthHostId alive. Fodder = synthFodderIds alive, not host. Need ≥1 fodder. Host gains 45% of each fodder's STR/DEX/INT/STA (sum), xp + 20*fodder level, sanity -14 each, stress +10, originMemory +0.05. One random fodder skill key with value>0 copied at 1 if host lacks it. Fodder alive=false and bury each killer "Synthesis". lobbyStress +11 each. All living loyalty -3. Clear fodder ids. Log bad. summary sentence.

## FILE src/game/sim/promotion.ts

```ts
export function beginPromotion(state: GameSnapshot, heroId: string): { state: GameSnapshot; result: PromoStart }
export function tickPromotion(state: GameSnapshot, realDt: number): GameSnapshot
```

Begin: hero alive, star<6, level>=starCap(star), stones>=PROMO_STONE_COST[star]. Else result.ok false with reason. Deduct stones. Set promo `{heroId, elapsed:0, heart:72, mana:20, logs:["Blast doors sealed. Camera signal blocked."], resolved:false, success:false}`. Overlay stays promotion.
Tick: if !promo or promo.resolved return state. elapsed += realDt. heart 60–160 sinusoid + noise from rngFromMaster(seed,"PROMO", floor elapsed). mana 10–90. Every time floor(elapsed/1.3) increases, push a telemetry line (mana spike, heartbeat, muffled steel, refusing to yield, homeworld name). At elapsed>=8.5 resolve: success if (composure*0.4 + sanity*0.25 + loyalty*0.15 + star*4) > 62. Success: star+1 via asStar, originMemory +0.4 clamp 1, stress +16, engravingAwake true, log good. Fail: alive false, bury floor 0 killer "Promotion Trial", log bad. promo.resolved true, success flag. Keep promo visible until UI closes.

## FILE src/game/sim/lobby.ts

```ts
export function lobbyBeat(state: GameSnapshot): GameSnapshot
```

One beat per call, rngFromMaster(seed,"LOBBY", day*24+hour). Possible beats (pick one): yard bullying (low star stress+6, high star loyalty+1), anomaly appraisal line if an alive anomaly exists (log violet, name a living 1★ with growthCeiling>=5), compatriot recognition, hunger already handled elsewhere — skip if no heroes. Always return new log array. Keep mutations small.

## FILE src/game/sim/citadel.ts

```ts
export function assignStation(state: GameSnapshot, heroId: string, station: Station): GameSnapshot
export function setTerrace(state: GameSnapshot, heroId: string, terrace: Terrace): GameSnapshot
export function advanceShift(state: GameSnapshot): GameSnapshot
export function giftHero(state: GameSnapshot, heroId: string, giftId: string): GameSnapshot
export function forgeCommit(state: GameSnapshot, quality: number): GameSnapshot
export function fuseStones(state: GameSnapshot): GameSnapshot
export function spar(state: GameSnapshot, heroId: string): GameSnapshot
```

assign/setTerrace: update that living hero, log info.
advanceShift: +8 hours via advanceHours. Living = alive heroes. Cost rationCost. If gold < cost: each stress+10 loyalty-4, log bad "The mess runs dry." Else pay, stress-7, terrace 3 loyalty+2, terrace 1 stress+1. Then per station: training xp += 22 + floor(aptitudes tactics? no) use aptitudes: training uses strength/4, skill profession bump — increment the highest skill by 1; smithy weaponDurability +20 cap 100; infirmary treatOne if injuries; mess stress-8 loyalty+2; alchemy stress-12; tactics composure+2. Level-ups: while xp>=xpToNext(level) and level<starCap, xp -= cost, level++. If living < 3 and gold < 800: createHero free? Call pullBanner(state,"normal",true) once and log "Emergency Desperate Levy". If count > housingCap: lobbyStress+12. Then lobbyBeat. Notice null.
giftHero: find GIFTS. Pay gold or gems. loyalty+gift.loyalty, stress-gift.stress. Log.
forgeCommit: requires selectedHeroId living, gold>=200 else notice. Quality 0–1. Pay 200. Hero strength += round(4+quality*10), weapon = quality>0.66 ? `Masterwork ${weapon}` : weapon, weaponMaker = hero.name, weaponDurability=100, log gold.
fuseStones: gold>=300, 80% success via rngFromMaster(seed,"ALTAR", stones+day). Success stones+1 log good else log bad. Always pay 300.
spar: if swornEnemy, both stress-8 loyalty+3, clear swornEnemy both sides, log. Else notice "No sworn enemy."

## FILE src/game/sim/newGame.ts

```ts
export function createNewGame(difficulty: Difficulty, seedRaw?: string): GameSnapshot
```

Seed: trim seedRaw or `S${crypto random 6 hex}` or Date.now fallback. buildAtlas. facilities from FACILITY_META level 1. Empty heroes. Pull STARTING.levy free normal via repeated pullBanner. Then linkBonds. If difficulty unmeasurable and no anomaly, flip heroes[0] into anomaly fields (isAnomaly, engraving Appraisal already trait). screen citadel. overlay null. fairyName "Iselle". accountLabel `Seed ${seed.slice(0,8)}`. dimensionNo = dimensions[0].id. worldName dimensions[0].name. Log welcome from Iselle. iselleStep 0. housingCap HOUSING_CAP. version 1. All other numbers from STARTING / zeros. combat null debrief null promo null summonFlash null notice null selected first hero. synth arrays empty. seedNum = mixHash([seed]).toString() — import mixHash. lobbyStress 5. renown 0. forgedBonus 0.

## FILE src/game/sim/save.ts

```ts
export function toDisk(state: GameSnapshot): void
export function fromDisk(): GameSnapshot | null
```

Key SAVE_KEY. Strip nothing but do not persist functions. Guard `typeof window === "undefined"`. fromDisk returns null if missing/bad version. toDisk JSON.stringify. Never throw.

## FILE src/game/sim/combat.ts

```ts
export function startCombat(state: GameSnapshot): GameSnapshot
export function stepCombat(state: GameSnapshot, realDt: number): GameSnapshot
```

start: if fewer than 1 living, set notice and return. Pick up to 5 highest-level living heroes as squad (prefer terrace 3). Floor = 1 + (renown>40?1:0) + (renown>90?1:0) capped 3. Build CombatState from FLOORS. Hero units left side x=18+i*4, y=30+i*12. Stats from hero (see below). Enemy units from spawns scaled by difficulty multiplier on hp and atk. status live. ce 100. screen combat. overlay null. slowMo false.
Hero hp = 48 + stamina*3.2 + star*12 - injuries.length*14. atk = melee strength*1.35, ranged dexterity*1.3, magic intelligence*1.45, support (strength+intelligence)*0.65. def = stamina*0.35+star*1.2. speed = 7+dexterity*0.12. range melee/support 8, ranged 22, magic 16. skillUse {}.
step: if !combat or status!=="live" return. Cap realDt 0.05. If slowMo, drain CE by CE.slowmoPerSec*realDt; if ce<=0 set slowMo false and log. Else ce += CE.regen*realDt cap 100. sim = realDt * (slowMo?0.25:1). timeLeft -= sim. elapsed += sim. Move units, attacks, rally timer, portal timer.
Movement: desired speed * sim * 4 (coordinates are 0–100). Panicked (stress>78 && composure<42 && !(rally && dist<16)): step away from nearest enemy. Else if order: step toward order, clear order when dist<3. Else if ranged and dist<8 to enemy, kite back else chase nearest living foe. Attack if dist<=range and cooldown<=0: cooldown = archetype==="ranged"?0.85:0.7. Damage max(1, atk*(0.85+rand*0.3) - def*0.4) where rand from rngFromMaster(seed,"CBT", floor(elapsed*10)+unit index). Target flash=0.15, anim hit. Attacker anim attack. On hero hit, hero.skillUse pain++. On hero attack, increment sword/bow/spear/fire matching archetype. applyFusion on a parallel skills copy stored by mutating unit.skillUse only — ALSO if the source hero exists, we sync skills at end of combat not each frame. Track fusions: when skillUse sword>=8 and shield>=8 etc. compare to FUSIONS using skillUse as the counter map (seed skillUse from hero.skills at start). If fusion newly crossed, push combat.fusions and log.
Death at hp<=0 anim death. 
End victory if no living enemies. Defeat if no living heroes or timeLeft<=0. Extract: if portal, portal.t -= sim; living heroes with dist to portal<8 are "out". When portal.t<=0, heroes not out die.
On end: map results back. Dead heroes bury floor killer = boss or "Goblin Frontier", alive false. Survivors: copy stress from unit, weaponDurability -8-floor*4, maybe rollInjury heavy if hp<35% or defeat. Add gold floorGold. renown += victory? 12+floor*4 : 2. Sync skillUse into hero.skills then applyFusion, record new names. Set debrief. screen debrief. combat.status stays so UI can show last frame — KEEP combat object with status victory/defeat/extract so the canvas can freeze. Set status before building debrief. Do not step again once status!==live (early return).
Rally already on state: if rally, t -= sim, null if t<=0. While rally, units in range stress -= 30*sim (clamp), refusal null.
Portal position x=8,y=50.

## FILE src/game/sim/commands.ts

```ts
export function withSlow(state: GameSnapshot, on: boolean): GameSnapshot
export function withArrow(state: GameSnapshot, heroId: string, x: number, y: number): { state: GameSnapshot; result: ArrowResult }
export function withRally(state: GameSnapshot, x: number, y: number): GameSnapshot
export function withEvacuate(state: GameSnapshot): GameSnapshot
```

No-op if !combat or status!==live. withSlow: if turning on, pay CE.slowmoStart once (if ce too low, notice and stay off). Store slowMo.
withArrow: pay CE.arrow. Find hero unit. Refusal: if stress>78 && composure<40 → tag [Panicked], set refusal, do not set order. Else if loyalty<32 && composure>58 → [Distrusts Master]. Else if bondedWith unit alive and that unit hp/max<0.3 and distance from order to ally increases → [Protecting Ally]. Else set order {x,y}, refusal null, tag undefined, ok true. Push combat log.
withRally: pay 40. Set rally {x,y,t:6}. Clear refusal on heroes in range 16.
withEvacuate: pay 80. Set portal {x:8,y:50,t:4}. Log.

If cannot pay, result ok false reason "Not enough Command Energy."

## FILE src/game/store.ts

Zustand `create`. Export `useGame`. Type is `GameSnapshot & GameActions`. Initial snapshot: a blank citadel-less boot state (seed "", screen boot, empty arrays, ready false, numbers 0, fairy Iselle, difficulty standard, version 1, housingCap 8, facilities [], worldName "", accountLabel "NO SIGNAL"). hydrate: fromDisk, if found replace and ready true else ready true. Every mutation calls toDisk when screen!=="boot". newGame → createNewGame + toDisk. continueGame uses fromDisk. Wire every action to the sim module that owns it. tickPromotion uses promotion.tickPromotion. combatTick uses commands? No: combatTick calls stepCombat ONLY. setSlowMo calls withSlow. issueArrow/rally/evacuate call command fns. startExpedition calls startCombat. dismissDebrief: screen citadel, debrief null, combat null. closeOverlay clears overlay; if promo resolved also promo null. dismissSummon clears summonFlash. advanceIselle increments iselleStep cap ISELLE_STEPS.length. clearNotice nulls notice. selectHero sets id and overlay dossier if id. Keep selected if hero dies.

## FILE src/components/game/BootScreen.tsx

Export `BootScreen`. Full viewport. Wordmark "MOEBIUS". Subtitle "Prototype 0.1 — The First Expedition". Three difficulty buttons (standard / hardcore / unmeasurable) with one-line consequence from the design (rates, hell-seed anomaly). Text input for optional seed. Primary button "Open the client" calls newGame. If fromDisk() is non-null show "Resume ironman". Use tokens: bg-bg, bg-surface, text-fg, text-muted, text-cyan, text-gold, text-crimson, border-line, font-display, font-mono. min-h-12. No hex in className. No emoji. Lucide icons OK.

## FILE src/components/game/TelemetryBar.tsx

Export `TelemetryBar`. Top bar h-14. Shows accountLabel, DIFFICULTY_LABEL, clockLabel(day,hour), note "1 real hour = 3 in-world", gold, gems, living/housingCap, stones, renown. Pull from useGame.

## FILE src/components/game/CitadelStage.tsx

Export `CitadelStage`. Fills space under the bar. Canvas 2.5D: three terraces (dirt, stone, keep), stairs, pads from PADS, heroes as upright pixel billboards (draw rect body, head, weapon using hero.palette and look). Selected ring cyan. Canvas resize to parent * devicePixelRatio, draw in CSS pixels. Click: hit-test heroes then pads. Hero → selectHero. Pad expedition → startExpedition. plaza → open summon. smithy → smithy. synthesis → synthesis. promotion → promotion. archive → memorial. mess → gift? open gift. yard → assign selected to training if selected else open dossier hint via notice — call assignStation if a hero is selected. quarters → setTerrace 3. Also a bottom rail of real buttons (min-h-12): Shift, Summon, Tower, Memorial, Synthesis, Promotion, Smithy, Gift. Show notice toast if notice. Names under sprites.

## FILE src/components/game/HeroDossier.tsx

Export `HeroDossier`. If overlay!=="dossier" or no selected return null. Right panel w-full md:w-[38%] h-full border-l bg-surface/95. Portrait block (CSS divs using palette). Name, stars, profession, world, faction, level/cap, bio. Four attributes. Bars loyalty stress composure sanity originMemory. Injuries. Skills. Engraving. Weapon + durability. Buttons: Train, Mess, Infirmary, Terrace 1/2/3, Treat (treat action), Spar, Send to Promotion, Close. Station buttons call assignStation.

## FILE src/components/game/SummonPlaza.tsx

Export `SummonPlaza`. If overlay!=="summon" return null. Two cards Normal 1000 Gold / Advanced 500 Gems. Button summon(banner). If summonFlash, feature that hero large (name, star, world, bio, profession). Dismiss button. Warn if housing full.

## FILE src/components/game/SynthesisPanel.tsx

Export `SynthesisPanel`. overlay==="synthesis". List living heroes. Choose host (setSynthHost) and fodder toggles. Forecast text: fodder will be erased, sanity loss 14 each, lobby panic. Confirm commitSynthesis. Irreversible styling text-crimson. Close.

## FILE src/components/game/PromotionOverlay.tsx

Export `PromotionOverlay`. overlay==="promotion". If !promo: list living heroes who can attempt (level>=cap) and startPromotion; show reason if not. If promo: full blackout panel, title CAMERA SIGNAL BLOCKED, fake ECG using heart as bar width animation, mana number, scrolling logs, elapsed. rAF loop calls tickPromotion(dt) while !resolved. When resolved show success or death. Close button.

## FILE src/components/game/CombatStage.tsx

Export `CombatStage`. Canvas battlefield (mud, palisade, units as billboards). HUD: objective, timer, CE arc number, floor title. Squad buttons to pick arrow target hero (local state). Pointer down on canvas: setSlowMo(true). Pointer move: draw ghost arrow. Pointer up: if drag>18px issueArrow(selected, x,y in 0–100 space) else rally at point. Then setSlowMo(false). Buttons Rally, Evacuate. Status chips for refusal. Log last 4 lines. Min targets 48px. Stop the rAF when status!=="live" but keep drawing last frame. combatTick from rAF while live.

## FILE src/components/game/DebriefPanel.tsx

Export `DebriefPanel`. screen==="debrief" && debrief. Timeline of highlights, gold, renown, deaths, injuries, fusions. Button "Return to citadel" dismissDebrief.

## FILE src/components/game/MemorialDrawer.tsx

Export `MemorialDrawer`. overlay==="memorial". Relics list. Enshrine button if !enshrined. Empty state copy. Close. Stress note: each enshrined relic eases lobby grief.

## FILE src/components/game/SmithyPanel.tsx

Export `SmithyPanel`. overlay==="smithy". 5 second oscillating marker (rAF). Tap "Strike" stores accuracy = 1-abs(marker-0.72)*2 clamp 0–1. After 5s or 3 strikes, average quality and forgeCommit(quality). Show selected hero name or prompt to select one. Cost 200 gold. Close.

## FILE src/components/game/GameApp.tsx

Export `GameApp`. useEffect hydrate once. Boot if screen boot OR !ready (ready false shows a plain "Linking Moebius…" line). Else column: TelemetryBar, flex-1 relative stage (citadel or combat), DebriefPanel (it is a modal over the stage when screen debrief — still mount it), all overlays, Iselle card bottom-left if iselleStep < ISELLE_STEPS.length: title/body + Advance button advanceIselle. Click first pointer on window resumes a tiny AudioContext beep (optional, must not throw). Root: `h-dvh w-full overflow-hidden bg-bg text-fg font-sans`.

---

UI rules: lucide-react icons only. Tailwind classes from theme tokens only (bg-bg, bg-surface, bg-elevated, text-fg, text-muted, text-cyan, text-gold, text-emerald, text-crimson, text-violet, border-line, font-display, font-mono). No arbitrary hex. No emoji. Buttons min-h-12. `type="button"`.
