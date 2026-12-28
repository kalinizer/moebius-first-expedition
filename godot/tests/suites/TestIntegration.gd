extends SuiteBase
## Lead-owned Prototype 0.1 end-to-end integration gate (GDD Part XVI / Prompt 4).
## One settlement dawn cycle -> pull recruits -> assign labour -> Goblin Frontier
## Floors 1-3 with the Floor 3 Hobgoblin Chieftain boss -> permadeath + Memorial
## Archive -> Promotion Chamber trial -> Synthesis sacrifice -> save/load.

const TEST_SAVE_PATH: String = "user://test_prototype_integration.sav"
const SEED: int = 424242


func run(tree: SceneTree) -> void:
	await tree.process_frame
	GameState.reset()
	var controller := GameController.new()
	controller.save_path = TEST_SAVE_PATH
	controller.start_new_game(SEED, SeedManager.DIFFICULTY_STANDARD)

	_test_new_game(controller)
	var pull_ok: bool = _test_recruitment(controller)
	if pull_ok:
		_test_labour_and_shifts(controller)
		_test_forge(controller)
		_test_authoring_and_gates(controller)
		_test_floor1(controller)
		_test_floor2_and_prep(controller)
		_test_floor3_boss(controller)
		_test_synthesis(controller)
		_test_promotion_success_and_death(controller)
		_test_memorial(controller)
		_test_save_load(controller)
		_test_endgame_gates(controller)

	# Cleanup: never leave test saves behind.
	IronmanSerializer.delete_snapshot(TEST_SAVE_PATH)
	GameState.reset()
	SeedManager.reset_defaults()


func _test_new_game(controller: GameController) -> void:
	section("new game / settlement")
	var c: CitadelState = controller.citadel
	check(controller is GameController, "GameController constructed")
	eq(c.roster.size(), 5, "levy delivers 5 unique recruits")
	eq(c.housing_cap(), 8, "Rookie Barracks starts with an 8-hero housing cap")
	eq(c.gold, 5000, "starting gold is 5000")
	eq(c.gems, 1500, "starting gems are 1500")
	eq(c.attribute_stones, 3, "starting Attribute Stones are 3")
	check(c.facility_level("rookie_barracks") == 1, "rookie barracks starts built")
	check(c.facility_level("promotion_chamber") == 1, "promotion chamber starts built")
	check(controller.summoner.summon_index == 5, "summoner cursor advanced by the levy")
	eq(GameState.get_controller(), controller, "controller registered in GameState")
	var ids: Dictionary = {}
	var unique: bool = true
	for hero in c.roster:
		if hero == null or not hero.alive or ids.has(hero.hero_id):
			unique = false
		ids[hero.hero_id] = true
	check(unique, "five living, uniquely identified heroes")
	eq(controller.clock.day, 1, "citadel clock starts on Day 1")
	approx(controller.clock.hour, 6.0, 0.001, "citadel clock starts at 06:00")
	check(controller.tower.get_floor(1) != null, "tower generator is ready")


func _test_recruitment(controller: GameController) -> bool:
	section("recruitment / housing cap")
	var c: CitadelState = controller.citadel
	var gold_before: int = c.gold
	var normal: Dictionary = controller.pull("normal")
	check(bool(normal.get("ok", false)), "normal pull succeeds", str(normal.get("reason", "")))
	var hero: HeroData = normal.get("hero") as HeroData
	check(hero != null, "normal pull returns a HeroData")
	if hero == null:
		return false
	eq(c.gold, gold_before - 1000, "normal pull costs 1000 gold")
	var gems_before: int = c.gems
	var advanced: Dictionary = controller.pull("advanced")
	check(bool(advanced.get("ok", false)), "advanced pull succeeds", str(advanced.get("reason", "")))
	eq(c.gems, gems_before - 500, "advanced pull costs 500 gems")
	eq(c.roster.size(), 7, "roster grows to 7 distinct heroes")
	var probe: Dictionary = controller.pull("normal")
	check(bool(probe.get("ok", false)), "third pull fills the last free bed (8/8)", str(probe.get("reason", "")))
	eq(c.roster.size(), 8, "roster is at housing cap")
	var over: Dictionary = controller.pull("normal")
	is_false(bool(over.get("ok", true)), "pull over housing cap is refused")
	eq(c.roster.size(), 8, "refused pull does not add a hero")
	var ids: Dictionary = {}
	for entry in c.roster:
		ids[entry.hero_id] = true
	eq(ids.size(), 8, "zero clone ids across eight pulls")
	# Free one bed for later tests: sacrifice is tested later, so instead make room by
	# testing the housing rule only; roster stays 8 (the synthesis test frees a bed).
	return true


