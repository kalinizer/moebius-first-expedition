Pick Me Up: Master-POV 2.5D Mobile Game — Architecture & Game Design Document
Executive Summary
Working Concept: A single-player mobile colony-management autobattler with psychological permadeath inspired by the Korean web novel and webtoon Pick Me Up, Infinite Gacha (픽 미 업!). Immediate focus is scoped to Prototype 0.1: The First Expedition (1 compact settlement, 5–8 unique recruits, 1 biome, 3 floors, 1 boss, autonomous autobattler combat, Promotion Chamber trial, Synthesis sacrifice, and Permadeath + Memorial Archive).
Player Role (Master POV): Instead of playing as a summoned hero, the player acts as the Master operating the Moebius client—pulling unique, non-replaceable recruits, managing a three-tier caste stronghold, balancing resource extraction against hero sanity, and issuing indirect tactical directives during timed 5-man Tower raids.
Visual & Camera Direction: 2.5D Semi-Pixel Art (upright modular 2D pixel-art character sprites paired with low-poly, pixel-textured 3D environments) viewed from a tilted bird's-eye camera (45°–55° pitch, low-FOV perspective) optimized for one-thumb mobile play.
Genre DNA: Fuses Lobotomy Corporation ("manager behind the glass" dread and emergency alarms), Darkest Dungeon (stress, quirks, trauma economy, and permadeath), RimWorld (autonomous utility-AI pawns, hidden aptitudes, and social conflict), and Majesty / Teamfight Manager (indirect battlefield command where fear and loyalty override player orders).
Part I: Source Material Deep Research (Pick Me Up, Infinite Gacha)
1. Overview & Narrative Premise
Creators: Written by Hermod and adapted into a webtoon by Wasakbasak and Cho Wooneh (Redice Studio).
Core Setup: Global ranker #5 Han Seojin—known on the leaderboards as Loki (Account #46631913), famous for conquering endgame content in Niflheimr (Dimension 1106) without ever pulling a natural 5★ hero—is pulled from Seoul into the game world. He incarnates as a 1★ Novice named Han Islat (Isratte) inside Townia (Dimension 1935, also translated as Taonere), a newly created account rated at "Unmeasurable" difficulty controlled by a clueless beginner Master named Anytng (Wuteva/Amkena) and guide fairy Iselle (Eselle).
2. Core System Laws ("Moebius" Architecture)
Unified 1:3 Time Dilation Architecture: Time flows three times faster in-world than in reality: 1 real-world day equals 3 in-world days (1 real-world hour equals 3 in-world hours; 1 in-world day equals 8 real-world hours). To eliminate architectural ambiguity, the engine separates three distinct simulation clocks:
Lobby Simulation Clock (1:3 Real-to-In-World): Governs facility upkeep, daily food rations, artisan shifts, training proficiency ticks, and overnight recovery.
Active Raid Clock (1:1 Real-Time with CE-Bounded Tactical Slow-Mo): Live 3-to-5 minute dungeon expeditions execute at true 1:1 real-time speed. Tactical Slow-Mo (0.25x timescale) drains Command Energy (CE) continuously per second alongside an activation cost, preventing players from trivializing autonomous AI combat with infinite slow-motion micro.
Offline Catch-Up Clock: Capped up to 24 real hours (3 in-world days) when the app is closed, resolving routine training and Mess Hall rations while pausing before lethal emergencies or starvation party wipes.
Absolute Permadeath & Zero Clones: Unlike standard mobile RPGs, Pick Me Up has zero resurrection mechanics and zero duplicate pulls. The Moebius Summons engine pulls strictly unique individuals; once a hero dies in a dungeon or is consumed in synthesis, they are permanently erased.
The "Quantum AI" Deception: Publisher Moebius Co. markets hero autonomy, speech, and trauma responses as advanced "Quantum AI." In reality, every hero is a living person abducted from dying worlds across the Mobius multiverse, and every Tower stage is a real battleground.
Account-Seeded RNG & Earth-Only Masters: Each account rolls a permanent world seed, difficulty modifier, and gacha probability curve. Only humans from Earth can register as Masters.
The Half-Master, Half-Hero Anomaly: Because Han retains his consciousness as a ranker, he exists as a hybrid anomaly capable of inspecting hidden stats/engravings, exploiting undocumented crafting and combat rules, and passing tactical directives to Anytng via guide fairy Iselle.
3. Hero Progression: Star Rarity, Stats, Skills & Chambers
Birth Rank
Archetype & Origin Background
Starting Kit & World Awareness
1★
Ordinary civilians (farmers, carpenters, housewives).
Zero combat skills, rags or basic tools, and total ignorance of why they were summoned.
2★
Low-level fighters (hunters, mercenaries, militia soldiers).
Minimal combat instincts and basic weaponry; still unaware of the Tower's true nature.
3★
Reputable professionals (knights, veteran mercenaries, mages).
Summoned with intermediate skills, dedicated equipment, and immediate awareness that they were summoned to fight.
4★
Elite knight commanders and archmages.
Summoned with intermediate/advanced skills, exclusive weapons, an innate Engraving, and knowledge of world secrets.
5★ – 6★
Transcendent champions.
Advanced skills, high-grade engravings, and exclusive armaments (typically reached through arduous promotion rather than gacha pulls).
7★
Semi-Master "anti-hero" existences.
Requires the mythical Book of Reverse Heaven to ascend; so rare that even ranker Loki never owned a 7-star unit.


Four Core Attributes & Level Cap: Heroes scale across Strength, Dexterity, Intelligence, and Stamina, with a standard cap of Lv. 99—beyond which extreme outliers break into an Exceed state (Lv. ???).
Class Advancements: Units spawn as Novice (or basic archetypes) and unlock formal classes (Warrior, Archer, Mage, Assassin, Knight, Priest) upon meeting stat and weapon-proficiency thresholds.
Experiential Skill Learning: Heroes have no skill-point menus; they gain and rank up abilities through muscle memory, survival stress, and combat trauma:
Skill Fusion: Practicing Basic Swordsmanship and Basic Shield Techniques simultaneously merges them into Sword-Shield Technique. Maxing Pain Tolerance and fusing Berserk with Composure awakens Exceed.
Achievement Skills: Unique passives such as Dragon Slayer unlock strictly through extreme feats (e.g., defeating a Half-Black Dragon barehanded on Floor 20).
Combat Shop Books: Non-combat utility skills (such as Basic Horse Riding or Lower Magic) can be purchased mid-run using Gems.
Synthesis vs. Promotion:
Synthesis Chamber: Drag-and-drop multiple heroes together, permanently sacrificing fodder units to boost a primary hero's stats and XP while bleeding fragments of the sacrificed units' skills, memories, and personality traits into the survivor. Overuse erodes sanity and sparks lobby-wide panic.
Promotion Chamber: Increases a hero's star rating after maxing required skills and levels, consuming Attribute Stones and rare Tower drops. The chamber blocks the Master's camera while the hero fights an isolated life-or-death trial inside.
4. Lobby Architecture & Facility Ecosystem
Three-Floor Caste System:
1st Floor: Unskilled newcomers and low-potential "leftovers" receiving basic rations.
2nd Floor: Aspiring combat trainees and non-combat logistics/crafting specialists.
3rd Floor: Elite active vanguard squads (Party 1 & 2) with superior bedding, high-grade meals, and recreational amenities.

Facility
In-World Function & Master Mechanics
Summoning Plaza
Houses two gacha banners: Normal Summon (Gold, yielding mostly 1★–2★ units) and Advanced Summon (Gems, yielding higher star rates).
Training Center
Sparring yards and practice dummies where units grind weapon mastery, physical conditioning, and combat instincts under senior instructors.
Smithy & Workshops
Includes the Smithy, Woodworking Shop, and Equipment Workshop. Masters can play manual forging minigames to raise gear quality, while heroes with crafting traits (such as Thousand Hand) forge custom gear in-world.
Restaurant
Restores stamina and stabilizes morale; meal quality directly impacts daily recovery rates.
Tactical Center
Unlocks deeper battlefield command tools, enabling finer tactical formations and directional directives during Tower stages.
Gifting Interface
Masters spend Gold or Gems on tailored gifts to raise hero favorability, occasionally unlocking hidden traits or loyalty bonuses.
Crack of Time & Space (Post-Prototype Roadmap)
Unlocks at Master Level 20+ in post-launch expansion content, opening portals for asynchronous cross-dimension raids against local AI rival Masters and Trainee Dispatch contracts.


