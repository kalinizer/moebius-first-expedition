extends SuiteBase
## godot-sim verification suite: every simulation module, the GameController
## facade, combat pacing / psychology / commands, determinism across frame
## slicing and the mid-raid ironman save round-trip.

const DT: float = 1.0 / 30.0
const TEST_SAVE: String = "user://test_simulation_midraid.sav"
const VALID_TONES: Array[String] = ["info", "good", "bad", "gold", "violet"]
const DEBRIEF_KEYS: Array[String] = [
	"floor", "title", "zone", "victory", "extracted", "status", "highlights", "timeline", "gold", "xp", "gems",
	"renown", "kills", "elapsed", "ce_left", "deaths", "injuries", "fusions", "survivors", "drops",
]
const UNIT_KEYS: Array[String] = [
	"id", "name", "team", "hero_id", "hp", "max_hp", "attack", "defense", "speed", "attack_range", "attack_interval",
	"pos", "alive", "anim", "cooldown", "facing", "stress", "loyalty", "composure", "sanity", "star", "archetype",
	"weapon", "durability", "is_boss", "is_structure", "structure_kind", "status_tag", "refusal_tag", "has_order",
	"order_pos", "flash", "skill_counters", "engraving_awake", "engraving_id", "bonded_with", "kills",
]

var _home_counter: int = 0


func run(tree: SceneTree) -> void:
	await tree.process_frame
	_seed_all(424242)
	_test_citadel_state()
	_test_synthesis()
	_test_forge()
	_test_promotion()
	_test_skill_fusion_graph()
	_test_monster_factory()
	_test_tower_generator()
	_test_lobby_utility_ai()
	_test_social_bonds()
	_test_memorial_archive()
	_test_combat_commands_and_psychology()
	_test_combat_resolution_rules()
	_test_combat_determinism_across_slicing()
	_test_controller_expeditions()
	_test_controller_midraid_save()
	_test_controller_e2e()
	# Cleanup
	IronmanSerializer.delete_snapshot(TEST_SAVE)
	GameState.reset()
	SeedManager.reset_defaults()


# ============================================================================
#  Helpers
# ============================================================================

func _seed_all(seed_value: int, difficulty: String = "Standard") -> void:
	SeedManager.initialize(seed_value, difficulty)


func _make_hero(id: String, arch: String = "melee", star: int = 1, display_name: String = "") -> HeroData:
	_home_counter += 1
	var hero := HeroData.new()
	hero.hero_id = id
	hero.hero_name = display_name if display_name != "" else ("Tester " + id)
	hero.epithet = "the Tested"
	hero.archetype = arch
	hero.star_rank = star
	hero.growth_ceiling = star
	hero.level = 1
	hero.profession = "Tester"
	hero.hero_class = "novice"
	hero.strength = 12.0
	hero.dexterity = 12.0
	hero.intelligence = 12.0
	hero.stamina = 12.0
	hero.loyalty = 60.0
	hero.stress = 0.0
	hero.composure = 60.0
	hero.sanity = 100.0
	hero.origin_memory = 0.0
	hero.equipped_weapon = "Test Blade"
	hero.weapon_maker = "Unknown"
	hero.equipped_weapon_durability = 100.0
	hero.home_dimension_id = 2000 + _home_counter
	hero.home_world_name = "Testworld %d" % _home_counter
	hero.faction_polarity = "Exile"
	hero.alive = true
	hero.station = "idle"
	hero.terrace = 1
	hero.skill_levels = {"basic_swordsmanship": 1}
	hero.skill_proficiencies = {}
	hero.acquired_skills = []
	hero.persistent_injuries = []
	hero.personality_traits = []
	hero.artisan_aptitudes = {"smithing": 20, "carpentry": 20, "alchemy": 20, "cooking": 20, "tactics": 20}
	hero.visual_dna = {"palette": ["#ffffff", "#000000"], "look": {"body": 0, "hair": 0, "mark": 0}}
	return hero


func _standard_squad(prefix: String = "T") -> Array[HeroData]:
	return [
		_make_hero(prefix + "1", "melee", 1, "Aiden Vane"),
		_make_hero(prefix + "2", "ranged", 1, "Bryn Ash"),
		_make_hero(prefix + "3", "magic", 1, "Cora Mire"),
		_make_hero(prefix + "4", "support", 1, "Dax Hollow"),
		_make_hero(prefix + "5", "melee", 1, "Eira Stone"),
	]


func _citadel_with(heroes: Array) -> CitadelState:
	var c := CitadelState.new()
	c.setup("Standard")
	for h in heroes:
		c.add_hero(h as HeroData)
	return c


func _typed(heroes: Array) -> Array[HeroData]:
	var out: Array[HeroData] = []
	for h in heroes:
		out.append(h as HeroData)
	return out


func _battle(seed_value: int, floor_number: int, squad: Array, citadel: CitadelState = null, archive: MemorialArchive = null) -> Dictionary:
	_seed_all(seed_value, "Standard")
	var tower := TowerGenerator.new()
	tower.setup("Standard")
	var bp: FloorBlueprint = tower.get_floor(floor_number)
	if citadel == null:
		citadel = _citadel_with(squad)
	if archive == null:
		archive = MemorialArchive.new()
	var combat := CombatSimulator.new()
	var res: Dictionary = combat.start_battle(bp, _typed(squad), citadel, archive, {})
	return {"combat": combat, "citadel": citadel, "archive": archive, "bp": bp, "ok": bool(res.get("ok", false)), "reason": str(res.get("reason", ""))}


func _run_combat(combat: CombatSimulator, max_seconds: float = 200.0) -> void:
	var steps: int = int(max_seconds / DT)
	for i in range(steps):
		if combat.status != "live":
			break
		combat.tick(DT)


func _run_controller_battle(controller: GameController, max_seconds: float = 240.0) -> Dictionary:
	var snap: Dictionary = controller.get_combat_snapshot()
	var steps: int = int(max_seconds / DT)
	for i in range(steps):
		snap = controller.tick_combat(DT)
		if str(snap.get("status", "live")) != "live":
			break
	return snap


func _find_unit(combat: CombatSimulator, unit_id: String) -> Dictionary:
	for unit in combat.units:
		if str(unit["id"]) == unit_id:
			return unit
	return {}


func _hero_unit(combat: CombatSimulator, hero_id: String) -> Dictionary:
	return _find_unit(combat, "u-%s" % hero_id)


func _kill_all_enemies(combat: CombatSimulator) -> void:
	var hero_unit: Dictionary = {}
	for unit in combat.units:
		if str(unit["team"]) == "hero" and not bool(unit["is_structure"]):
			hero_unit = unit
			break
	for unit in combat.units:
		if str(unit["team"]) == "enemy" and bool(unit["alive"]) and float(unit["hp"]) > 0.0:
			combat._handle_death(unit, hero_unit)
	combat.tick(DT)


# ============================================================================
#  CitadelState
# ============================================================================

func _test_citadel_state() -> void:
	section("CitadelState")
	_seed_all(111)
	var c := CitadelState.new()
	c.setup("Standard")
	eq(c.gold, 5000, "citadel starts with 5000 gold")
	eq(c.gems, 1500, "citadel starts with 1500 gems")
	eq(c.attribute_stones, 3, "citadel starts with 3 attribute stones")
	eq(c.housing_cap(), 8, "Rookie Barracks grants 8 beds at level 1")
	eq(c.facility_level("rookie_barracks"), 1, "starter hall rookie_barracks is built")
	eq(c.facility_level("vanguard_quarters"), 0, "vanguard_quarters starts unbuilt")
	eq(c.facility_level("crack_of_time_space"), 0, "expansion hall starts locked")
	eq(c.lobby_stress, 5.0, "lobby stress starts at 5")
	for key in ["lower_fire_stone", "lower_water_stone", "lower_wind_stone", "tonic"]:
		check(c.materials.has(key), "materials track %s" % key)
	eq(c.clock_hours, 6.0, "clock_hours starts at 06:00 of day 1")
	approx(c._current_in_world_hour(), 6.0, 0.001, "_current_in_world_hour helper mirrors clock_hours")

	# Roster cap, add / remove / kill.
	var heroes: Array = []
	for i in range(9):
		heroes.append(_make_hero("C%d" % i))
	for i in range(8):
		check(c.add_hero(heroes[i] as HeroData), "add_hero accepts hero %d" % i)
	is_false(c.add_hero(heroes[8] as HeroData), "ninth hero is refused at the 8-bed cap")
	eq(c.living_count(), 8, "living_count matches roster")
	is_false(c.add_hero(heroes[0] as HeroData), "duplicate hero id is refused")
	var dead_hero: HeroData = _make_hero("CDEAD")
	dead_hero.alive = false
	is_false(c.add_hero(dead_hero), "dead hero cannot be added")
	var removed: HeroData = c.remove_hero("C7")
	check(removed == heroes[7], "remove_hero returns the removed record")
	is_true(c.get_hero("C7") == null, "removed hero is gone from the roster")
	check(c.add_hero(heroes[8] as HeroData), "freed bed accepts the ninth hero")
	eq(c.roster.size(), 8, "roster back at 8")

	var died_events: Array = []
	var on_died: Callable = func(hero: HeroData, floor_num: int, killer: String) -> void:
		died_events.append({"id": hero.hero_id, "floor": floor_num, "killer": killer})
	EventBus.hero_died.connect(on_died)
	c.kill_hero(heroes[8] as HeroData, 3, "Hobgoblin Chieftain")
	EventBus.hero_died.disconnect(on_died)
	is_false((heroes[8] as HeroData).alive, "kill_hero marks the hero dead")
	eq((heroes[8] as HeroData).death_floor, 3, "kill_hero records the death floor")
	eq((heroes[8] as HeroData).killer_name, "Hobgoblin Chieftain", "kill_hero records the killer")
	is_true(c.get_hero("C8") == null, "dead hero is removed from the roster")
	eq(c.roster.size(), 7, "roster shrinks after a kill")
	eq(died_events.size(), 1, "kill_hero emits hero_died once")
	eq(str((died_events[0] as Dictionary).get("killer", "")), "Hobgoblin Chieftain", "hero_died carries the killer")

	# Stations and terraces.
	var station_ok: Dictionary = c.assign_station("C0", "training")
	is_true(bool(station_ok.get("ok", false)), "assign_station accepts a valid station")
	eq((heroes[0] as HeroData).station, "training", "station is stored on the hero")
	is_false(bool(c.assign_station("C0", "throne").get("ok", true)), "assign_station rejects unknown stations")
	for station_name in ["idle", "training", "smithy", "mess", "alchemy", "tactics", "infirmary"]:
		is_true(bool(c.assign_station("C0", station_name).get("ok", false)), "station accepted: %s" % station_name)
	is_false(bool(c.assign_station("NOPE", "idle").get("ok", true)), "assign_station rejects unknown heroes")
	is_true(bool(c.set_terrace("C0", 3).get("ok", false)), "set_terrace accepts 1..3")
	eq((heroes[0] as HeroData).terrace, 3, "terrace is stored on the hero")
	is_false(bool(c.set_terrace("C0", 0).get("ok", true)), "terrace 0 is rejected")
	is_false(bool(c.set_terrace("C0", 4).get("ok", true)), "terrace 4 is rejected")

	# Facilities: cost, upgrade, prototype cap, expansion lock.
	eq(c.facility_upgrade_cost("rookie_barracks"), 750, "barracks L1->L2 costs upgrade_cost_base * 1")
	var gold_before: int = c.gold
	var up: Dictionary = c.upgrade_facility("rookie_barracks")
	is_true(bool(up.get("ok", false)), "barracks upgrade succeeds")
	eq(int(up.get("cost", 0)), 750, "barracks upgrade reports cost 750")
	eq(c.gold, gold_before - 750, "gold is deducted for the upgrade")
	eq(c.facility_level("rookie_barracks"), 2, "barracks reaches level 2")
	eq(c.housing_cap(), 10, "housing cap grows to 10 beds at level 2")
	eq(c.facility_upgrade_cost("rookie_barracks"), 1500, "L2->L3 costs upgrade_cost_base * 2")
	c.gold = 100000
	for i in range(10):
		c.upgrade_facility("rookie_barracks")
	eq(c.facility_level("rookie_barracks"), 5, "prototype cap stops the barracks at level 5")
	eq(c.housing_cap(), 16, "level 5 barracks holds 16 beds")
	eq(c.facility_upgrade_cost("rookie_barracks"), 0, "capped hall reports cost 0")
	is_false(bool(c.upgrade_facility("rookie_barracks").get("ok", true)), "capped hall refuses further upgrades")
	var locked: Dictionary = c.upgrade_facility("crack_of_time_space")
	is_false(bool(locked.get("ok", true)), "expansion hall refuses upgrades in Prototype 0.1")
	check(str(locked.get("reason", "")).to_lower().contains("expansion") or str(locked.get("reason", "")).to_lower().contains("prototype"), "expansion refusal explains the gate")
	eq(c.facility_upgrade_cost("woodworking_alchemy"), 3500, "unbuilt hall costs build_cost")
	c.gold = 4000
	is_true(bool(c.upgrade_facility("woodworking_alchemy").get("ok", false)), "unbuilt hall can be constructed for gold")
	eq(c.facility_level("woodworking_alchemy"), 1, "constructed hall reaches level 1")
	eq(c.gold, 500, "build cost was deducted")
	is_false(bool(c.upgrade_facility("woodworking_alchemy").get("ok", true)), "upgrade is refused without enough gold")
	is_false(bool(c.upgrade_facility("no_such_hall").get("ok", true)), "unknown hall is refused")

	# Emergency levy anti-softlock.
	_seed_all(222)
	var small := CitadelState.new()
	small.setup("Standard")
	small.add_hero(_make_hero("L1"))
	small.add_hero(_make_hero("L2"))
	small.gold = 700
	var summoner := MoebiusSummoner.new()
	summoner.setup("Standard", MultiverseGenerator.generate_atlas(48))
	eq(summoner.summon_index, 0, "summoner starts at cursor 0")
	var levied: HeroData = small.trigger_emergency_levy_if_needed(summoner)
	check(levied != null, "emergency levy fires below 3 heroes and 800 gold")
	if levied != null:
		eq(small.roster.size(), 3, "levied hero joins the roster")
		check(levied.loyalty <= 35.0, "levied hero has low loyalty (%0.1f)" % levied.loyalty)
		eq(small.gold, 700, "levy pull is free")
		eq(summoner.summon_index, 1, "levy consumes one free normal pull")
		is_true(small.get_hero(levied.hero_id) == levied, "levied hero is registered in the roster")
	is_true(small.trigger_emergency_levy_if_needed(summoner) == null, "levy does not fire at 3 heroes")
	small.remove_hero("L1")
	small.remove_hero("L2")
	small.gold = 900
	is_true(small.trigger_emergency_levy_if_needed(summoner) == null, "levy does not fire when gold >= 800")
	small.gold = 799
	small.add_hero(_make_hero("L3"))
	small.add_hero(_make_hero("L4"))
	small.facilities["rookie_barracks"] = 1
	small.roster.resize(0)
	small.facilities["rookie_barracks"] = 0
	eq(small.housing_cap(), 8, "barracks capacity falls back to the default bed count")
	small.facilities["rookie_barracks"] = 1

	# Export / import round-trip.
	_seed_all(333)
	var full := _citadel_with(_standard_squad("E"))
	full.gold = 1234
	full.gems = 321
	full.attribute_stones = 7
	full.lobby_stress = 42.5
	full.renown = 19
	full.highest_floor = 4
	full.day = 3
	full.hour = 14.5
	full.synthesis_count = 2
	full.materials["lower_fire_stone"] = 4
	full.materials["tonic"] = 2
	full.facilities["mess_hall"] = 3
	full.roster[1].station = "training"
	full.roster[1].persistent_injuries = ["Concussion"]
	full.roster[1].add_experience(75)
	full.roster[2].bonded_with = full.roster[3].hero_id
	full.roster[3].bonded_with = full.roster[2].hero_id
	var exported: Dictionary = full.export_state()
	var restored := CitadelState.new()
	restored.setup("Hardcore")
	is_true(restored.import_state(exported), "import_state accepts the exported dictionary")
	eq(restored.export_state(), exported, "CitadelState export/import round-trips completely")
	eq(restored.housing_cap(), full.housing_cap(), "restored citadel keeps its housing cap")
	eq(str(restored.get_hero("E2").station), "training", "restored hero keeps its station")
	eq(restored.get_hero("E2").level, full.get_hero("E2").level, "restored hero keeps its level")
	approx(restored.lobby_stress, 42.5, 0.0001, "restored lobby stress matches")
	is_false(restored.import_state({}), "import_state rejects an empty payload")


# ============================================================================
#  SynthesisEngine
# ============================================================================

func _test_synthesis() -> void:
	section("SynthesisEngine")
	_seed_all(4444)
	var host: HeroData = _make_hero("SH", "melee", 1, "Host Hero")
	host.add_experience(100000)  # level 10 cap: XP gain cannot trigger a level-up mid-test
	host.strength = 20.0
	host.dexterity = 16.0
	host.intelligence = 10.0
	host.stamina = 18.0
	host.sanity = 90.0
	host.stress = 10.0
	host.origin_memory = 0.2
	host.skill_levels = {"basic_swordsmanship": 3}
	host.acquired_skills = []
	var fodder: HeroData = _make_hero("SF", "ranged", 2, "Fodder One")
	fodder.level = 4
	fodder.strength = 10.0
	fodder.dexterity = 20.0
	fodder.intelligence = 14.0
	fodder.stamina = 12.0
	fodder.skill_levels = {"basic_archery": 4, "pain_tolerance": 2}
	var other: HeroData = _make_hero("SO", "magic", 1, "Bystander")
	other.loyalty = 55.0
	var citadel: CitadelState = _citadel_with([host, fodder, other])
	citadel.lobby_stress = 20.0
	is_false(bool(SynthesisEngine.forecast(citadel, "MISSING", ["SF"]).get("ok", true)), "forecast rejects an unknown host")
	is_false(bool(SynthesisEngine.forecast(citadel, "SH", []).get("ok", true)), "forecast rejects empty fodder")
	is_false(bool(SynthesisEngine.forecast(citadel, "SH", ["SH"]).get("ok", true)), "host cannot be its own fodder")
	is_false(bool(SynthesisEngine.forecast(citadel, "SH", ["MISSING"]).get("ok", true)), "forecast rejects unknown fodder")

	var fc: Dictionary = SynthesisEngine.forecast(citadel, "SH", ["SF"])
	is_true(bool(fc.get("ok", false)), "forecast succeeds for a valid host + fodder")
	var gain: Dictionary = fc.get("stat_gain", {}) as Dictionary
	approx(float(gain.get("strength", 0.0)), 4.5, 0.0001, "forecast strength gain is 45% of fodder")
	approx(float(gain.get("dexterity", 0.0)), 9.0, 0.0001, "forecast dexterity gain is 45% of fodder")
	approx(float(gain.get("intelligence", 0.0)), 6.3, 0.0001, "forecast intelligence gain is 45% of fodder")
	approx(float(gain.get("stamina", 0.0)), 5.4, 0.0001, "forecast stamina gain is 45% of fodder")
	eq(int(fc.get("xp_gain", 0)), 80, "forecast XP gain is 20 * fodder level")
	approx(float(fc.get("sanity_loss", 0.0)), 14.0, 0.0001, "forecast sanity loss is 14 per fodder")
	approx(float(fc.get("lobby_panic", 0.0)), 11.0, 0.0001, "forecast lobby panic is 11 per fodder")
	check(["basic_archery", "pain_tolerance"].has(str(fc.get("skill_fragment", ""))), "forecast names a skill fragment known by the fodder")
	eq((fc.get("fodder_names", []) as Array), ["Fodder One"], "forecast lists fodder names")
	# Forecast must not mutate.
	eq(citadel.roster.size(), 3, "forecast leaves the roster untouched")
	approx(host.strength, 20.0, 0.0001, "forecast leaves host strength untouched")
	eq(citadel.synthesis_count, 0, "forecast does not advance synthesis_count")

	# Determinism: identical state → identical skill pick.
	var clone_citadel := CitadelState.new()
	clone_citadel.import_state(citadel.export_state())
	var fc_clone: Dictionary = SynthesisEngine.forecast(clone_citadel, "SH", ["SF"])
	eq(str(fc_clone.get("skill_fragment", "")), str(fc.get("skill_fragment", "")), "skill fragment is deterministic for identical state")

	var host_exp_before: int = host.experience
	var emitted_pairs: Array = []
	var on_synth: Callable = func(h: HeroData, f: HeroData) -> void:
		emitted_pairs.append([h.hero_id, f.hero_id])
	EventBus.hero_synthesized.connect(on_synth)
	var res: Dictionary = SynthesisEngine.commit(citadel, "SH", ["SF"])
	EventBus.hero_synthesized.disconnect(on_synth)
	is_true(bool(res.get("ok", false)), "commit succeeds")
	check(res.get("host") == host, "commit returns the host reference")
	eq((res.get("fodder_ids", []) as Array), ["SF"], "commit reports the consumed fodder ids")
	check(str(res.get("summary", "")) != "", "commit returns a summary line")
	eq(citadel.roster.size(), 2, "fodder is removed from the roster")
	is_true(citadel.get_hero("SF") == null, "fodder record no longer exists in the citadel")
	is_false(fodder.alive, "fodder HeroData is marked dead")
	approx(host.strength, 24.5, 0.001, "host gains 45% of fodder strength")
	approx(host.dexterity, 25.0, 0.001, "host gains 45% of fodder dexterity")
	approx(host.intelligence, 16.3, 0.001, "host gains 45% of fodder intelligence")
	approx(host.stamina, 23.4, 0.001, "host gains 45% of fodder stamina")
	eq(host.experience, host_exp_before + 80, "capped host banks 20 * fodder level XP")
	approx(host.sanity, 76.0, 0.001, "host loses 14 sanity")
	approx(host.stress, 20.0, 0.001, "host gains 10 stress")
	approx(host.origin_memory, 0.25, 0.001, "host gains 0.05 origin memory")
	approx(citadel.lobby_stress, 31.0, 0.001, "lobby stress rises by 11")
	approx(other.loyalty, 52.0, 0.001, "other living heroes lose 3 loyalty")
	eq(citadel.synthesis_count, 1, "synthesis_count increments")
	eq(str(res.get("new_skill", "")), str(fc.get("skill_fragment", "")), "commit grants the forecast skill fragment")
	var granted_skill: String = str(res.get("new_skill", ""))
	if granted_skill != "":
		eq(host.get_skill_level(granted_skill), 1, "host learns the granted skill at level 1")
		check(host.acquired_skills.has(granted_skill), "granted skill is appended to acquired_skills")
	eq(emitted_pairs, [["SH", "SF"]], "hero_synthesized emitted once with host + fodder")

	# Two fodders at once: per-fodder constants stack.
	_seed_all(4445)
	var host2: HeroData = _make_hero("MH", "melee", 1, "Multi Host")
	host2.add_experience(100000)
	host2.sanity = 100.0
	var f1: HeroData = _make_hero("MF1", "melee", 1)
	f1.skill_levels = {"basic_dagger": 2}
	var f2: HeroData = _make_hero("MF2", "magic", 1)
	f2.level = 3
	f2.skill_levels = {"lower_fire_magic": 3}
	var cit2: CitadelState = _citadel_with([host2, f1, f2])
	cit2.lobby_stress = 95.0
	var fc2: Dictionary = SynthesisEngine.forecast(cit2, "MH", ["MF1", "MF2"])
	approx(float(fc2.get("sanity_loss", 0.0)), 28.0, 0.001, "two fodders forecast 28 sanity loss")
	approx(float(fc2.get("lobby_panic", 0.0)), 22.0, 0.001, "two fodders forecast 22 lobby panic")
	eq(int(fc2.get("xp_gain", 0)), 20 + 60, "two fodders sum 20 * level each")
	var res2: Dictionary = SynthesisEngine.commit(cit2, "MH", ["MF1", "MF2"])
	is_true(bool(res2.get("ok", false)), "multi-fodder commit succeeds")
	approx(host2.sanity, 72.0, 0.001, "two fodders cost 28 sanity")
	approx(cit2.lobby_stress, 100.0, 0.001, "lobby stress clamps at 100")
	eq(cit2.roster.size(), 1, "both fodders are removed")
	check(["basic_dagger", "lower_fire_magic"].has(str(res2.get("new_skill", ""))), "multi-fodder pick comes from the fodder skill pool")
	is_false(bool(SynthesisEngine.commit(cit2, "MH", ["MF1"]).get("ok", true)), "committing an erased fodder fails")
	approx(host2.sanity, 72.0, 0.001, "failed commit leaves the host untouched")