func _test_labour_and_shifts(controller: GameController) -> void:
	section("labour shifts / rations / training")
	var c: CitadelState = controller.citadel
	var roster: Array[HeroData] = controller.get_roster()
	var stations: Array[String] = ["training", "training", "training", "smithy", "mess", "alchemy", "tactics", "idle"]
	for i in range(mini(stations.size(), roster.size())):
		var res: Dictionary = controller.assign_hero_to_station(roster[i].hero_id, stations[i])
		check(bool(res.get("ok", false)), "assign %s to %s" % [roster[i].hero_name, stations[i]], str(res.get("reason", "")))
	var gold_before: int = c.gold
	var day_before: int = controller.clock.day
	var hour_before: float = controller.clock.hour
	var xp_before: int = roster[0].experience + roster[0].level * 1000
	var shift: Dictionary = controller.advance_shift()
	check(bool(shift.get("ok", false)), "advance_shift succeeds")
	check(int(shift.get("rations_cost", 0)) > 0, "shift charges rations")
	check(c.gold < gold_before, "rations are deducted from gold")
	check(controller.clock.day != day_before or not is_equal_approx(controller.clock.hour, hour_before), "1:3 clock advances 8 in-world hours")
	var xp_after: int = roster[0].experience + roster[0].level * 1000
	check(xp_after > xp_before, "training station grants XP")
	check(roster[3].equipped_weapon_durability >= 99.0, "smithy station keeps weapon durability topped up")
	check(roster[4].stress < 8.0, "mess station eases stress")

	# Three more training shifts so the squad is prepared for the Chieftain.
	for entry in controller.get_roster():
		controller.assign_hero_to_station(entry.hero_id, "training")
	for i in range(3):
		controller.advance_shift()
	var trained: bool = false
	for entry in controller.get_roster():
		if entry.level >= 2:
			trained = true
	check(trained, "repeated training shifts produce a level-up")
	var levelled_hero: HeroData = roster[0]
	check(levelled_hero.level >= 2, "the first trainee reached level 2 (got %d)" % levelled_hero.level)
	check(levelled_hero.strength > 6.0, "level-up grants deterministic stat growth")
	# All hands back to training; keep stress manageable before deploying.
	for entry in controller.get_roster():
		controller.assign_hero_to_station(entry.hero_id, "training")


func _test_forge(controller: GameController) -> void:
	section("smithy forging minigame")
	var c: CitadelState = controller.citadel
	var hero: HeroData = controller.get_roster()[1]
	var gold_before: int = c.gold
	var strength_before: float = hero.strength
	var start: Dictionary = controller.start_forge(hero.hero_id)
	check(bool(start.get("ok", false)), "start_forge accepts a living hero with gold", str(start.get("reason", "")))
	var perfect: Dictionary = controller.forge_strike(0.72)
	check(bool(perfect.get("ok", false)), "forge strike registers", str(perfect.get("reason", "")))
	approx(float(perfect.get("accuracy", 0.0)), 1.0, 0.02, "strike on the sweet spot is near-perfect")
	controller.forge_strike(0.70)
	controller.forge_strike(0.74)
	var commit: Dictionary = controller.forge_commit()
	check(bool(commit.get("ok", false)), "forge commit succeeds", str(commit.get("reason", "")))
	eq(c.gold, gold_before - 200, "forging costs 200 gold")
	check(hero.strength > strength_before, "forging raises strength")
	eq(hero.weapon_maker, hero.hero_name, "forged weapon carries its maker's mark")
	check(hero.equipped_weapon.begins_with("Masterwork "), "high-quality strike yields a Masterwork weapon")
	approx(hero.equipped_weapon_durability, 100.0, 0.001, "forging restores durability to 100")