Endgame Reference Scale (Niflheimr): Han's original lobby spans 13 stories in a single lounge, houses up to 200,000 residents (20,000 active members), and runs Level 18–22 facilities—built by cultivating natural 1★–4★ units into 6★ champions rather than relying on reckless synthesis.
5. The 100-Floor Tower, Key Cast & Cosmology
Tower Stages & Daily Dungeons: Climbing the 100-Floor Tower is supplemented by Daily Dungeons whose biomes and drop tables (Attribute Stones, Promotion Materials) rotate by weekday.
5-Man Squad Objectives: Masters deploy 5-hero squads across Annihilation, Siege Defense, Escort/Protection, Infiltration, and Subjugation (major boss encounters every 5th and 10th floor, such as Floor 20's Half-Black Dragon).
Morale as a Combat Stat: Panic, fear, and distrust of the Master visibly degrade accuracy, defense, and obedience in combat.
Key Reference Cast:
Townia Vanguard: Han Islat (balanced sword-and-shield commander & master smith), Jenna Shirai (1★-born archer/dagger sniper; Blessing of the Wind Arrow), Eolka Graia (fire/arcane mage; Tears of the Sage), Aaron Delcut (1★ spearman), Velkist Kraven (dual-wielding berserker), and Kishasha (beastman martial artist; Water King bloodline).
Niflheimr Leadership: Siris Argentheim (natural 4★ Vice-Master), Yurnet Sid (chief administrator commanding airship Brunhilde), Muden Nidelk (1★-born spear legend), and Nihaku Guestpel (5th-ranked archer prodigy).
Cosmology & Endgame Context: The Mobius multiverse faces heat-death collapse; the 100-floor Tower was engineered by gods/spirits posing as Moebius Corp executives to forge and harvest a Transcendent Being as a cosmic anchor. Han's true origin is Isratte Al Ragna, illegitimate prince of Taonere's Dragonian royal family (Golden Bloodline), sent to Earth as an infant by his half-sister Friacis Al Ragna before eventually defying the Tower using the Book of Reverse Heaven and merging Townia and Niflheimr into Valhalla.
6. Deep Novel Lore: Cosmology, Factions, Guide Fairies & Transcendence
Cosmic Entropy & The Refining Furnace: The core metaphysical reality of the Mobius multiverse is inexorable heat-death collapse. Seven ancient creator spirits and primordial gods—masquerading as corporate executives of Moebius Co.—designed the 100-Floor Tower as a macro-alchemical crucible. Its true objective is not entertainment, but distilling billions of abducted souls to forge a single Transcendent Soul capable of acting as an eternal cosmic anchor. The Earth mobile app client is a dimensional transmission interface through which Earth humans—uniquely stable consciousnesses—act as Masters directing dimensional pawns across space-time.
Dimensional Lore & Factions:
Taonere / Townia (Dimension 1935): The shattered remains of the once-mighty Dragonian Empire (the Golden Bloodline of Al Ragna) and realm of spatial-rift swordmasters led by royal scion Friacis Al Ragna. Classified by Moebius as an "Unmeasurable" difficulty seed because it is a dead, scorched world being rebuilt from raw ruin under novice Master Anytng. Citadel affairs are administered by Guide Fairy Iselle (Eselle), whose robotic bureaucratic loyalty gradually softens into fierce personal devotion toward Han and the survival of Townia.
Niflheimr (Dimension 1106): Han Seojin's (Loki's) legendary endgame stronghold spanning a 13-story citadel lounge, supported by the dread sky-fortress flagship Brunhilde. Its veteran governing council features natural 4★ Vice-Master Siris Argentheim, Chief Administrator Yurnet Sid, 1★-born spear immortal Muden Nidelk, and prodigy archer Nihaku Guestpel. It also establishes the Trainee Dispatch & Appraisal System, where smaller lobbies transfer high-potential recruits to Niflheimr's proving grounds in exchange for 500 Gems per trainee.
Local AI Rival Masters (Crack of Time and Space): Seeded single-player AI accounts representing rival Earth Masters (such as syndicates like Unity) provide asynchronous leaderboard competition and Trainee Dispatch contracts.
Promotion Chamber Inner Trials & Telemetry: The camera blackout during Promotion conceals a solitary crucible. Behind sealed doors, the chamber projects an individualized metaphysical trial drawn from the hero's deepest trauma and combat flaws—forcing them to relive the fall of their burning homeland, fight a dark mirror double, or survive elemental baptism. The Master receives zero video feed, reading only indirect biometric telemetry (surging heart rates, spikes in mana density, muffled impacts, elapsed duration) while dreading the moment the blast doors open.
Origin Memory Awakening & Soul Resonance: Promoting a 1★ civilian to 3★–5★ breaks their memory seal, restoring recollections of the family and kingdom they were ripped from. Ignorant obedience transforms into conscious agency; heroes will interrogate suicidal tactical commands unless earned through established trust. In Synthesis, harmonized souls awaken Inherited Will (transferring muscle memory, battle techniques, and guardian instincts), whereas mismatched souls or mass-sacrifice fodder inflict Ego Fracture, drowning the survivor in nightmarish soul hallucinations.
Endgame Divergence (Post-Prototype Expansion Roadmap): Defying the Moebius soul-harvest cycle via the mythic Book of Reverse Heaven, 7★ Sovereign ascension, and cross-dimensional Valhalla unification are reserved for post-launch expansion updates.
Part II: Master-POV Game Design & Core Systems
1. The Living Lobby & Autonomous Heroes
Surface vs. Hidden Stats: Gacha pulls only reveal star ratings (1★–4★) and basic starting classes. A 1★ farmer may secretly carry an S-tier Engraving, high pain tolerance, or master blacksmithing affinity—discovered only by observing how they train, spar, and react under stress.
Daily Simulation Loop: Between Tower runs, heroes eat, sleep, form friendships or rivalries, and autonomously grind at the Training Center. Aggressive 3★ recruits may bully 1★ rookies in the yard, forcing the Master to intervene, pair them in squads, or allow public duels to settle hierarchy.
Favorability & Loyalty: Tailored gifts (e.g., a 5,000 Gold Warhorse Statue) and prime quarters raise trust. High-loyalty units execute dangerous orders without hesitation; distrustful units freeze up or disobey commands mid-boss fight.
2. Currencies & Resource Economy
Gold (Soft Currency): Earned from Tower floor clears and daily expeditions. Spent on Normal Summons (primarily 1★–2★ recruits with rare 3★/4★ drops), facility upkeep, rations, and favorability gifts.
Gems (Hard In-Game Currency): Earned from milestone floors, first-clear achievements, and disciplined Trainee Dispatch contracts. Spent on Advanced Summons (500 Gems per pull), mid-dungeon Combat Shop emergency drops, and high-grade gifts.
3. Waiting Room Infrastructure & Competing Labor Pools
Hard Housing Caps: The lobby starts at Level 1 with a 20-hero capacity. Pulling above capacity forces an immediate triage choice: expand housing, synthesize/banish fodder, or suffer severe overcrowding morale penalties.
Caste Segregation: Assigning heroes to higher tiers accelerates stamina recovery and boosts loyalty; leaving recruits in lower slums conserves resources at the risk of resentment and Refusal to Deploy strikes.
Competing Labor Pools: Combatants, artisans (Smithy, Carpentry, Material Processing), and administrators draw from the same roster. Deploying the best blacksmith into Party 1 halts weapon production; overworking craftsmen accelerates facility repairs at the direct cost of worker health.
Persistent Injuries vs. The Memorial Archive: Returning from an expedition does not instantly regrow severed limbs or erase damage. Heroes suffer Persistent Trauma & Injuries (such as Fractured Rib, Maimed Sword-Arm, Mana Burn, or Concussion) imposing severe combat and labor penalties until treated over in-world days in the Mess Hall / Infirmary or stabilized with Alchemy tonics. Fallen heroes are permanently erased; enshrining recovered gear in the Memorial Archive mitigates lobby-wide bereavement stress.
Pre-Clear Anti-Softlock (Emergency Desperate Levy): In addition to repeatable Garrison Patrols on cleared floors, if a catastrophic wipe leaves an account with fewer than 3 combat-ready heroes and zero Gold, the Master can trigger an Emergency Desperate Levy—spawning a free 1★ civilian recruit with ragged tools and low starting Loyalty to guarantee the save can never soft-lock on Day 1.
4. The Three-Pillar Upgrade Loop
Pillar
Master Action
Strategic Risk & Trade-Off
Synthesis Chamber
Drag-and-drop fodder units into a primary hero to instantly transfer raw stats, XP, and partial skills.
Causes Memory Bleed (sanity erosion) in the survivor and triggers Lobby-Wide Panic. Can also be weaponized via the Guide Fairy to execute mutinous units.
Item & Stone Composition
Combine lower dungeon stones (e.g., Lower Fire + Water + Wind Stones → Lower Attribute Stone at an 87% success rate) and play Smithy forging minigames.
RNG failure wastes scarce dungeon materials; forging minigames reward active Master skill with over-stat weapons.
Promotion Chamber
Meet level/skill caps (e.g., Lv. 10 for 1★→2★) and spend Attribute Stones to lock a unit into an isolated promotion trial.
Camera blackout. The Master cannot watch or intervene—only wait to see if the doors open with a newly awakened star or an empty room. High-star units also recover origin-world memories, making them harder to blindly control.

