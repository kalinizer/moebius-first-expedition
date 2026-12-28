class_name GameController
extends RefCounted
## Single UI + test facade: owns every simulation module and the ironman save.
## See docs/CONTRACTS.md -> GameController for the full API contract.

const SAVE_VERSION: int = 1
const MAX_SQUAD: int = 5
const LEVY_SIZE: int = 5
const MAX_TRIES_LEVY: int = 15
const HEAL_COST_GOLD: int = 40
const ALTAR_GOLD_COST: int = 300
const OFFLINE_MAX_SHIFTS: int = 9
const GIFT_LOYALTY_PER_PAVILION_LEVEL: float = 0.10
const ALTAR_BASE_RATE: float = 0.87
const ALTAR_RATE_PER_LEVEL: float = 0.01
const ALTAR_INT_THRESHOLD: int = 20
const ALTAR_RATE_PER_INT: float = 0.005
const ALTAR_MAX_CHANCE: float = 0.99
const SHIFT_HOURS: float = 8.0

const GIFTS: Dictionary = {
	"ration_cask": {"name": "Warm Ration Cask", "cost": 200, "currency": "gold", "loyalty": 4.0, "stress": 8.0, "blurb": "A sealed mess cask of hot stew. Cheap favour, and the first real rest of the day."},
	"drill_oil": {"name": "Yard Drill Oil", "cost": 450, "currency": "gold", "loyalty": 8.0, "stress": 6.0, "blurb": "Fine oil and a whetstone for the practice yard. Hands stay steady under orders."},
	"ledger_kit": {"name": "Archive Ledger Kit", "cost": 800, "currency": "gold", "loyalty": 12.0, "stress": 10.0, "blurb": "Bound paper, ink, and a quiet lamp. The mind unclenches when the record is theirs."},
	"field_clasp": {"name": "Vanguard Field Clasp", "cost": 80, "currency": "gems", "loyalty": 16.0, "stress": 14.0, "blurb": "A cut gem set in a field clasp. High-grade trust, worn into the tower."},
}

var citadel: CitadelState = null
var summoner: MoebiusSummoner = null
var tower: TowerGenerator = null
var combat: CombatSimulator = null
var archive: MemorialArchive = null
var clock: DilationClock = null
var trial: PromotionEngine = null
var forge: ForgeEngine = null
var rift_manager_state: Dictionary = {}
var save_path: String = "user://ironman_slot_1.sav"
var last_debrief: Dictionary = {}

var _promo_death_handled: bool = false


# ============================================================================
#  New game
# ============================================================================

func start_new_game(seed_value: int, p_difficulty: String = "Standard") -> void:
	var diff: String = p_difficulty if SeedManager.DIFFICULTIES.has(p_difficulty) else SeedManager.DIFFICULTY_STANDARD
	SeedManager.initialize(seed_value, diff)
	citadel = CitadelState.new()
	citadel.setup(diff)
	var atlas: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	summoner = MoebiusSummoner.new()
	summoner.setup(diff, atlas)
	tower = TowerGenerator.new()
	tower.setup(diff)
	archive = MemorialArchive.new()
	clock = DilationClock.new()
	trial = PromotionEngine.new()
	forge = ForgeEngine.new()
	combat = CombatSimulator.new()
	rift_manager_state = {}
	last_debrief = {}
	_promo_death_handled = false

	# Five free levy heroes from the Normal banner (unique living people).
	var attempts: int = 0
	while citadel.living_count() < LEVY_SIZE and attempts < MAX_TRIES_LEVY:
		attempts += 1
		var res: Dictionary = summoner.pull("normal", true)
		if not bool(res.get("ok", false)):
			break
		var hero: HeroData = res.get("hero") as HeroData
		if hero != null:
			citadel.add_hero(hero)
	SocialBondManager.link_bonds(citadel)

	GameState.register_controller(self)
	GameState.account_seed = SeedManager.account_seed
	GameState.difficulty = diff
	GameState.is_initialized = true
	EventBus.state_changed.emit()


func get_roster(_include_dead: bool = false) -> Array[HeroData]:
	var out: Array[HeroData] = []
	if citadel == null:
		return out
	for hero in citadel.roster:
		if hero != null and hero.alive:
			out.append(hero)
	return out