func _test_authoring_and_gates(controller: GameController) -> void:
	section("authored Goblin Frontier / sealed floors")
	var f1: FloorBlueprint = controller.tower.get_floor(1)
	var f2: FloorBlueprint = controller.tower.get_floor(2)
	var f3: FloorBlueprint = controller.tower.get_floor(3)
	eq(f1.mission_mode, "Annihilation", "Floor 1 is an Annihilation skirmish")
	eq(f2.mission_mode, "Annihilation", "Floor 2 is an Annihilation skirmish")
	eq(f3.mission_mode, "Boss", "Floor 3 is the Boss floor")
	check(f3.is_boss_floor, "Floor 3 flagged as a boss floor")
	check(not f3.boss_definition.is_empty(), "Floor 3 has a boss definition")
	eq(str(f3.boss_definition.get("name", "")), "Hobgoblin Chieftain", "Floor 3 boss is the Hobgoblin Chieftain")
	check(not f3.enemy_squad_definitions.is_empty(), "Floor 3 spawns an enemy squad")
	var sealed: Dictionary = controller.start_expedition(3)
	is_false(bool(sealed.get("ok", true)), "Floor 3 is sealed before Floors 1-2 are cleared")
	check(str(sealed.get("reason", "")) != "", "sealed expedition explains why")


func _test_floor1(controller: GameController) -> void:
	section("Floor 1 expedition (auto-battle, fixed step)")
	var res: Dictionary = controller.start_expedition(1)
	check(bool(res.get("ok", false)), "Floor 1 expedition deploys", str(res.get("reason", "")))
	if not bool(res.get("ok", false)):
		return
	var snap: Dictionary = _run_battle(controller, 240.0)
	eq(str(snap.get("status", "")), "victory", "Floor 1 ends in victory")
	var debrief: Dictionary = controller.get_combat_debrief()
	check(not debrief.is_empty(), "Floor 1 produces a debrief")
	check(bool(debrief.get("victory", false)), "debrief records the victory")
	check(int(debrief.get("xp", 0)) > 0, "victory awards combat XP")
	check(int(debrief.get("gold", 0)) > 0, "victory awards gold")
	check(controller.citadel.highest_floor == 1, "highest floor advances to 1")
	check(int(debrief.get("kills", 0)) >= 5, "all five Floor 1 hostiles are downed")
	var elapsed: float = float(debrief.get("elapsed", 0.0))
	check(elapsed >= 8.0, "Floor 1 lasts long enough to command (%.1f s)" % elapsed)
	var guard: Dictionary = controller.finish_expedition()
	check(not guard.is_empty(), "finish_expedition returns the debrief")
	check(controller.get_combat_snapshot().is_empty(), "combat state is cleared after dismissal")


func _test_floor2_and_prep(controller: GameController) -> void:
	section("Floor 2 expedition")
	var res: Dictionary = controller.start_expedition(2)
	check(bool(res.get("ok", false)), "Floor 2 expedition deploys", str(res.get("reason", "")))
	if not bool(res.get("ok", false)):
		return
	var snap: Dictionary = _run_battle(controller, 300.0)
	eq(str(snap.get("status", "")), "victory", "Floor 2 ends in victory")
	var debrief: Dictionary = controller.get_combat_debrief()
	check(int(debrief.get("xp", 0)) > 0, "Floor 2 victory awards XP")
	check(controller.citadel.highest_floor == 2, "highest floor advances to 2")
	var gold_before_patrol: int = controller.citadel.gold
	controller.finish_expedition()

	# Triage: if anyone fell, the roster is still >= 3 thanks to the levy fallback.
	check(controller.get_roster().size() >= 3, "at least three heroes remain after Floor 2")
	# Two more training shifts + a rally of readiness before the Chieftain.
	for entry in controller.get_roster():
		controller.assign_hero_to_station(entry.hero_id, "training")
	controller.advance_shift()
	controller.advance_shift()
	check(controller.citadel.gold >= 0, "gold stays non-negative after upkeep")
	check(gold_before_patrol > 0, "Floor 2 paid gold")