5. Tactical Post & "Interference Force" Command
Pre-Battle Planning vs. Live Signal Restrictions: Unlocking the Tactical Post opens the Tactics tab. Before battle begins, the Master can freely circle squad groups, draw movement arrows, and place ambush waypoints. Once combat starts, heavy interference penalties restrict live input to high-cooldown directional arrows, rally flares, and an Emergency Evacuate signal.
Tactical Mock-Battle Minigame: Inside the Tactical Post, the Master can play a two-sided wargame (Heroes vs. Monsters using autonomous AI plus limited directional arrows) to practice battle flow and earn trust from analytical squad leaders.
Derived Tactical Disobedience Feedback: Autonomous obedience is derived at runtime from the Five-Attribute Psychological Model (Loyalty, Stress, Composure, Sanity, Origin Memory) rather than raw meter comparisons. Refused orders display explicit transparent tags ([Panicked], [Distrusts Master], [Protecting Ally]) so AI decisions remain predictable.
6. Seeded Accounts & Cross-Dimension Rifts
Account Seeds: Every new save rolls a deterministic seed governing gacha pull curves, facility blueprints, and Tower mutations—culminating in masochistic "Unmeasurable" Hell Seeds where 4★ pulls are virtually nonexistent and players must cultivate 1★ farmers into 6★ powerhouses.
Crack of Time and Space (Post-Prototype Roadmap): Single-player asynchronous AI rival Master interactions and cross-dimension incursions scheduled for Post-Prototype Expansion Phase 2+.
7. Novel-Faithful Systems: The Self-Aware Anomaly, Subterranean Ruins, Gear Durability & Moebius Leaderboard
The "Self-Aware Anomaly" Archetype (The Loki Mechanic): Once per seed (and guaranteed in Unmeasurable Hell-Seeds), one 1★ recruit awakens as a Self-Aware Anomaly—a fallen ranker from a collapsed lobby reincarnated inside your citadel. Stationing the Anomaly in the courtyard or Training Yard unlocks Appraisal Eye (flagging 1★/2★ rookies who possess high hidden GrowthCeiling or dormant Engravings). Deploying the Anomaly as Squad Leader acts as an in-world Field Relay—revealing hidden Floor ambushes during pre-battle planning, reducing CE interference latency, and maintaining squad obedience even when live CE is depleted.
Subterranean Citadel Ruins (Stream 0 Excavation): Rather than relying purely on Gold purchases, clearing rubble beneath the Lower Courtyard and Middle Terrace uncovers seeded ruins tied to your home dimension (Stream 0): Ancient Bloodline Altars (accelerating Engraving awakenings), Lost Guild Forges (unlocking masterwork weapon blueprints), and Stasis Crypts (freeing trapped 3★–4★ survivors from the homeworld's collapse).
Equipment Durability, Shattered Blades & Field Scavenging: Weapons and shields carry finite Durability that degrades when blocking boss attacks or magma/acid hazards. Shattered weapons force heroes into desperate barehanded or improvised combat (spiking stress while enabling extreme achievement unlocks like Dragon Slayer) or scavenging dropped enemy weapons mid-raid—keeping Middle Terrace Smithy and Woodworking artisans (Thousand Hand trait) vital throughout the campaign.
Moebius Ranking Board & Trainee Dispatch Guardrails: Local AI rival Master rankings track Tactical Renown. To close any infinite currency loophole, Trainee Dispatch Contracts (rewarding 500 Gems upon dispatching a cultivated recruit to allied mega-lobbies) require the hero to reach Lv. 15+ and 2★+, permanently erase them from your roster, and are strictly rate-limited to 1 Contract Slot per in-world week (every 3 in-world days / 1 real-world day).
Part III: Genre Precedents & Design Guardrails
Reference Game
Core Lesson Applied
Pitfall Avoided
Lobotomy Corporation
Watching autonomous employees enter lethal rooms while controlling only high-level work orders and emergency alarms builds unmatched tension and attachment.
Avoid tedious real-time UI micromanagement on touchscreens by including Tactical Slow-Mo and pause options.
Darkest Dungeon
Stress, negative quirks, and permanent roster loss force squad rotation and make survival matter more than raw DPS.
Prevent low-level replacement grind by letting Synthesis and veteran mentorship transfer progression momentum.
RimWorld
Hidden passion flames and emergent social interactions (fights, friendships, mental breaks) make procedural recruits feel alive without scripted dialogue.
Keep pawn needs streamlined (Hunger, Fatigue, Stress, Loyalty) so lobby upkeep never stalls Tower pacing.
Majesty / Teamfight Manager
Heroes acting on personal AI weights—and ignoring player flags when fear or ego overrides loyalty—makes command feel earned.
Always surface clear status tags explaining why a unit refused an order.

Part IV: Core Simulation Engine Architecture
1. Unified Five-Attribute Psychological Model & Derived States
Five Canonical Psychological Attributes: Replaces disparate emotional meters with five canonical variables on HeroData:
loyalty (0–100): Trust in the Master, earned through fair housing, successful orders, and gifts.
stress (0–100): Acute psychological strain from injury, hazard exposure, and near-death combat.
composure (0–100): Innate and trained mental fortitude governing tactical focus under extreme fire.
sanity (0–100): Long-term psychological integrity, permanently eroded by Synthesis Memory Bleed and witnessing ally deaths.
origin_memory (0.0–1.0): Pre-summon identity awakened via star Promotions, boosting self-agency and critical evaluation of commands.
Derived Behavioral States (Evaluated at Runtime): Fear, obedience, panic thresholds, and mental breaks are runtime evaluations combining the five attributes, personality traits, and battlefield hazards:
High Loyalty + Low Composure: Executes dangerous orders despite acute derived fear, followed by severe post-combat stress spikes or mental breaks.
Low Loyalty + High Composure: Evaluates suicidal commands calmly, refusing suicidal charges with deliberate tags ([Distrusts Master] or [Protecting Ally]).
High Stress + Low Composure: Triggers combat panic, freezing or fleeing from threat telegraphs ([Panicked]).
Hidden Potential Axis: True Growth Ceiling, hidden Engraving (unlocked under near-death stress or Promotion), and Artisan Aptitude (Blacksmithing, Carpentry, Cooking, Tactics).
Experiential Skill Graph: Tracks hidden usage counters (Sword_Exp, Shield_Exp, Pain_Count). Crossing dual thresholds automatically triggers mid-combat Skill Fusion events.
2. Utility-AI Lobby Loop & Ironman Integrity
Utility-AI Scoring: On every lobby tick, each hero evaluates and scores available actions (Train, Craft, Eat, Rest, Duel Rival, Petition Fairy) based on floor assignment, needs, and the Master's recent actions (e.g., witnessing a Synthesis spikes Fear and Training Urgency across the lower courtyard).
Ironman Auto-Save: Account seeds, gacha pulls, and permadeath flags serialize immediately upon resolution via lightweight binary/JSON snapshots so force-closing the mobile app cannot reset RNG outcomes.
Part V: Visual Direction — 2.5D Semi-Pixel Art & Tilted Bird's-Eye View
1. Camera & Projection Setup ("The Master's Eye")
Tilted Bird's-Eye Angle (45°–55° Pitch, 25°–35° Low-FOV Perspective): Inspired by Cult of the Lamb and Ragnarok Online, pairing upright 2D pixel sprites with low-poly, pixel-textured 3D terrain keeps spatial distances readable for tactical combat while preserving character silhouettes, weapons, and panic expressions.
Y-Axis Cylindrical Billboards & Seven Core Sprite States: Recruits use standard upright Y-axis cylindrical billboard shaders (backward_tilt_rad = 0.0 default, adjusted only after camera/shadow/collision profiling). Sprites implement seven core animation states: idle, walk, attack, block, hit, death, and weapon_swing.
Waist-High Cutaway Architecture: Interior walls remain low or automatically fade when heroes pass behind structures so no unit is ever hidden from view.
2. High-Velocity 2.5D Modular Asset Pipeline
Layer
Tooling & Format
Combinatorial Multiplication Strategy
Environments & Props
Blockbench low-poly meshes + 32×32 Nearest-filtered pixel textures
Build modular stone floors, wooden stairs, anvils, beds, and pillars once; snap them together to construct 100 Tower biomes and lobby upgrades.
Hero Sprites (2 Angles Only)
2D pixel art (48×48 or 64×64 canvas) using Skeleton2D / paper-doll layers
Draw only Front-Diagonal and Back-Diagonal frames per part and mirror horizontally for left/right movement—cutting sprite work in half.
Modular Recruit Assembly
5 stacked layers (Body/Armor, Head/Hair, Main-Hand, Off-Hand, Aura)
Pair ~25 base parts with a palette-swap shader (skin, hair, cloth dye, bloodstains) to generate thousands of unique recruits automatically.
Star-Rank & Monster Variants
Socket overlays + biome palette shaders
Promoting a 1★ unit upgrades their sprite armor and adds glowing Engraving runes; 12–15 base monster rigs scale 2×–3× with horns/crowns for Floor 5, 10, and 20 bosses.

3. Stepped Three-Terrace Citadel Layout (Bird's-Eye Adaptation)
Rather than a vertical skyscraper that obscures lower rooms, Townia is laid out as a stepped three-terrace citadel rising from south to north:

Lower Courtyard (1st Tier — Rookies & Leftovers): Packed dirt ground, tattered tents, wooden sparring dummies, and the Summoning Plaza portal where new 1★ pulls materialize.
Middle Terrace (2nd Tier — Artisans & The Crucible): Connected by wide stone stairs, housing the Smithy, Carpentry, Mess Hall, and the glowing Synthesis Chamber in the central square—forcing trainees to walk past the chamber where fodder units are erased.
High Keep (3rd Tier — Vanguard Quarters): An elevated stone citadel overlooking both lower terraces with private barracks, tactical war tables, and the Promotion Chamber, keeping the caste hierarchy visually legible at a glance.
Part VI: Mobile UX, Touch Controls & Technical Performance
1. Mobile Pacing & Monetization Ethics
Session Pacing: Built for 5–15 minute mobile check-ins around Training/Promotion cycles, Daily Dungeons, and compact 3-minute Tower stages with Tactical Slow-Mo.
Monetization Model: Buy-to-Play ($4.99–$7.99) or cosmetic-only F2P with zero real-money Gem microtransactions—ensuring the game never becomes the predatory gacha villain it satirizes.
2. Zero-Collision Mobile Touch Gesture Arbitration
Camera Pan & Pinch-Zoom (2-Finger Exclusive): Two-finger drag pans across the stepped citadel or dungeon floor; two-finger pinch zooms within bounded PhantomCamera limits. Single-finger inputs never move the camera, eliminating accidental map scrolling during tense unit management.
Lobby Tap vs. Drag-and-Drop (1-Finger < 180 ms vs. >= 180 ms): Tapping a recruit (< 180 ms duration, < 12 px drift) opens the compact Hero Dossier slide-out card displaying stats, stress, and skill progression. Holding >= 180 ms lifts the unit with a grounded target ring so dragging onto a Training Dummy, Smithy Anvil, Barracks terrace, or Synthesis/Promotion pad assigns them immediately.
Combat Tactical Arrows & CE-Draining Slow-Mo: Touching and dragging across the 3D ground plane activates Tactical Slow-Mo (0.25x timescale) which drains Command Energy (5 CE activation + 8 CE/sec) to prevent infinite pause cheese. Committing the directional swipe expends an additional 25 CE order cost. Quick ground taps drop a 40 CE Rally Flare.
3. Engine & 60 FPS Mobile Performance Rules
Recommended Stack: Blockbench (.glb export) paired with Godot 4 (Mobile Renderer) or Unity URP.
Crisp Pixel Rendering: Disable texture mipmaps and lock filtering to Nearest / Point so pixels stay sharp when pinching to zoom on high-DPI mobile screens.
MultiMesh Batching Architecture & Device Profiling: MultiMeshInstance3D batches identical mesh/material instances per layer type (e.g., all Body sprites or all Weapon sprites). Cross-layer draw-call targets must be validated via on-device GPU profiling on physical Android/iOS hardware rather than assumed headlessly.
4. Diegetic "Moebius Terminal" HUD, Sequential Onboarding & Post-Raid Debrief
Diegetic Moebius Client Telemetry: Frame all HUD panels as the literal Earth mobile terminal—clean dark-slate telemetry borders, live biometric heart-rate and mana waveforms outside the sealed Promotion Chamber blast doors, and subtle crimson viewport edge pulses whenever a vanguard unit drops below 15% HP or reaches Stress >= 90.
Iselle's Sequential First-10-Minutes Onboarding & Garrison Patrols: Guide Fairy Iselle unlocks systems progressively—opening with a brisk 60-second Floor 1 skirmish and one guided hidden-trait discovery before revealing Training, Smithing, Synthesis, and Promotion—preventing early meter overload. Cleared lower floors remain repeatable as low-yield Garrison Patrols (modest Gold and rations), ensuring a catastrophic party wipe is a dramatic rebuild arc rather than a soft-locked save.
5-Second Post-Raid After-Action Debrief: Every Tower run concludes with a compact 5-second visual timeline highlighting decisive moments: who landed the killing blow, which hidden skill counters leveled up, when Fear overrode a Tactical Arrow, and which fallen hero's weapon was recovered for the Memorial Archive.
Part VII: Game Engine Selection & Technical Verdict (2026)
Godot 4.8 Stable (released December 10, 2026; MIT license) is the primary engine choice for the 2.5D semi-pixel tilted bird's-eye mobile architecture. Note that Godot does not designate LTS versions (the official recommendation is tracking the latest 4.x stable release). Unity 6.7 LTS (announced December 9, 2026) is the runner-up for teams requiring turnkey enterprise ad/mediation plugins.

Criterion
Godot 4.8 Stable (Primary Pick)
Unity 6.7 LTS (Runner-Up)
2.5D Sprite + 3D Terrain Pipeline
Native Sprite3D and MultiMeshInstance3D with built-in Y-billboarding, Nearest filtering, and NavigationServer3D pathing.
Requires custom URP quad-billboard shaders and manual sorting setups to prevent alpha-transparency depth artifacts.
Mobile Performance & Footprint
Minimal engine runtime overhead; verified via physical Android/iOS profiling against 60 FPS budgets.
Heavier IL2CPP compilation footprint with extensive enterprise mobile profiling tools.
Licensing & Release Model
100% MIT open-source; latest stable 4.x track without restrictive seat fees or revenue cutoffs.
Reverted to free Personal tier up to revenue caps; per-seat Pro subscription for commercial tiers.
Workflow & Agent Iteration
Instant scene instancing, direct .glb drag-and-drop from Blockbench, and fast GDScript iteration for AI agents.
Established C# ecosystem with heavier project serialization overhead.

Part VIII: Complete Core Game Loop & 1:3 Time Dilation Architecture
The simulation is anchored by the canonical 1:3 Time Dilation rule (1 real day = 3 in-world days; 1 in-world day = 8 real hours). Active expeditions run on a 1:1 real-time raid clock with CE-draining Tactical Slow-Mo, while offline simulation catches up routine settlement shifts up to 24 real hours without lethal events.
Phase 1 — Dawn Roll Call & Rations:
Auto-deduct Gold facility upkeep and Mess Hall food rations per terrace.
Resolve overnight injury recovery, fatigue reduction, and Memorial Archive bereavement stress relief.
Trigger Morning Events (courtyard bullying incidents, dormant Engravings surfacing, Guide Fairy Iselle alerts).
Phase 2 — Citadel Shift & Recruitment:
Summoning Plaza: Pull from Normal Banner (Gold) or Advanced Banner (500 Gems) with permanent pool depletion (zero duplicate clones).
Labor Allocation: Assign recruits across Training Yard, Smithy, Carpentry, Alchemy, or Tactical Post roles.
Upgrade Loop: Execute drag-and-drop Synthesis, Attribute Stone Composition, or blind Promotion trials.
Phase 3 — Tower Expedition / Daily Dungeon:
Deploy a 5-man Vanguard Squad (Party 1) plus an optional 5-man Support Squad (Party 2).
Pre-Battle Tactical Post: Draw movement waypoints, set squad formations, and configure aggro priorities.
Live 3-Minute Raid: Autonomous squad combat steered indirectly via Interference Force directional arrows, Rally Flares, and Combat Shop drops.
Phase 4 — Extraction, Trauma & Night Cycle:
Permadeath Resolution: Fallen heroes are permanently erased; recovered weapons and belongings are enshrined in the Memorial Archive.
Persistent Trauma & Injury Resolution: Physical wounds develop into persistent injuries (Fractured Rib, Maimed Arm, Concussion) requiring multi-day medical convalescence in the Mess Hall/Infirmary or Alchemy treatments.
Night Events: Underground rivalry duels, desertion attempts, mutiny strikes, or near-death Exceed breakthroughs.
Part IX: Exhaustive Gameplay Systems & Mathematical Rules
1. Account-Seeded RNG & Difficulty Tiers
Every new save hashes a 64-bit Account Seed (AccountID + DifficultyModifier) that deterministically governs gacha pull curves, hidden recruit aptitudes, dungeon floor mutators, and item composition RNG:

Seed Difficulty
Normal Banner (Gold) Rates
Advanced Banner (Gems) Rates
Special Seed Rules
Standard (Rank D–B)
84.0% / 14.9% / 1.0% / 0.1%
55.0% / 32.0% / 11.0% / 2.0%
Standard expedition progression; Guide Fairy gives frequent tactical warnings.
Hardcore (Rank A–S)
88.0% / 11.4% / 0.58% / 0.02%
65.0% / 28.0% / 6.5% / 0.5%
1.25x enemy stats; bosses gain 1 mutator affix; Synthesis panic spreads 25% faster.
Unmeasurable (??? Hell-Seed)
94.0% / 5.89% / 0.1% / 0.01%
78.0% / 19.5% / 2.45% / 0.05%
The Townia Experience: Guaranteed 1★ Anomaly recruit; 4★ drops virtually nonexistent; survival requires cultivating 1★ civilians.

2. Complete Hero Simulation Schema (Three-Axis Model)
Every summoned hero is stored as a unique entity across three interlocking data layers:
Combat & Growth Axis:
Star Rarity (1★ to 7★): Sets the level cap per star tier (1★: Lv.10, 2★: Lv.25, 3★: Lv.45, 4★: Lv.70, 5★: Lv.90, 6★: Lv.99, 7★: Lv.??? Exceed).
Core Attributes: STR (melee damage, carry weight), DEX (attack speed, crit rate, evasion, bow/dagger scaling), INT (magic output, mana efficiency, stone composition bonus), and STA (HP pool, stamina drain resistance).
Hidden Potential (GrowthCeiling & Engraving): A 1★ civilian can roll a 6★ growth ceiling and a dormant Grade-A Engraving (such as Blessing of the Wind Arrow, Tears of the Sage, or Descendants of the Water King) that only awakens during a near-death boss encounter or Promotion trial.
Artisan & Labor Axis (0–100 Aptitude):
Blacksmithing: Forges weapons and armor; high aptitude unlocks custom masterwork traits such as Thousand Hand.
Carpentry: Constructs and repairs citadel expansions, barricades, and siege defenses.
Alchemy & Composition: Increases Attribute Stone fusion success rates and brews stress-suppressing tonics.
Cooking: Multiplies Mess Hall stamina recovery and daily morale gains.
Tactical Insight: Reduces Interference Force cooldowns when appointed Squad Leader.
Five-Attribute Psychological Model & Runtime Behavioral Rules:
loyalty (0–100): Trust in the Master, earned through fair housing, successful orders, and gifts.
stress (0–100): Acute psychological strain from injury, hazard exposure, and near-death combat.
composure (0–100): Innate and trained mental fortitude governing tactical focus under extreme fire.
sanity (0–100): Long-term psychological integrity, permanently eroded by Synthesis Memory Bleed and witnessing ally deaths.
origin_memory (0.0–1.0): Pre-summon identity awakened via star Promotions, boosting self-agency and critical evaluation of commands.
Derived Evaluators (No Raw Meter Property Mismatches): Obedience and panic are derived from runtime evaluations: units with high Loyalty but low Composure obey orders despite severe derived fear (spiking stress afterward), while units with low Loyalty and high Composure rationally refuse suicidal orders ([Distrusts Master]).
3. Experiential Skill Graph & Fusion Recipes
Heroes have zero skill trees. Every combat swing, blocked blow, and injury increments hidden proficiency counters. When mastered base skills reach threshold levels under combat stress, they fuse automatically:
Base Skill A + Base Skill B
Trigger Condition
Awakened Fused / Achievement Skill
Basic Swordsmanship (Lv.5) + Basic Shield (Lv.5)
Block 100+ attacks while armed with sword & shield
Sword-Shield Technique (unlocks counter-slash parry)
Sword-Shield Technique (Lv.10) + Combat Instinct (Lv.5)
Solo-survive an ambush at below 20% HP
Intermediate Sword Technique (multi-hit aura slashes)
Berserk (Lv.6) + Composure (Lv.5) + Pain Tolerance (Max)
Witness a bonded ally fall during a boss fight
Exceed (Lv. ???) (breaks level cap; zero sanity loss during rage)
Basic Archery (Lv.5) + Wind Affinity / Movement (Lv.5)
Land 50+ moving shots on airborne or fast targets
Gale Sniping (piercing wind-imbued arrows)
Lower Fire Magic (Lv.5) + Mana Circulation (Lv.5)
Cast while out of mana using stamina overflow
Advanced Magical Formula (dual-chant casting)
Basic Spear (Lv.5) + Focus / Breathing (Lv.5)
Spend 200+ hours in Training Yard thrust drills
Pierce-Point Mastery (ignores 40% physical armor)
Stealthy Movements (Lv.4) + Basic Dagger (Lv.5)
Clear an Infiltration stage without triggering alarms
Phantom Step (brief invisibility on backstab)
Indomitability (Lv.1) + Barehanded Boss Kill
Kill a Dragon-kin boss while bleeding/poisoned
Dragon Slayer (passive status immunity & +50% vs. Dragons)

Part X: Complete Citadel Facility Matrix (Stepped Bird's-Eye Layout)
The stronghold expands across three primary elevation terraces plus an endgame Apex Spire, creating a clear caste hierarchy from south to north:
Terrace
Facility
Base Cost & Max Lv.
Gameplay Function & Master Interactions
1. Lower Courtyard (Rookie Slums)
Summoning Plaza
Starter (Lv.1–20)
Normal Banner (1,000 Gold) & Advanced Banner (500 Gems). Upgrading adds multi-pull discounts and reveals 1 hidden trait on pull.
1. Lower Courtyard
Rookie Barracks
Prototype: 8 Cap (Post-Launch: 20–50+)
Starts with an initial 8-hero housing cap in Prototype 0.1 (expanding to 20+ in post-launch milestones). Overcrowding causes severe Morale drain and courtyard brawls.
1. Lower Courtyard
Training Yard
1,500 Gold (Lv.1–20)
Wooden dummies & obstacle courses. Assigning a 3★+ veteran as Drill Instructor doubles 1★–2★ weapon XP gain.
1. Lower Courtyard
Memorial Archive
2,000 Gold (Lv.1–10)
Enshrines weapons/items recovered from dead heroes (starts at 5 display slots). Each enshrined relic cuts lobby bereavement stress by 5%.
2. Middle Terrace (Artisan & Crucible)
Mess Hall
2,500 Gold (Lv.1–15)
Converts Gold and monster meat into daily rations. Upgrading meal tiers boosts overnight stamina recovery and Loyalty.
2. Middle Terrace
Smithy
3,500 Gold (Lv.1–20)
Craft weapons and armor using artisan-pool heroes. Includes a 5-second heat-zone tap minigame for the Master to forge +10% to +25% over-stat gear.
2. Middle Terrace
Woodworking & Alchemy
3,500 Gold (Lv.1–20)
Builds bows, shields, siege barricades, and trauma-calming potions.
2. Middle Terrace
Composition Altar
4,000 Gold (Lv.1–15)
Fuses lower elemental stones into Attribute Stones (87% base success rate, scaled by facility level and assigned Alchemist INT).
2. Middle Terrace
Synthesis Chamber
Starter (Lv.1–10)
Drag-and-drop fodder units into a host unit. Transfers 35%–60% of fodder stats plus 1 random skill fragment, at the cost of Sanity and Lobby Panic.
3. High Keep (Vanguard Sanctum)
Vanguard Quarters
8,000 Gold (Lv.1–15)
Private stone suites for Party 1 & 2. Grants +20% Stamina Regen, +2 Loyalty/day, and motivates Lower Courtyard rookies to compete for promotion.
3. High Keep
Sparring Arena
6,000 Gold (Lv.1–15)
Host formal 1v1 duels to settle rivalries, test hidden 1★ prodigies against 3★ veterans, or let Party 1 candidates earn roster spots.
3. High Keep
Tactical Post
7,500 Gold (Lv.1–15)
Unlocks the Tactics Tab (pre-battle waypoints), reduces live Interference Force cooldowns, and unlocks the Tactical Mock-Battle minigame.
3. High Keep
Promotion Chamber
10,000 Gold (Lv.1–10)
Consumes Attribute Stones plus max level/skill cap to run an isolated camera-blackout trial. Survive = star upgrade; fail = permanent death.
3. High Keep
Gifting Pavilion
5,000 Gold (Lv.1–10)
Curated catalog of Gold and Gem gifts matched to hero personality tags (Scholarly, Martial, Glutton, Pragmatic).
Apex Spire (Master Lv. 20+)
Crack of Time & Space
50,000 Gold (Lv.1–10)
Post-Prototype Expansion Roadmap: Asynchronous single-player AI rival Master raids and Trainee Dispatch contracts (Lv. 15+, 2★+, 1 slot per in-world week).

Part XI: The 100-Floor Tower, Biome Brackets & Combat Architecture
1. Tower Biome Progression (10-Floor Brackets)
Floors 1–10 (Goblin Frontier): Muddy trenches, wooden palisades, Goblin shamans, and Floor 5/10 Hobgoblin Warlords. Introduces siege barricades and basic flanking.
Floors 11–20 (Sunken Ruin & Dragon's Nest): Flooded stone halls slowing heavy armor, venom-spitting Drake hatchlings, and the Floor 20 Half-Black Dragon Subjugation Boss.
Floors 21–30 (Frozen Bastion): Blizzard visibility penalties and frostbite stamina drain; requires Mess Hall warm rations and fire mages.
Floors 31–40 (Cinder Foundry): Collapsing magma bridges and armored Golems requiring high-armor-pierce spearmen and blunt weapons.
Floors 41–50 (Clockwork Labyrinth): Shifting maze walls and trap corridors testing squad perception and Infiltration tactics.
Floors 51–60 (Abyssal Mire): Underwater and swamp pressure mechanics (-25% DEX without Water King or Aquatic Adaptation traits) and psychological terror auras.
Floors 61–70 (Skyward Sanctum): Narrow bridge chokepoints, aerial Wyvern riders, and ranged sniper duels.
Floors 71–80 (Blood Coliseum): Multi-wave gladiatorial gauntlets with zero mid-stage rest and crowd morale modifiers.
Floors 81–90 (Void Fracture): Reality-warping enemies that mimic your squad's fused skills and exploit low-Sanity heroes.
Floors 91–100 (Moebius Throne): Multi-phase celestial guardians and the Floor 100 Cosmic Harvester—clearing it unlocks the Book of Reverse Heaven questline.
2. Five Tactical Mission Modes
Annihilation (3-Min Timer): Eliminate 100% of hostiles before reinforcement portals overwhelm the arena.
Siege Defense (4-Min Timer): Hold a destructible gate or crystal against 4 escalating waves; carpenters can repair barricades mid-wave.
Escort / Extraction (3.5-Min Timer): Protect a wounded NPC or relic wagon across an ambush canyon.
Infiltration (3-Min Timer): Reach the target altar and assassinate the commander before alarm bells summon infinite guards.
Boss Subjugation (5-Min Timer, Every 5th/10th Floor): Multi-phase colossal boss with telegraphed wipe attacks, breakable body parts, and mid-battle Combat Shop emergency drops.
3. Interference Force & Live Command Rules
Command Energy (CE): Starts at 100 CE, regenerating slowly during combat.
Directional Arrow & Tactical Slow-Mo (25 CE Order + Slow-Mo CE Drain): Dragging across the ground plane triggers 0.25x Tactical Slow-Mo draining 5 CE on activation plus 8 CE/sec, committing an arrow for 25 CE. Refused commands emit transparent tags ([Panicked], [Distrusts Master], [Protecting Ally]).
Rally Flare (40 CE, 15s Cooldown): Drops a golden beacon that clears Panic Freeze in a 4-meter radius and boosts defense for 6 seconds.
Combat Shop Drop (Gems): Instant mid-battle delivery of a utility skill book (such as Basic Horse Riding, Torch Mastery, or Antidote Craft) or emergency potion when a floor gimmick catches the squad unprepared.
Emergency Evacuate (80 CE): Opens a 4-second retreat portal—units must physically run into the portal to survive; anyone left behind is permanently lost.
Part XII: Complete 2026 Indie & Open-Source Tooling Stack
Production Domain
Primary Tool (Free / Indie)
Open-Source / Free Alternative
Exact Role in Your Pipeline
Game Engine
Godot 4 (4.6–4.8) (MIT, Free)
Unity 6 (6.3 LTS) (Free Personal tier)
Core 2.5D rendering, NavigationServer3D, mobile touch input, and Android/iOS export.
Low-Poly 3D Citadel & Dungeons
Blockbench (Free / Open-Source)
Crocotile 3D / Blender + Sprytile
Model modular terrace walls, stairs, anvils, and dungeon tiles with native 32×32 pixel UV painting; export directly to .glb.
2D Modular Pixel Characters
Aseprite ($19.99, source-available)
LibreSprite (100% Free GPL fork)
Paint modular 48×48 / 64×64 sprite sheets (Body, Head, Hair, MainHand, OffHand) across 2 diagonal angles.
2D Normal Maps & Rim Lighting
Laigter (Free / Open-Source)
PixelOver / SpriteIlluminator
Auto-generates normal, specular, and parallax maps from flat pixel sprites so 3D torches and boss spells cast real dynamic lighting onto 2D heroes.
Procedural PBR Pixel Textures
Material Maker (Free / Open-Source)
Pixel Composer
Generate seamless 32×32 and 64×64 stone, dirt, wood, and water textures with matching roughness/normal maps.
SFX & Hybrid Chiptune/Orchestral Audio
ChipTone + Bosca Ceoil Blue (Free)
LMMS + Audacity + jsfxr
Craft crisp UI gacha chimes, anvil clangs, panic heartbeats, and dark-fantasy loopable OST tracks.
Data Balancing & Localization
Google Sheets + JSON Export Script
CastleDB (Free structured game DB)
Manage 100 floors, 150+ skills/fusions, engravings, and gacha seed tables outside engine code.

Diegetic Audio & Tension Soundscape Triggers
Citadel Ambience: Rhythmic anvil clangs rising dynamically from the Middle Terrace when Smithy artisans are forging; solemn wind chimes around the Lower Courtyard Memorial Archive.
Promotion Chamber Telemetry Audio: Muffled weapon impacts and escalating heartbeat pulses behind closed doors, followed by dead silence and a heavy hydraulic latch hiss as the doors unseal.
Combat & Command Feedback: Deep muffled bass heartbeat during 0.25x Tactical Slow-Mo arrow drawing, sharp radio-static clicks when a unit refuses an order ([Panicked] / [Distrusts Master]), and a crystalline harmonic chime when a mid-battle Skill Fusion or Exceed state awakens.
Part XIII: Public GitHub Repositories & CC0 Asset Libraries
1. Ready-to-Use GitHub Repositories
AI & Autonomous Behavior:
limbonaut/limboai — High-performance C++ GDExtension combining Behavior Trees and Hierarchical State Machines with a live visual debugger in Godot 4; ideal for 5-man squad combat and autonomous lobby routines.
bitbrain/beehave — Pure GDScript Behavior Tree addon for zero C++ build dependencies on mobile.
Camera, Dialogue & 2.5D Architecture:
ramokz/phantom-camera — Smooth tilted bird's-eye camera framing, pinch-to-zoom bounds, and boss-telegraph camera focus for Godot 4.
nathanhoad/godot_dialogue_manager — Branching narrative engine for Guide Fairy Iselle's alerts, night mutiny events, and Promotion aftermath logs.
kumabotz/godot-2.5d — Reference implementation for 2.5D coordinate projection, Y-sorting, and downward shadow math.
godotengine/godot-demo-projects (3d/navigation & 3d/waypoints) — Official templates for NavigationServer3D pathfinding and screen-projected unit status markers.
2. CC0 / Free Starter Assets (For Rapid Grayboxing)
0x72 DungeonTileset II (0x72.itch.io/dungeontileset-ii, CC0) — Industry-standard 16×16 modular fantasy heroes, weapons, and dungeon props for rapid paper-doll prototyping.
Kenney Retro Medieval Kit & Tiny Dungeon (kenney.nl/assets, CC0) — Clean low-poly .glb architecture blocks and mobile touch prompt icons.
Quaternius Ultimate Modular Dungeon & Medieval Packs (quaternius.com, CC0) — Snap-together low-poly stairs, walls, crates, and torches for building the three-terrace citadel in hours.
KayKit Adventurers & Dungeon Remastered (kaylousberg.itch.io, CC0) — Modular low-poly rigs and boss monsters for 3D colossal bosses towering over 2D pixel recruits.
Part XIV: Production Shader & Ironman Save Architecture Blueprint
1. Godot 4 2.5D Billboard + Palette-Swap Spatial Shader
Attach this spatial shader to a MultiMeshInstance3D or modular Sprite3D quad to keep pixel sprites upright, tilted ~22° backward toward the bird's-eye camera (preventing stair clipping), crisp with Nearest filtering, and dynamically recolored via a 16×1 LUT texture:

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D sprite_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D palette_lut : source_color, filter_nearest, repeat_disable;
uniform float backward_tilt_rad = 0.0; // Default upright billboard; adjust only after profiling
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;

void vertex() {
    // Cylindrical Y-billboard keeps sprite upright while facing camera yaw
    vec3 cam_dir = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), cam_dir));
    float c = cos(backward_tilt_rad);
    float s = sin(backward_tilt_rad);
    vec3 tilted_up = vec3(0.0, c, 0.0) + cam_dir * s;
    VERTEX = right * VERTEX.x + tilted_up * VERTEX.y;
    NORMAL = cam_dir;
}

void fragment() {
    vec4 mask = texture(sprite_atlas, UV);
    if (mask.a < 0.5) {
        discard;
    }
    vec4 colored = texture(palette_lut, vec2(mask.r, 0.5));
    ALBEDO = mix(colored.rgb, vec3(1.0), flash_white);
    ROUGHNESS = 0.85;
}
2. Ironman Save & Anti-Save-Scum Architecture
Atomic Event Logging: Every irreversible event (GachaPull, SynthesisCommit, PromotionStart, HeroDeath, FloorClear) immediately increments the deterministic PRNG cursor and writes an encrypted/checksummed JSON+binary snapshot (user://ironman_slot_1.sav.tmp followed by an atomic rename to user://ironman_slot_1.sav).
Mid-Combat Crash Recovery: If the mobile OS closes the app during a Tower run, reloading resumes at the exact wave timestamp with current HP, CE, and stress intact—preventing force-close RNG resets while protecting players from legitimate battery deaths.
Part XV: Procedural Seeded Worlds, Unique Heroes & Emergent Lore Engine
1. Hierarchical Deterministic Seed Tree (MasterAccountSeed)
To guarantee that every playthrough generates a completely unique multiverse while keeping saves 100% deterministic and anti-save-scum safe, the root 64-bit MasterAccountSeed splits via SplitMix64 / PCG64 into seven isolated sub-streams so pulling a hero never alters dungeon loot RNG and exploring a floor never shifts gacha odds:
Seed Stream
Derivation Key
Deterministic Output Domain
Stream 0: Home Citadel & Fairy
hash(Seed, "HOME_WORLD")
Home dimension number (e.g., Dimension #4812), world name, sky/lighting LUT, subterranean ruin seal, and Guide Fairy personality archetype & quirk.
Stream 1: Multiverse Atlas
hash(Seed, "MULTIVERSE_ATLAS")
Generates 32–64 distinct dying worlds across the Mobius multiverse before the first pull ever occurs.
Stream 2: Unique Hero Generator
hash(Seed, BannerID, SummonIndex)
Guarantees zero clones across infinite pulls; binds every recruit to a dying world, personal history, hidden bloodline, visual DNA, and dormant Engraving.
Stream 3: 100-Floor Tower Architect
hash(Seed, "TOWER", FloorNumber)
Procedural floor room graphs, elevation terraces, hazards, mutated monster ecology, Floor Guardian affixes, and engraved Lore Tablets.
Stream 4: Relic & Forge Registry
hash(Seed, "RELIC", ItemSeqID)
Procedural weapon/artifact epithets, blacksmith maker's marks, boss-slaying kill histories, and Memorial Archive resonance buffs.
Stream 5: Rival Masters & Rifts
hash(Seed, "RIVALS", RivalIndex)
Generates 24 rival Earth Master accounts with AI doctrine profiles (P2W Tyrant, Synthesis Grinder, 1★ Purist, Tactician), lobby emblems, and Rift dungeons.
Stream 6: Emergent Lore Weaver
hash(Seed, "CODEX", TriggerID)
Synthesizes fragmented World Chronicles, Engraving Deciphers, and Moebius Intercept Logs into a cohesive save-specific mystery leading to the Book of Reverse Heaven.

2. Procedural Multiverse Atlas (Dying Dimensions)
Every hero summoned into your lobby is abducted from one of 32–64 procedurally generated dying dimensions in the save's Multiverse Atlas. Each dimension is generated with structured cultural and ecological parameters:
World Identity & Cosmology: Procedural Dimension ID (Dimension #0104 to #9999), phonetic world name (using culture-specific syllable grammars), dominant magic/aura paradigm (Mana Circuits, Aura Breathing, Spirit Pacts, Runic Alchemy, Bloodline Arts), and sky/biome aesthetic.
Cultural Naming & Visual Grammar: Each dimension defines a phoneme table for first/family names, favored weapon classes, skin/hair/eye pigment ranges, and garment trims—so two recruits pulled 50 summons apart from the same dying world visibly share cultural dress and naming patterns.
Apocalypse State & Collapse Clock: Every world in the atlas suffers from a specific existential catastrophe (Abyssal Rift, Dragon Civil War, Eternal Blizzard, Clockwork Plague, Mana Drought, Celestial Harvest). As the player climbs the Tower, news fragments reveal whether a hero's homeworld has fallen—spiking stress or awakening vengeful resolve in survivors from that dimension.
3. Infinite Unique Hero Pipeline (Zero Clones, Deep Individuality)
Every gacha pull increments SummonIndex monotonically and generates a non-repeatable individual across five layers:
Origin & Social Station (1★–4★):
1★ Civilians: Farmers, miners, tavern cooks, herbalists, village carpenters—pulled mid-chore with sealed homeworld memories (OriginMemoryLock = 0%).
2★ Marginals: Frontier hunters, caravan guards, poachers, militia conscripts—possessing basic survival instincts and rough gear.
3★ Professionals: Order knights, battlefield mages, guild assassins, siege engineers—arriving with immediate awareness of being summoned and intact memory of their world's crisis.
4★ Legends & Exiled Heirs: Knight commanders, archmages, royal bastards, or bloodline bearers—arriving with signature armaments, an active Engraving, and partial knowledge of Moebius's secrets.
Procedural Biography & Secret Hook: Combines (HomeDimension, Profession, TraumaTag, SecretBloodline) into a concise dossier bio and hidden gameplay trigger (e.g., Exiled third heir of a fallen dragon-hunting house, Guild smith who burned their own forge to keep invaders from claiming it, Apothecary who survived a plague by testing antidotes on themselves).
Cross-Hero Social & Cultural Bonds:
Recruits sharing the same HomeDimensionID automatically trigger a Compatriot Recognition event in the courtyard—forming instant bonds, sharing homeland rations, or settling old civil-war grudges in the Sparring Arena.
Recruits with complementary trauma tags (e.g., Protective Mentor + Orphaned Rookie) develop Bonded Pair status in combat, granting morale shields when fighting side-by-side—and triggering devastating grief or Exceed awakenings if one dies.
Procedural Visual DNA (2.5D Modular Assembly):
Selects modular sprite indices (BodyType, HairStyle, FacialMark/Scar, StarterGarment, WeaponClass, OffHand) and generates a unique 16×1 RGBA Palette LUT encoding skin tone, hair color, homeworld cloth dye, and weathered patina.
Star Promotions (1★ → 6★) dynamically upgrade armor silhouettes, add cape/pauldrons, and ignite glowing Engraving rune decals on the sprite layer.
Procedural Promotion Trial Generator: When locked inside the Promotion Chamber, the engine generates a bespoke solo trial scenario matching the hero's HomeDimension catastrophe and psychological flaw, streaming live text telemetry logs to the Master ("Mana spike detected—subject reliving the Siege of Ashfall", "Heart rate critical—refusing to yield") until the door opens.
4. Procedural 100-Floor Tower, Boss Mutations & Living Relics
Procedural Floor Blueprints: Every floor (1–100) combines its 10-floor biome bracket with seeded room topology (bridged chasms, flooded ruins, destructible siege gates, elevation terraces), dynamic weather/hazard mutators, and enemy squad compositions tailored to counter careless brute-force parties.
Mutated Floor Guardians (Every 5th & 10th Floor): Bosses roll procedural titles, body-part weak points, elemental shells, and phase-2 enrage triggers (e.g., Corrupted Drake of Dimension #712 — Scales of Cinder & Mirror Carapace), rewarding squads that scout weaknesses or purchase mid-battle Combat Shop counter-books.
Living Weapons & Memorial Relics:
Weapons forged in the Smithy permanently bear their creator's name (e.g., Iron Bastard Sword — Forged by Hans).
Weapons that survive boss kills accumulate Battle Resonance (minor stat/crit bonuses and procedural epithets).
If a hero dies in the Tower and their squad extracts their gear, enshrining that weapon in the Memorial Archive preserves the fallen hero's engraved name, kill count, and homeworld—providing a permanent lobby stress-reduction aura and inspiring trainees who equip inherited gear.
5. Procedural Lore Codex & Rival Master Ecosystem
Rival Earth Masters (Crack of Time and Space): The seed generates 24 rival accounts across dimensions (modeled after Niflheimr, Unity, and solo rankers), each governed by an AI Master profile (Whale Synthesis Abuser, Cautious Veteran, 1★ Craftsman, Ruthless Speedrunner). Players can dispatch promising recruits to allied mega-lobbies for Gems, trade surplus attribute stones, or raid rival Rift dungeons.
Emergent Lore Codex: Every awakened Engraving, decoded Floor Tablet, and high-star Promotion unlocks a cross-referenced entry in the Moebius Archive—gradually piecing together the truth of the seven Cosmic Architects, the heat-death anchor conspiracy, and the seed-specific coordinates of the Book of Reverse Heaven.
6. Procedural Lore-to-Mechanics Binding Matrix (Zero Flavor-Only Tags)
The simulation pairs deterministic generation with authored emotional event templates (rivalries, grief, mentorships). Key gameplay tags carry mechanical weight while cultural and origin lore tags provide pure narrative atmosphere without forcing mechanical overhead onto every string:
Homeworld Faction Polarity (Loyalist, Rebel, Exile): Every hero rolls an origin faction tag. Two recruits sharing the same HomeDimensionID with opposing polarity (e.g., Loyalist vs. Rebel) refuse to deploy in the same 5-man squad (emitting [Sworn Enemy] refusal tags) until their grievance is resolved via a formal Sparring Arena duel or mediated by a designated Squad Leader with Loyalty >= 75.
Apocalypse Trauma Resonance: A hero's origin catastrophe (Abyssal Rift, Dragon Civil War, Eternal Blizzard, Clockwork Plague, Mana Drought, Celestial Harvest) grants an innate +15% stress resistance against matching Tower floor hazards (e.g., a Blizzard survivor resists Frozen Bastion cold). However, if that dimension's asynchronous Collapse Clock reaches zero mid-campaign, all surviving compatriots from that world suffer an immediate +35 Stress shock and risk triggering instant courtyard mental breaks.
Bloodline & Artisan Lineage Hooks: Procedural biographical hooks unlock tangible gameplay multipliers. A Fallen Dragon-Hunter Heir requires 20% fewer proficiency counts to fuse Dragon Slayer; a Scorched-Earth Guild Smith yields a +20% critical craft chance for over-stat weapons in the Smithy minigame; a Plague Apothecary increases Composition Altar stone fusion rates by a flat +5%.
Part XVI: AI-Agent Execution DAG & Prototype 0.1 Gate Specification
Development is structured as an incremental Directed Acyclic Graph (DAG) gated strictly by Prototype 0.1: The First Expedition. All broader mechanics (Floors 4–100, Crack of Time & Space cross-dimension raids, 150+ skills, Book of Reverse Heaven) are cataloged under the Post-Prototype Expansion Roadmap.
Prototype 0.1: The First Expedition Scope & Acceptance Gate:
Settlement: 1 compact settlement with Barracks (cap 8), Mess Hall, Training Yard, Smithy Workshop, Synthesis Pad, Promotion Chamber, and Memorial Archive.
Roster: 5–8 unique procedural recruits with the Five-Attribute Psychological Model (loyalty, stress, composure, sanity, origin_memory), autonomous utility-AI routines, and 1–2 authored interpersonal bonds/rivalries.
Expedition: 1 biome (Goblin Frontier), 3 floors (Floors 1–2 skirmishes + Floor 3 Hobgoblin Chieftain Boss), 5-person autonomous squad combat with directional arrows (CE), Rally Flares, and CE-draining Tactical Slow-Mo.
Consequence Loop: At least 1 Promotion Chamber trial (camera blackout + ECG telemetry), 1 Synthesis sacrifice, 1 permanent death + Memorial Archive relic recovery, and 1 post-raid management decision.
1. Topological Dependency Graph (Execution Order)
[Node 0: Deterministic Seed & PRNG Core]
       │
       ├──► [Node 1: Multiverse Atlas & Procedural Lore Generator]
       │           │
       │           ▼
       ├──► [Node 2: Three-Axis Hero Schema & Unique Gacha Factory]
       │           │
       │           ├──► [Node 3: Citadel Economy, Facilities & Crafting Engine]
       │           │           │
       │           │           ▼
       │           └──► [Node 4: Utility-AI Lobby Scheduler & Social/Trauma Sim]
       │                       │
       │                       ▼
       ├──► [Node 5: Procedural 100-Floor Tower & Monster Generator]
       │           │
       │           ▼
       │    [Node 6: 5-Man Autobattler, Skill Fusion & Interference Force]
       │           │
       │           ▼
       └──► [Node 7: Atomic Ironman Save, Telemetry & Offline Time-Dilation]
                   │
                   ▼
            [Node 8: 2.5D Bird's-Eye Terrain, Billboard Shader & Modular Sprites]
                   │
                   ▼
            [Node 9: Mobile Touch Controls, Dossier UI & Tactical HUD]
                   │
                   ▼
            [Node 10: Endgame Rifts (Crack of Time & Space), Hell-Seeds & Profiling]
2. Atomic Module Specifications & Headless Verification Invariants
Node & Module Name
Upstream Dependencies
Target Files & Data Contracts
Core Implementation & Headless CLI Verification Invariants
Node 0: Seed & Stream PRNG
None (Root)
core/rng/SeedManager.gd, core/rng/DeterministicStream.gd
Implements 64-bit SplitMix64 stream hashing (get_stream(tag, index)). Invariant: Pulling 1,000 heroes on Stream 2 produces identical byte-for-byte results regardless of how many dungeon runs occur on Stream 3.
Node 1: Multiverse Atlas Generator
Node 0
core/world/DimensionData.gd, core/world/MultiverseGenerator.gd
Generates 32–64 dying worlds with phoneme grammars, magic systems, pigment ranges, apocalypse clocks, and codex fragments. Invariant: Every dimension ID is unique; phoneme generator produces zero empty or duplicate world names per seed.
Node 2: Unique Hero & Gacha Factory
Node 0, Node 1
core/hero/HeroData.gd, core/hero/EngravingData.gd, core/gacha/MoebiusSummoner.gd
Generates non-repeatable recruits (1★–4★) bound to MultiverseAtlas worlds, rolling visible stats, hidden GrowthCeiling, ArtisanAptitude, dormant Engraving, and visual DNA LUTs. Invariant: Across 10,000 simulated pulls, zero duplicate hero IDs or identical name+origin pairs occur; Unmeasurable seed 4★ rate matches 0.01% tolerance.
Node 3: Citadel Facilities & Upgrade Loop
Node 0, Node 2
core/citadel/CitadelState.gd, core/citadel/SynthesisEngine.gd, core/citadel/PromotionEngine.gd, core/citadel/ForgeEngine.gd
Enforces 20-hero starting housing cap, competing combat/artisan labor pools, Synthesis stat/skill bleed + Lobby Panic spikes, 87% Stone Composition, Smithy quality rolls, and blind Promotion trials. Invariant: Synthesizing a unit permanently deletes the fodder HeroData record and increments Sanity erosion and LobbyStress deterministically.
Node 4: Utility-AI Lobby & Trauma Sim
Node 2, Node 3
core/ai/LobbyUtilityAI.gd, core/ai/SocialBondManager.gd, core/ai/MemorialArchive.gd
Scores autonomous actions (Train, Craft, Eat, Rest, Duel, Mourn) every tick based on terrace assignment, hunger, fatigue, stress, and compatriot/bonded-pair relationships. Invariant: Overcrowding above housing cap or witnessing Synthesis reliably shifts utility weights toward Fear, TrainingUrgency, or MentalBreak thresholds.
Node 5: Procedural 100-Floor Tower
Node 0, Node 1
core/tower/FloorBlueprint.gd, core/tower/TowerGenerator.gd, core/tower/MonsterFactory.gd
Generates 100 floors across 10 biome brackets with room graphs, environmental hazards, 5 mission objective types, and mutated 5th/10th-floor bosses. Invariant: Every floor 1..100 generates a valid connected path from spawn to objective/boss with valid loot tables.
Node 6: Autobattler, Skill Fusion & Command
Node 2, Node 4, Node 5
core/combat/CombatSimulator.gd, core/combat/SkillFusionGraph.gd, core/combat/InterferenceController.gd
Runs 5-man squad combat (Annihilation, Siege, Escort, Infiltration, Boss), tracks hidden skill usage counters (Sword_Exp, Shield_Exp, Pain_Count) for mid-fight Skill Fusion and Exceed awakenings, and resolves CE Directional Arrows against Loyalty vs. Fear. Invariant: Heroes with Fear > Loyalty emit explicit refusal tags ([Panicked], [Distrusts Master]); dead heroes are permanently purged from active rosters and logged for Memorial recovery.
Node 7: Ironman Save & 1:3 Time Dilation
Node 0–Node 6
core/save/IronmanSerializer.gd, core/time/DilationClock.gd
Atomic temp-file rename saves (user://ironman_slot.sav) on every pull, death, synthesis, and wave tick, plus capped offline simulation (1 real min = 1 in-world hr). Invariant: Simulating an abrupt process kill mid-pull or mid-raid restores exact deterministic state with zero RNG rollbacks.
Node 8: 2.5D Bird's-Eye World & Shaders
Node 1, Node 2, Node 5
render/citadel/ThreeTerraceCitadel.tscn, render/shaders/billboard_palette.gdshader, render/hero/ModularSpriteAssembler.gd
Builds the stepped 3-terrace Blockbench citadel (Lower Courtyard, Middle Terrace, High Keep), 45°–55° tilted bird's-eye camera (PhantomCamera), 5-layer modular pixel sprites with 22° backward tilt, and 16×1 LUT recoloring. Invariant: Texture filtering is locked to Nearest with mipmaps disabled; scene draw calls remain <= 30 with 40 active recruits spawned.
Node 9: Mobile Touch Controls & HUD
Node 3, Node 6, Node 8
ui/hud/MasterCommandHUD.tscn, ui/dossier/HeroDossierPanel.tscn, ui/combat/TacticalSwipeOverlay.gd
Implements one-thumb pinch-to-zoom, courtyard drag-and-drop onto anvils/chambers, tap-to-inspect hero dossiers, Smithy heat-zone minigame, and ground-plane swipe Tactical Arrows + Tactical Slow-Mo. Decoupled Architecture & Invariant: All UI Control scenes delegate 100% of player actions to headless simulation controller methods (assign_hero_to_station(), issue_tactical_arrow(), commit_synthesis()), enabling headless CLI tests to verify the complete user loop without simulated viewport clicks or xvfb-run; all interactive touch targets meet >= 48×48 dp mobile ergonomics.
Node 10: Endgame Rifts, Hell-Seeds & Profiling
Node 1–Node 9
core/endgame/RiftRaidManager.gd, core/endgame/ReverseHeavenQuest.gd, tests/HeadlessSuite.gd
Enables Unmeasurable (??? ) Hell-Seeds, Crack of Time & Space rival Master raids and Trainee Dispatches, Book of Reverse Heaven 7★ ascension, and automated headless 100-floor soak tests. Invariant: Full 100-floor headless simulation completes with zero null references, zero memory leaks, and sustained 60 FPS frame-time budget (< 16.6 ms) on mobile renderer targets.
3. Godot 4.8 Headless Protocol, Canonical GDScript Schemas & AGENTS.md Rulebook
Godot 4.8 Headless CLI Execution Protocol: In Godot 4.8+, running unit tests headlessly without first importing assets causes missing script class errors and unimported 3D mesh failures. AI coding agents must always execute the two-phase headless validation sequence:
# Step 1: Headless import pass to compile class_name registry and import Blockbench .glb assets
godot --headless --path . --import

# Step 2: Headless test execution running the comprehensive validation suite
godot --headless --path . --script res://tests/HeadlessSuite.gd
Canonical GDScript 4.8 Typed Data Contracts: To ensure modules across the DAG compile without missing property names or mismatched types, the following canonical typed schemas define the simulation data layer:
# DimensionData.gd
class_name DimensionData extends RefCounted

var dimension_id: int
var world_name: String
var magic_system: String
var catastrophe_type: String # e.g. "Dragon Civil War", "Eternal Blizzard"
var collapse_clock_ticks: int
var naming_phonemes: PackedStringArray
var palette_lut_seed: int



# HeroData.gd
class_name HeroData extends RefCounted

var hero_id: String
var hero_name: String
var home_dimension_id: int
var faction_polarity: String # "Loyalist", "Rebel", "Exile"
var star_rank: int # 1 to 7
var growth_ceiling: int # 1 to 7
var level: int
var experience: int
var is_anomaly: bool = false
var equipped_weapon_durability: float = 100.0

# Core attributes
var strength: float
var dexterity: float
var intelligence: float
var stamina: float

# Unified Five-Attribute Psychological Model
var loyalty: float = 50.0 # 0 to 100
var stress: float = 0.0 # 0 to 100
var composure: float = 50.0 # 0 to 100
var sanity: float = 100.0 # 100 down to 0
var origin_memory: float = 0.0 # 0.0 to 1.0

# Persistent Injuries & Traits
var persistent_injuries: Array[String] = []
var personality_traits: Array[String] = []
var dormant_engraving: String = ""
var artisan_lineage_hook: String = ""
var artisan_aptitudes: Dictionary = {} # StringName -> int
var skill_proficiencies: Dictionary = {} # StringName -> int

# FloorBlueprint.gd
class_name FloorBlueprint extends RefCounted

var floor_number: int
var biome_type: String
var mission_mode: String # "Annihilation", "Siege", "Escort", "Infiltration", "Boss"
var hazard_tag: String
var time_limit_sec: float
var enemy_squad_definitions: Array[Dictionary] = []
var room_nav_graph: Dictionary = {}

# EventBus.gd (Autoload Singleton)
extends Node

signal hero_summoned(hero: HeroData)
signal hero_died(hero: HeroData, floor_num: int, killer_name: String)
signal skill_fused(hero: HeroData, fused_skill_name: String)
signal order_refused(hero: HeroData, reason_tag: String)
signal promotion_completed(hero: HeroData, success: bool, new_star_rank: int)
signal collapse_clock_expired(dimension_id: int)
AGENTS.md — Autonomous Agent Operating Rules:


# AGENTS.md — Pick Me Up (Master-POV) Operating Rulebook

## 1. Engine & CLI Verification Protocol (Godot 4.8 Stable)
- Target Engine: Godot 4.8 Stable (Mobile Renderer, GDScript 2.0; MIT License).
- Mandatory two-step headless test protocol:
  godot --headless --path . --import
  godot --headless --path . --script res://tests/HeadlessSuite.gd
- Exit code 0 with zero warnings/errors is strictly required.

## 2. Eight Mandatory Coding-Agent Operating Rules
1. Inspect the actual repository before changing anything.
2. Never replace working systems simply because implementing them from scratch is easier.
3. Never create placeholder implementations to satisfy tests.
4. Never modify acceptance tests just to make an implementation pass.
5. Implement and verify one module at a time.
6. Report actual test output and distinguish successful tests from unverified requirements.
7. Stop expansion when a vertical-slice requirement fails.
8. Never claim mobile performance based solely on headless testing (use deterministic boundary tests for gacha RNG and separate physical device profiling for GPU/FPS claims).

## 3. Scope Boundary: Prototype 0.1 Gate
- Active scope is strictly limited to Prototype 0.1 (1 settlement, 5–8 recruits, Goblin Frontier Floors 1–3, Hobgoblin Boss, Promotion trial, Synthesis, Permadeath + Memorial Archive).
- All remaining 97 floors, cross-dimension Rifts, and Reverse Heaven questlines belong strictly to the Post-Prototype Roadmap.
4. Externalized JSON Data Tables (res://data/) & Repository Baseline
Externalized Data Contracts (res://data/): Store balance definitions outside GDScript logic in four validated JSON tables:
res://data/skills.json: Base skills, proficiency thresholds, and dual-skill fusion recipes.
res://data/engravings.json: Dormant and awakened Engravings with lineage and stress trigger conditions.
res://data/facilities.json: Terrace upgrade costs, housing capacity curves, and artisan station multipliers.
res://data/floors_1_20.json: Vertical slice encounter tables, environmental hazards, and Floor 5/10/15/20 boss configurations.
Canonical Repository Tree & project.godot Baseline: The clean Godot 4.8 LTS project layout organizes production code, assets, and data contracts deterministically:
res://
├── project.godot
├── core/
│   ├── rng/         # SeedManager.gd, DeterministicStream.gd
│   ├── world/       # DimensionData.gd, MultiverseGenerator.gd
│   ├── hero/        # HeroData.gd, EngravingData.gd
│   ├── gacha/       # MoebiusSummoner.gd
│   ├── citadel/     # CitadelState.gd, SynthesisEngine.gd, PromotionEngine.gd, ForgeEngine.gd
│   ├── ai/          # LobbyUtilityAI.gd, SocialBondManager.gd, MemorialArchive.gd
│   ├── tower/       # FloorBlueprint.gd, TowerGenerator.gd, MonsterFactory.gd
│   ├── combat/      # CombatSimulator.gd, SkillFusionGraph.gd, InterferenceController.gd
│   ├── save/        # IronmanSerializer.gd
│   ├── time/        # DilationClock.gd
│   └── endgame/     # RiftRaidManager.gd, ReverseHeavenQuest.gd
├── render/
│   ├── citadel/     # ThreeTerraceCitadel.tscn, TerraceMeshes.glb
│   ├── hero/        # ModularSpriteAssembler.gd, SpriteLayers.png
│   └── shaders/     # billboard_palette.gdshader
├── ui/
│   ├── hud/         # MasterCommandHUD.tscn
│   ├── dossier/     # HeroDossierPanel.tscn
│   └── combat/      # TacticalSwipeOverlay.gd
├── data/
│   ├── skills.json
│   ├── engravings.json
│   ├── facilities.json
│   └── floors_1_20.json
└── tests/
    └── HeadlessSuite.gd
Autoload Singleton Order & Renderer Defaults: Configure project.godot with singleton registration in strict sequence: SeedManager (root PRNG), followed by EventBus (decoupled observer signals), and GameState (in-memory simulation registry). Under mobile renderer settings, set rendering/textures/canvas_textures/default_texture_filter=0 (forcing Nearest filtering), configure a landscape mobile viewport, and enforce telemetry assertions maintaining <= 30 active draw calls with 40 recruits.




Part XVII: Complete UI/UX Visual Blueprint & Screen-by-Screen Architecture
1. Visual Grammar, Color System & Typography ("The Moebius Client")
Design Philosophy: The interface adopts a clean, minimal dark-slate styling modeled as the literal Earth Moebius smartphone client rather than ornate fantasy scrollbars or skeuomorphic parchment. Over 75% of the mobile viewport remains completely unobstructed, guaranteeing that the 2.5D semi-pixel stepped citadel and dynamic dungeon combat remain the primary visual focus at all times.
Semantic Telemetry Palette:
Obsidian Slate Base (#0E1218) & Elevated Card Panels (#161C26): Grounding container backgrounds framed with crisp 1px hairline borders (#2B3544) to delineate interactive tactile surfaces.
Moebius Cyan (#38BDF8): Encodes active Command Energy (CE), tactical movement waypoints, system telemetry feeds, and Guide Fairy Iselle's holographic frame.
Starlight Gold (#FBBF24): Designates star ratings (1★–7★), hard-currency Gems, mid-combat Skill Fusion and Exceed breakthroughs, and awakened Engraving runes.
Vanguard Emerald (#34D399): Indicates healthy vital signs, high hero loyalty, successful Promotion Chamber unsealings, and active extraction escape portals.
Crimson Alert (#F43F5E): Highlights critical health (< 15% HP), Stress >= 90 viewport edge pulses, explicit order refusal tags ([Panicked]), and permadeath hero erasure logs.
Void Violet (#A78BFA): Signifies Synthesis Memory Bleed, Sanity erosion, Self-Aware Anomaly Appraisal Eye reticles, and Crack of Time & Space Rift incursions.
Typography & Crisp Number Alignment: Headers and data labels employ geometric condensed sans-serif typefaces, paired with monospaced tabular numerals for timers, heart rates, and live CE counters—preventing horizontal digit jitter during fast-paced autobattler raids.
2. Screen-by-Screen Mobile Layout (Landscape One-Thumb Ergonomics)
Citadel Command View (Main Hub):
Top Telemetry Bar (36dp): Left sector displays Master Rank, Account Seed ID and Difficulty badge (e.g., Seed #4812 — Standard or ??? Unmeasurable), and the 1:3 Dilation Clock (Day & Hour). Right sector displays Gold, Gems, Housing Capacity indicator pill (e.g., 18/20), and Moebius Global Leaderboard rank badge.
Center 2.5D Viewport: Unobstructed panoramic view of the three-terrace citadel. In-world recruits display contextual status pips only when actionable (sweat-drop icon during extreme Stress, anvil sparks while actively forging, or a violet eye badge when the Self-Aware Anomaly pinpoints a dormant 1★ prodigy).
Left Edge Dock: Floating holographic orb for Guide Fairy Iselle (pulsing cyan for incoming alerts and sequential tutorial steps) and a collapsible Archive Drawer toggle accessing the Memorial Archive, Multiverse Atlas, and Moebius Ranking Board.
Bottom-Right Thumb Cluster: Oversized 64dp primary TOWER EXPEDITION launch button flanked by compact SUMMONING PLAZA and BUILD / EXCAVATE quick-action pills within natural thumb reach.
Slide-Out Hero Dossier Card (Tap Recruit < 180ms): Tapping a recruit smoothly slides a dark-slate card out from the right edge, occupying 38% screen width while keeping the 3D citadel active on the left. Features an animated modular 2.5D portrait, Name, Star Rank, Class, Level/Cap, Homeworld origin tag, STR/DEX/INT/STA attribute grids, equipped weapon with maker's mark and real-time Durability gauge, horizontal telemetry bars for Loyalty, Stress, Sanity, and Origin Memory Lock %, circular skill proficiency progress rings, dormant/awakened Engraving slots, and quick commands (Assign Terrace, Gift, Send to Chamber, Dispatch Trainee).
Summoning Plaza Overlay: Camera smoothly glides down to the Lower Courtyard portal. Two minimalist cards display the Normal Summon (1,000 Gold) and Advanced Summon (500 Gems) banners alongside real-time Zero-Clone pool counters. Pulling channels a descending column of light onto the runic ring, materializing an upright 2.5D recruit with an identification card detailing home dimension, social background, and starting kit.
Middle Terrace & High Keep Interactive Overlays:
Smithy Forging Minigame: A compact lower-third temperature bar with oscillating strike indicators. Tapping inside the golden sweet-spot during a 5-second cycle awards +10% to +25% over-stat masterwork quality to the newly forged weapon.
Synthesis Chamber Crucible: Left-hand host hero receptacle paired with right-hand sacrificial fodder sockets. Displays a real-time stat/skill transfer forecast alongside a Crimson Alert bar projecting permanent Sanity loss and Lobby Panic before confirming irreversible sacrifice.
Promotion Chamber Biometric Blackout Monitor: Once the blast doors seal, an obsidian overlay displays [CAMERA SIGNAL BLOCKED]. Live vital telemetry streams an ECG heart-rate waveform, mana density spikes, muffled audio cues from the trial chamber, and real-time trial logs until the hydraulic doors unseal to reveal the outcome.
Live Tower Combat HUD & Tactical Slow-Mo Overlay:
Top Bar: Mission objective counter or segmented multi-phase Boss HP gauge with breakable body-part markers alongside the raid countdown timer.
Bottom-Left Squad Strip: Five compact vanguard cards detailing current HP, Mana/Stamina, weapon durability pips, and tap-to-focus camera centering.
Bottom-Right CE Arc: Circular 0–100 Command Energy meter flanked by action buttons for Rally Flare (40 CE), Combat Shop Drop (Gems), and Emergency Evacuate (80 CE).
Ground-Plane Drag Arrow & 0.25x Slow-Mo: Dragging across the 3D ground plane frames the viewport in cyan scanlines, triggers 0.25x timescale with a muffled heartbeat audio cue, and traces a glowing directional arrow (-25 CE). If Fear overrides Loyalty, the unit stops and emits an explicit status tag ([Panicked], [Distrusts Master], [Protecting Ally]).
5-Second Post-Raid After-Action Debrief: A concise horizontal debrief timeline highlighting the decisive final blow, hidden experiential skill breakthroughs, logged order refusals, recovered fallen-hero weapons routed to the Memorial Archive, and total Tactical Renown awarded toward the global rankings.
Part XVIII: Single-Module Incremental Coding-Agent Prompts (Prototype 0.1 Gate)
The following prompts enforce single-module execution and the 8 Mandatory Coding-Agent Rules to build and verify Prototype 0.1: The First Expedition:
Prompt 1 — Foundation & Procedural Core (Nodes 0–2)

You are an expert game systems engineer and Godot 4 specialist building Prototype 0.1 of "Pick Me Up".

### STRICT MANDATE
Adhere strictly to all 8 AGENTS.md Operating Rules: inspect the repo first, do not overwrite working code with placeholders, never alter tests to pass, verify one module at a time, and never conflate headless CLI passing with physical mobile profiling.

### OBJECTIVE
Implement Node 0 (Deterministic Seed & PRNG Core) and Node 2 (Hero Schema & Dual-Banner Gacha Factory) in Godot 4.8 Stable.

### STEP-BY-STEP DIRECTIVES
1. Write AGENTS.md enforcing strict typing, SplitMix64 stream isolation (Streams 0–6), and the 8 operating rules.
2. Configure project.godot: mobile renderer, default_texture_filter=0 (Nearest), and register SeedManager, EventBus, and GameState autoloads.
3. Implement res://core/rng/SeedManager.gd with 64-bit SplitMix64 independent streams.
4. Implement res://core/hero/HeroData.gd with the canonical Five-Attribute Psychological Model (loyalty, stress, composure, sanity, origin_memory), persistent_injuries, and typed collections.
5. Implement res://core/gacha/MoebiusSummoner.gd with distinct Normal Banner (Gold) and Advanced Banner (Gems) probability curves for Standard, Hardcore, and Unmeasurable seeds.
6. Write res://tests/HeadlessSuite.gd with deterministic boundary assertions (verifying stream isolation, zero clone IDs across 1,000 pulls, and banner probability curves).
7. Run `godot --headless --path . --import` followed by `godot --headless --path . --script res://tests/HeadlessSuite.gd` and report raw output.
Prompt 2 — Playable Vertical Slice Simulation: Floors 1–20 (Nodes 3–7)

You are an expert game systems engineer implementing the core simulation loop for Prototype 0.1.

### OBJECTIVE
Implement Settlement Facilities (cap 8), Synthesis with Sanity loss, Promotion Chamber trial with telemetry, Persistent Injuries, and Goblin Frontier Floors 1–3 autobattler combat.

### STEP-BY-STEP DIRECTIVES
1. Implement res://core/citadel/CitadelState.gd enforcing 8-hero starting cap and Emergency Desperate Levy fallback when roster < 3 and Gold = 0.
2. Implement SynthesisEngine.gd (permanent sacrifice, sanity erosion, lobby panic) and PromotionEngine.gd (camera blackout trial, ECG telemetry).
3. Implement persistent injury mechanics on HeroData and recovery treatments in Mess Hall / Smithy.
4. Implement Floors 1–3 in res://core/tower/ (Goblin Frontier skirmishes and Floor 3 Hobgoblin Chieftain Boss).
5. Implement CombatSimulator.gd and InterferenceController.gd: 5-man squad combat, CE-draining Tactical Slow-Mo (5 activation + 8/sec), directional arrows (25 CE), Rally Flare (40 CE), and derived disobedience tags ([Panicked], [Distrusts Master], [Protecting Ally]).
6. Implement MemorialArchive.gd enshrining fallen heroes' weapons.
7. Expand res://tests/HeadlessSuite.gd to assert: Synthesis permanently deletes fodder, trial telemetry emits correctly, high-fear units refuse orders with explicit tags, and anti-softlock levy triggers when roster < 3.
8. Verify headlessly and report output.
Prompt 3 — 2.5D Bird's-Eye Rendering & Moebius Client UI (Nodes 8–9 — Vertical Slice Gate)

You are an expert Godot 4 graphics and UI engineer implementing the Prototype 0.1 client.

### OBJECTIVE
Implement the 2.5D settlement viewport, upright Y-billboard shader, and decoupled Moebius Client UI for Prototype 0.1.

### STEP-BY-STEP DIRECTIVES
1. Implement res://render/shaders/billboard_palette.gdshader with standard upright Y-axis cylindrical billboarding (backward_tilt_rad = 0.0 default), Nearest filtering, and 16x1 palette LUT recoloring.
2. Create res://render/citadel/ThreeTerraceCitadel.tscn representing the compact settlement viewed from a 45°–55° tilted bird's-eye camera.
3. Implement modular sprite assembler with 7 core animation states (idle, walk, attack, block, hit, death, weapon_swing).
4. Implement decoupled Moebius HUD (res://ui/hud/MasterCommandHUD.tscn) and Hero Dossier card (res://ui/dossier/HeroDossierPanel.tscn) delegating all actions to simulation controller methods.
5. Implement Promotion Chamber Biometric Blackout overlay and post-raid debrief panel.
6. Expand res://tests/HeadlessSuite.gd to verify headless UI execution and touch target ergonomics (>= 48x48 dp).
7. Execute import and headless test suite, confirming exit code 0.
Prompt 4 — Endgame Rifts, Hell-Seeds & 100-Floor Profiling (Node 10)


You are an expert game systems and performance engineer validating Prototype 0.1 and archiving the Post-Prototype Roadmap.

### OBJECTIVE
Run the complete Prototype 0.1 end-to-end integration suite and establish clean modular scaffolding for the Post-Prototype Expansion Roadmap.

### STEP-BY-STEP DIRECTIVES
1. Run end-to-end integration test: 1 settlement dawn cycle -> pull 5 recruits -> assign labor -> dispatch to Goblin Frontier Floors 1–3 -> resolve Floor 3 Hobgoblin Boss battle -> return with 1 persistent injury and 1 death -> enshrine weapon in Memorial Archive -> execute 1 Promotion trial and 1 Synthesis sacrifice.
2. Assert zero null references, deterministic state serialization, and complete headless execution.
3. Scaffold Post-Prototype Expansion interfaces (Floors 4–100, Crack of Time & Space AI rival Master raids, Trainee Dispatch contracts with Lv. 15+/2★+ limits, and Reverse Heaven questline) behind clean modular feature gates.
4. Document physical device profiling protocol for Android/iOS frame times and draw calls.
5. Run final verification suite: `godot --headless --path . --import` and `godot --headless --path . --script res://tests/HeadlessSuite.gd`. Confirm status 0.