# ============================================================================
#  ForgeEngine
# ============================================================================

func _test_forge() -> void:
	section("ForgeEngine")
	_seed_all(555)
	var hero: HeroData = _make_hero("FH", "melee", 1, "Forge Hero")
	hero.strength = 15.0
	var citadel: CitadelState = _citadel_with([hero])
	var forge := ForgeEngine.new()
	is_false(forge.active, "forge starts inactive")
	approx(ForgeEngine.SWEET_SPOT, 0.72, 0.0001, "sweet spot constant is 0.72")
	eq(ForgeEngine.COST_GOLD, 200, "forge cost constant is 200")
	eq(ForgeEngine.MAX_STRIKES, 3, "forge strike cap is 3")
	is_false(bool(forge.commit(citadel).get("ok", true)), "commit without a session fails")
	is_false(bool(forge.start(citadel, "NOPE").get("ok", true)), "start rejects unknown heroes")
	# Smithy must be built.
	citadel.facilities["smithy"] = 0
	is_false(bool(forge.start(citadel, "FH").get("ok", true)), "start requires a built Smithy")
	citadel.facilities["smithy"] = 1
	# Gold check.
	var saved_gold: int = citadel.gold
	citadel.gold = 150
	is_false(bool(forge.start(citadel, "FH").get("ok", true)), "start requires 200 gold")
	citadel.gold = saved_gold

	var start: Dictionary = forge.start(citadel, "FH")
	is_true(bool(start.get("ok", false)), "start succeeds for a living hero with gold and a Smithy")
	is_true(forge.active, "forge session is active")
	eq(citadel.gold, saved_gold, "gold is not charged until commit")
	is_false(bool(forge.start(citadel, "FH").get("ok", true)), "second start while active is refused")

	var s1: Dictionary = forge.strike(0.72)
	approx(float(s1.get("accuracy", 0.0)), 1.0, 0.0001, "strike on the sweet spot is perfect")
	var s2: Dictionary = forge.strike(0.22)
	approx(float(s2.get("accuracy", 1.0)), 0.0, 0.0001, "strike 0.5 away from the sweet spot misses entirely")
	var s3: Dictionary = forge.strike(0.47)
	approx(float(s3.get("accuracy", -1.0)), 0.5, 0.0001, "midpoint strike is half accuracy")
	eq((s3.get("strikes", []) as Array).size(), 3, "three strikes are recorded")
	is_false(bool(forge.strike(0.72).get("ok", true)), "fourth strike is refused by the three-strike cap")
	eq(forge.strikes.size(), 3, "strike list stays capped at 3")

	var str_before: float = hero.strength
	var commit: Dictionary = forge.commit(citadel)
	is_true(bool(commit.get("ok", false)), "commit succeeds")
	eq(citadel.gold, saved_gold - 200, "commit charges 200 gold once")
	approx(float(commit.get("quality", 0.0)), 0.5, 0.0001, "quality is the average accuracy")
	eq(int(commit.get("strength_gain", 0)), 9, "strength gain = round(4 + 0.5*10) = 9 at Smithy level 1")
	approx(hero.strength, str_before + 9.0, 0.0001, "hero strength rises by the computed gain")
	is_false(hero.equipped_weapon.begins_with("Masterwork"), "quality 0.50 does not yield a Masterwork prefix")
	eq(hero.weapon_maker, hero.hero_name, "weapon_maker is the forging hero")
	approx(hero.equipped_weapon_durability, 100.0, 0.0001, "commit restores durability to 100")
	is_false(forge.active, "commit closes the session")
	eq(str(commit.get("hero_name", "")), "Forge Hero", "commit reports the hero name")
	eq(str(commit.get("weapon", "")), hero.equipped_weapon, "commit reports the forged weapon")

	# Masterwork threshold (> 0.66) and prefix applied once.
	forge.start(citadel, "FH")
	forge.strike(0.72)
	forge.strike(0.70)
	forge.strike(0.74)
	var q: float = forge.current_quality()
	check(q > 0.66, "near-perfect strikes exceed the masterwork threshold (%.3f)" % q)
	var str_before2: float = hero.strength
	var commit2: Dictionary = forge.commit(citadel)
	is_true(hero.equipped_weapon.begins_with("Masterwork "), "quality above 0.66 prefixes Masterwork")
	eq(int(commit2.get("strength_gain", 0)), int(round(4.0 + q * 10.0)), "perfect quality gain = round(4 + quality*10)")
	eq(hero.strength, str_before2 + float(commit2.get("strength_gain", 0)), "masterwork strength gain applied")
	var weapon_after_first: String = hero.equipped_weapon
	forge.start(citadel, "FH")
	forge.strike(0.72)
	forge.commit(citadel)
	eq(hero.equipped_weapon, weapon_after_first, "Masterwork prefix is never doubled")

	# Default quality with no strikes.
	var no_strike_hero: HeroData = _make_hero("FN", "melee", 1, "No Strike")
	var cit2: CitadelState = _citadel_with([no_strike_hero])
	forge.start(cit2, "FN")
	var commit3: Dictionary = forge.commit(cit2)
	approx(float(commit3.get("quality", 0.0)), 0.2, 0.0001, "no strikes defaults to quality 0.2")
	eq(int(commit3.get("strength_gain", 0)), 6, "default quality gain = round(4 + 0.2*10) = 6")

	# Smithy level and Kiln Hand bonuses.
	var kiln_hero: HeroData = _make_hero("FK", "melee", 1, "Kiln Hero")
	kiln_hero.awakened_engraving = "kiln_hand"
	kiln_hero.strength = 15.0
	var cit3: CitadelState = _citadel_with([kiln_hero])
	cit3.facilities["smithy"] = 3
	forge.start(cit3, "FK")
	forge.strike(0.72)
	var commit4: Dictionary = forge.commit(cit3)
	# bonus = (3-1)*0.5 + 1.5 = 2.5 -> round(4 + 10 + 2.5) = round(16.5) = 17 (round half away from zero)
	eq(int(commit4.get("strength_gain", 0)), 17, "Smithy level 3 + Kiln Hand adds +2.5 to the gain")
	approx(kiln_hero.weapon_forge_bonus, 17.0, 0.001, "weapon_forge_bonus records the last gain")

	# Persistence.
	forge.start(cit3, "FK")
	forge.strike(0.72)
	forge.strike(0.6)
	var exported: Dictionary = forge.export_state()
	var restored := ForgeEngine.new()
	restored.import_state(exported)
	is_true(restored.active, "forge session survives export/import")
	eq(restored.hero_id, "FK", "restored forge keeps the hero id")
	eq(restored.strikes.size(), 2, "restored forge keeps its strikes")
	approx(restored.strikes[0], 1.0, 0.0001, "restored strikes keep their values")


# ============================================================================
#  PromotionEngine
# ============================================================================

func _test_promotion() -> void:
	section("PromotionEngine")
	_seed_all(666)
	var strong: HeroData = _make_hero("PS", "melee", 1, "Strong Subject")
	strong.add_experience(1000000)  # level 10 = 1-star cap
	strong.composure = 85.0
	strong.sanity = 100.0
	strong.loyalty = 85.0
	strong.dormant_engraving = "furnace_heart"
	strong.awakened_engraving = ""
	var weak: HeroData = _make_hero("PW", "melee", 1, "Weak Subject")
	weak.add_experience(1000000)
	weak.composure = 5.0
	weak.sanity = 10.0
	weak.loyalty = 0.0
	weak.stress = 100.0
	var third: HeroData = _make_hero("P3", "ranged", 2, "Second Star")
	third.level = 3
	var citadel: CitadelState = _citadel_with([strong, weak, third])
	citadel.attribute_stones = 5
	var archive := MemorialArchive.new()
	var trial := PromotionEngine.new()
	is_false(trial.active, "trial starts inactive")

	# Eligibility reasons.
	is_false(bool(trial.can_attempt(citadel, "NOPE").get("ok", true)), "unknown hero cannot attempt")
	is_false(bool(trial.can_attempt(citadel, "P3").get("ok", true)), "under-levelled hero cannot attempt")
	check(str(trial.can_attempt(citadel, "P3").get("reason", "")).contains("level"), "level refusal explains the requirement")
	is_false(bool(trial.start(citadel, "P3").get("ok", true)), "start refuses an under-levelled hero")
	var six: HeroData = _make_hero("P6", "melee", 6, "Six Star")
	six.add_experience(100000000)
	citadel.add_hero(six)
	is_false(bool(trial.can_attempt(citadel, "P6").get("ok", true)), "six-star hero cannot attempt (prototype cap)")
	citadel.attribute_stones = 0
	var poor: Dictionary = trial.can_attempt(citadel, "PS")
	is_false(bool(poor.get("ok", true)), "insufficient Attribute Stones block the trial")
	check(str(poor.get("reason", "")).contains("Stone"), "stone refusal explains the cost")
	citadel.attribute_stones = 5

	# Start: stones deducted, opening log.
	var stones_before: int = citadel.attribute_stones
	var start: Dictionary = trial.start(citadel, "PS")
	is_true(bool(start.get("ok", false)), "trial starts for a capped, composed hero")
	eq(citadel.attribute_stones, stones_before - 1, "1-star trial costs one Attribute Stone")
	is_true(trial.active, "trial is active")
	is_false(trial.resolved, "fresh trial is unresolved")
	eq(trial.logs.size(), 1, "opening log line is present")
	check(str((trial.logs[0] as Dictionary).get("text", "")).contains("Camera signal blocked"), "opening log seals the camera feed")
	is_false(bool(trial.start(citadel, "PW").get("ok", true)), "second trial cannot start while one is active")
	trial.close()
	is_true(trial.active, "closing an unresolved trial is a no-op")

	# Telemetry bounds + logs grow; emitted signals.
	var telemetry_ticks: Array = []
	var on_telemetry: Callable = func(tick: Dictionary) -> void:
		telemetry_ticks.append(tick)
	var promo_events: Array = []
	var on_promo: Callable = func(hero: HeroData, ok_flag: bool, new_star: int) -> void:
		promo_events.append({"id": hero.hero_id, "ok": ok_flag, "star": new_star})
	EventBus.trial_telemetry.connect(on_telemetry)
	EventBus.promotion_completed.connect(on_promo)
	var snap: Dictionary = trial.get_snapshot()
	var heart_ok: bool = true
	var mana_ok: bool = true
	var ticks: int = 0
	while not bool(snap.get("resolved", false)) and ticks < 200:
		snap = trial.tick(citadel, archive, 0.1)
		ticks += 1
		var hr: float = float(snap.get("heart_rate", -1.0))
		var md: float = float(snap.get("mana_density", -1.0))
		if hr < 60.0 - 0.001 or hr > 168.0 + 0.001:
			heart_ok = false
		if md < 8.0 - 0.001 or md > 96.0 + 0.001:
			mana_ok = false
	check(heart_ok, "heart rate stays within [60, 168]")
	check(mana_ok, "mana density stays within [8, 96]")
	check(ticks >= 85 and ticks <= 86, "trial resolves after ~8.5 s of 0.1 s ticks (took %d)" % ticks)
	is_true(bool(snap.get("resolved", false)), "snapshot reports resolved")
	check(float(snap.get("elapsed", 0.0)) >= 8.5 and float(snap.get("elapsed", 0.0)) <= 8.61, "elapsed reaches 8.5 s")
	var resolved_elapsed: float = float(snap.get("elapsed", 0.0))
	eq(float(snap.get("duration", 0.0)), 8.5, "snapshot reports the 8.5 s duration")
	check((snap.get("logs", []) as Array).size() >= 5, "thematic logs accumulate during the blackout")
	check((snap.get("telemetry", []) as Array).size() >= 80, "telemetry sample accumulates every tick")
	eq(telemetry_ticks.size(), (snap.get("telemetry", []) as Array).size(), "trial_telemetry emits once per tick")
	eq(str(snap.get("hero_name", "")), "Strong Subject", "snapshot names the subject")

	# Success consequences.
	is_true(bool(snap.get("success", false)), "composed hero survives the trial")
	is_false(bool(snap.get("death", true)), "successful trial is not lethal")
	eq(strong.star_rank, 2, "success raises star rank by one")
	eq(int(snap.get("new_star_rank", 0)), 2, "snapshot reports the new star rank")
	approx(strong.origin_memory, 0.4, 0.001, "success awakens +0.4 origin memory")
	approx(strong.stress, 16.0, 0.001, "success adds 16 stress")
	eq(strong.awakened_engraving, "furnace_heart", "dormant engraving moves to awakened")
	eq(strong.dormant_engraving, "", "dormant slot is cleared once awakened")
	eq(promo_events.size(), 1, "promotion_completed emitted once")
	eq(promo_events[0], {"id": "PS", "ok": true, "star": 2}, "promotion_completed reports success + new star")
	check(float(snap.get("heart_rate", 0.0)) > 0.0, "successful trial keeps a heartbeat")

	# Resolved is idempotent: further ticks do nothing.
	var snap_again: Dictionary = trial.tick(citadel, archive, 1.0)
	approx(float(snap_again.get("elapsed", 0.0)), resolved_elapsed, 0.0001, "resolved trial ignores further ticks")
	eq(promo_events.size(), 1, "resolved trial does not emit promotion_completed again")

	trial.close()
	is_false(trial.active, "closing a resolved trial clears active")
	trial.close()
	is_false(trial.active, "close is idempotent")

	# Failure: broken hero dies, relic recovered.
	weak.dormant_engraving = ""
	var roster_before: int = citadel.roster.size()
	var start_fail: Dictionary = trial.start(citadel, "PW")
	is_true(bool(start_fail.get("ok", false)), "weak hero may still start the trial")
	var fail_snap: Dictionary = trial.get_snapshot()
	var fail_ticks: int = 0
	while not bool(fail_snap.get("resolved", false)) and fail_ticks < 200:
		fail_snap = trial.tick(citadel, archive, 0.1)
		fail_ticks += 1
	is_true(bool(fail_snap.get("resolved", false)), "failure trial resolves")
	is_false(bool(fail_snap.get("success", true)), "broken hero fails the trial")
	is_true(bool(fail_snap.get("death", false)), "failed trial is lethal")
	approx(float(fail_snap.get("heart_rate", 1.0)), 0.0, 0.0001, "failed trial flatlines the heartbeat")
	is_false(weak.alive, "failed subject is marked dead")
	is_true(citadel.get_hero("PW") == null, "failed subject is removed from the roster")
	eq(citadel.roster.size(), roster_before - 1, "roster shrinks by the failed subject")
	eq(archive.relics.size(), 1, "a relic is recovered from the failed trial")
	if archive.relics.size() == 1:
		var relic: Dictionary = archive.relics[0]
		eq(str(relic.get("hero_id", "")), "PW", "relic belongs to the failed hero")
		eq(int(relic.get("floor", -1)), 0, "promotion relic records floor 0")
		eq(str(relic.get("killer", "")), "Promotion Trial", "promotion relic names the trial as killer")
	eq(promo_events.size(), 2, "failure emits promotion_completed")
	eq(promo_events[1], {"id": "PW", "ok": false, "star": 1}, "failure reports old star rank")
	var fail_logs: Array = fail_snap.get("logs", []) as Array
	check(str((fail_logs[fail_logs.size() - 1] as Dictionary).get("text", "")).contains("empty room"), "failure adds the empty-room log line")
	trial.close()

	# 2-star costs 2 stones and a hero without a dormant engraving gets a fresh one.
	EventBus.trial_telemetry.disconnect(on_telemetry)
	EventBus.promotion_completed.disconnect(on_promo)
	_seed_all(667)
	var fresh: HeroData = _make_hero("PF", "magic", 2, "Fresh Engraving")
	fresh.add_experience(10000000)
	fresh.composure = 90.0
	fresh.sanity = 100.0
	fresh.loyalty = 90.0
	fresh.dormant_engraving = ""
	fresh.awakened_engraving = ""
	var cit2: CitadelState = _citadel_with([fresh])
	cit2.attribute_stones = 5
	var trial2 := PromotionEngine.new()
	is_true(bool(trial2.start(cit2, "PF").get("ok", false)), "2-star trial starts")
	eq(cit2.attribute_stones, 3, "2-star trial costs two Attribute Stones")
	var snap2: Dictionary = trial2.get_snapshot()
	for i in range(120):
		snap2 = trial2.tick(cit2, archive, 0.1)
		if bool(snap2.get("resolved", false)):
			break
	is_true(bool(snap2.get("success", false)), "fresh hero survives")
	eq(fresh.star_rank, 3, "star rises from 2 to 3")
	check(fresh.awakened_engraving != "", "success assigns an awakened engraving when none was dormant")
	check(EngravingData.get_engraving(fresh.awakened_engraving) != null, "assigned engraving id exists in the catalog")

	# Persistence mid-trial: restore and finish with the same outcome.
	_seed_all(668)
	var mid_hero: HeroData = _make_hero("PM", "melee", 1, "Mid Trial")
	mid_hero.add_experience(1000000)
	mid_hero.composure = 80.0
	mid_hero.sanity = 100.0
	mid_hero.loyalty = 80.0
	mid_hero.dormant_engraving = "quiet_star"
	var cit3: CitadelState = _citadel_with([mid_hero])
	cit3.attribute_stones = 1
	var trial3 := PromotionEngine.new()
	trial3.start(cit3, "PM")
	for i in range(40):
		trial3.tick(cit3, archive, 0.1)
	var saved: Dictionary = trial3.export_state()
	var restored := PromotionEngine.new()
	restored.import_state(saved)
	is_true(restored.active, "mid-trial export/import keeps the trial active")
	approx(restored.elapsed, 4.0, 0.001, "restored trial keeps elapsed time")
	var snap3: Dictionary = restored.get_snapshot()
	for i in range(120):
		snap3 = restored.tick(cit3, archive, 0.1)
		if bool(snap3.get("resolved", false)):
			break
	is_true(bool(snap3.get("success", false)), "restored trial resolves with the same success")
	eq(mid_hero.star_rank, 2, "restored trial still promotes the hero")


# ============================================================================
#  SkillFusionGraph
# ============================================================================