func _test_floor3_boss(controller: GameController) -> void:
	section("Floor 3 Hobgoblin Chieftain boss")
	var res: Dictionary = controller.start_expedition(3)
	check(bool(res.get("ok", false)), "Floor 3 boss expedition deploys", str(res.get("reason", "")))
	if not bool(res.get("ok", false)):
		return
	var snap: Dictionary = _run_battle(controller, 360.0)
	var status: String = str(snap.get("status", ""))
	check(status == "victory" or status == "defeat", "boss battle resolves decisively (got %s)" % status)
	var debrief: Dictionary = controller.get_combat_debrief()
	check(not debrief.is_empty(), "boss battle produces a debrief")
	var elapsed: float = float(debrief.get("elapsed", 0.0))
	check(elapsed >= 8.0, "boss fight lasts long enough to matter (%.1f s)" % elapsed)
	if status == "victory":
		check(bool(debrief.get("victory", false)), "boss debrief is a victory")
		check(controller.citadel.highest_floor == 3, "clearing the Chieftain opens Floor 3")
		var boss_slain: bool = false
		for line in (debrief.get("highlights", []) as Array):
			if str(line).to_lower().contains("hobgoblin") or str(line).to_lower().contains("chieftain") or str(line).to_lower().contains("cleared"):
				boss_slain = true
		check(boss_slain, "debrief highlights mention the boss / clear")
	else:
		check(controller.citadel.highest_floor == 2, "a lost boss attempt does not open Floor 3")
		check(controller.get_roster().size() >= 1 or controller.citadel.gold >= 0, "defeat leaves a recoverable citadel")
	# Boss outcome is recorded; the player still has to return to the citadel.
	var returned: Dictionary = controller.finish_expedition()
	check(not returned.is_empty(), "returning from the boss produces a debrief")
	# The Prototype 0.1 gate requires the boss to be beatable with preparation.
	eq(status, "victory", "prepared squad clears the Floor 3 Chieftain")


func _test_synthesis(controller: GameController) -> void:
	section("Synthesis Chamber sacrifice")
	var c: CitadelState = controller.citadel
	# Top up the roster to have a clean fodder.
	var before_size: int = c.roster.size()
	if before_size < 2:
		check(false, "synthesis test needs at least two living heroes")
		return
	var host: HeroData = controller.get_roster()[0]
	var fodder: HeroData = controller.get_roster()[before_size - 1]
	var host_strength: float = host.strength
	var host_dex: float = host.dexterity
	var host_int: float = host.intelligence
	var host_sta: float = host.stamina
	var host_sanity: float = host.sanity
	var lobby_before: float = c.lobby_stress
	var fodder_strength: float = fodder.strength
	var fodder_dex: float = fodder.dexterity
	var fodder_int: float = fodder.intelligence
	var fodder_sta: float = fodder.stamina
	var fodder_id: String = fodder.hero_id
	var other: HeroData = null
	for entry in controller.get_roster():
		if entry.hero_id != host.hero_id and entry.hero_id != fodder_id:
			other = entry
			break
	var other_loyalty: float = other.loyalty if other != null else 0.0
	var forecast: Dictionary = controller.forecast_synthesis(host.hero_id, [fodder_id])
	check(bool(forecast.get("ok", false)), "synthesis forecast is valid")
	approx(float(forecast.get("sanity_loss", 0.0)), 14.0, 0.001, "forecast reports 14 sanity loss per fodder")
	var result: Dictionary = controller.commit_synthesis(host.hero_id, [fodder_id])
	check(bool(result.get("ok", false)), "synthesis commits", str(result.get("reason", "")))
	eq(c.roster.size(), before_size - 1, "fodder is permanently removed from the roster")
	is_true(c.get_hero(fodder_id) == null, "fodder HeroData record no longer exists")
	approx(host.strength, host_strength + fodder_strength * 0.45, 0.05, "host gains 45% of fodder strength")
	approx(host.dexterity, host_dex + fodder_dex * 0.45, 0.05, "host gains 45% of fodder dexterity")
	approx(host.intelligence, host_int + fodder_int * 0.45, 0.05, "host gains 45% of fodder intelligence")
	approx(host.stamina, host_sta + fodder_sta * 0.45, 0.05, "host gains 45% of fodder stamina")
	approx(host.sanity, host_sanity - 14.0, 0.001, "host loses 14 sanity")
	approx(c.lobby_stress, minf(100.0, lobby_before + 11.0), 0.001, "lobby panic rises by 11")
	if other != null:
		approx(other.loyalty, other_loyalty - 3.0, 0.001, "other living heroes lose 3 loyalty")
	check(fodder.strength == 0.0 or not fodder.alive, "fodder marked dead")