func get_state_snapshot() -> Dictionary:
	if citadel == null or clock == null:
		return {}
	return {
		"gold": citadel.gold,
		"gems": citadel.gems,
		"attribute_stones": citadel.attribute_stones,
		"day": clock.day,
		"hour": clock.hour,
		"clock_label": clock.get_clock_label(),
		"highest_floor": citadel.highest_floor,
		"lobby_stress": citadel.lobby_stress,
		"renown": citadel.renown,
		"housing_cap": citadel.housing_cap(),
		"roster_size": citadel.living_count(),
		"difficulty": citadel.difficulty,
		"master_level": citadel.master_level,
		"master_label": "Master · Rank %d" % citadel.master_level,
		"seed": SeedManager.account_seed,
		"printable_legacy": "Moebius Record · Seed %d · %s" % [SeedManager.account_seed, citadel.difficulty],
		"relics": archive.relics.size() if archive != null else 0,
		"relics_enshrined": archive.enshrined_count() if archive != null else 0,
		"guild_housing": "%d/%d" % [citadel.living_count(), citadel.housing_cap()],
	}


# ============================================================================
#  Time
# ============================================================================

func _sync_citadel_clock() -> void:
	if citadel != null and clock != null:
		citadel.day = clock.day
		citadel.hour = clock.hour


## UI timer: advances the 1:3 clock in real time, mirrors day/hour, never
## auto-resolves shifts or lethal events.
func tick_lobby(real_seconds: float) -> Dictionary:
	if clock == null:
		return {}
	var res: Dictionary = clock.advance_real_seconds(real_seconds)
	_sync_citadel_clock()
	return res


func _would_starve_next_shift() -> bool:
	if citadel == null or citadel.living_count() <= 0:
		return false
	return citadel.gold < LobbyUtilityAI.ration_cost(citadel)


func catch_up_offline(real_seconds: float) -> Dictionary:
	if clock == null or citadel == null:
		return {"shifts_applied": 0, "stopped_for_hunger": false, "was_capped": false, "in_world_hours": 0.0}
	var hours_before: float = clock.total_in_world_hours
	var res: Dictionary = clock.catch_up_offline(real_seconds)
	# Tolerate a clock that only computes the catch-up without advancing itself.
	if is_equal_approx(clock.total_in_world_hours, hours_before):
		var in_world: float = float(res.get("in_world_hours", 0.0))
		if in_world > 0.0:
			clock.advance_in_world_hours(in_world)
	_sync_citadel_clock()
	var shifts_due: int = mini(int(res.get("shifts", 0)), OFFLINE_MAX_SHIFTS)
	var applied: int = 0
	var stopped_for_hunger: bool = false
	for i in range(shifts_due):
		if _would_starve_next_shift():
			stopped_for_hunger = true
			break
		_resolve_shift_effects()
		applied += 1
	_sync_citadel_clock()
	if applied > 0:
		EventBus.day_advanced.emit(clock.day, clock.hour)
		EventBus.state_changed.emit()
	return {
		"shifts_applied": applied,
		"stopped_for_hunger": stopped_for_hunger,
		"was_capped": bool(res.get("was_capped", false)),
		"in_world_hours": float(res.get("in_world_hours", 0.0)),
	}


## Resolves one 8-in-world-hour shift (without touching the clock).
func _resolve_shift_effects() -> Dictionary:
	var res: Dictionary = LobbyUtilityAI.resolve_shift(citadel)
	var events: Array[String] = []
	for line in (res.get("events", []) as Array):
		events.append(str(line))
	var levied: HeroData = citadel.trigger_emergency_levy_if_needed(summoner)
	if levied != null:
		SocialBondManager.link_bonds(citadel)
		events.append("Emergency levy: %s joins the roster." % levied.hero_name)
		EventBus.state_changed.emit()
	return {
		"rations_cost": int(res.get("rations_cost", 0)),
		"hungry": bool(res.get("hungry", false)),
		"levied_hero": levied,
		"events": events,
		"hours": float(res.get("hours", SHIFT_HOURS)),
	}