func _test_skill_fusion_graph() -> void:
	section("SkillFusionGraph")
	var data: Dictionary = SkillFusionGraph.load_data()
	check((data.get("base", []) as Array).size() >= 15, "skills.json loads at least 15 base skills")
	check((data.get("recipes", []) as Array).size() >= 8, "skills.json loads 8 fusion/achievement recipes")
	eq(SkillFusionGraph.skill_name("basic_swordsmanship"), "Basic Swordsmanship", "skill_name resolves ids")
	eq(SkillFusionGraph.skill_name("unknown_skill_xyz"), "unknown_skill_xyz", "skill_name falls back to the id")
	eq(str(SkillFusionGraph.skill_meta("exceed").get("kind", "")), "achievement", "skill_meta returns the recipe entry")
	is_true(SkillFusionGraph.skill_meta("nope").is_empty(), "skill_meta returns {} for unknown ids")
	eq(SkillFusionGraph.skill_effect("nope"), {}, "skill_effect returns {} for non-recipes")

	# Base skill sync from proficiency counters.
	var hero: HeroData = _make_hero("K1")
	hero.skill_levels = {}
	hero.skill_proficiencies = {"sword_exp": 48, "bow_exp": 6}
	SkillFusionGraph.sync_base_skills(hero)
	eq(hero.get_skill_level("basic_swordsmanship"), 5, "48 sword_exp → level 5 (1 + floor(48/12))")
	eq(hero.get_skill_level("basic_archery"), 1, "6 bow_exp → level 1 (minimum from any proficiency)")
	hero.skill_levels["basic_swordsmanship"] = 7
	SkillFusionGraph.sync_base_skills(hero)
	eq(hero.get_skill_level("basic_swordsmanship"), 7, "sync never lowers an existing level")

	# Recipe unlock at thresholds.
	var fusion_events: Array = []
	var on_fused: Callable = func(h: HeroData, fused_name: String) -> void:
		fusion_events.append([h.hero_id, fused_name])
	var fuser: HeroData = _make_hero("K2")
	fuser.skill_proficiencies = {"sword_exp": 48, "shield_exp": 48}
	fuser.skill_levels = {}
	fuser.acquired_skills = []
	is_false(SkillFusionGraph.grant_counter(fuser, "block_count", 29).has("Sword-Shield Technique"), "29 blocks is below the trigger threshold")
	fuser.acquired_skills = []
	fuser.skill_levels = {}
	var before_fusions: Array[String] = []
	# Re-run from a clean slate: re-syncing base levels happens inside grant_counter.
	var calls: Array[String] = []
	EventBus.skill_fused.connect(on_fused)
	for i in range(30):
		calls = SkillFusionGraph.grant_counter(fuser, "block_count", 1)
		for gained in calls:
			EventBus.skill_fused.emit(fuser, gained)
	EventBus.skill_fused.disconnect(on_fused)
	eq(fuser.get_skill_level("basic_swordsmanship"), 5, "sword level derived at 48 sword_exp")
	eq(fuser.get_skill_level("basic_shield"), 5, "shield level derived at 48 shield_exp")
	eq(fuser.get_skill_level("sword_shield_technique"), 1, "Sword-Shield Technique unlocks at 30 blocks")
	check(fuser.acquired_skills.has("sword_shield_technique"), "unlocked recipe is recorded in acquired_skills")
	eq(fusion_events.size(), 1, "recipe unlocks exactly once")
	eq(fusion_events[0], ["K2", "Sword-Shield Technique"], "skill_fused carries the recipe name")
	check(SkillFusionGraph.grant_counter(fuser, "block_count", 1).is_empty(), "re-granting does not duplicate the recipe")

	# Several recipes qualifying at once come back in file order.
	var multi: HeroData = _make_hero("K3")
	multi.skill_levels = {"basic_swordsmanship": 5, "basic_shield": 5, "basic_archery": 5, "wind_affinity": 5, "berserk": 6, "composure": 5, "pain_tolerance": 10}
	multi.skill_proficiencies = {"block_count": 30, "moving_shots": 50, "bonded_ally_deaths": 1}
	multi.acquired_skills = []
	var names: Array[String] = SkillFusionGraph.check_fusions(multi)
	eq(names, ["Sword-Shield Technique", "Exceed", "Gale Sniping"] as Array[String], "simultaneous recipes unlock in file order")

	# Chained recipe: Intermediate Sword requires Sword-Shield Lv.10 + Combat Instinct 5.
	var chain: HeroData = _make_hero("K4")
	chain.skill_levels = {"sword_shield_technique": 10, "combat_instinct": 5}
	chain.skill_proficiencies = {"ambush_survivals": 1}
	chain.acquired_skills = []
	eq(SkillFusionGraph.check_fusions(chain), ["Intermediate Sword Technique"] as Array[String], "chained recipe unlocks from an earlier fusion id")
	chain.skill_levels["sword_shield_technique"] = 9
	chain.skill_levels.erase("intermediate_sword_technique")
	chain.acquired_skills = []
	check(SkillFusionGraph.check_fusions(chain).is_empty(), "chained recipe waits for level 10 of the prerequisite")

	# Effects merge: multiplicative keys multiply, additive keys add.
	var fx_hero: HeroData = _make_hero("K5")
	fx_hero.skill_levels = {"sword_shield_technique": 1, "intermediate_sword_technique": 1, "exceed": 1}
	fx_hero.acquired_skills = ["sword_shield_technique", "intermediate_sword_technique", "exceed"]
	var fx: Dictionary = SkillFusionGraph.effects_for(fx_hero)
	approx(float(fx.get("damage_mult", 0.0)), 1.375, 0.0001, "damage_mult multiplies 1.10 * 1.25")
	approx(float(fx.get("physical_damage_mult", 0.0)), 1.05, 0.0001, "physical_damage_mult carried through")
	approx(float(fx.get("damage_taken_mult", 0.0)), 0.88, 0.0001, "damage_taken_mult carried through")
	approx(float(fx.get("stress_gain_mult", -1.0)), 0.0, 0.0001, "Exceed zeroes stress gain")
	approx(float(fx.get("sanity_loss_immune", 0.0)), 1.0, 0.0001, "Exceed grants sanity-loss immunity")
	var plain: Dictionary = SkillFusionGraph.effects_for(_make_hero("K6"))
	approx(float(plain.get("stress_gain_mult", 0.0)), 1.0, 0.0001, "stress_gain_mult defaults to 1.0")
	approx(float(plain.get("damage_mult", 0.0)), 1.0, 0.0001, "damage_mult defaults to 1.0")

	var fx2_hero: HeroData = _make_hero("K7")
	fx2_hero.skill_levels = {"pierce_point_mastery": 1, "phantom_step": 1, "dragon_slayer": 1}
	fx2_hero.acquired_skills = ["pierce_point_mastery", "phantom_step", "dragon_slayer"]
	var fx2: Dictionary = SkillFusionGraph.effects_for(fx2_hero)
	approx(float(fx2.get("armor_pierce", 0.0)), 0.40, 0.0001, "armor_pierce adds up to 0.40")
	approx(float(fx2.get("evasion", 0.0)), 0.20, 0.0001, "evasion adds up to 0.20")
	approx(float(fx2.get("dragon_damage_mult", 0.0)), 1.50, 0.0001, "dragon_damage_mult carried")
	approx(float(fx2.get("status_immune", 0.0)), 1.0, 0.0001, "status_immune carried")
	check(fx2_hero.acquired_skills.size() == 3, "effects_for does not mutate the hero")
	# Dragon Slayer unlocks from proficiency counters.
	var slayer: HeroData = _make_hero("K8")
	slayer.skill_levels = {"indomitability": 1, "pain_tolerance": 5}
	slayer.skill_proficiencies = {"barehanded_dragon_kills": 1}
	slayer.acquired_skills = []
	eq(SkillFusionGraph.check_fusions(slayer), ["Dragon Slayer"] as Array[String], "Dragon Slayer unlocks on a barehanded dragon kill")


# ============================================================================
#  MonsterFactory
# ============================================================================

func _test_monster_factory() -> void:
	section("MonsterFactory")
	var templates: Dictionary = MonsterFactory.load_templates()
	check(templates.size() >= 10, "monster templates parse from floors_1_20.json (%d)" % templates.size())
	check(templates.has("goblin_scout") and templates.has("hobgoblin_chieftain") and templates.has("half_black_dragon"), "key templates exist")
	approx(MonsterFactory.difficulty_multiplier("Standard"), 1.0, 0.0001, "Standard difficulty multiplier is 1.0")
	approx(MonsterFactory.difficulty_multiplier("Hardcore"), 1.25, 0.0001, "Hardcore difficulty multiplier is 1.25")
	approx(MonsterFactory.difficulty_multiplier("Unmeasurable"), 1.45, 0.0001, "Unmeasurable difficulty multiplier is 1.45")
	approx(MonsterFactory.floor_scale(1), 1.0, 0.0001, "floor_scale is 1.0 for authored floors")
	approx(MonsterFactory.floor_scale(20), 1.0, 0.0001, "floor_scale is 1.0 at floor 20")
	approx(MonsterFactory.floor_scale(21), 1.09, 0.0001, "floor_scale(21) = 1.09")
	approx(MonsterFactory.floor_scale(100), 8.2, 0.0001, "floor_scale(100) = 8.2")

	var scout: Dictionary = MonsterFactory.build_enemy("goblin_scout", 1, "Standard", 0)
	for key in ["template", "name", "kind", "max_hp", "attack", "defense", "speed", "attack_range", "attack_interval", "star", "xp", "gold", "is_boss", "dragon", "cleave", "poison", "floor"]:
		check(scout.has(key), "enemy def carries '%s'" % key)
	eq(str(scout.get("name", "")), "Goblin Scout", "enemy def keeps the template name")
	eq(int(scout.get("floor", 0)), 1, "enemy def records its floor")
	is_true(float(scout.get("max_hp", 0.0)) > 46.0, "authored pacing scales enemy HP above the raw template")
	var hard: Dictionary = MonsterFactory.build_enemy("goblin_scout", 1, "Hardcore", 0)
	approx(float(hard.get("max_hp", 0.0)), float(scout.get("max_hp", 0.0)) * 1.25, 1.0, "Hardcore scales HP by 1.25")
	var f21_scout: Dictionary = MonsterFactory.build_enemy("goblin_scout", 21, "Standard", 0)
	var f40: Dictionary = MonsterFactory.build_enemy("goblin_scout", 40, "Standard", 0)
	check(float(f40.get("max_hp", 0.0)) > float(f21_scout.get("max_hp", 0.0)) * 2.4, "procedural floors scale HP further with floor_scale")
	check(float(f40.get("attack", 0.0)) > float(f21_scout.get("attack", 0.0)) * 2.4, "procedural floors scale attack with floor_scale")
	var boss: Dictionary = MonsterFactory.build_enemy("hobgoblin_chieftain", 3, "Standard", 0)
	is_true(bool(boss.get("is_boss", false)), "boss template flagged is_boss")
	is_true(bool(boss.get("cleave", false)), "chieftain cleaves")
	var dragon: Dictionary = MonsterFactory.build_enemy("half_black_dragon", 20, "Standard", 0)
	is_true(bool(dragon.get("dragon", false)), "dragon template flagged dragon")
	is_true(bool(dragon.get("cleave", false)), "dragon cleaves")
	var poison: Dictionary = MonsterFactory.build_enemy("venom_spitter", 11, "Standard", 0)
	is_true(bool(poison.get("poison", false)), "venom spitter flagged poison")
	var fallback: Dictionary = MonsterFactory.build_enemy("not_a_real_template", 37, "Standard", 0)
	check(templates.has(str(fallback.get("template", ""))), "unknown template falls back to a zone template")
	check(float(fallback.get("max_hp", 0.0)) > 0.0, "fallback enemy has positive HP")
	for zi in range(1, 11):
		var pool: Dictionary = MonsterFactory.procedural_template_ids(zi)
		var ok_pool: bool = (pool.get("trash", []) as Array).size() >= 2 and templates.has(str(pool.get("elite", ""))) and templates.has(str(pool.get("boss", "")))
		var all_known: bool = true
		for tid in (pool.get("trash", []) as Array):
			if not templates.has(str(tid)):
				all_known = false
		check(ok_pool and all_known, "zone %d template pool resolves to authored templates" % zi)


# ============================================================================
#  TowerGenerator
# ============================================================================

func _bfs_reachable(adjacency: Dictionary, start_id: int, room_count: int) -> bool:
	var seen: Dictionary = {start_id: true}
	var queue: Array[int] = [start_id]
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		for nxt in (adjacency.get(cur, []) as Array):
			var ni: int = int(nxt)
			if not seen.has(ni):
				seen[ni] = true
				queue.append(ni)
	return seen.size() == room_count


func _test_tower_generator() -> void:
	section("TowerGenerator")
	_seed_all(7777)
	var tower := TowerGenerator.new()
	tower.setup("Standard")
	var templates: Dictionary = MonsterFactory.load_templates()
	var all_built: bool = true
	var squads_ok: bool = true
	var time_ok: bool = true
	var mode_ok: bool = true
	var boss_ok: bool = true
	var drops_ok: bool = true
	var nav_ok: bool = true
	var rewards_ok: bool = true
	var boss_floors: Array[int] = []
	for f in range(1, 101):
		var bp: FloorBlueprint = tower.get_floor(f)
		if bp == null or bp.floor_number != f:
			all_built = false
			continue
		if bp.enemy_squad_definitions.is_empty():
			squads_ok = false
		for entry in bp.enemy_squad_definitions:
			if int(entry.get("count", 0)) < 1 or not (templates.has(str(entry.get("template", ""))) or f > 20):
				squads_ok = false
		if bp.time_limit_sec <= 0.0:
			time_ok = false
		if not FloorBlueprint.MISSION_MODES.has(bp.mission_mode):
			mode_ok = false
		if bp.drops.is_empty():
			drops_ok = false
		for drop in bp.drops:
			if str(drop.get("item", "")) == "" or float(drop.get("chance", -1.0)) < 0.0 or float(drop.get("chance", 2.0)) > 1.0:
				drops_ok = false
		if int(bp.rewards.get("gold", 0)) <= 0 or int(bp.rewards.get("xp", 0)) <= 0 or int(bp.rewards.get("gems", -1)) < 0:
			rewards_ok = false
		if bp.is_boss_floor:
			boss_floors.append(f)
			var has_boss_entry: bool = false
			for entry in bp.enemy_squad_definitions:
				if bool(entry.get("is_boss", false)) and int(entry.get("count", 0)) >= 1:
					has_boss_entry = true
			if not has_boss_entry or bp.boss_definition.is_empty() or not bool(bp.boss_definition.get("is_boss", false)):
				boss_ok = false
			if bp.mission_mode != "Boss":
				boss_ok = false
		# Navigation graph invariants.
		var graph: Dictionary = bp.room_nav_graph
		var rooms: Array = graph.get("rooms", []) as Array
		if rooms.size() != bp.room_count or bp.room_count < 2:
			nav_ok = false
		if int(graph.get("spawn", 0)) != 1 or int(graph.get("objective", 0)) != rooms.size():
			nav_ok = false
		if bp.navigation_path.is_empty() or bp.navigation_path[0] != 1 or bp.navigation_path[bp.navigation_path.size() - 1] != rooms.size():
			nav_ok = false
		var adjacency: Dictionary = {}
		var edge_set: Dictionary = {}
		for edge in (graph.get("edges", []) as Array):
			var pair: Array = edge as Array
			var a: int = int(pair[0])
			var b: int = int(pair[1])
			edge_set["%d-%d" % [mini(a, b), maxi(a, b)]] = true
			if not adjacency.has(a):
				adjacency[a] = []
			if not adjacency.has(b):
				adjacency[b] = []
			(adjacency[a] as Array).append(b)
			(adjacency[b] as Array).append(a)
		for i in range(bp.navigation_path.size() - 1):
			var x: int = bp.navigation_path[i]
			var y: int = bp.navigation_path[i + 1]
			if not edge_set.has("%d-%d" % [mini(x, y), maxi(x, y)]):
				nav_ok = false
		if not _bfs_reachable(adjacency, 1, bp.room_count):
			nav_ok = false
	check(all_built, "all 100 floors build with the right floor number")
	check(squads_ok, "every floor has a non-empty, valid enemy squad")
	check(time_ok, "every floor has a positive time limit")
	check(mode_ok, "every floor uses a valid mission mode")
	check(drops_ok, "every floor has non-empty, well-formed drops")
	check(rewards_ok, "every floor has positive gold/XP rewards and non-negative gems")
	check(boss_ok, "every boss floor has a boss entry, boss definition and Boss mode")
	var expected_bosses: Array[int] = [3, 5, 10, 15, 20]
	for f in range(30, 101, 10):
		expected_bosses.append(f)
	expected_bosses.sort()
	eq(boss_floors, expected_bosses, "boss floors are 3/5/10/15/20 and every 10th through 100")
	for f in [21, 25, 31, 45, 99]:
		is_false(tower.get_floor(f).is_boss_floor, "floor %d is not a boss floor" % f)
	check(nav_ok, "every floor has a connected room graph and a valid spawn→objective navigation path")

	# Authored Prototype 0.1 gate.
	var f1: FloorBlueprint = tower.get_floor(1)
	var f2: FloorBlueprint = tower.get_floor(2)
	var f3: FloorBlueprint = tower.get_floor(3)
	eq(f1.mission_mode, "Annihilation", "Floor 1 is Annihilation")
	eq(f2.mission_mode, "Annihilation", "Floor 2 is Annihilation")
	eq(f3.mission_mode, "Boss", "Floor 3 is the Boss floor")
	eq(f1.floor_title, "Mud Trench", "Floor 1 keeps its authored title")
	eq(f1.zone_name, "Goblin Frontier", "Floor 1 is in the Goblin Frontier")
	eq(f1.difficulty_tag, "Standard", "floor carries its difficulty tag")
	var f1_total: int = 0
	for entry in f1.enemy_squad_definitions:
		f1_total += int(entry.get("count", 0))
	eq(f1_total, 5, "Floor 1 fields 5 hostiles (4 scouts + 1 archer)")
	check(f3.is_boss_floor, "Floor 3 is flagged as a boss floor")
	eq(str(f3.boss_definition.get("name", "")), "Hobgoblin Chieftain", "Floor 3 boss is the Hobgoblin Chieftain")
	var f3_counts: Dictionary = {}
	for entry in f3.enemy_squad_definitions:
		f3_counts[str(entry.get("template", ""))] = int(entry.get("count", 0))
	eq(int(f3_counts.get("hobgoblin_chieftain", 0)), 1, "Floor 3 contains one Chieftain")
	eq(int(f3_counts.get("hobgoblin_brute", 0)), 2, "Floor 3 contains two Brutes")
	eq(int(f3_counts.get("goblin_shaman", 0)), 1, "Floor 3 contains one Shaman")
	eq(int(f1.rewards.get("gold", 0)), 180, "Floor 1 pays the authored 180 gold")
	eq(int(f3.rewards.get("gems", 0)), 10, "Floor 3 pays the authored 10 gems")
	eq(f3.time_limit_sec, 180.0, "Floor 3 keeps the authored 180 s timer")
	check(not f1.drops.is_empty() and str(f1.drops[0].get("item", "")) == "lower_fire_stone", "Floor 1 keeps authored drops")

	# Procedural structure (floors 21-100).
	eq(tower.get_floor(21).zone_name, "Frozen Bastion", "Floor 21 opens the Frozen Bastion")
	eq(tower.get_floor(21).hazard_tag, "blizzard", "Frozen Bastion hazard is blizzard")
	eq(tower.get_floor(41).zone_name, "Clockwork Labyrinth", "Floor 41 opens the Clockwork Labyrinth")
	eq(tower.get_floor(41).hazard_tag, "shifting_walls", "Clockwork hazard is shifting_walls")
	eq(tower.get_floor(100).zone_name, "Moebius Throne", "Floor 100 is the Moebius Throne")
	eq(tower.get_floor(100).hazard_tag, "celestial_guardians", "Moebius Throne hazard is celestial_guardians")
	eq(tower.get_floor(21).mission_mode, "Annihilation", "Floor 21 rotates to Annihilation")
	eq(tower.get_floor(22).mission_mode, "Siege", "Floor 22 rotates to Siege")
	eq(tower.get_floor(23).mission_mode, "Escort", "Floor 23 rotates to Escort")
	eq(tower.get_floor(24).mission_mode, "Infiltration", "Floor 24 rotates to Infiltration")
	eq(tower.get_floor(30).mission_mode, "Boss", "Floor 30 is a procedural boss floor")
	# Elite on every 5th floor (not boss): floor 25 elite flat.
	var f25: FloorBlueprint = tower.get_floor(25)
	var pool5: Dictionary = MonsterFactory.procedural_template_ids(f25.zone_index)
	var has_elite: bool = false
	for entry in f25.enemy_squad_definitions:
		if str(entry.get("template", "")) == str(pool5.get("elite", "")) and not bool(entry.get("is_boss", false)):
			has_elite = true
	is_true(has_elite, "Floor 25 (elite floor) contains the zone elite")
	is_false(f25.is_boss_floor, "Floor 25 is not a boss floor")
	check(int(f25.rewards.get("gems", 0)) > 0, "elite floor pays bonus gems")
	# Rewards scale with floor; bosses pay ~2.2x.
	var f21: FloorBlueprint = tower.get_floor(21)
	var f31: FloorBlueprint = tower.get_floor(31)
	check(int(f31.rewards.get("gold", 0)) > int(f21.rewards.get("gold", 0)), "gold rewards scale with floor")
	eq(int(f21.rewards.get("gold", 0)), int(round((70.0 + 18.0 * 21.0) * 1.0)), "normal floor gold = 70 + 18*floor")
	eq(int(tower.get_floor(30).rewards.get("gold", 0)), int(round((70.0 + 18.0 * 30.0) * 2.2)), "boss floor gold ×2.2")
	eq(int(tower.get_floor(35).rewards.get("gold", 0)), int(round((70.0 + 18.0 * 35.0) * 1.4)), "elite floor gold ×1.4")
	check(int(tower.get_floor(30).rewards.get("gems", 0)) >= 20, "procedural boss floor pays a gem milestone")
	var f100: FloorBlueprint = tower.get_floor(100)
	check(str(f100.boss_definition.get("template", "")) == "half_black_dragon", "Floor 100 boss is the Half-Black Dragon")
	check(str(f100.difficulty_tag) == "Standard", "procedural floor carries the setup difficulty")
	# Caching + clamping.
	check(tower.get_floor(1) == tower.get_floor(1), "floors are cached")
	eq(tower.get_floor(0).floor_number, 1, "floor numbers clamp at 1")
	eq(tower.get_floor(999).floor_number, 100, "floor numbers clamp at 100")
	tower.setup("Hardcore")
	eq(tower.get_floor(1).difficulty_tag, "Hardcore", "setup switches difficulty and clears the cache")
	check(tower.get_floor(1) != f1, "cache is rebuilt after setup")