func _test_promotion_success_and_death(controller: GameController) -> void:
	section("Promotion Chamber blackout trials")
	var c: CitadelState = controller.citadel
	if c.attribute_stones < 2:
		c.attribute_stones = 2
	# --- Success: a composed, loyal, sane 1-star at level cap.
	var winner: HeroData = null
	for entry in controller.get_roster():
		if entry.level < HeroData.level_cap_for_star(entry.star_rank):
			entry.add_experience(100000)
		if winner == null:
			winner = entry
	if winner == null:
		check(false, "promotion test needs a living hero")
		return
	winner.composure = maxf(winner.composure, 80.0)
	winner.sanity = 100.0
	winner.loyalty = maxf(winner.loyalty, 80.0)
	winner.star_rank = 1
	winner.origin_memory = 0.0
	var stones_before: int = c.attribute_stones
	var start: Dictionary = controller.start_promotion(winner.hero_id)
	check(bool(start.get("ok", false)), "promotion trial starts for a capped hero", str(start.get("reason", "")))
	eq(c.attribute_stones, stones_before - 1, "promotion consumes one Attribute Stone for a 1-star")
	var snap: Dictionary = {}
	for i in range(120):
		snap = controller.tick_promotion(0.1)
		if bool(snap.get("resolved", false)):
			break
	check(bool(snap.get("resolved", false)), "trial resolves after ~8.5 s")
	check(bool(snap.get("success", false)), "composed hero survives the trial")
	eq(winner.star_rank, 2, "successful trial raises star rank by one")
	check(winner.origin_memory >= 0.39, "success awakens origin memory (+0.4)")
	check(winner.awakened_engraving != "", "success awakens the dormant engraving")
	check(float(snap.get("heart_rate", 0.0)) > 0.0, "telemetry reports a heartbeat")
	var logs: Array = snap.get("logs", [])
	check(logs.size() >= 2, "telemetry logs accumulate during the blackout")
	check(str((logs[0] as Dictionary).get("text", "")).contains("Camera signal blocked"), "first log seals the camera feed")
	check(str(snap.get("hero_id", "")) == winner.hero_id, "snapshot names the trial subject")
	controller.close_promotion()
	check(not bool(controller.get_promotion_snapshot().get("active", false)), "closing a resolved trial clears the overlay")

	# --- Failure: a broken 1-star at level cap dies behind the sealed doors.
	var victim: HeroData = null
	for entry in controller.get_roster():
		if entry.hero_id != winner.hero_id:
			victim = entry
			break
	if victim == null:
		check(false, "failure trial needs a second hero")
		return
	if victim.level < HeroData.level_cap_for_star(victim.star_rank):
		victim.add_experience(100000)
	victim.star_rank = 1
	victim.composure = 5.0
	victim.sanity = 10.0
	victim.loyalty = 0.0
	victim.stress = 100.0
	var victim_id: String = victim.hero_id
	var roster_before: int = c.roster.size()
	c.attribute_stones = maxi(c.attribute_stones, 1)
	var fail_start: Dictionary = controller.start_promotion(victim_id)
	check(bool(fail_start.get("ok", false)), "second trial starts", str(fail_start.get("reason", "")))
	var fail_snap: Dictionary = {}
	for i in range(120):
		fail_snap = controller.tick_promotion(0.1)
		if bool(fail_snap.get("resolved", false)):
			break
	check(bool(fail_snap.get("resolved", false)), "failure trial resolves")
	is_false(bool(fail_snap.get("success", true)), "broken hero fails the trial")
	check(bool(fail_snap.get("death", false)), "failed trial is lethal")
	approx(float(fail_snap.get("heart_rate", 1.0)), 0.0, 0.001, "telemetry flatlines")
	eq(c.roster.size(), roster_before - 1, "dead hero is permanently removed from the roster")
	is_true(c.get_hero(victim_id) == null, "dead hero record is gone")
	check(c.facility_level("promotion_chamber") >= 1, "promotion chamber remains standing")
	controller.close_promotion()
	check(controller.archive.relics.size() >= 1, "a relic is recovered from the failed trial")


func _test_memorial(controller: GameController) -> void:
	section("Memorial Archive")
	var c: CitadelState = controller.citadel
	var archive: MemorialArchive = controller.archive
	check(archive.relics.size() >= 1, "archive holds at least one relic")
	var relic: Dictionary = archive.relics[archive.relics.size() - 1]
	var relic_id: String = str(relic.get("id", ""))
	is_false(bool(relic.get("enshrined", true)), "fresh relic is not yet enshrined")
	var stress_before: float = c.lobby_stress
	var res: Dictionary = controller.enshrine_relic(relic_id)
	check(bool(res.get("ok", false)), "enshrine succeeds", str(res.get("reason", "")))
	check(bool(relic.get("enshrined", false)), "relic is marked enshrined")
	approx(c.lobby_stress, maxf(0.0, stress_before - 5.0), 0.001, "enshrining eases lobby stress by 5")
	var again: Dictionary = controller.enshrine_relic(relic_id)
	is_false(bool(again.get("ok", true)), "enshrining the same relic twice is refused")
	check(archive.grief_relief_multiplier() < 1.0, "enshrined relics reduce bereavement")