func advance_shift() -> Dictionary:
	if clock == null or citadel == null:
		return {"ok": false, "rations_cost": 0, "hungry": false, "levied_hero": null, "events": []}
	clock.advance_in_world_hours(SHIFT_HOURS)
	_sync_citadel_clock()
	var result: Dictionary = _resolve_shift_effects()
	EventBus.day_advanced.emit(clock.day, clock.hour)
	EventBus.state_changed.emit()
	result["ok"] = true
	return result


# ============================================================================
#  Recruitment & hero care
# ============================================================================

func pull(banner: String) -> Dictionary:
	if citadel == null or summoner == null:
		return {"ok": false, "reason": "No game in progress.", "hero": null}
	if banner != "normal" and banner != "advanced":
		return {"ok": false, "reason": "Unknown banner: %s" % banner, "hero": null}
	if citadel.living_count() >= citadel.housing_cap():
		return {"ok": false, "reason": "Barracks full (%d/%d). Upgrade the Rookie Barracks." % [citadel.living_count(), citadel.housing_cap()], "hero": null}
	var cost_gold: int = int(MoebiusSummoner.NORMAL_COST_GOLD) if banner == "normal" else int(MoebiusSummoner.ADVANCED_COST_GOLD)
	var cost_gems: int = int(MoebiusSummoner.NORMAL_COST_GEMS) if banner == "normal" else int(MoebiusSummoner.ADVANCED_COST_GEMS)
	if citadel.gold < cost_gold:
		return {"ok": false, "reason": "A Normal summon costs %d gold." % cost_gold, "hero": null}
	if citadel.gems < cost_gems:
		return {"ok": false, "reason": "An Advanced summon costs %d gems." % cost_gems, "hero": null}
	var res: Dictionary = summoner.pull(banner, false)
	if not bool(res.get("ok", false)):
		return {"ok": false, "reason": str(res.get("reason", "The summon fails.")), "hero": null}
	var hero: HeroData = res.get("hero") as HeroData
	if hero == null:
		return {"ok": false, "reason": str(res.get("reason", "The summon fails.")), "hero": null}
	var charged_gold: int = int(res.get("cost_gold", cost_gold))
	var charged_gems: int = int(res.get("cost_gems", cost_gems))
	if charged_gold == 0 and charged_gems == 0 and not bool(res.get("free", false)):
		# Summoner may report zero costs when it priced the pull itself; fall back to banner price.
		if banner == "normal":
			charged_gold = cost_gold
		else:
			charged_gems = cost_gems
	if not citadel.add_hero(hero):
		return {"ok": false, "reason": "Barracks full.", "hero": null}
	citadel.gold = maxi(0, citadel.gold - charged_gold)
	citadel.gems = maxi(0, citadel.gems - charged_gems)
	SocialBondManager.link_bonds(citadel)
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "hero": hero, "cost_gold": charged_gold, "cost_gems": charged_gems}


func _require_hero(hero_id: String) -> HeroData:
	if citadel == null:
		return null
	var hero: HeroData = citadel.get_hero(hero_id)
	if hero == null or not hero.alive:
		return null
	return hero