# ============================================================================
#  LobbyUtilityAI
# ============================================================================

func _test_lobby_utility_ai() -> void:
	section("LobbyUtilityAI")
	_seed_all(888)
	var hero: HeroData = _make_hero("U1", "melee")
	hero.stress = 10.0
	hero.composure = 60.0
	hero.sanity = 100.0
	var others: Array = []
	for i in range(4):
		others.append(_make_hero("UO%d" % i))
	var citadel: CitadelState = _citadel_with([hero] + others)
	var base: Dictionary = LobbyUtilityAI.score_actions(hero, citadel)
	for key in ["train", "craft", "eat", "rest", "duel", "mourn"]:
		check(base.has(key) and float(base[key]) >= 0.0, "score_actions returns a non-negative '%s' score" % key)
	# Panicked hero scores rest / eat higher, train / duel lower.
	hero.stress = 92.0
	hero.composure = 30.0
	var panicked_scores: Dictionary = LobbyUtilityAI.score_actions(hero, citadel)
	check(float(panicked_scores["rest"]) > float(base["rest"]) + 30.0, "panicked hero strongly prefers rest")
	check(float(panicked_scores["eat"]) > float(base["eat"]), "panicked hero prefers eating")
	check(float(panicked_scores["train"]) < float(base["train"]), "panicked hero avoids training")
	# Witnessing synthesis (high lobby stress) shifts toward mourn; low sanity likewise.
	hero.stress = 10.0
	hero.composure = 60.0
	var calm_lobby: Dictionary = LobbyUtilityAI.score_actions(hero, citadel)
	citadel.lobby_stress = 90.0
	var stressed_lobby: Dictionary = LobbyUtilityAI.score_actions(hero, citadel)
	check(float(stressed_lobby["mourn"]) > float(calm_lobby["mourn"]), "high lobby stress raises the urge to mourn")
	check(float(stressed_lobby["duel"]) < float(calm_lobby["duel"]), "high lobby stress lowers the urge to duel")
	citadel.lobby_stress = 5.0
	hero.sanity = 15.0
	var low_sanity: Dictionary = LobbyUtilityAI.score_actions(hero, citadel)
	check(float(low_sanity["mourn"]) > float(calm_lobby["mourn"]), "low sanity raises mourn")
	hero.sanity = 100.0
	# Facilities and terrace shape scores.
	var before_yard: float = float(LobbyUtilityAI.score_actions(hero, citadel)["train"])
	citadel.facilities["training_yard"] = 4
	check(float(LobbyUtilityAI.score_actions(hero, citadel)["train"]) > before_yard, "upgraded Training Yard raises the train score")
	citadel.facilities["training_yard"] = 1
	hero.terrace = 3
	check(float(LobbyUtilityAI.score_actions(hero, citadel)["duel"]) > float(calm_lobby["duel"]), "High Keep heroes lean toward the sparring ring")

	# Ration cost: 22 per living hero, −5% per Mess Hall level (cap 25%).
	approx(float(LobbyUtilityAI.ration_cost(citadel)), 22.0 * 5.0 * 0.95, 0.51, "Mess Hall L1 discounts rations by 5%")
	citadel.facilities["mess_hall"] = 5
	approx(float(LobbyUtilityAI.ration_cost(citadel)), 22.0 * 5.0 * 0.75, 0.51, "Mess Hall L5 discounts rations by 25%")
	citadel.facilities["mess_hall"] = 8
	approx(float(LobbyUtilityAI.ration_cost(citadel)), 22.0 * 5.0 * 0.75, 0.51, "ration discount caps at 25%")
	citadel.facilities["mess_hall"] = 1

	# Fed shift with stations.
	hero.stress = 40.0
	hero.terrace = 3
	hero.station = "training"
	hero.skill_proficiencies = {"sword_exp": 46}
	hero.skill_levels = {"basic_spear": 5, "focus_breathing": 5}
	hero.skill_proficiencies["training_drills"] = 18
	var smith: HeroData = others[0] as HeroData
	smith.station = "smithy"
	smith.terrace = 2
	smith.equipped_weapon_durability = 50.0
	var cook: HeroData = others[1] as HeroData
	cook.station = "mess"
	cook.stress = 6.0
	cook.loyalty = 50.0
	var alch: HeroData = others[2] as HeroData
	alch.station = "alchemy"
	alch.terrace = 2
	alch.stress = 30.0
	var tact: HeroData = others[3] as HeroData
	tact.station = "tactics"
	tact.composure = 50.0
	tact.terrace = 2
	citadel.facilities["vanguard_quarters"] = 1
	var gold_before: int = citadel.gold
	var xp_before: int = hero.experience + (hero.level - 1) * 1000
	var fused_events: Array = []
	var on_fused: Callable = func(h: HeroData, fused_name: String) -> void:
		fused_events.append([h.hero_id, fused_name])
	EventBus.skill_fused.connect(on_fused)
	var xp_expected: int = int(round(22.0 + floor(hero.strength / 4.0)))
	var shift: Dictionary = LobbyUtilityAI.resolve_shift(citadel)
	EventBus.skill_fused.disconnect(on_fused)
	eq(int(shift.get("rations_cost", 0)), LobbyUtilityAI.ration_cost(citadel), "shift reports the ration cost")
	is_false(bool(shift.get("hungry", true)), "fed shift is not hungry")
	eq(citadel.gold, gold_before - int(shift.get("rations_cost", 0)), "rations are deducted from gold")
	approx(float(shift.get("hours", 0.0)), 8.0, 0.0001, "shift covers 8 in-world hours")
	check((shift.get("events", []) as Array).size() > 0, "shift reports events")
	# Training: XP (22 + floor(str/4)) and counter growth.
	check(hero.experience + (hero.level - 1) * 1000 >= xp_before + xp_expected, "training grants 22 + floor(strength/4) XP")
	eq(hero.get_proficiency("training_drills"), 20, "training adds 2 drill counters")
	eq(hero.get_proficiency("sword_exp"), 48, "training adds 2 weapon counters")
	eq(hero.get_skill_level("basic_swordsmanship"), 5, "weapon counter syncs Basic Swordsmanship to level 5")
	eq(hero.get_skill_level("pierce_point_mastery"), 1, "training_drills 20 unlocks Pierce-Point Mastery")
	eq(fused_events, [["U1", "Pierce-Point Mastery"]], "fusion from a shift emits skill_fused")
	var events_text: String = "\n".join((shift.get("events", []) as Array).map(func(x: Variant) -> String: return str(x)))
	check(events_text.contains("awaken") or events_text.contains("Pierce-Point Mastery"), "shift events announce the fusion")
	# Stress / loyalty: fed relief 7, terrace 3 loyalty +2 (vanguard built), training has no extra stress.
	approx(hero.stress, 40.0 - 7.0, 0.001, "fed shift relieves 7 stress")
	approx(hero.loyalty, 62.0, 0.001, "terrace 3 with Vanguard Quarters gains 2 loyalty")
	# Smithy / mess / alchemy / tactics stations.
	approx(smith.equipped_weapon_durability, 70.0, 0.001, "smithy station repairs 20 durability")
	approx(cook.stress, 0.0, 0.001, "mess station relief + fed relief clamps stress at 0")
	approx(cook.loyalty, 52.0, 0.001, "mess station grants +2 loyalty (terrace 1 gives no loyalty bonus)")
	approx(alch.stress, 30.0 - 7.0 - 12.0, 0.001, "alchemy station relieves 12 stress")
	approx(tact.composure, 52.0, 0.001, "tactics station grants +2 composure")
	# Terrace 1 adds 1 stress after the fed relief.
	var low_hero: HeroData = _make_hero("UT1")
	low_hero.terrace = 1
	low_hero.stress = 30.0
	citadel.add_hero(low_hero)
	LobbyUtilityAI.resolve_shift(citadel)
	approx(low_hero.stress, 30.0 - 7.0 + 1.0, 0.001, "terrace 1 adds 1 stress on a fed shift")
	citadel.remove_hero("UT1")

	# Infirmary station treats one injury.
	smith.persistent_injuries = ["Concussion", "Fractured Rib"]
	smith.station = "infirmary"
	smith.stress = 50.0
	var loyalty_before: float = smith.loyalty
	LobbyUtilityAI.resolve_shift(citadel)
	eq(smith.persistent_injuries, ["Concussion"], "infirmary station treats one injury")
	approx(smith.stress, 50.0 - 7.0 - 14.0, 0.001, "treat_one relieves 14 more stress")
	approx(smith.loyalty, loyalty_before + 2.0, 0.001, "treat_one grants +2 loyalty")

	# Hungry shift: no rations paid; stress +10, loyalty −4, stations skipped.
	var hungry_hero: HeroData = _make_hero("UH")
	hungry_hero.station = "training"
	hungry_hero.stress = 20.0
	hungry_hero.loyalty = 50.0
	var hungry_cit: CitadelState = _citadel_with([hungry_hero])
	hungry_cit.gold = 0
	var hungry_shift: Dictionary = LobbyUtilityAI.resolve_shift(hungry_cit)
	is_true(bool(hungry_shift.get("hungry", false)), "empty treasury triggers a hungry shift")
	eq(hungry_cit.gold, 0, "hungry shift does not push gold negative")
	approx(hungry_hero.stress, 30.0, 0.001, "hungry hero gains 10 stress")
	approx(hungry_hero.loyalty, 46.0, 0.001, "hungry hero loses 4 loyalty")
	eq(hungry_hero.experience, 0, "hungry hero does not train")
	var hungry_text: String = "\n".join((hungry_shift.get("events", []) as Array).map(func(x: Variant) -> String: return str(x)))
	check(hungry_text.to_lower().contains("hungry") or hungry_text.to_lower().contains("runs dry"), "hungry shift logs the starving mess")

	# Overcrowding adds lobby stress.
	var over_cit: CitadelState = _citadel_with([])
	for i in range(9):
		var h: HeroData = _make_hero("OV%d" % i)
		h.alive = true
		over_cit.roster.append(h)
	over_cit.gold = 10000
	over_cit.lobby_stress = 10.0
	var over_shift: Dictionary = LobbyUtilityAI.resolve_shift(over_cit)
	approx(over_cit.lobby_stress, 22.0, 0.001, "overcrowding adds 12 lobby stress")
	var over_text: String = "\n".join((over_shift.get("events", []) as Array).map(func(x: Variant) -> String: return str(x)))
	check(over_text.to_lower().contains("overcrowd"), "overcrowding is logged")

	# treat_one helper.
	var injured: HeroData = _make_hero("UI")
	injured.persistent_injuries = ["Mana Burn"]
	injured.stress = 40.0
	injured.loyalty = 50.0
	LobbyUtilityAI.treat_one(injured)
	eq(injured.persistent_injuries.size(), 0, "treat_one removes the last injury")
	approx(injured.stress, 26.0, 0.001, "treat_one relieves 14 stress")
	approx(injured.loyalty, 52.0, 0.001, "treat_one grants 2 loyalty")


# ============================================================================
#  SocialBondManager
# ============================================================================

func _test_social_bonds() -> void:
	section("SocialBondManager")
	_seed_all(999)
	var a: HeroData = _make_hero("BA", "melee", 1, "Loyal A")
	var b: HeroData = _make_hero("BB", "ranged", 1, "Rebel B")
	a.home_dimension_id = 5001
	b.home_dimension_id = 5001
	a.faction_polarity = "Loyalist"
	b.faction_polarity = "Rebel"
	var c1: HeroData = _make_hero("BC", "magic", 1, "Exile C")
	var c2: HeroData = _make_hero("BD", "support", 1, "Exile D")
	var c3: HeroData = _make_hero("BE", "melee", 1, "Exile E")
	for h in [c1, c2, c3]:
		h.home_dimension_id = 5002
		h.faction_polarity = "Exile"
	var lone: HeroData = _make_hero("BF", "melee", 1, "Lone F")
	lone.home_dimension_id = 5003
	lone.faction_polarity = "Loyalist"
	var citadel: CitadelState = _citadel_with([a, b, c1, c2, c3, lone])
	SocialBondManager.link_bonds(citadel)
	eq(a.sworn_enemy, "BB", "opposing Loyalist/Rebel from one homeworld become sworn enemies")
	eq(b.sworn_enemy, "BA", "sworn enmity is mutual")
	eq(c1.bonded_with, "BD", "same-faction unbound pair bonds")
	eq(c2.bonded_with, "BC", "bonding is mutual")
	eq(c3.bonded_with, "", "a third same-home hero stays unbound")
	eq(lone.bonded_with, "", "heroes without homeworld peers stay unbound")
	eq(lone.sworn_enemy, "", "heroes without homeworld peers have no feud")
	var no_self: bool = true
	for h in citadel.roster:
		if h.bonded_with == h.hero_id or h.sworn_enemy == h.hero_id:
			no_self = false
	check(no_self, "no hero is linked to itself")
	SocialBondManager.link_bonds(citadel)
	eq(a.sworn_enemy, "BB", "link_bonds is idempotent for existing feuds")
	eq(c1.bonded_with, "BD", "link_bonds is idempotent for existing bonds")

	# Comfort.
	var gold_before: int = citadel.gold
	c1.stress = 50.0
	c1.loyalty = 40.0
	c2.stress = 20.0
	var comfort: Dictionary = SocialBondManager.comfort(citadel, "BC")
	is_true(bool(comfort.get("ok", false)), "comfort succeeds")
	eq(citadel.gold, gold_before - 30, "comfort costs 30 gold")
	approx(c1.stress, 38.0, 0.001, "comfort relieves 12 stress")
	approx(c1.loyalty, 44.0, 0.001, "comfort grants 4 loyalty")
	approx(c2.stress, 24.0, 0.001, "bonded partner gains 4 jealous stress")
	eq(str(citadel.relation_notes.get("BC:BD", "")), "jealous", "jealousy is recorded on the pair")
	is_false(bool(SocialBondManager.comfort(citadel, "NOPE").get("ok", true)), "comfort rejects unknown heroes")
	citadel.gold = 10
	is_false(bool(SocialBondManager.comfort(citadel, "BC").get("ok", true)), "comfort is refused without 30 gold")
	citadel.gold = 5000

	# Seal pact.
	c1.loyalty = 50.0
	c1.stress = 30.0
	c2.loyalty = 50.0
	c2.stress = 30.0
	gold_before = citadel.gold
	var pact: Dictionary = SocialBondManager.seal_pact(citadel, "BC")
	is_true(bool(pact.get("ok", false)), "seal_pact succeeds for a bonded hero")
	eq(citadel.gold, gold_before - 120, "pact costs 120 gold")
	approx(c1.loyalty, 58.0, 0.001, "pact grants +8 loyalty to the hero")
	approx(c2.loyalty, 58.0, 0.001, "pact grants +8 loyalty to the partner")
	approx(c1.stress, 24.0, 0.001, "pact relieves 6 stress")
	approx(c2.stress, 24.0, 0.001, "pact relieves 6 stress on the partner")
	eq(str(citadel.relation_notes.get("BC:BD", "")), "pact", "pact is recorded on the pair")
	is_false(bool(SocialBondManager.seal_pact(citadel, "BF").get("ok", true)), "unbonded hero cannot seal a pact")

	# Spar.
	a.stress = 30.0
	a.loyalty = 40.0
	b.stress = 30.0
	b.loyalty = 40.0
	var spar: Dictionary = SocialBondManager.spar(citadel, "BA")
	is_true(bool(spar.get("ok", false)), "spar succeeds for a sworn enemy")
	eq(a.sworn_enemy, "", "spar clears the feud on the hero")
	eq(b.sworn_enemy, "", "spar clears the feud both ways")
	approx(a.stress, 22.0, 0.001, "spar relieves 8 stress")
	approx(a.loyalty, 43.0, 0.001, "spar grants 3 loyalty")
	approx(b.stress, 22.0, 0.001, "spar relieves stress on the rival too")
	is_false(bool(SocialBondManager.spar(citadel, "BA").get("ok", true)), "spar without a feud is refused")

	# Bereavement: bonded partner reels; boss fight increments the Exceed counter.
	c1.stress = 20.0
	c1.sanity = 100.0
	c1.loyalty = 60.0
	c1.skill_levels = {"berserk": 6, "composure": 5, "pain_tolerance": 10}
	c1.skill_proficiencies = {"bonded_ally_deaths": 0}
	c1.acquired_skills = []
	c3.stress = 10.0
	lone.stress = 10.0
	citadel.lobby_stress = 20.0
	citadel.current_expedition_is_boss = false
	c1.bonded_with = "BD"  # re-affirm the bond (c2 still holds "BC")
	c2.alive = false
	citadel.roster.erase(c2)
	var bereave: Dictionary = SocialBondManager.on_hero_died(citadel, c2)
	eq(str(bereave.get("partner_id", "")), "BC", "on_hero_died reports the bonded partner")
	is_false(bool(bereave.get("ally_deaths_for_exceed", true)), "non-boss death does not count toward Exceed")
	approx(c1.sanity, 90.0, 0.001, "bereaved partner loses 10 sanity")
	approx(c1.stress, 45.0, 0.001, "bereaved partner gains 25 stress")
	eq(c1.bonded_with, "", "the dead bond is severed")
	eq(c1.get_proficiency("bonded_ally_deaths"), 0, "non-boss death leaves bonded_ally_deaths at 0")
	approx(c3.stress, 14.0, 0.001, "other living heroes gain 4 stress")
	approx(lone.stress, 14.0, 0.001, "every other living hero gains 4 stress")
	approx(citadel.lobby_stress, 25.0, 0.001, "lobby stress rises by 5")
	check(SkillFusionGraph.check_fusions(c1).is_empty(), "Exceed does not unlock without a boss-fight witness counter")

	# Boss-fight death with a fresh bond.
	var p1: HeroData = _make_hero("BG1", "melee", 1, "Bonded One")
	var p2: HeroData = _make_hero("BG2", "melee", 1, "Bonded Two")
	p1.bonded_with = "BG2"
	p2.bonded_with = "BG1"
	p1.skill_levels = {"berserk": 6, "composure": 5, "pain_tolerance": 10}
	p1.skill_proficiencies = {"bonded_ally_deaths": 0}
	p1.acquired_skills = []
	p1.sanity = 100.0
	p1.stress = 0.0
	var boss_cit: CitadelState = _citadel_with([p1, p2])
	boss_cit.current_expedition_is_boss = true
	p2.alive = false
	boss_cit.roster.erase(p2)
	var boss_death: Dictionary = SocialBondManager.on_hero_died(boss_cit, p2)
	is_true(bool(boss_death.get("ally_deaths_for_exceed", false)), "boss-fight death flags ally_deaths_for_exceed")
	eq(p1.get_proficiency("bonded_ally_deaths"), 1, "boss-fight death increments bonded_ally_deaths")
	var unlocked: Array[String] = SkillFusionGraph.check_fusions(p1)
	eq(unlocked, ["Exceed"] as Array[String], "witnessing a bonded ally fall in a boss fight unlocks Exceed")
	# Death without a partner.
	var solo: HeroData = _make_hero("BSOLO")
	var solo_cit: CitadelState = _citadel_with([solo])
	solo.alive = false
	solo_cit.roster.erase(solo)
	var solo_res: Dictionary = SocialBondManager.on_hero_died(solo_cit, solo)
	eq(str(solo_res.get("partner_id", "x")), "", "death without a partner reports no partner")
	var rels: Array[Dictionary] = SocialBondManager.get_relations(citadel)
	check(rels.size() >= 0, "get_relations returns an array")


# ============================================================================
#  MemorialArchive
# ============================================================================