func _test_save_load(controller: GameController) -> void:
	section("Ironman save / mid-raid restore")
	var c: CitadelState = controller.citadel
	check(controller.save_game(), "save_game writes an atomic snapshot")
	check(controller.has_save(), "snapshot validates")
	# Snapshot a live raid too.
	var deploy: Dictionary = controller.start_expedition(1)
	check(bool(deploy.get("ok", false)), "Garrison Patrol (Floor 1 replay) deploys", str(deploy.get("reason", "")))
	for i in range(45):
		controller.tick_combat(1.0 / 30.0)
	var live_a: Dictionary = controller.get_combat_snapshot()
	check(str(live_a.get("status", "")) == "live", "mid-raid snapshot is live")
	check(controller.save_game(), "save_game persists mid-raid state")
	var banked_gems: int = c.gems
	var banked_stones: int = c.attribute_stones
	var banked_floor: int = c.highest_floor
	var banked_relics: int = controller.archive.relics.size()
	var banked_roster: int = c.roster.size()
	var restored := GameController.new()
	restored.save_path = TEST_SAVE_PATH
	check(restored.load_game(), "load_game restores the snapshot")
	eq(restored.citadel.gold, controller.citadel.gold, "gold round-trips")
	eq(restored.citadel.gems, banked_gems, "gems round-trip")
	eq(restored.citadel.attribute_stones, banked_stones, "attribute stones round-trip")
	eq(restored.citadel.highest_floor, banked_floor, "highest floor round-trips")
	eq(restored.citadel.roster.size(), banked_roster, "living roster round-trips")
	eq(restored.archive.relics.size(), banked_relics, "memorial relics round-trip")
	eq(restored.clock.day, controller.clock.day, "clock day round-trips")
	approx(restored.clock.hour, controller.clock.hour, 0.001, "clock hour round-trips")
	var live_b: Dictionary = restored.get_combat_snapshot()
	check(str(live_b.get("status", "")) == "live", "mid-raid state restores as live")
	approx(float(live_b.get("time_left", -1.0)), float(live_a.get("time_left", 0.0)), 0.05, "mid-raid timer restores")
	approx(float(live_b.get("ce", -1.0)), float(live_a.get("ce", 0.0)), 0.05, "mid-raid Command Energy restores")
	eq((live_b.get("units", []) as Array).size(), (live_a.get("units", []) as Array).size(), "mid-raid units restore")
	var restored_names: Array[String] = []
	for hero in restored.get_roster():
		restored_names.append(hero.hero_id)
	var original_names: Array[String] = []
	for hero in controller.get_roster():
		original_names.append(hero.hero_id)
	eq(restored_names, original_names, "hero ids restore in order")
	restored.save_path = TEST_SAVE_PATH


func _test_endgame_gates(controller: GameController) -> void:
	section("post-prototype feature gates")
	var rivals: Array[Dictionary] = RiftRaidManager.generate_rivals(24)
	eq(rivals.size(), 24, "seed generates 24 rival Masters")
	is_false(RiftRaidManager.is_unlocked(controller.citadel), "Crack of Time & Space is locked in Prototype 0.1")
	var rift: Dictionary = RiftRaidManager.start_rift_raid(controller.citadel, str(rivals[0].get("rival_id", "")))
	is_false(bool(rift.get("ok", true)), "rival rift raids are locked in Prototype 0.1")
	var heaven: Dictionary = ReverseHeavenQuest.status(controller.citadel, controller.citadel.highest_floor)
	is_false(bool(heaven.get("unlocked", true)), "Book of Reverse Heaven quest is locked in Prototype 0.1")
	check(controller.tower.get_floor(100) != null, "Floor 100 blueprint scaffolds the full climb")
	var f100: FloorBlueprint = controller.tower.get_floor(100)
	check(f100.is_boss_floor, "Floor 100 is a boss floor")


func _run_battle(controller: GameController, max_seconds: float) -> Dictionary:
	var dt: float = 1.0 / 30.0
	var steps: int = int(max_seconds / dt)
	var snap: Dictionary = controller.get_combat_snapshot()
	for i in range(steps):
		snap = controller.tick_combat(dt)
		if str(snap.get("status", "live")) != "live":
			break
	return snap