func assign_hero_to_station(hero_id: String, station: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	return citadel.assign_station(hero_id, station)


func set_hero_terrace(hero_id: String, terrace: int) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	return citadel.set_terrace(hero_id, terrace)


func gift_hero(hero_id: String, gift_id: String) -> Dictionary:
	var hero: HeroData = _require_hero(hero_id)
	if hero == null:
		return {"ok": false, "reason": "No such living hero."}
	if not GIFTS.has(gift_id):
		return {"ok": false, "reason": "Unknown gift: %s" % gift_id}
	var def: Dictionary = GIFTS[gift_id] as Dictionary
	var cost: int = int(def.get("cost", 0))
	var currency: String = str(def.get("currency", "gold"))
	if currency == "gems":
		if citadel.gems < cost:
			return {"ok": false, "reason": "That gift costs %d gems." % cost}
		citadel.gems -= cost
	else:
		if citadel.gold < cost:
			return {"ok": false, "reason": "That gift costs %d gold." % cost}
		citadel.gold -= cost
	var pavilion_level: int = maxi(0, citadel.facility_level("gifting_pavilion"))
	var mult: float = 1.0 + GIFT_LOYALTY_PER_PAVILION_LEVEL * float(pavilion_level)
	var loyalty_gain: float = round(float(def.get("loyalty", 0.0)) * mult)
	var stress_relief: float = float(def.get("stress", 0.0))
	hero.loyalty = clampf(hero.loyalty + loyalty_gain, 0.0, 100.0)
	hero.stress = clampf(hero.stress - stress_relief, 0.0, 100.0)
	EventBus.state_changed.emit()
	return {
		"ok": true,
		"reason": "",
		"gift": str(def.get("name", gift_id)),
		"loyalty_gain": loyalty_gain,
		"stress_relief": stress_relief,
		"hero_id": hero.hero_id,
	}


func comfort_hero(hero_id: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	return SocialBondManager.comfort(citadel, hero_id)


func seal_pact(hero_id: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	return SocialBondManager.seal_pact(citadel, hero_id)


func spar_hero(hero_id: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	return SocialBondManager.spar(citadel, hero_id)


func heal_hero(hero_id: String) -> Dictionary:
	var hero: HeroData = _require_hero(hero_id)
	if hero == null:
		return {"ok": false, "reason": "No such living hero."}
	if hero.persistent_injuries.is_empty():
		return {"ok": false, "reason": "No injuries to treat."}
	if citadel.gold < HEAL_COST_GOLD:
		return {"ok": false, "reason": "Treatment costs %d gold." % HEAL_COST_GOLD}
	citadel.gold -= HEAL_COST_GOLD
	LobbyUtilityAI.treat_one(hero)
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "gold": HEAL_COST_GOLD, "injuries_left": hero.persistent_injuries.size()}


func get_relation_summary() -> Dictionary:
	var relations: Array[Dictionary] = SocialBondManager.get_relations(citadel) if citadel != null else []
	var bonds: Array[Dictionary] = []
	var feuds: Array[Dictionary] = []
	for rel in relations:
		if str(rel.get("kind", "")) == "feud":
			feuds.append(rel)
		else:
			bonds.append(rel)
	return {"bonds": bonds, "feuds": feuds, "bond_count": bonds.size(), "feud_count": feuds.size(), "relations": relations}


# ============================================================================
#  Altar & facilities
# ============================================================================

func fuse_stones() -> Dictionary:
	if citadel == null:
		return {"ok": false, "success": false, "reason": "No game in progress.", "chance": 0.0}
	var altar_level: int = citadel.facility_level("composition_altar")
	if altar_level < 1:
		return {"ok": false, "success": false, "reason": "Build the Composition Altar first.", "chance": 0.0}
	for stone in ["lower_fire_stone", "lower_water_stone", "lower_wind_stone"]:
		if int(citadel.materials.get(stone, 0)) < 1:
			return {"ok": false, "success": false, "reason": "The altar needs one Lower Fire, Water and Wind Stone.", "chance": 0.0}
	if citadel.gold < ALTAR_GOLD_COST:
		return {"ok": false, "success": false, "reason": "The ritual costs %d gold." % ALTAR_GOLD_COST, "chance": 0.0}
	var best_alchemist_int: float = 0.0
	for hero in citadel.roster:
		if hero != null and hero.alive and hero.station == "alchemy":
			best_alchemist_int = maxf(best_alchemist_int, hero.intelligence)
	var chance: float = ALTAR_BASE_RATE + ALTAR_RATE_PER_LEVEL * float(altar_level - 1) + ALTAR_RATE_PER_INT * maxf(0.0, best_alchemist_int - float(ALTAR_INT_THRESHOLD))
	chance = clampf(chance, 0.0, ALTAR_MAX_CHANCE)
	citadel.gold -= ALTAR_GOLD_COST
	for stone in ["lower_fire_stone", "lower_water_stone", "lower_wind_stone"]:
		citadel.materials[stone] = int(citadel.materials.get(stone, 0)) - 1
	var stream: DeterministicStream = SeedManager.get_stream("ALTAR", citadel.day * 100 + citadel.synthesis_count + 1)
	var success: bool = stream.chance(chance)
	if success:
		citadel.attribute_stones += 1
		citadel.materials["lower_attribute_stone"] = int(citadel.materials.get("lower_attribute_stone", 0)) + 1
	EventBus.state_changed.emit()
	return {
		"ok": true,
		"success": success,
		"reason": "The altar fuses an Attribute Stone." if success else "The stones shatter into slag.",
		"chance": chance,
	}


func upgrade_facility(facility_id: String) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress.", "cost": 0, "level": 0}
	return citadel.upgrade_facility(facility_id)


# ============================================================================
#  Synthesis
# ============================================================================

func forecast_synthesis(host_id: String, fodder_ids: Array) -> Dictionary:
	if citadel == null:
		return SynthesisEngine.forecast(null, host_id, fodder_ids)
	return SynthesisEngine.forecast(citadel, host_id, fodder_ids)


func commit_synthesis(host_id: String, fodder_ids: Array) -> Dictionary:
	if citadel == null:
		return {"ok": false, "reason": "No game in progress.", "summary": "", "host": null, "fodder_ids": [], "new_skill": ""}
	var res: Dictionary = SynthesisEngine.commit(citadel, host_id, fodder_ids)
	if bool(res.get("ok", false)):
		EventBus.state_changed.emit()
	return res


# ============================================================================
#  Promotion Chamber
# ============================================================================

func start_promotion(hero_id: String) -> Dictionary:
	if trial == null or citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	if trial.active and not trial.resolved:
		return {"ok": false, "reason": "A trial is already in progress."}
	if trial.active and trial.resolved:
		trial.close()
	citadel.current_expedition_is_boss = false
	var res: Dictionary = trial.start(citadel, hero_id)
	if bool(res.get("ok", false)):
		_promo_death_handled = false
		EventBus.state_changed.emit()
	return res


func tick_promotion(real_dt: float) -> Dictionary:
	if trial == null:
		return {}
	var snap: Dictionary = trial.tick(citadel, archive, real_dt)
	if bool(snap.get("resolved", false)) and not _promo_death_handled:
		_promo_death_handled = true
		if bool(snap.get("death", false)) and trial._resolved_hero != null and citadel != null:
			SocialBondManager.on_hero_died(citadel, trial._resolved_hero, false)
		EventBus.state_changed.emit()
	return snap


func get_promotion_snapshot() -> Dictionary:
	if trial == null:
		return {}
	return trial.get_snapshot()


func close_promotion() -> void:
	if trial == null:
		return
	trial.close()
	EventBus.state_changed.emit()


# ============================================================================
#  Smithy
# ============================================================================

func start_forge(hero_id: String) -> Dictionary:
	if forge == null or citadel == null:
		return {"ok": false, "reason": "No game in progress."}
	return forge.start(citadel, hero_id)


func forge_strike(position: float) -> Dictionary:
	if forge == null:
		return {"ok": false, "reason": "No game in progress.", "accuracy": 0.0, "strikes": []}
	return forge.strike(position)


func forge_commit() -> Dictionary:
	if forge == null or citadel == null:
		return {"ok": false, "reason": "No game in progress.", "quality": 0.0, "hero_name": "", "weapon": ""}
	return forge.commit(citadel)


func get_forge_active() -> bool:
	return forge != null and forge.active


# ============================================================================
#  Memorial Archive
# ============================================================================

func enshrine_relic(relic_id: String) -> Dictionary:
	if archive == null or citadel == null:
		return {"ok": false, "reason": "No game in progress.", "relic": {}}
	return archive.enshrine(citadel, relic_id)


# ============================================================================
#  Expeditions
# ============================================================================

func _pick_squad(living: Array[HeroData], squad_ids: Array) -> Array[HeroData]:
	var chosen: Array[HeroData] = []
	if squad_ids != null and not squad_ids.is_empty():
		var seen: Dictionary = {}
		for raw_id in squad_ids:
			if chosen.size() >= MAX_SQUAD:
				break
			var hid: String = str(raw_id)
			if seen.has(hid):
				continue
			for hero in living:
				if hero.hero_id == hid:
					seen[hid] = true
					chosen.append(hero)
					break
	if not chosen.is_empty():
		return chosen
	var sorted: Array[HeroData] = living.duplicate()
	sorted.sort_custom(_compare_deploy_priority)
	for i in range(mini(MAX_SQUAD, sorted.size())):
		chosen.append(sorted[i])
	return chosen


static func _compare_deploy_priority(a: HeroData, b: HeroData) -> bool:
	if a.star_rank != b.star_rank:
		return a.star_rank > b.star_rank
	if a.level != b.level:
		return a.level > b.level
	var sa: float = a.strength + a.dexterity + a.intelligence + a.stamina
	var sb: float = b.strength + b.dexterity + b.intelligence + b.stamina
	if not is_equal_approx(sa, sb):
		return sa > sb
	return a.hero_id < b.hero_id


func start_expedition(floor_number: int, squad_ids: Array = []) -> Dictionary:
	if combat == null or citadel == null or tower == null:
		return {"ok": false, "reason": "No game in progress.", "floor": floor_number}
	if combat.active and combat.status == "live":
		return {"ok": false, "reason": "An expedition is already live.", "floor": floor_number}
	if floor_number < 1 or floor_number > 100:
		return {"ok": false, "reason": "Floor %d does not exist." % floor_number, "floor": floor_number}
	if floor_number > citadel.highest_floor + 1:
		return {"ok": false, "reason": "Floor %d is sealed. Clear floor %d first." % [floor_number, floor_number - 1], "floor": floor_number}
	var living: Array[HeroData] = get_roster()
	if living.is_empty():
		return {"ok": false, "reason": "No one left who can deploy.", "floor": floor_number}
	var squad: Array[HeroData] = _pick_squad(living, squad_ids)
	var bp: FloorBlueprint = tower.get_floor(floor_number)
	var res: Dictionary = combat.start_battle(bp, squad, citadel, archive, {"renown": citadel.renown})
	if not bool(res.get("ok", false)):
		return {"ok": false, "reason": str(res.get("reason", "Deployment failed.")), "floor": floor_number}
	last_debrief = {}
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "floor": floor_number, "squad_size": squad.size()}


func tick_combat(real_dt: float) -> Dictionary:
	if combat == null:
		return {}
	combat.tick(real_dt)
	if combat.active:
		# Keep the outer debrief in sync with the live snapshot delegate.
		return combat.get_snapshot()
	if combat.status != "idle" and not combat.debrief.is_empty():
		if last_debrief.is_empty():
			last_debrief = combat.get_debrief().duplicate(true)
			EventBus.state_changed.emit()
		return combat.get_snapshot()
	return {}


func get_combat_snapshot() -> Dictionary:
	if combat == null:
		return {}
	if combat.active or combat.status != "idle":
		return combat.get_snapshot()
	return {}


func get_combat_debrief() -> Dictionary:
	if not last_debrief.is_empty():
		return last_debrief
	if combat != null:
		return combat.get_debrief()
	return {}


## "Return to citadel": returns the debrief, clears the battle + outer debrief.
func finish_expedition() -> Dictionary:
	var out: Dictionary = {}
	if not last_debrief.is_empty():
		out = last_debrief.duplicate(true)
	elif combat != null and not combat.get_debrief().is_empty():
		out = combat.get_debrief().duplicate(true)
	last_debrief = {}
	if combat != null:
		combat.reset()
	EventBus.state_changed.emit()
	return out


func dismiss_debrief() -> Dictionary:
	return finish_expedition()


# --- Combat commands delegated to CombatSimulator ---------------------------

func _no_battle() -> Dictionary:
	return {"ok": false, "reason": "No live expedition.", "refused": false, "tag": ""}


func issue_tactical_arrow(hero_id: String, target_pos: Vector2) -> Dictionary:
	if combat == null or not combat.active:
		return _no_battle()
	return combat.issue_arrow(hero_id, target_pos)


func set_slow_mo(active_flag: bool) -> Dictionary:
	if combat == null or not combat.active:
		return _no_battle()
	return combat.set_slow_mo(active_flag)


func drop_rally_flare(pos: Vector2) -> Dictionary:
	if combat == null or not combat.active:
		return _no_battle()
	return combat.drop_rally_flare(pos)


func emergency_evacuate() -> Dictionary:
	if combat == null or not combat.active:
		return _no_battle()
	return combat.emergency_evacuate()


func use_tonic() -> Dictionary:
	if combat == null or not combat.active:
		return _no_battle()
	return combat.use_tonic()


# ============================================================================
#  Persistence
# ============================================================================

func export_state() -> Dictionary:
	if citadel == null:
		return {}
	var seed_value: int = SeedManager.account_seed if SeedManager.is_initialized else 0
	return {
		"version": SAVE_VERSION,
		"seed": seed_value,
		"seed_str": str(seed_value),
		"difficulty": citadel.difficulty,
		"citadel": citadel.export_state(),
		"summoner": summoner.export_state() if summoner != null else {},
		"archive": archive.export_state() if archive != null else {},
		"clock": clock.export_state() if clock != null else {},
		"trial": trial.export_state() if trial != null else {},
		"forge": forge.export_state() if forge != null else {},
		"combat": combat.export_state() if combat != null else {},
		"last_debrief": last_debrief.duplicate(true),
		"tower_difficulty": tower.difficulty if tower != null else citadel.difficulty,
		"rift_manager_state": rift_manager_state.duplicate(true),
		"promo_death_handled": _promo_death_handled,
	}


func import_state(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var seed_value: int = 0
	if data.has("seed_str"):
		seed_value = int(str(data["seed_str"]))
	else:
		seed_value = int(data.get("seed", 0))
	var diff: String = str(data.get("difficulty", "Standard"))
	if not SeedManager.DIFFICULTIES.has(diff):
		diff = SeedManager.DIFFICULTY_STANDARD
	SeedManager.initialize(seed_value, diff)

	var raw_citadel: Variant = data.get("citadel", {})
	if not (raw_citadel is Dictionary) or (raw_citadel as Dictionary).is_empty():
		return false
	if citadel == null:
		citadel = CitadelState.new()
	if not citadel.import_state(raw_citadel as Dictionary):
		return false

	if tower == null:
		tower = TowerGenerator.new()
	tower.setup(str(data.get("tower_difficulty", diff)))

	if archive == null:
		archive = MemorialArchive.new()
	var raw_archive: Variant = data.get("archive", {})
	archive.import_state(raw_archive as Dictionary if raw_archive is Dictionary else {})

	if clock == null:
		clock = DilationClock.new()
	var raw_clock: Variant = data.get("clock", {})
	clock.import_state(raw_clock as Dictionary if raw_clock is Dictionary else {})
	_sync_citadel_clock()

	if summoner == null:
		summoner = MoebiusSummoner.new()
	if summoner.atlas.is_empty():
		summoner.setup(diff, MultiverseGenerator.generate_atlas(48))
	var raw_summoner: Variant = data.get("summoner", {})
	summoner.import_state(raw_summoner as Dictionary if raw_summoner is Dictionary else {})

	if trial == null:
		trial = PromotionEngine.new()
	var raw_trial: Variant = data.get("trial", {})
	trial.import_state(raw_trial as Dictionary if raw_trial is Dictionary else {})

	if forge == null:
		forge = ForgeEngine.new()
	var raw_forge: Variant = data.get("forge", {})
	forge.import_state(raw_forge as Dictionary if raw_forge is Dictionary else {})

	if combat == null:
		combat = CombatSimulator.new()
	var raw_combat: Variant = data.get("combat", {})
	combat.import_state(raw_combat as Dictionary if raw_combat is Dictionary else {}, citadel, archive)

	var raw_debrief: Variant = data.get("last_debrief", {})
	last_debrief = (raw_debrief as Dictionary).duplicate(true) if raw_debrief is Dictionary else {}
	rift_manager_state = {}
	var raw_rift: Variant = data.get("rift_manager_state", {})
	if raw_rift is Dictionary:
		rift_manager_state = (raw_rift as Dictionary).duplicate(true)
	_promo_death_handled = bool(data.get("promo_death_handled", false))

	GameState.register_controller(self)
	GameState.account_seed = SeedManager.account_seed
	GameState.difficulty = citadel.difficulty
	GameState.is_initialized = true
	EventBus.state_changed.emit()
	return true


func save_game() -> bool:
	if citadel == null:
		return false
	return IronmanSerializer.save_snapshot(save_path, export_state())


func load_game() -> bool:
	var data: Dictionary = IronmanSerializer.load_snapshot(save_path)
	if data.is_empty():
		return false
	return import_state(data)


func has_save() -> bool:
	return IronmanSerializer.has_valid_snapshot(save_path)