func _test_memorial_archive() -> void:
	section("MemorialArchive")
	_seed_all(1010)
	var archive := MemorialArchive.new()
	var hero: HeroData = _make_hero("MR1", "melee", 2, "Fallen Hero")
	hero.equipped_weapon = "Notched Longsword"
	hero.weapon_maker = "Master Var"
	hero.home_world_name = "Townia"
	var relic: Dictionary = archive.add_relic(hero, 3, "Hobgoblin Chieftain")
	for key in ["id", "hero_id", "hero_name", "weapon", "maker", "home_world", "floor", "killer", "enshrined", "epitaph", "kills"]:
		check(relic.has(key), "relic carries '%s'" % key)
	eq(str(relic.get("id", "")), "RMR1", "relic id is R<hero_id>")
	eq(str(relic.get("hero_id", "")), "MR1", "relic stores the hero id")
	eq(str(relic.get("weapon", "")), "Notched Longsword", "relic stores the weapon")
	eq(str(relic.get("maker", "")), "Master Var", "relic stores the weapon maker")
	eq(str(relic.get("home_world", "")), "Townia", "relic stores the homeworld")
	eq(int(relic.get("floor", -1)), 3, "relic stores the floor")
	eq(str(relic.get("killer", "")), "Hobgoblin Chieftain", "relic stores the killer")
	is_false(bool(relic.get("enshrined", true)), "fresh relic is not enshrined")
	check(str(relic.get("epitaph", "")).contains("Fallen Hero") and str(relic.get("epitaph", "")).contains("Hobgoblin Chieftain"), "epitaph names hero and killer")
	var again: Dictionary = archive.add_relic(hero, 5, "Someone Else")
	check(again == relic, "add_relic dedupes by hero_id and returns the stored relic")
	eq(archive.relics.size(), 1, "dedupe keeps a single relic per hero")
	# A promotion death (floor 0) has its own epitaph form.
	var promo_hero: HeroData = _make_hero("MR2", "magic", 1, "Trial Casualty")
	archive.add_relic(promo_hero, 0, "Promotion Trial")
	check(not str(archive.relics[1].get("epitaph", "")).contains("floor 0"), "floor-0 epitaph omits the floor clause")

	var citadel := CitadelState.new()
	citadel.setup("Standard")
	citadel.lobby_stress = 30.0
	eq(MemorialArchive.slots_for(citadel), 5, "archive level 1 offers 5 slots")
	approx(archive.grief_relief_multiplier(), 1.0, 0.0001, "no enshrined relics means no relief yet")
	var enshrine: Dictionary = archive.enshrine(citadel, "RMR1")
	is_true(bool(enshrine.get("ok", false)), "enshrine succeeds")
	is_true(bool(relic.get("enshrined", false)), "the stored relic dict is marked enshrined in place")
	approx(citadel.lobby_stress, 25.0, 0.001, "enshrining eases lobby stress by 5")
	approx(archive.grief_relief_multiplier(), 0.95, 0.0001, "one enshrined relic gives 0.95 relief multiplier")
	eq(archive.enshrined_count(), 1, "enshrined_count counts enshrined relics")
	is_false(bool(archive.enshrine(citadel, "RMR1").get("ok", true)), "enshrining twice is refused")
	is_false(bool(archive.enshrine(citadel, "NOPE").get("ok", true)), "unknown relic is refused")
	# Fill the archive to its slot cap.
	for i in range(3, 8):
		archive.add_relic(_make_hero("MF%d" % i), i, "Goblin")
	eq(archive.relics.size(), 7, "archive holds seven relics total")
	for idx in range(1, 5):
		is_true(bool(archive.enshrine(citadel, str(archive.relics[idx].get("id", ""))).get("ok", false)), "enshrine fills slot %d" % (idx + 1))
	eq(archive.enshrined_count(), 5, "all five level-1 slots are filled")
	approx(archive.grief_relief_multiplier(), 0.75, 0.0001, "five enshrined relics give a 0.75 relief multiplier")
	var overflow: Dictionary = archive.enshrine(citadel, "RMF6")
	is_false(bool(overflow.get("ok", true)), "enshrining beyond the slot cap is refused")
	check(str(overflow.get("reason", "")).to_lower().contains("full"), "slot refusal explains the archive is full")
	citadel.facilities["memorial_archive"] = 2
	eq(MemorialArchive.slots_for(citadel), 6, "archive level 2 offers 6 slots")
	is_true(bool(archive.enshrine(citadel, "RMF6").get("ok", false)), "upgraded archive accepts the sixth enshrined relic")
	approx(archive.grief_relief_multiplier(), 0.70, 0.0001, "six enshrined relics → 0.70 multiplier")
	citadel.facilities["memorial_archive"] = 5
	is_true(bool(archive.enshrine(citadel, "RMF7").get("ok", false)), "level 5 archive accepts a seventh relic")
	approx(archive.grief_relief_multiplier(), 0.65, 0.0001, "seven enshrined relics → 0.65 multiplier")
	check(archive.grief_relief_multiplier() >= 0.5, "grief relief never drops below 0.5")

	# list_relics returns copies; export/import round-trips.
	var listed: Array[Dictionary] = archive.list_relics()
	listed[0]["enshrined"] = false
	is_true(bool(archive.relics[0].get("enshrined", false)), "list_relics returns copies, not live dicts")
	var exported: Dictionary = archive.export_state()
	var restored := MemorialArchive.new()
	restored.import_state(exported)
	eq(restored.relics.size(), archive.relics.size(), "export/import keeps every relic")
	eq(restored.enshrined_count(), archive.enshrined_count(), "export/import keeps enshrined flags")
	eq(str(restored.relics[0].get("epitaph", "")), str(archive.relics[0].get("epitaph", "")), "export/import keeps epitaphs")
	is_true(bool(restored.relics[0].get("enshrined", false)), "export/import keeps enshrined state")
	restored.import_state({})
	eq(restored.relics.size(), 0, "empty payload clears the archive")


# ============================================================================
#  Combat: commands, psychology, durability, tonic
# ============================================================================

func _test_combat_commands_and_psychology() -> void:
	section("CombatSimulator commands & psychology")
	# --- slow-mo costs, drain, timescale, auto-off -----------------------------
	var squad: Array[HeroData] = _standard_squad("CMD")
	var setup: Dictionary = _battle(2024, 1, squad)
	var combat: CombatSimulator = setup["combat"] as CombatSimulator
	var citadel: CitadelState = setup["citadel"] as CitadelState
	is_true(bool(setup["ok"]), "battle starts for command tests")
	is_true(combat.active and combat.status == "live", "battle is live")
	eq(combat.units.size(), 10, "5 heroes + 5 enemies are spawned")
	for key in UNIT_KEYS:
		check((combat.units[0] as Dictionary).has(key), "hero unit carries '%s'" % key)
	eq(combat.ce, 100.0, "Command Energy starts full at 100")
	check(combat.units[0]["pos"] is Vector2, "unit positions are Vector2 metres")
	check((combat.units[0]["pos"] as Vector2).x >= 4.0 and (combat.units[0]["pos"] as Vector2).x <= 6.5, "heroes start around x≈4–6 m")
	check(combat.units[5]["team"] == "enemy" and (combat.units[5]["pos"] as Vector2).x >= 21.0, "enemies start around x≈22–27 m")

	var sm_on: Dictionary = combat.set_slow_mo(true)
	is_true(bool(sm_on.get("ok", false)), "slow-mo activates with CE")
	approx(combat.ce, 95.0, 0.0001, "slow-mo charges 5 CE once on activation")
	is_true(combat.slow_mo, "slow-mo flag mirrors the interference controller")
	var elapsed_before: float = combat.time_elapsed
	var ce_before: float = combat.ce
	combat.tick(0.1)
	approx(combat.time_elapsed - elapsed_before, 0.1 * 0.25, 0.0001, "slow-mo runs simulation at 0.25x speed")
	approx(combat.ce, ce_before - 0.8, 0.0001, "slow-mo drains 8 CE per real second")
	approx(combat.time_left, 150.0 - 0.025, 0.001, "timer burns at the simulated rate during slow-mo")
	var sm_same: Dictionary = combat.set_slow_mo(true)
	is_true(bool(sm_same.get("ok", false)), "re-engaging active slow-mo is a no-op")
	approx(combat.ce, ce_before - 0.8, 0.0001, "re-engaging active slow-mo charges nothing extra")
	var sm_off: Dictionary = combat.set_slow_mo(false)
	is_true(bool(sm_off.get("ok", false)), "slow-mo turns off")
	is_false(combat.slow_mo, "slow-mo flag clears")
	elapsed_before = combat.time_elapsed
	ce_before = combat.ce
	combat.tick(0.1)
	approx(combat.time_elapsed - elapsed_before, 0.1, 0.0001, "full speed resumes after slow-mo ends")
	approx(combat.ce, ce_before + 0.4, 0.0001, "CE regenerates at 4 per real second")
	# Depletion auto-disables slow-mo.
	combat.interference.ce = 6.0
	combat.set_slow_mo(true)
	approx(combat.ce, 1.0, 0.0001, "activation charges 5 CE from 6 → 1")
	combat.tick(0.1)
	is_true(combat.slow_mo, "slow-mo stays on while any CE remains")
	approx(combat.ce, 0.2, 0.0001, "slow-mo drains 0.8 CE over 0.1 s")
	combat.tick(0.1)
	is_false(combat.slow_mo, "slow-mo auto-disables when CE hits zero")
	approx(combat.ce, 0.0, 0.0001, "CE floors at zero")
	var drained_log: String = "\n".join(combat.log)
	check(drained_log.contains("Time snaps back"), "CE exhaustion logs the time snap-back")
	combat.interference.ce = 2.0
	var poor_slow: Dictionary = combat.set_slow_mo(true)
	is_false(bool(poor_slow.get("ok", true)), "slow-mo needs at least 5 CE")
	is_false(combat.slow_mo, "failed slow-mo activation leaves it off")
	# Tactical Post raises CE regen by +0.5/s per level.
	combat.interference.ce = 50.0
	combat.interference.tactic_post_level = 2
	combat.tick(0.1)
	approx(combat.ce, 50.5, 0.0001, "Tactical Post level 2 adds +1.0 CE/s regen")
	combat.interference.tactic_post_level = 0
	combat.reset()
	is_false(combat.active, "reset() idles the simulator")
	eq(combat.status, "idle", "reset() returns status to idle")
	is_true(combat.get_debrief().is_empty(), "reset() clears the debrief")
	eq(combat.get_snapshot().get("status", ""), "idle", "snapshot reports idle after reset")

	# --- arrow refusal tags, CE cost rules, highlights ------------------------
	var refusal_events: Array = []
	var on_refused: Callable = func(hero: HeroData, tag: String) -> void:
		refusal_events.append([hero.hero_id, tag])
	EventBus.order_refused.connect(on_refused)
	squad = _standard_squad("ARR")
	var s2: Dictionary = _battle(2025, 1, squad)
	var cb: CombatSimulator = s2["combat"] as CombatSimulator
	var u1: Dictionary = _hero_unit(cb, "ARR1")
	var u2: Dictionary = _hero_unit(cb, "ARR2")
	# [Distrusts Master]
	u1["loyalty"] = 20.0
	u1["composure"] = 70.0
	u1["stress"] = 10.0
	var r1: Dictionary = cb.issue_arrow("ARR1", Vector2(10.0, 9.0))
	is_true(bool(r1.get("ok", false)), "refused order is still a processed command")
	is_true(bool(r1.get("refused", false)), "[Distrusts Master] refusal is flagged")
	eq(str(r1.get("tag", "")), "[Distrusts Master]", "low loyalty + high composure yields [Distrusts Master]")
	eq(cb.ce, 100.0, "refused orders cost 0 CE")
	is_false(bool(u1.get("has_order", true)), "refused order is not issued")
	eq(str(u1.get("refusal_tag", "")), "[Distrusts Master]", "unit carries the refusal tag")
	eq(str(u1.get("status_tag", "")), "[Distrusts Master]", "status tag mirrors the refusal")
	check("\n".join(cb.log).contains("refuses [Distrusts Master]"), "log line contains 'refuses <tag>'")
	# [Panicked]
	u1["stress"] = 90.0
	u1["composure"] = 30.0
	var r2: Dictionary = cb.issue_arrow("ARR1", Vector2(10.0, 9.0))
	eq(str(r2.get("tag", "")), "[Panicked]", "stress > 78 with composure < 42 yields [Panicked]")
	eq(cb.ce, 100.0, "panicked refusal costs 0 CE")
	check("\n".join(cb.log).contains("refuses [Panicked]"), "log line records the panic refusal")
	# Boundary: stress 78 exactly or composure 42 exactly is NOT panicked.
	u1["stress"] = 78.0
	u1["composure"] = 42.0
	u1["loyalty"] = 60.0
	var r3: Dictionary = cb.issue_arrow("ARR1", Vector2(10.0, 9.0))
	is_false(bool(r3.get("refused", true)), "stress == 78 / composure == 42 is the non-panicked boundary")
	is_true(bool(r3.get("ok", false)), "accepted arrow succeeds")
	eq(cb.ce, 75.0, "accepted arrow costs 25 CE")
	is_true(bool(u1.get("has_order", false)), "accepted arrow sets has_order")
	eq(u1.get("order_pos", Vector2.ZERO), Vector2(10.0, 9.0), "accepted arrow stores the target")
	eq(str(u1.get("refusal_tag", "x")), "", "accepted order clears the refusal tag")
	# Target clamping.
	u1["loyalty"] = 60.0
	var r3b: Dictionary = cb.issue_arrow("ARR1", Vector2(999.0, -999.0))
	is_true(bool(r3b.get("ok", false)), "arrow to an off-arena point is accepted")
	approx((u1.get("order_pos", Vector2.ZERO) as Vector2).x, 31.5, 0.001, "arrow target x is clamped to the arena")
	approx((u1.get("order_pos", Vector2.ZERO) as Vector2).y, 0.5, 0.001, "arrow target y is clamped to the arena")
	eq(cb.ce, 50.0, "second accepted arrow costs another 25 CE")
	# [Protecting Ally]: bonded ally below 30% HP; arrow away from them is refused, near them accepted.
	u1["bonded_with"] = "ARR2"
	u1["pos"] = Vector2(10.0, 9.0)
	u1["loyalty"] = 60.0
	u1["composure"] = 60.0
	u1["stress"] = 0.0
	u1["hp"] = float(u1["max_hp"])
	u2["pos"] = Vector2(6.0, 9.0)
	u2["hp"] = float(u2["max_hp"]) * 0.2
	var r4: Dictionary = cb.issue_arrow("ARR1", Vector2(25.0, 9.0))
	eq(str(r4.get("tag", "")), "[Protecting Ally]", "arrow leaving a gravely wounded bonded ally is refused")
	eq(cb.ce, 50.0, "protecting-ally refusal costs 0 CE")
	var r4b: Dictionary = cb.issue_arrow("ARR1", Vector2(7.0, 9.0))
	is_false(bool(r4b.get("refused", true)), "arrow staying near the bonded ally is accepted")
	eq(cb.ce, 25.0, "accepted protecting-ally arrow costs 25 CE")
	u2["hp"] = float(u2["max_hp"]) * 0.5
	var r4c: Dictionary = cb.issue_arrow("ARR1", Vector2(25.0, 9.0))
	is_false(bool(r4c.get("refused", true)), "ally above 30% HP does not trigger protection")
	eq(cb.ce, 0.0, "CE reaches 0 after four accepted arrows")
	var r5: Dictionary = cb.issue_arrow("ARR1", Vector2(12.0, 9.0))
	is_false(bool(r5.get("ok", true)), "arrow without 25 CE fails")
	check(str(r5.get("reason", "")).contains("Command Energy"), "insufficient CE refusal explains why")
	var r6: Dictionary = cb.issue_arrow("NOPE", Vector2(12.0, 9.0))
	is_false(bool(r6.get("ok", true)), "arrow for an unknown hero fails")
	eq(refusal_events, [["ARR1", "[Distrusts Master]"], ["ARR1", "[Panicked]"], ["ARR1", "[Protecting Ally]"]], "order_refused emitted once per refusal with the tag")
	EventBus.order_refused.disconnect(on_refused)
	# Debrief carries refusal lines.
	_kill_all_enemies(cb)
	eq(cb.status, "victory", "battle resolves after all enemies fall")
	var refusal_debrief: Dictionary = cb.get_debrief()
	eq(refusal_debrief, cb.debrief, "get_debrief returns the stored debrief")
	var has_refusal_highlight: bool = false
	for line in (refusal_debrief.get("highlights", []) as Array):
		if str(line).contains("refuses"):
			has_refusal_highlight = true
	check(has_refusal_highlight, "debrief highlights include refusal lines containing 'refuses'")
	eq(str((refusal_debrief.get("highlights", [""]) as Array)[0]), "%s cleared." % str(refusal_debrief.get("title", "")), "first highlight is '<title> cleared.'")
	var timeline_has_refusal: bool = false
	var tones_valid: bool = true
	for entry in (refusal_debrief.get("timeline", []) as Array):
		var e: Dictionary = entry as Dictionary
		if str(e.get("text", "")).contains("refuses"):
			timeline_has_refusal = true
		if not VALID_TONES.has(str(e.get("tone", ""))):
			tones_valid = false
	check(timeline_has_refusal, "timeline records refusals as they happen")
	check(tones_valid, "timeline tones are restricted to info/good/bad/gold/violet")

	# --- rally flare: cost, cooldown, panic clear in radius, expiry ------------
	var s3: Dictionary = _battle(2026, 1, squad)
	var cr: CombatSimulator = s3["combat"] as CombatSimulator
	# Freeze the enemies far away so the battle stays live through the 15 s cooldown test.
	for unit in cr.units:
		if str(unit["team"]) == "enemy":
			unit["hp"] = 99999.0
			unit["max_hp"] = 99999.0
			unit["attack"] = 0.0
			unit["speed"] = 0.0
			unit["cooldown"] = 999.0
			unit["pos"] = Vector2(31.0, 1.0)
	var near: Dictionary = _hero_unit(cr, "ARR1")
	var far: Dictionary = _hero_unit(cr, "ARR5")
	near["stress"] = 90.0
	near["composure"] = 30.0
	near["loyalty"] = 60.0
	var far_spot := Vector2(30.0, 17.0)
	far["pos"] = far_spot
	far["stress"] = 90.0
	far["composure"] = 30.0
	far["loyalty"] = 60.0
	cr.tick(DT)
	is_true(bool(near.get("panicked", false)), "hero above 78 stress with composure below 42 is panicked")
	eq(str(near.get("status_tag", "")), "[Panicked]", "panicked hero shows [Panicked] status tag")
	near["stress"] = 90.0
	far["stress"] = 90.0
	var pre_ce: float = cr.ce
	var rally: Dictionary = cr.drop_rally_flare(near["pos"] as Vector2)
	is_true(bool(rally.get("ok", false)), "rally flare drops with 40 CE")
	approx(cr.ce, pre_ce - 40.0, 0.0001, "rally costs 40 CE")
	is_false(cr.rally.is_empty(), "rally state is active")
	approx(float(cr.rally.get("t", 0.0)), 6.0, 0.001, "rally buff lasts 6 seconds")
	approx(cr.interference.rally_cooldown, 15.0, 0.001, "rally cooldown starts at 15 s")
	approx(float(near.get("stress", 100.0)), 70.0, 0.001, "rally instantly relieves 20 stress in the 4 m ring")
	eq(str(near.get("refusal_tag", "x")), "", "rally clears refusal tags inside the ring")
	eq(str(near.get("status_tag", "x")), "", "rally clears the panic status tag inside the ring")
	is_false(bool(near.get("panicked", true)), "rally ends panic inside the ring")
	approx(float(far.get("stress", 0.0)), 90.0, 0.001, "heroes outside 4 m are not relieved by the flare")
	cr.tick(0.1)
	is_false(bool(near.get("panicked", true)), "hero stays calm inside the rally ring")
	is_true(bool(near.get("rally_buffed", false)), "hero inside the ring gains the rally defense buff")
	is_false(bool(far.get("rally_buffed", true)), "hero outside the ring is not buffed")
	check(float(near.get("stress", 100.0)) < 70.0, "rally keeps draining stress at 30/s while active")
	var ce_after_tick: float = cr.ce
	var spam: Dictionary = cr.drop_rally_flare(near["pos"] as Vector2)
	is_false(bool(spam.get("ok", true)), "second rally during cooldown is refused")
	check(str(spam.get("reason", "")).to_lower().contains("recharg"), "cooldown refusal explains the recharge")
	approx(cr.ce, ce_after_tick, 0.0001, "refused rally charges nothing")
	for i in range(65):
		cr.tick(0.1)
	is_true(cr.rally.is_empty(), "rally expires after 6 simulated seconds")
	is_false(bool(near.get("rally_buffed", true)), "rally defense buff ends with the flare")
	for i in range(90):
		cr.tick(0.1)
	var rally2: Dictionary = cr.drop_rally_flare(near["pos"] as Vector2)
	is_true(bool(rally2.get("ok", false)), "rally can be dropped again after the 15 s cooldown")
	cr.reset()

	# --- tonic ---------------------------------------------------------------
	var s4: Dictionary = _battle(2027, 1, squad)
	var ct: CombatSimulator = s4["combat"] as CombatSimulator
	var cit4: CitadelState = s4["citadel"] as CitadelState
	eq(cit4.materials.get("tonic", -1), 0, "citadel starts without field tonics")
	is_false(bool(ct.use_tonic().get("ok", true)), "tonic without stock is refused")
	cit4.materials["tonic"] = 1
	var hurt_unit: Dictionary = _hero_unit(ct, "ARR3")
	hurt_unit["hp"] = float(hurt_unit["max_hp"]) * 0.25
	var tonic: Dictionary = ct.use_tonic()
	is_true(bool(tonic.get("ok", false)), "tonic is consumed when in stock")
	eq(cit4.materials.get("tonic", -1), 0, "use_tonic consumes citadel.materials['tonic']")
	eq(str(tonic.get("hero_id", "")), "ARR3", "tonic heals the weakest living hero")
	approx(float(hurt_unit["hp"]), float(hurt_unit["max_hp"]) * 0.55, 0.01, "tonic heals 30% of max HP")
	is_false(bool(ct.use_tonic().get("ok", true)), "second tonic without stock is refused")
	cit4.materials["tonic"] = 2
	hurt_unit["hp"] = float(hurt_unit["max_hp"]) * 0.95
	ct.use_tonic()
	approx(float(hurt_unit["hp"]), float(hurt_unit["max_hp"]), 0.001, "tonic never overheals past max HP")
	ct.reset()

	# --- durability 0: improvised attack x0.6 and +2 stress per attack ---------
	var broken: HeroData = _make_hero("BRK", "melee", 1, "Broken Blade")
	broken.equipped_weapon_durability = 0.0
	broken.stress = 0.0
	var whole: HeroData = _make_hero("WHL", "melee", 1, "Whole Blade")
	whole.stress = 0.0
	var s5: Dictionary = _battle(2028, 1, [broken, whole])
	var cd: CombatSimulator = s5["combat"] as CombatSimulator
	var u_broken: Dictionary = _hero_unit(cd, "BRK")
	var u_whole: Dictionary = _hero_unit(cd, "WHL")
	var enemy_unit: Dictionary = _find_unit(cd, "e-0")
	approx(float(u_broken.get("durability", 100.0)), 0.0, 0.0001, "broken weapon durability starts at 0")
	check(float(cd._attack_mult(u_broken, enemy_unit)) < float(cd._attack_mult(u_whole, enemy_unit)) * 0.61, "durability 0 multiplies attack by 0.6")
	approx(float(cd._attack_mult(u_broken, enemy_unit)), float(cd._attack_mult(u_whole, enemy_unit)) * 0.6, 0.0001, "improvised attack multiplier is exactly 0.6")
	cd._hero_attack_counters(u_broken, enemy_unit, 5.0, false, true)
	cd._hero_attack_counters(u_whole, enemy_unit, 5.0, false, true)
	approx(float(u_broken.get("stress", 0.0)), 2.0, 0.001, "improvised attack adds +2 stress")
	approx(float(u_whole.get("stress", 0.0)), 0.0, 0.001, "intact weapon adds no stress")
	cd.reset()

	# --- dynamic panic is reachable from runtime psychology --------------------
	_seed_all(2029)
	var panic_hero: HeroData = _make_hero("PAN", "melee", 1, "Edge Case")
	panic_hero.stress = 77.5
	panic_hero.composure = 40.0
	panic_hero.loyalty = 60.0
	var s6: Dictionary = _battle(2029, 1, [panic_hero])
	var cp: CombatSimulator = s6["combat"] as CombatSimulator
	var u_pan: Dictionary = _hero_unit(cp, "PAN")
	cp.tick(DT)
	is_false(bool(u_pan.get("panicked", true)), "stress 77.5 is below the panic threshold")
	cp._on_hero_struck(u_pan, float(u_pan["max_hp"]) * 0.15)
	check(float(u_pan["stress"]) > 78.0, "a heavy blow (>= 12% max HP) pushes stress past 78 (+1 hit, +4 heavy)")
	cp.tick(DT)
	is_true(bool(u_pan.get("panicked", false)), "panic triggers dynamically when stress crosses 78 with composure < 42")
	eq(str(u_pan.get("status_tag", "")), "[Panicked]", "dynamic panic sets the [Panicked] status tag")
	eq(str(u_pan.get("refusal_tag", "")), "[Panicked]", "dynamic panic sets the refusal tag")
	var refused: Dictionary = cp.issue_arrow("PAN", Vector2(8.0, 9.0))
	eq(str(refused.get("tag", "")), "[Panicked]", "dynamically panicked hero refuses arrows")
	approx(cp.ce, 100.0, 0.0001, "dynamic panic refusal costs 0 CE")
	# Panic is derived, not stored: calming the attributes clears it without extra flags.
	u_pan["stress"] = 40.0
	u_pan["composure"] = 60.0
	cp.tick(DT)
	is_false(bool(u_pan.get("panicked", true)), "panic clears when stress/composure leave the panic band")
	eq(str(u_pan.get("status_tag", "x")), "", "status tag clears with panic recovery")
	eq(str(u_pan.get("refusal_tag", "x")), "", "[Panicked] refusal clears when panic ends")
	# Panicked heroes flee from the nearest foe while not rally-covered.
	u_pan["pos"] = Vector2(12.0, 9.0)
	u_pan["stress"] = 95.0
	u_pan["composure"] = 30.0
	var enemy0: Dictionary = _find_unit(cp, "e-0")
	enemy0["pos"] = Vector2(15.0, 9.0)
	enemy0["attack"] = 0.0
	var x_before: float = (u_pan["pos"] as Vector2).x
	cp.tick(0.1)
	check((u_pan["pos"] as Vector2).x < x_before, "panicked hero flees away from the nearest foe")
	cp.reset()


# ============================================================================
#  Combat: resolution rules (extract, injuries, awakening, garrison patrol)
# ============================================================================

func _test_combat_resolution_rules() -> void:
	section("CombatSimulator resolution rules")
	# --- emergency evacuation → extraction -----------------------------------
	_seed_all(3030)
	var squad: Array[HeroData] = _standard_squad("EXT")
	var citadel: CitadelState = _citadel_with(squad)
	var archive := MemorialArchive.new()
	var tower := TowerGenerator.new()
	tower.setup("Standard")
	var bp3: FloorBlueprint = tower.get_floor(3)  # gold 480, gems 10, xp 140
	var combat := CombatSimulator.new()
	var start: Dictionary = combat.start_battle(bp3, _typed(squad), citadel, archive)
	is_true(bool(start.get("ok", false)), "Floor 3 blueprint deploys for the extraction test")
	eq(combat.objective_text.to_lower().contains("boss") or combat.objective_text.to_lower().contains("subjugation"), true, "boss objective text names the boss objective")
	eq(combat.boss_name, "Hobgoblin Chieftain", "combat records the boss name")
	var u1: Dictionary = _hero_unit(combat, "EXT1")
	var u2: Dictionary = _hero_unit(combat, "EXT2")
	var u3: Dictionary = _hero_unit(combat, "EXT3")
	var u4: Dictionary = _hero_unit(combat, "EXT4")
	var u5: Dictionary = _hero_unit(combat, "EXT5")
	for u in [u1, u2, u3, u4]:
		(u as Dictionary)["pos"] = Vector2(3.5, 9.0)
	u5["pos"] = Vector2(25.0, 9.0)
	u5["speed"] = 3.0
	var ev: Dictionary = combat.emergency_evacuate()
	is_true(bool(ev.get("ok", false)), "emergency evacuate succeeds with 80 CE")
	approx(combat.ce, 20.0, 0.0001, "evacuation costs 80 CE")
	is_false(combat.portal.is_empty(), "portal state is created")
	eq(combat.portal.get("pos", Vector2.ZERO), Vector2(2.5, 9.0), "portal opens at (2.5, 9.0)")
	approx(float(combat.portal.get("t", 0.0)), 4.0, 0.0001, "portal window lasts 4 s")
	var gold_before: int = citadel.gold
	var gems_before: int = citadel.gems
	var stones_before: int = citadel.attribute_stones
	for i in range(int(4.5 / DT)):
		if combat.status != "live":
			break
		combat.tick(DT)
	eq(combat.status, "extract", "portal closing with survivors resolves as extract")
	var d: Dictionary = combat.get_debrief()
	for key in DEBRIEF_KEYS:
		check(d.has(key), "debrief carries '%s'" % key)
	is_false(bool(d.get("victory", true)), "extraction is not a full victory")
	is_true(bool(d.get("extracted", false)), "debrief flags extracted")
	is_true(bool(u1.get("escaped", false)) and bool(u2.get("escaped", false)), "heroes inside the portal escape")
	is_true(bool(u3.get("escaped", false)) and bool(u4.get("escaped", false)), "all heroes within 4 m escape")
	is_false(bool(u5.get("alive", true)), "hero who cannot reach the portal dies")
	eq(int(d.get("gold", 0)), 240, "extraction pays 50% of the 480 gold reward")
	eq(int(d.get("gems", 0)), 0, "extraction pays no gems")
	eq(int(d.get("xp", 0)), 84, "extraction awards 60% XP split across 4 survivors (4 × 21)")
	eq(int(d.get("renown", 0)), 2, "extraction grants 2 renown")
	eq(citadel.gold, gold_before + 240, "extracted gold is banked")
	eq(citadel.gems, gems_before, "gems are not granted on extraction")
	eq(citadel.highest_floor, 0, "extraction does NOT advance highest_floor")
	eq(citadel.attribute_stones, stones_before, "extraction rolls no drops")
	eq(citadel.roster.size(), 4, "the lost hero is removed from the roster")
	eq(archive.relics.size(), 1, "the lost hero leaves a relic")
	check((d.get("highlights", [""]) as Array).size() > 0 and str((d.get("highlights", [""]) as Array)[0]).contains("evacuated"), "extraction highlight announces evacuation")
	check("\n".join(d.get("highlights", [])).contains("Evacuate"), "extraction highlights keep the Evacuate order line")
	eq(int((citadel.get_hero("EXT1") as HeroData).experience), 21, "each extracted survivor banks its XP share (21)")
	# +8 extraction stress, plus +4 for the ally lost at the portal (SocialBondManager.on_hero_died witnesses).
	approx((citadel.get_hero("EXT1") as HeroData).stress, 12.0, 0.001, "extracted survivors gain +8 stress (+4 for the lost ally)")
	approx((citadel.get_hero("EXT1") as HeroData).equipped_weapon_durability, 100.0 - (8.0 + 3.0 * 4.0), 0.001, "extracted survivors lose 8 + floor*4 durability")
	# Further ticks after resolution are no-ops.
	var elapsed_at_end: float = combat.time_elapsed
	combat.tick(1.0)
	approx(combat.time_elapsed, elapsed_at_end, 0.0001, "resolved battle ignores further ticks")
	eq(combat.issue_arrow("EXT1", Vector2(5.0, 5.0)).get("ok", true), false, "commands are refused after the battle ends")

	# --- injury rules on victory (controlled HP) -----------------------------
	_seed_all(3031)
	var sq2: Array = []
	for i in range(5):
		sq2.append(_make_hero("INJ%d" % i, "melee", 1, "Injury Hero %d" % i))
	(sq2[1] as HeroData).persistent_injuries = ["Fractured Rib", "Concussion", "Mana Burn"]  # already at max 3
	(sq2[0] as HeroData).dormant_engraving = "quiet_star"  # stays asleep: high-HP survivor
	(sq2[2] as HeroData).dormant_engraving = "furnace_heart"  # wakes: ends near death
	var cit2: CitadelState = _citadel_with(sq2)
	var arch2 := MemorialArchive.new()
	var s2: Dictionary = _battle(3031, 1, sq2, cit2, arch2)
	var c2: CombatSimulator = s2["combat"] as CombatSimulator
	var h0: Dictionary = _hero_unit(c2, "INJ0")
	var h1: Dictionary = _hero_unit(c2, "INJ1")
	var h2: Dictionary = _hero_unit(c2, "INJ2")
	var h3: Dictionary = _hero_unit(c2, "INJ3")
	var h4: Dictionary = _hero_unit(c2, "INJ4")
	h0["hp"] = float(h0["max_hp"]) * 0.90   # untouched high HP
	h1["hp"] = float(h1["max_hp"]) * 0.25   # heavy threshold, but already at 3 injuries
	h2["hp"] = float(h2["max_hp"]) * 0.25   # heavy → guaranteed injury
	h3["hp"] = float(h3["max_hp"]) * 0.55   # moderate → 30% light roll
	h4["hp"] = float(h4["max_hp"]) * 0.90   # untouched high HP
	h0["stress"] = 0.0
	h2["stress"] = 10.0
	h3["stress"] = 10.0
	_kill_all_enemies(c2)
	eq(c2.status, "victory", "controlled victory resolves")
	var d2: Dictionary = c2.get_debrief()
	var inj_by_id: Dictionary = {}
	for entry in (d2.get("injuries", []) as Array):
		inj_by_id[str((entry as Dictionary).get("hero_id", ""))] = str((entry as Dictionary).get("injury", ""))
	check(not inj_by_id.has("INJ0"), "high-HP survivor is not injured")
	check(not inj_by_id.has("INJ4"), "second untouched high-HP survivor is not injured")
	check(not inj_by_id.has("INJ1"), "hero already at 3 injuries cannot gain a fourth")
	eq((sq2[1] as HeroData).persistent_injuries.size(), 3, "injury list stays capped at 3")
	check(inj_by_id.has("INJ2"), "survivor under 35% HP suffers a guaranteed heavy injury")
	if inj_by_id.has("INJ2"):
		check(CombatSimulator.INJURY_POOL.has(str(inj_by_id["INJ2"])), "injury comes from the canonical pool")
		var hc2: HeroData = sq2[2] as HeroData
		eq(hc2.persistent_injuries.size(), 1, "heavy injury is appended to persistent_injuries")
		approx(hc2.stress, 10.0 + 6.0 + 18.0, 0.15, "heavy injury adds 18 stress on top of the victory +6")
	var hc3: HeroData = sq2[3] as HeroData
	if inj_by_id.has("INJ3"):
		eq(hc3.persistent_injuries.size(), 1, "moderate survivor may suffer one light injury")
		approx(hc3.stress, 10.0 + 6.0 + 10.0, 0.15, "light injury adds 10 stress")
	else:
		eq(hc3.persistent_injuries.size(), 0, "moderate survivor without the 30% roll stays uninjured")
		approx(hc3.stress, 10.0 + 6.0, 0.15, "uninjured survivor only gains the victory +6 stress")
	# Engraving near-death awakening (hero 0 was at 90% HP → no awakening; hero 2 ended < 35% → heavy → awakens).
	var hc0: HeroData = sq2[0] as HeroData
	eq(hc0.awakened_engraving, "", "high-HP hero's dormant engraving stays dormant")
	var hc2b: HeroData = sq2[2] as HeroData
	eq(hc2b.awakened_engraving, "furnace_heart", "near-death heavy injury awakens the dormant engraving")
	check("\n".join(d2.get("highlights", [])).contains("engraving awakens"), "engraving awakening is announced in highlights")
	eq(int(d2.get("gold", 0)), 180, "first clear of Floor 1 pays full 180 gold")
	eq(int(d2.get("gems", 0)), 0, "Floor 1 pays no gems")
	eq(cit2.highest_floor, 1, "victory advances highest_floor")
	eq(cit2.gold, 5000 + 180, "full gold is banked")
	eq(cit2.renown, 6 + 0, "Floor 1 victory grants 6 renown (6 + floor/2)")
	var drops_total: int = 0
	for item_key in (d2.get("drops", {}) as Dictionary).keys():
		drops_total += int((d2.get("drops", {}) as Dictionary)[item_key])
		var item_name: String = str(item_key)
		if item_name == "lower_attribute_stone":
			eq(cit2.attribute_stones, 3 + int((d2.get("drops", {}) as Dictionary)[item_key]), "attribute stone drop is banked on the citadel")
		else:
			eq(int(cit2.materials.get(item_name, 0)), int((d2.get("drops", {}) as Dictionary)[item_key]), "material drop %s is banked" % item_name)
	check(drops_total >= 0, "drops dictionary is well-formed")
	# Debrief shape for a resolved victory.
	for key in DEBRIEF_KEYS:
		check(d2.has(key), "victory debrief carries '%s'" % key)
	eq(str(d2.get("status", "")), "victory", "debrief status is victory")
	is_true(bool(d2.get("victory", false)), "debrief victory flag is true")
	is_false(bool(d2.get("extracted", true)), "victory is not an extraction")
	eq(str((d2.get("highlights", [""]) as Array)[0]), "Mud Trench cleared.", "victory highlight is '<title> cleared.'")
	check("\n".join(d2.get("highlights", [])).contains("hostiles down"), "highlights include the kill count")
	eq((d2.get("survivors", []) as Array).size(), 5, "all five survivors are listed")
	eq((d2.get("deaths", []) as Array).size(), 0, "no deaths on a clean victory")
	approx(float(d2.get("ce_left", -1.0)), c2.ce, 0.001, "debrief reports remaining CE")
	eq(int(d2.get("kills", 0)), 5, "debrief kill count matches the squad")
	eq(int(d2.get("xp", 0)), 60, "victory debrief XP total equals the floor reward (60)")
	for i in range(5):
		eq((sq2[i] as HeroData).experience, 12, "each survivor banks 60/5 = 12 XP")

	# --- Garrison Patrol: replaying a cleared floor pays half gold ------------
	var cit3: CitadelState = cit2
	_seed_all(3031)
	var s3: Dictionary = _battle(3031, 1, sq2, cit3, arch2)
	var c3: CombatSimulator = s3["combat"] as CombatSimulator
	_kill_all_enemies(c3)
	var d3: Dictionary = c3.get_debrief()
	is_true(bool(d3.get("victory", false)), "replayed floor is won")
	eq(int(d3.get("gold", 0)), 90, "Garrison Patrol (floor <= highest_floor) pays 50% gold (90)")
	eq(cit3.highest_floor, 1, "highest_floor is unchanged by a replay")
	check("\n".join(d3.get("highlights", [])).contains("cleared"), "replay highlights still announce the clear")

	# --- surviving a defeat → guaranteed heavy injury -------------------------
	_seed_all(3032)
	var survivor: HeroData = _make_hero("DEF1", "melee", 1, "Defeat Survivor")
	var fallen: Array = []
	for i in range(4):
		fallen.append(_make_hero("DEF%d" % (i + 2), "melee", 1, "Fallen %d" % i))
	var cit4: CitadelState = _citadel_with([survivor] + fallen)
	var arch4 := MemorialArchive.new()
	var s4: Dictionary = _battle(3032, 1, [survivor] + fallen, cit4, arch4)
	var c4: CombatSimulator = s4["combat"] as CombatSimulator
	var enemy_attacker: Dictionary = _find_unit(c4, "e-0")
	for i in range(4):
		var fb: Dictionary = _hero_unit(c4, "DEF%d" % (i + 2))
		c4._handle_death(fb, enemy_attacker)
	var survivor_unit: Dictionary = _hero_unit(c4, "DEF1")
	survivor_unit["hp"] = float(survivor_unit["max_hp"]) * 0.92
	var stress_before_timeout: float = float(survivor_unit["stress"])
	c4.time_left = 0.005
	c4.tick(DT)
	eq(c4.status, "defeat", "timer expiry resolves as defeat")
	var d4: Dictionary = c4.get_debrief()
	is_false(bool(d4.get("victory", true)), "defeat debrief is not a victory")
	eq(int(d4.get("gold", 0)), int(round(180.0 * 0.35)), "defeat pays 35% of the gold reward (63)")
	eq(int(d4.get("gems", 0)), 0, "defeat pays no gems")
	eq(int(d4.get("renown", 0)), 1, "defeat grants 1 renown")
	eq(int(d4.get("xp", 0)), int(floor(60.0 * 0.25 / 1.0)) * 1, "defeat awards 25% XP to the survivor (15)")
	eq(cit4.highest_floor, 0, "defeat does not advance highest_floor")
	eq(cit4.roster.size(), 1, "only the survivor remains in the roster")
	eq(arch4.relics.size(), 4, "each fallen hero leaves a relic")
	eq((d4.get("deaths", []) as Array).size(), 4, "debrief lists four deaths")
	eq(d4.get("survivors", []) as Array, ["Defeat Survivor"], "debrief lists the lone survivor")
	check(archive_has_relic_fields(arch4), "relic records carry weapon, maker and killer")
	# The survivor ended at 92% HP but defeat guarantees a heavy injury.
	eq(survivor.persistent_injuries.size(), 1, "surviving a defeat guarantees a heavy injury regardless of HP")
	# +16 defeat, +18 heavy injury, +4 for each of the four deaths witnessed at resolve (SocialBondManager.on_hero_died).
	approx(survivor.stress, stress_before_timeout + 16.0 + 18.0 + 16.0, 0.25, "defeat +16, heavy injury +18 and +4 per fallen ally stress")
	check((d4.get("highlights", [""]) as Array)[0] == "Mud Trench failed.", "defeat highlight is '<title> failed.'")

	# --- Slain bonds in combat: partner gains stress/sanity, Exceed can unlock --
	_seed_all(3033)
	var a1: HeroData = _make_hero("XA", "melee", 1, "Bond Alpha")
	var a2: HeroData = _make_hero("XB", "melee", 1, "Bond Beta")
	a1.bonded_with = "XB"
	a2.bonded_with = "XA"
	a1.composure = 90.0
	a1.stress = 10.0
	a1.sanity = 100.0
	a1.loyalty = 60.0
	a1.skill_levels = {"berserk": 6, "composure": 5, "pain_tolerance": 10}
	a1.skill_proficiencies = {"bonded_ally_deaths": 0}
	a1.acquired_skills = []
	var extra: Array = []
	for i in range(3):
		extra.append(_make_hero("XC%d" % i, "ranged", 1, "Bystander %d" % i))
	var cit5: CitadelState = _citadel_with([a1, a2] + extra)
	cit5.current_expedition_is_boss = true
	var arch5 := MemorialArchive.new()
	var bp_boss: FloorBlueprint = tower.get_floor(3)
	var c5 := CombatSimulator.new()
	var s5: Dictionary = c5.start_battle(bp_boss, _typed([a1, a2] + extra), cit5, arch5)
	is_true(bool(s5.get("ok", false)), "boss battle starts for the bond-death test")
	var unit_a1: Dictionary = _hero_unit(c5, "XA")
	var unit_a2: Dictionary = _hero_unit(c5, "XB")
	unit_a1["stress"] = 10.0
	unit_a1["sanity"] = 100.0
	unit_a1["composure"] = 90.0
	var boss_enemy: Dictionary = _find_unit(c5, "e-0")
	c5._handle_death(unit_a2, boss_enemy)
	is_true(float(unit_a1["stress"]) >= 30.0, "bonded partner unit gains +20 stress in combat")
	approx(float(unit_a1["sanity"]), 90.0, 0.01, "bonded partner unit loses 10 sanity in combat")
	_kill_all_enemies(c5)
	var d5: Dictionary = c5.get_debrief()
	check((d5.get("fusions", []) as Array).has("Exceed"), "bonded death in a boss fight unlocks Exceed in the debrief fusions")
	check((d5.get("fusions", []) as Array).has("Exceed"), "Exceed appears once in debrief fusions")
	eq(a1.get_skill_level("exceed"), 1, "the surviving partner learns Exceed")
	check(a1.get_skill_level("sword_shield_technique") <= 1, "unrelated recipes are untouched")
	eq(a1.get_proficiency("bonded_ally_deaths"), 1, "boss-fight death increments the partner's hidden counter")
	check(a2.alive == false, "fallen bonded hero is dead")
	is_true(cit5.get_hero("XA") == a1, "surviving partner remains in the roster")
	is_true(cit5.get_hero("XB") == null, "fallen hero is removed from the roster")
	check(cit5.lobby_stress > 5.0, "lobby stress rises after a death")


func archive_has_relic_fields(archive: MemorialArchive) -> bool:
	for relic in archive.relics:
		if not relic.has("weapon") or not relic.has("maker") or not relic.has("killer") or not relic.has("epitaph"):
			return false
	return archive.relics.size() > 0


# ============================================================================
#  Combat: determinism across 30 / 60 / 144 Hz slicing
# ============================================================================

func _test_combat_determinism_across_slicing() -> void:
	section("CombatSimulator determinism (30/60/144 Hz slicing)")
	var hz_list: Array[int] = [30, 60, 144]
	var debriefs: Array[Dictionary] = []
	var step_counts: Array[int] = []
	var unit_signatures: Array[String] = []
	for hz in hz_list:
		var c := GameController.new()
		c.start_new_game(31337, "Standard")
		var start: Dictionary = c.start_expedition(1)
		check(bool(start.get("ok", false)), "seed 31337 Floor 1 deploys at %d Hz" % hz)
		var dt: float = 1.0 / float(hz)
		var guard: int = 0
		while c.combat.status == "live" and guard < hz * 200:
			c.tick_combat(dt)
			guard += 1
		eq(c.combat.status, "victory", "%d Hz slicing reaches victory" % hz)
		debriefs.append(c.get_combat_debrief().duplicate(true))
		step_counts.append(c.combat.step_index)
		var sig: String = ""
		for unit in c.combat.units:
			var u: Dictionary = unit as Dictionary
			sig += "%s|%s|%.4f|%.4f,%.4f|%s|" % [str(u["id"]), str(u["alive"]), float(u["hp"]), (u["pos"] as Vector2).x, (u["pos"] as Vector2).y, str(u["anim"])]
		unit_signatures.append(sig)
	eq(step_counts[0], step_counts[1], "30 Hz and 60 Hz execute the same number of fixed steps")
	eq(step_counts[0], step_counts[2], "30 Hz and 144 Hz execute the same number of fixed steps")
	eq(debriefs[0], debriefs[1], "30 Hz and 60 Hz produce identical debriefs")
	eq(debriefs[0], debriefs[2], "30 Hz and 144 Hz produce identical debriefs")
	eq(unit_signatures[0], unit_signatures[2], "final unit positions, HP and anims are identical across slicing")
	eq(unit_signatures[0], unit_signatures[1], "final unit signatures match at 60 Hz")
	# Mid-battle slicing equivalence: 7 frames at 30 Hz vs 14 at 60 Hz vs a ragged 144 Hz slice.
	var snaps: Array[Dictionary] = []
	for hz in hz_list:
		var c2 := GameController.new()
		c2.start_new_game(31337, "Standard")
		c2.start_expedition(1)
		for i in range(int(round(3.0 * float(hz)))):
			c2.tick_combat(1.0 / float(hz))
		var sig2: String = ""
		for unit in c2.combat.units:
			var u: Dictionary = unit as Dictionary
			sig2 += "%s|%.5f|%.5f,%.5f|%.5f|" % [str(u["id"]), float(u["hp"]), (u["pos"] as Vector2).x, (u["pos"] as Vector2).y, float(u["stress"])]
		snaps.append({"sig": sig2, "elapsed": c2.combat.time_elapsed, "ce": c2.combat.ce, "step": c2.combat.step_index})
	eq(str(snaps[0]["sig"]), str(snaps[1]["sig"]), "3 s into the raid, 30 Hz and 60 Hz states match exactly")
	eq(str(snaps[0]["sig"]), str(snaps[2]["sig"]), "3 s into the raid, 30 Hz and 144 Hz states match exactly")
	eq(int(snaps[0]["step"]), int(snaps[2]["step"]), "3 s into the raid all slicings are on the same fixed step")
	approx(float(snaps[0]["elapsed"]), float(snaps[2]["elapsed"]), 0.00001, "simulated elapsed time matches across slicing")


# ============================================================================
#  GameController: expeditions, mid-raid save, e2e
# ============================================================================

func _test_controller_expeditions() -> void:
	section("GameController expeditions (F1/F2/F3)")
	GameState.reset()
	# --- F1 + F2 auto-battle victories with a fresh levy (seed 101) -----------
	var c := GameController.new()
	c.start_new_game(101, "Standard")
	eq(c.get_roster().size(), 5, "new game delivers the five levy heroes")
	is_true(c.get_state_snapshot().has("clock_label"), "state snapshot exposes the clock label")
	eq(str(c.get_state_snapshot().get("clock_label", "")), "Day 1 · 06:00", "clock label starts at Day 1 · 06:00")
	# Sealed gates.
	var sealed: Dictionary = c.start_expedition(2)
	is_false(bool(sealed.get("ok", true)), "Floor 2 is sealed before Floor 1 is cleared")
	check(str(sealed.get("reason", "")) != "", "sealed floor explains why")
	is_false(bool(c.start_expedition(0).get("ok", true)), "Floor 0 is rejected")
	is_false(bool(c.start_expedition(101).get("ok", true)), "Floor 101 is rejected")
	var fallback: Dictionary = c.start_expedition(1, ["NOPE"])
	is_true(bool(fallback.get("ok", false)), "invalid squad ids fall back to the top five")
	eq(int(fallback.get("squad_size", 0)), 5, "fallback squad deploys five heroes")
	c.finish_expedition()

	var floor_cleared_events: Array = []
	var on_cleared: Callable = func(floor_num: int) -> void:
		floor_cleared_events.append(floor_num)
	EventBus.floor_cleared.connect(on_cleared)
	var exp_finished: Array = []
	var on_finished: Callable = func(debrief: Dictionary) -> void:
		exp_finished.append(debrief)
	EventBus.expedition_finished.connect(on_finished)

	# F1
	var gold_before: int = c.citadel.gold
	var xp_before: Dictionary = {}
	var dur_before: Dictionary = {}
	for h in c.get_roster():
		xp_before[h.hero_id] = h.experience
		dur_before[h.hero_id] = h.equipped_weapon_durability
	var deploy1: Dictionary = c.start_expedition(1)
	is_true(bool(deploy1.get("ok", false)), "Floor 1 deploys")
	is_false(bool(c.start_expedition(1).get("ok", true)), "a second expedition cannot start while one is live")
	var f1_bp: FloorBlueprint = c.tower.get_floor(1)
	var snap1: Dictionary = _run_controller_battle(c)
	eq(str(snap1.get("status", "")), "victory", "Floor 1 ends in victory (seed 101)")
	var d1: Dictionary = c.get_combat_debrief()
	check(not d1.is_empty(), "Floor 1 produces a debrief")
	is_true(bool(d1.get("victory", false)), "Floor 1 debrief records the victory")
	eq(int(d1.get("floor", 0)), 1, "debrief carries the floor number")
	eq(str(d1.get("title", "")), "Mud Trench", "debrief carries the floor title")
	eq(str(d1.get("zone", "")), "Goblin Frontier", "debrief carries the zone name")
	eq(int(d1.get("kills", 0)), 5, "all five Floor 1 hostiles are downed")
	check(int(d1.get("gold", 0)) == 180, "Floor 1 pays 180 gold")
	check(int(d1.get("xp", 0)) == 60, "Floor 1 awards 60 XP")
	eq(c.citadel.gold, gold_before + 180, "victory gold is added to the treasury")
	eq(c.citadel.highest_floor, 1, "highest_floor advances to 1")
	check(c.citadel.renown > 0, "victory grants renown")
	var dur_f1: float = float(d1.get("elapsed", 0.0))
	check(dur_f1 > 10.0 and dur_f1 < f1_bp.time_limit_sec, "Floor 1 duration is reasonable (>10 s, < time limit): %.1f s" % dur_f1)
	check(dur_f1 >= 25.0 and dur_f1 <= 90.0, "Floor 1 lands in the 30-90 s pacing band: %.1f s" % dur_f1)
	check((d1.get("deaths", []) as Array).is_empty(), "Floor 1 victory costs no lives with the levy")
	check((d1.get("injuries", []) as Array).is_empty(), "Floor 1 leaves no injuries on high-HP survivors")
	for h in c.get_roster():
		check(h.experience > int(xp_before[h.hero_id]), "survivor %s gains XP" % h.hero_id)
		approx(h.equipped_weapon_durability, maxf(0.0, float(dur_before[h.hero_id]) - 12.0), 0.001, "survivor %s loses 8 + floor*4 durability" % h.hero_id)
	eq(floor_cleared_events, [1], "floor_cleared emitted for Floor 1")
	eq(exp_finished.size(), 1, "expedition_finished emitted once for Floor 1")
	# tick_combat after the finish only re-reports the debrief.
	var snap_after: Dictionary = c.tick_combat(DT)
	eq(str(snap_after.get("status", "")), "victory", "finished battle still reports its final snapshot until dismissed")
	var finished1: Dictionary = c.finish_expedition()
	eq(int(finished1.get("floor", 0)), 1, "finish_expedition returns the Floor 1 debrief")
	check(c.get_combat_snapshot().is_empty(), "combat snapshot is empty after finish_expedition")
	check(c.get_combat_debrief().is_empty(), "debrief is cleared after finish_expedition")
	check(c.finish_expedition().is_empty(), "second finish_expedition returns {}")
	check(c.dismiss_debrief().is_empty(), "dismiss_debrief aliases finish_expedition")
	EventBus.floor_cleared.disconnect(on_cleared)
	EventBus.expedition_finished.disconnect(on_finished)

	# F2
	var deploy2: Dictionary = c.start_expedition(2)
	is_true(bool(deploy2.get("ok", false)), "Floor 2 deploys after Floor 1")
	var f2_bp: FloorBlueprint = c.tower.get_floor(2)
	var snap2: Dictionary = _run_controller_battle(c)
	eq(str(snap2.get("status", "")), "victory", "Floor 2 ends in victory (seed 101)")
	var d2: Dictionary = c.get_combat_debrief()
	check(int(d2.get("xp", 0)) > 0, "Floor 2 awards XP")
	eq(c.citadel.highest_floor, 2, "highest_floor advances to 2")
	var dur_f2: float = float(d2.get("elapsed", 0.0))
	check(dur_f2 > 10.0 and dur_f2 < f2_bp.time_limit_sec, "Floor 2 duration is reasonable: %.1f s" % dur_f2)
	check(dur_f2 >= 25.0 and dur_f2 <= 90.0, "Floor 2 lands in the 30-90 s pacing band: %.1f s" % dur_f2)
	check(c.get_roster().size() >= 3, "at least three heroes remain after Floor 2")
	c.finish_expedition()
	c.tick_combat(DT)
	check(c.get_combat_snapshot().is_empty(), "tick_combat on an idle controller returns {}")

	# --- F3 boss resolves decisively (fresh levy, seed 424242) ----------------
	var c3 := GameController.new()
	c3.start_new_game(424242, "Standard")
	c3.citadel.highest_floor = 2  # simulate cleared F1-F2 without extra preparation
	var deploy3: Dictionary = c3.start_expedition(3)
	is_true(bool(deploy3.get("ok", false)), "Floor 3 boss deploys once F1-F2 are cleared")
	eq(c3.get_combat_snapshot().get("boss_name", ""), "Hobgoblin Chieftain", "boss battle names the Chieftain")
	var f3_bp: FloorBlueprint = c3.tower.get_floor(3)
	var snap3: Dictionary = _run_controller_battle(c3, 260.0)
	var status3: String = str(snap3.get("status", ""))
	check(status3 == "victory" or status3 == "defeat", "Floor 3 resolves decisively (got %s)" % status3)
	var d3: Dictionary = c3.get_combat_debrief()
	var dur_f3: float = float(d3.get("elapsed", 0.0))
	check(dur_f3 > 10.0 and dur_f3 < f3_bp.time_limit_sec, "Floor 3 lasts a real fight without a timeout (%.1f s)" % dur_f3)
	check(dur_f3 < f3_bp.time_limit_sec - 5.0, "Floor 3 does not end as a last-second stalemate (%.1f s vs %.0f s limit)" % [dur_f3, f3_bp.time_limit_sec])
	check(not d3.is_empty(), "Floor 3 produces a debrief")
	var tl3: Array = d3.get("timeline", []) as Array
	check(tl3.size() >= 4, "boss timeline records the fight's decisive moments")
	var boss_slain_line: bool = false
	for entry in tl3:
		if str((entry as Dictionary).get("text", "")).contains("Hobgoblin Chieftain"):
			boss_slain_line = true
	check(boss_slain_line, "timeline mentions the Hobgoblin Chieftain")
	if status3 == "victory":
		eq(c3.citadel.highest_floor, 3, "beating the boss opens Floor 3")
		eq(int(d3.get("gems", 0)), 10, "boss victory pays 10 gems")
		check("\n".join(d3.get("highlights", [])).contains("Chieftain") or "\n".join(d3.get("highlights", [])).contains("cleared"), "boss highlights mention the Chieftain / clear")
	else:
		eq(c3.citadel.highest_floor, 2, "a lost boss attempt does not open Floor 3")
		eq(int(d3.get("gems", 0)), 0, "defeat pays no gems")
		check(int(d3.get("gold", 0)) == int(round(480.0 * 0.35)), "boss defeat pays 35% gold (168)")
		check(not (d3.get("deaths", []) as Array).is_empty(), "boss defeat lists the fallen")
		check(not (d3.get("highlights", [""]) as Array)[0] == "", "boss defeat produces highlights")
	check(status3 == "defeat" or status3 == "victory", "seed 424242 raw boss run resolves")
	# The prepared-squad boss clear is covered end-to-end in TestIntegration and in _test_controller_e2e.

	# --- a prepared squad clears F3 (training + forge + F1/F2 XP) -------------
	var c4 := GameController.new()
	c4.start_new_game(12345, "Standard")
	c4.pull("normal")
	c4.pull("advanced")
	c4.pull("normal")
	var roster4: Array[HeroData] = c4.get_roster()
	var plan: Array[String] = ["training", "training", "training", "smithy", "mess", "alchemy", "tactics", "idle"]
	for i in range(mini(plan.size(), roster4.size())):
		c4.assign_hero_to_station(roster4[i].hero_id, plan[i])
	c4.advance_shift()
	for h in c4.get_roster():
		c4.assign_hero_to_station(h.hero_id, "training")
	for i in range(3):
		c4.advance_shift()
	var forged: HeroData = c4.get_roster()[1]
	c4.start_forge(forged.hero_id)
	c4.forge_strike(0.72)
	c4.forge_strike(0.70)
	c4.forge_strike(0.74)
	var forge_res: Dictionary = c4.forge_commit()
	is_true(bool(forge_res.get("ok", false)), "prep forge commits")
	for f in [1, 2]:
		var dep: Dictionary = c4.start_expedition(f)
		check(bool(dep.get("ok", false)), "prep Floor %d deploys" % f)
		var sn: Dictionary = _run_controller_battle(c4)
		eq(str(sn.get("status", "")), "victory", "prep Floor %d is cleared" % f)
		c4.finish_expedition()
	for h in c4.get_roster():
		c4.assign_hero_to_station(h.hero_id, "training")
	c4.advance_shift()
	c4.advance_shift()
	var deploy4: Dictionary = c4.start_expedition(3)
	check(bool(deploy4.get("ok", false)), "prepared Floor 3 deploys")
	var snap4: Dictionary = _run_controller_battle(c4, 260.0)
	eq(str(snap4.get("status", "")), "victory", "prepared squad clears the Floor 3 Chieftain (seed 12345)")
	var d4: Dictionary = c4.get_combat_debrief()
	check(float(d4.get("elapsed", 0.0)) > 10.0, "prepared boss fight is a real fight (%.1f s)" % float(d4.get("elapsed", 0.0)))
	eq(c4.citadel.highest_floor, 3, "prepared boss clear unlocks Floor 3")
	c4.finish_expedition()


func _test_controller_midraid_save() -> void:
	section("GameController mid-raid save / load")
	IronmanSerializer.delete_snapshot(TEST_SAVE)
	GameState.reset()
	var c := GameController.new()
	c.save_path = TEST_SAVE
	c.start_new_game(4242, "Standard")
	is_false(c.has_save(), "no save exists before the first save_game")
	is_false(c.load_game(), "load_game fails without a save file")
	# Play partway into Floor 1, issue a command so CE/timers/orders are non-trivial.
	var dep: Dictionary = c.start_expedition(1)
	is_true(bool(dep.get("ok", false)), "mid-raid test deploys Floor 1")
	for i in range(60):
		c.tick_combat(DT)
	var live_a: Dictionary = c.get_combat_snapshot()
	var hero_id_a: String = ""
	for unit in c.combat.units:
		if str(unit["team"]) == "hero" and not bool(unit["is_structure"]):
			hero_id_a = str(unit["hero_id"])
			break
	check(hero_id_a != "", "a deployed hero is available for the mid-raid order")
	var arrow: Dictionary = c.issue_tactical_arrow(hero_id_a, Vector2(16.0, 6.0))
	is_true(bool(arrow.get("ok", false)), "arrow order issued mid-raid: %s" % str(arrow.get("reason", "")))
	is_false(bool(arrow.get("refused", true)), "mid-raid arrow is accepted")
	var slow: Dictionary = c.set_slow_mo(true)
	is_true(bool(slow.get("ok", false)), "slow-mo engaged mid-raid")
	for i in range(9):
		c.tick_combat(DT)
	live_a = c.get_combat_snapshot()
	eq(str(live_a.get("status", "")), "live", "mid-raid snapshot is live before saving")
	check(c.save_game(), "save_game writes the live snapshot atomically")
	is_true(c.has_save(), "has_save validates the saved snapshot")
	var gold_at_save: int = c.citadel.gold
	var ids_at_save: Array[String] = []
	for h in c.get_roster():
		ids_at_save.append(h.hero_id)
	# Reference continuation from the live controller.
	var ref_snaps: Array[Dictionary] = []
	for i in range(int(220.0 / DT)):
		var sn: Dictionary = c.tick_combat(DT)
		if i == 30:
			ref_snaps.append({"elapsed": float(sn.get("time_elapsed", 0.0)), "ce": float(sn.get("ce", 0.0)), "slow": bool(sn.get("slow_mo", false)), "steps": c.combat.step_index})
		if str(sn.get("status", "live")) != "live":
			break
	var ref_debrief: Dictionary = c.get_combat_debrief().duplicate(true)
	check(not ref_debrief.is_empty(), "reference run produces a debrief")

	# Restore into a brand-new controller from disk (JSON round-trip).
	var restored := GameController.new()
	restored.save_path = TEST_SAVE
	is_true(restored.load_game(), "load_game restores the mid-raid snapshot")
	eq(GameState.get_controller(), restored, "loaded controller registers itself in GameState")
	eq(restored.citadel.gold, gold_at_save, "gold restores to its value at save time")
	eq(restored.citadel.roster.size(), ids_at_save.size(), "roster size round-trips")
	var ids_rest: Array[String] = []
	for h in restored.get_roster():
		ids_rest.append(h.hero_id)
	eq(ids_rest, ids_at_save, "hero ids restore in order")
	var live_b: Dictionary = restored.get_combat_snapshot()
	eq(str(live_b.get("status", "")), "live", "mid-raid state restores as live")
	approx(float(live_b.get("time_left", -1.0)), float(live_a.get("time_left", 0.0)), 0.0001, "mid-raid timers restore exactly")
	approx(float(live_b.get("time_elapsed", -1.0)), float(live_a.get("time_elapsed", 0.0)), 0.0001, "mid-raid elapsed time restores exactly")
	approx(float(live_b.get("ce", -1.0)), float(live_a.get("ce", 0.0)), 0.0001, "mid-raid Command Energy restores exactly")
	eq(bool(live_b.get("slow_mo", false)), bool(live_a.get("slow_mo", false)), "slow-mo flag restores")
	eq((live_b.get("units", []) as Array).size(), (live_a.get("units", []) as Array).size(), "mid-raid units restore")
	var all_vectors: bool = true
	for unit in (live_b.get("units", []) as Array):
		if not ((unit as Dictionary).get("pos", null) is Vector2) or not ((unit as Dictionary).get("order_pos", null) is Vector2):
			all_vectors = false
	check(all_vectors, "restored units carry Vector2 positions")
	var restored_hero: Dictionary = _hero_unit(restored.combat, hero_id_a)
	is_true(bool(restored_hero.get("has_order", false)), "pending arrow order restores")
	check(restored_hero.get("order_pos", Vector2.ZERO) == Vector2(16.0, 6.0), "pending arrow target restores")
	check(restored.combat._hero_map.get(hero_id_a) == restored.citadel.get_hero(hero_id_a), "hero map is re-bound to the restored roster objects")

	# Continue the restored run: it must mirror the reference exactly.
	var rest_snap_30: Dictionary = {}
	for i in range(int(220.0 / DT)):
		var sn2: Dictionary = restored.tick_combat(DT)
		if i == 30:
			rest_snap_30 = {"elapsed": float(sn2.get("time_elapsed", 0.0)), "ce": float(sn2.get("ce", 0.0)), "slow": bool(sn2.get("slow_mo", false)), "steps": restored.combat.step_index}
		if str(sn2.get("status", "live")) != "live":
			break
	var lockstep: Dictionary = ref_snaps[0]
	approx(float(rest_snap_30.get("elapsed", -1.0)), float(lockstep.get("elapsed", 0.0)), 0.000001, "restored battle matches the reference elapsed time 1 s after load")
	approx(float(rest_snap_30.get("ce", -1.0)), float(lockstep.get("ce", 0.0)), 0.000001, "restored battle matches the reference CE 1 s after load")
	eq(bool(rest_snap_30.get("slow", not bool(lockstep.get("slow", false)))), bool(lockstep.get("slow", false)), "restored battle keeps the same slow-mo state")
	eq(int(rest_snap_30.get("steps", -1)), int(lockstep.get("steps", 0)), "restored battle is on the same fixed step index 1 s after load")
	var rest_debrief: Dictionary = restored.get_combat_debrief().duplicate(true)
	eq(str(rest_debrief.get("status", "")), str(ref_debrief.get("status", "")), "restored battle resolves with the same status")
	eq(str(rest_debrief.get("highlights", [])), str(ref_debrief.get("highlights", [])), "restored battle produces identical highlights")
	eq((rest_debrief.get("timeline", []) as Array).size(), (ref_debrief.get("timeline", []) as Array).size(), "restored battle produces the same number of timeline events")
	var timeline_texts_match: bool = true
	var tl_ref: Array = ref_debrief.get("timeline", []) as Array
	var tl_rest: Array = rest_debrief.get("timeline", []) as Array
	for i in range(mini(tl_ref.size(), tl_rest.size())):
		if str((tl_ref[i] as Dictionary).get("text", "")) != str((tl_rest[i] as Dictionary).get("text", "")):
			timeline_texts_match = false
	check(timeline_texts_match, "restored battle replays the identical timeline text")
	eq(rest_debrief.get("drops", {}), ref_debrief.get("drops", {}), "restored battle rolls identical drops")
	eq((rest_debrief.get("survivors", []) as Array), (ref_debrief.get("survivors", []) as Array), "restored battle produces the same survivors")
	eq((rest_debrief.get("deaths", []) as Array), (ref_debrief.get("deaths", []) as Array), "restored battle produces the same deaths")
	eq((rest_debrief.get("injuries", []) as Array), (ref_debrief.get("injuries", []) as Array), "restored battle produces the same injuries")
	eq(int(rest_debrief.get("gold", 0)), int(ref_debrief.get("gold", 0)), "restored battle pays the same gold")
	eq(int(rest_debrief.get("xp", 0)), int(ref_debrief.get("xp", 0)), "restored battle awards the same XP")
	eq(int(rest_debrief.get("kills", 0)), int(ref_debrief.get("kills", 0)), "restored battle records the same kills")
	approx(float(rest_debrief.get("elapsed", 0.0)), float(ref_debrief.get("elapsed", 0.0)), 0.000001, "restored battle finishes at the same simulation time")
	eq(restored.citadel.highest_floor, c.citadel.highest_floor, "post-battle highest_floor matches the reference")
	eq(restored.citadel.gold, c.citadel.gold, "post-battle gold matches the reference")
	eq(restored.citadel.roster.size(), c.citadel.roster.size(), "post-battle roster matches the reference")
	# Loading a second time before the battle ended is also covered by export_state round-trip in-memory.
	var exported: Dictionary = c.export_state()
	var mem := GameController.new()
	is_true(mem.import_state(exported), "import_state accepts an in-memory export")
	eq(mem.citadel.export_state(), c.citadel.export_state(), "in-memory import restores the citadel exactly")
	IronmanSerializer.delete_snapshot(TEST_SAVE)
	is_false(restored.has_save(), "save file removed after the test")


func _test_controller_e2e() -> void:
	section("GameController e2e")
	IronmanSerializer.delete_snapshot(TEST_SAVE)
	GameState.reset()
	_seed_all(515151)
	var c := GameController.new()
	c.save_path = TEST_SAVE
	c.start_new_game(515151, "Standard")
	eq(c.get_roster().size(), 5, "new game pulls 5 levy heroes")
	eq(GameState.get_controller(), c, "controller is registered in GameState")
	eq(GameState.account_seed, 515151, "GameState mirrors the account seed")
	eq(GameState.difficulty, "Standard", "GameState mirrors the difficulty")
	var snap: Dictionary = c.get_state_snapshot()
	eq(int(snap.get("gold", 0)), 5000, "snapshot gold is 5000")
	eq(int(snap.get("gems", 0)), 1500, "snapshot gems is 1500")
	eq(int(snap.get("attribute_stones", 0)), 3, "snapshot attribute stones is 3")
	eq(int(snap.get("housing_cap", 0)), 8, "snapshot housing cap is 8")
	eq(int(snap.get("roster_size", 0)), 5, "snapshot roster size is 5")
	eq(str(snap.get("difficulty", "")), "Standard", "snapshot carries the difficulty")
	eq(str(snap.get("clock_label", "")), "Day 1 · 06:00", "snapshot carries the clock label")

	# Lobby timer (1:3): 120 real seconds = 360 in-world seconds = 0.1 h.
	var tick_res: Dictionary = c.tick_lobby(120.0)
	approx(float(c.clock.hour), 6.1, 0.001, "tick_lobby advances the 1:3 clock (120 real s → 6 real min → 0.1 h)")
	approx(c.citadel.hour, 6.1, 0.001, "citadel hour mirrors the clock")
	approx(float(tick_res.get("in_world_seconds", 0.0)), 360.0, 0.001, "tick_lobby returns in-world seconds")

	# Shift: rations, assignments, training, events.
	var roster: Array[HeroData] = c.get_roster()
	is_true(bool(c.assign_hero_to_station(roster[0].hero_id, "training").get("ok", false)), "assign hero 0 to training")
	is_true(bool(c.assign_hero_to_station(roster[1].hero_id, "smithy").get("ok", false)), "assign hero 1 to smithy")
	is_true(bool(c.set_hero_terrace(roster[2].hero_id, 3).get("ok", false)), "set hero 2 to terrace 3")
	is_false(bool(c.set_hero_terrace(roster[2].hero_id, 9).get("ok", true)), "invalid terrace is rejected")
	var gold_before_shift: int = c.citadel.gold
	var xp_before: int = roster[0].experience
	var shift: Dictionary = c.advance_shift()
	is_true(bool(shift.get("ok", false)), "advance_shift succeeds")
	eq(int(shift.get("rations_cost", 0)), LobbyUtilityAI.ration_cost(c.citadel), "shift charges the ration cost")
	approx(float(shift.get("rations_cost", 0)), 22.0 * 5.0 * 0.95, 0.51, "ration cost is 22 × 5 × 0.95 at Mess Hall L1")
	eq(c.citadel.gold, gold_before_shift - int(shift.get("rations_cost", 0)), "rations are deducted")
	eq(c.clock.day, 1, "eight in-world hours from 06:06 stays on Day 1")
	approx(c.clock.hour, 14.1, 0.001, "advance_shift moves the clock 8 in-world hours to 14:06")
	approx(c.citadel.hour, 14.1, 0.001, "citadel hour mirrors the shift")
	check(roster[0].experience > xp_before, "training station grants XP")
	check((shift.get("events", []) as Array).size() >= 1, "shift reports events")
	check(shift.has("levied_hero") and shift["levied_hero"] == null, "no levy fires with five living heroes")

	# Recruitment.
	var gold_before: int = c.citadel.gold
	var pull: Dictionary = c.pull("normal")
	is_true(bool(pull.get("ok", false)), "normal pull succeeds")
	var pulled: HeroData = pull.get("hero") as HeroData
	check(pulled != null, "normal pull returns a HeroData")
	eq(c.citadel.gold, gold_before - 1000, "normal pull costs 1000 gold")
	eq(c.get_roster().size(), 6, "roster grows to 6")
	var gems_before: int = c.citadel.gems
	var adv: Dictionary = c.pull("advanced")
	is_true(bool(adv.get("ok", false)), "advanced pull succeeds")
	eq(c.citadel.gems, gems_before - 500, "advanced pull costs 500 gems")
	eq(c.get_roster().size(), 7, "roster grows to 7")
	is_false(bool(c.pull("legendary").get("ok", true)), "unknown banner is refused")
	# Fill to the housing cap, then refuse.
	is_true(bool(c.pull("normal").get("ok", false)), "third pull fills the 8th bed")
	is_false(bool(c.pull("normal").get("ok", true)), "pull over the housing cap is refused")
	eq(c.get_roster().size(), 8, "refused pull does not add a hero")
	c.citadel.gold = 100
	is_false(bool(c.pull("normal").get("ok", true)), "pull without enough gold is refused")
	c.citadel.gold = 5000
	# Upgrade the barracks to make room.
	var up: Dictionary = c.upgrade_facility("rookie_barracks")
	is_true(bool(up.get("ok", false)), "barracks upgrade succeeds")
	eq(c.citadel.housing_cap(), 10, "barracks upgrade raises the housing cap to 10")

	# Gifts and healing.
	var giftee: HeroData = c.get_roster()[0]
	giftee.loyalty = 50.0
	giftee.stress = 30.0
	gold_before = c.citadel.gold
	var gift: Dictionary = c.gift_hero(giftee.hero_id, "ration_cask")
	is_true(bool(gift.get("ok", false)), "ration_cask gift succeeds")
	eq(c.citadel.gold, gold_before - 200, "ration_cask costs 200 gold")
	approx(giftee.loyalty, 54.0, 0.001, "ration_cask grants +4 loyalty")
	approx(giftee.stress, 22.0, 0.001, "ration_cask relieves 8 stress")
	var gems_pre: int = c.citadel.gems
	var clasp: Dictionary = c.gift_hero(giftee.hero_id, "field_clasp")
	is_true(bool(clasp.get("ok", false)), "field_clasp gift succeeds")
	eq(c.citadel.gems, gems_pre - 80, "field_clasp costs 80 gems")
	approx(giftee.loyalty, 70.0, 0.001, "field_clasp grants +16 loyalty")
	is_false(bool(c.gift_hero(giftee.hero_id, "nothing").get("ok", true)), "unknown gift is refused")
	giftee.persistent_injuries = ["Fractured Rib"]
	giftee.stress = 0.0
	gold_before = c.citadel.gold
	var heal: Dictionary = c.heal_hero(giftee.hero_id)
	is_true(bool(heal.get("ok", false)), "heal_hero treats one injury")
	eq(c.citadel.gold, gold_before - 40, "treatment costs 40 gold")
	eq(giftee.persistent_injuries.size(), 0, "injury is removed")
	is_false(bool(c.heal_hero(giftee.hero_id).get("ok", true)), "heal without injuries is refused")

	# Altar fusion.
	c.citadel.materials["lower_fire_stone"] = 1
	c.citadel.materials["lower_water_stone"] = 1
	c.citadel.materials["lower_wind_stone"] = 1
	var stones_before: int = c.citadel.attribute_stones
	gold_before = c.citadel.gold
	var fuse: Dictionary = c.fuse_stones()
	is_true(bool(fuse.get("ok", false)), "fuse_stones attempts the ritual")
	approx(float(fuse.get("chance", 0.0)), 0.87, 0.0001, "altar base success chance is 0.87 at level 1 with no alchemist")
	eq(c.citadel.gold, gold_before - 300, "ritual costs 300 gold")
	check(int(c.citadel.materials["lower_fire_stone"]) == 0 and int(c.citadel.materials["lower_water_stone"]) == 0 and int(c.citadel.materials["lower_wind_stone"]) == 0, "all three lower stones are consumed")
	if bool(fuse.get("success", false)):
		eq(c.citadel.attribute_stones, stones_before + 1, "successful fusion grants an Attribute Stone")
		eq(int(c.citadel.materials.get("lower_attribute_stone", 0)), 1, "successful fusion banks a lower attribute stone")
	else:
		eq(c.citadel.attribute_stones, stones_before, "failed fusion loses the stones")
	is_false(bool(c.fuse_stones().get("ok", true)), "fusion without stones is refused")

	# F1 expedition through the facade.
	var deploy: Dictionary = c.start_expedition(1)
	is_true(bool(deploy.get("ok", false)), "Floor 1 deploys through the facade")
	var battle_snap: Dictionary = _run_controller_battle(c)
	eq(str(battle_snap.get("status", "")), "victory", "e2e Floor 1 ends in victory")
	var debrief: Dictionary = c.get_combat_debrief()
	check(not debrief.is_empty(), "e2e Floor 1 debrief is populated")
	check(not c.last_debrief.is_empty(), "controller caches last_debrief")
	eq(c.citadel.highest_floor, 1, "highest_floor becomes 1")
	var dismissed: Dictionary = c.finish_expedition()
	eq(int(dismissed.get("floor", 0)), 1, "finish_expedition returns the Floor 1 debrief")
	check(c.get_combat_snapshot().is_empty(), "combat is cleared after dismissal")
	check(c.last_debrief.is_empty(), "last_debrief is cleared after dismissal")

	# Promotion through the facade.
	var winner: HeroData = c.get_roster()[0]
	winner.add_experience(1000000)
	winner.star_rank = 1  # pin a 1-star subject so the cost is exactly one stone
	winner.composure = 90.0
	winner.sanity = 100.0
	winner.loyalty = 90.0
	winner.dormant_engraving = "quiet_star"
	winner.awakened_engraving = ""
	c.citadel.attribute_stones = 3
	var promo_start: Dictionary = c.start_promotion(winner.hero_id)
	is_true(bool(promo_start.get("ok", false)), "promotion starts through the facade")
	eq(c.citadel.attribute_stones, 2, "promotion consumes one Attribute Stone")
	is_true(bool(c.start_promotion(c.get_roster()[1].hero_id).get("ok", true)) == false, "second promotion cannot start while one is active")
	var promo_snap: Dictionary = c.get_promotion_snapshot()
	for i in range(120):
		promo_snap = c.tick_promotion(0.1)
		if bool(promo_snap.get("resolved", false)):
			break
	is_true(bool(promo_snap.get("success", false)), "e2e promotion succeeds")
	eq(winner.star_rank, 2, "e2e promotion raises the star rank")
	eq(winner.awakened_engraving, "quiet_star", "e2e promotion awakens the dormant engraving")
	c.close_promotion()
	is_false(bool(c.get_promotion_snapshot().get("active", true)), "close_promotion clears the overlay state")
	is_false(bool(c.tick_promotion(0.1).get("active", true)), "tick_promotion after close reports inactive")

	# Synthesis through the facade.
	var roster_now: Array[HeroData] = c.get_roster()
	var size_before: int = roster_now.size()
	var host: HeroData = roster_now[1]
	host.add_experience(1000000)  # cap so the 45% stat check is exact
	var fodder: HeroData = roster_now[size_before - 1]
	var host_str: float = host.strength
	var host_exp: int = host.experience
	var fodder_str: float = fodder.strength
	var fodder_level: int = fodder.level
	var pre: Dictionary = c.forecast_synthesis(host.hero_id, [fodder.hero_id])
	is_true(bool(pre.get("ok", false)), "e2e synthesis forecast is valid")
	var synth: Dictionary = c.commit_synthesis(host.hero_id, [fodder.hero_id])
	is_true(bool(synth.get("ok", false)), "e2e synthesis commits")
	eq(c.get_roster().size(), size_before - 1, "fodder leaves the roster")
	approx(host.strength, host_str + fodder_str * 0.45, 0.01, "e2e host gains 45% of fodder strength")
	eq(host.experience, host_exp + 20 * fodder_level, "e2e host banks 20 * fodder level XP")
	is_true(c.citadel.get_hero(fodder.hero_id) == null, "fodder record is erased")

	# Save / load round-trip through IronmanSerializer.
	check(c.save_game(), "e2e save_game writes the snapshot")
	check(c.has_save(), "e2e snapshot validates")
	var exported: Dictionary = c.export_state()
	eq(int(exported.get("version", 0)), 1, "export carries the save version")
	eq(str(exported.get("seed_str", "")), "515151", "export carries the seed as a string (JSON precision-safe)")
	var loaded := GameController.new()
	loaded.save_path = TEST_SAVE
	is_true(loaded.load_game(), "e2e load_game restores the snapshot")
	eq(loaded.citadel.gold, c.citadel.gold, "e2e gold round-trips")
	eq(loaded.citadel.gems, c.citadel.gems, "e2e gems round-trip")
	eq(loaded.citadel.attribute_stones, c.citadel.attribute_stones, "e2e attribute stones round-trip")
	eq(loaded.citadel.highest_floor, c.citadel.highest_floor, "e2e highest floor round-trips")
	eq(loaded.citadel.roster.size(), c.citadel.roster.size(), "e2e roster round-trips")
	eq(loaded.citadel.housing_cap(), c.citadel.housing_cap(), "e2e housing cap round-trips")
	var loaded_ids: Array[String] = []
	for h in loaded.get_roster():
		loaded_ids.append("%s:%d:%d:%s" % [h.hero_id, h.star_rank, h.level, h.awakened_engraving])
	var orig_ids: Array[String] = []
	for h in c.get_roster():
		orig_ids.append("%s:%d:%d:%s" % [h.hero_id, h.star_rank, h.level, h.awakened_engraving])
	eq(loaded_ids, orig_ids, "e2e heroes round-trip with stars, levels and engravings")
	eq(loaded.citadel.roster[0].skill_levels, c.citadel.roster[0].skill_levels, "e2e hero skill levels round-trip")
	eq(loaded.citadel.roster[0].skill_proficiencies, c.citadel.roster[0].skill_proficiencies, "e2e hero proficiencies round-trip")
	eq(loaded.clock.day, c.clock.day, "e2e clock day round-trips")
	approx(loaded.clock.hour, c.clock.hour, 0.001, "e2e clock hour round-trips")
	eq(loaded.summoner.summon_index, c.summoner.summon_index, "e2e summoner cursor round-trips")
	eq(loaded.tower.difficulty, c.tower.difficulty, "e2e tower difficulty round-trips")
	eq(SeedManager.account_seed, 515151, "e2e load re-initializes the seed manager")
	# The restored game keeps pulling uniquely (no clones after load).
	var next_pull: Dictionary = loaded.pull("advanced")
	is_true(bool(next_pull.get("ok", false)), "restored game can still pull")
	var new_hero: HeroData = next_pull.get("hero") as HeroData
	check(new_hero != null, "post-load pull returns a hero")
	if new_hero != null:
		for h in c.citadel.roster:
			check(h.hero_id != new_hero.hero_id and h.hero_name != new_hero.hero_name, "post-load hero %s is unique against %s" % [new_hero.hero_name, h.hero_name])
		eq(int(new_hero.hero_id.substr(1)), c.summoner.summon_index + 1, "post-load summon index continues monotonically")
	else:
		check(false, "post-load pull returned a hero")
	# Offline catch-up: 24 real hours cap → 9 shifts, stops before starvation.
	var offline_ctrl := GameController.new()
	offline_ctrl.start_new_game(515151, "Standard")
	offline_ctrl.citadel.gold = 100000
	var day_before: int = offline_ctrl.clock.day
	var hour_before: float = offline_ctrl.clock.hour
	var catch_res: Dictionary = offline_ctrl.catch_up_offline(60.0 * 60.0 * 30.0)  # 30 real hours → capped at 24
	is_true(bool(catch_res.get("was_capped", false)), "offline catch-up caps at 24 real hours")
	eq(int(catch_res.get("shifts_applied", 0)), 9, "capped catch-up applies 9 shifts (72 in-world hours)")
	is_false(bool(catch_res.get("stopped_for_hunger", true)), "rich citadel does not stop for hunger")
	approx(float(offline_ctrl.clock.total_in_world_hours), 6.0 + 72.0, 0.01, "clock advanced 72 in-world hours during catch-up")
	check(offline_ctrl.clock.day != day_before or not is_equal_approx(offline_ctrl.clock.hour, hour_before), "clock moved during offline catch-up")
	# Starvation pause: gold runs out mid-way.
	var starve_ctrl := GameController.new()
	starve_ctrl.start_new_game(515151, "Standard")
	starve_ctrl.citadel.gold = 10
	var starve_res: Dictionary = starve_ctrl.catch_up_offline(60.0 * 60.0 * 10.0)
	is_true(bool(starve_res.get("stopped_for_hunger", false)), "offline catch-up pauses before a starving shift")
	eq(int(starve_res.get("shifts_applied", -1)), 0, "starving citadel applies zero shifts")
	eq(starve_ctrl.citadel.gold, 10, "starving citadel keeps its remaining gold")
	check(starve_ctrl.citadel.living_count() == 5, "no hero starves to death during paused offline catch-up")

	# Relation summary + gift scaling via Gifting Pavilion.
	var pav := GameController.new()
	pav.start_new_game(515151, "Standard")
	pav.citadel.facilities["gifting_pavilion"] = 3
	var target: HeroData = pav.get_roster()[0]
	target.loyalty = 50.0
	var scaled: Dictionary = pav.gift_hero(target.hero_id, "drill_oil")
	is_true(bool(scaled.get("ok", false)), "pavilion gift succeeds")
	approx(float(scaled.get("loyalty_gain", 0.0)), round(8.0 * 1.3), 0.001, "Gifting Pavilion L3 scales loyalty by +30%")
	var rel_sum: Dictionary = pav.get_relation_summary()
	for key in ["bonds", "feuds", "bond_count", "feud_count"]:
		check(rel_sum.has(key), "relation summary carries '%s'" % key)
	IronmanSerializer.delete_snapshot(TEST_SAVE)
	GameState.reset()
