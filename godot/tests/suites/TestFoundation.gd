extends SuiteBase
## Lead-owned foundation checks: deterministic stream isolation, typed data
## contracts, HeroData growth/round-trip, and JSON data contracts.


func run(tree: SceneTree) -> void:
	await tree.process_frame
	_test_stream_determinism()
	_test_stream_isolation()
	_test_hero_data()
	_test_data_contracts()
	_test_floor_blueprint()


func _test_stream_determinism() -> void:
	section("DeterministicStream")
	var a := DeterministicStream.new(12345)
	var b := DeterministicStream.new(12345)
	var same: bool = true
	for i in range(64):
		if a.next_u64() != b.next_u64():
			same = false
			break
	check(same, "same seed yields identical u64 sequence")
	check(a.get_state() == b.get_state(), "states stay in lockstep after 64 draws")
	var c := DeterministicStream.new(12345)
	c.next_u64()
	var c2 := c.clone()
	check(c.next_u64() == c2.next_u64(), "clone continues the same sequence")

	var stream := DeterministicStream.new(987654321)
	var in_range: bool = true
	var min_seen: float = 1.0
	var max_seen: float = 0.0
	for i in range(2000):
		var f: float = stream.next_float()
		if f < 0.0 or f >= 1.0:
			in_range = false
		min_seen = minf(min_seen, f)
		max_seen = maxf(max_seen, f)
	check(in_range, "next_float stays inside [0, 1)")
	check(min_seen < 0.05 and max_seen > 0.95, "next_float spans the unit interval (min %.4f, max %.4f)" % [min_seen, max_seen])

	var ints_ok: bool = true
	for i in range(500):
		var n: int = stream.next_int(3, 7)
		if n < 3 or n > 7:
			ints_ok = false
	check(ints_ok, "next_int respects inclusive bounds")
	eq(stream.pick_index(0), -1, "pick_index on empty collection returns -1")
	var weighted := DeterministicStream.new(42)
	var hits: Array[int] = [0, 0, 0]
	for i in range(1000):
		var w: int = weighted.weighted_index([1.0, 0.0, 3.0])
		if w >= 0:
			hits[w] += 1
	eq(hits[1], 0, "weighted_index never picks a zero-weight entry")
	check(hits[2] > hits[0] * 2, "weighted_index favours the heavier weight")


func _test_stream_isolation() -> void:
	section("SeedManager stream tree")
	SeedManager.initialize(0x5EED1234, SeedManager.DIFFICULTY_STANDARD)
	var hero_before: Array[int] = []
	var hero_stream := SeedManager.get_stream("HERO", 1)
	for i in range(12):
		hero_before.append(hero_stream.next_u64())

	# Consume a completely different stream many times.
	var dungeon := SeedManager.get_stream("TOWER", 3)
	for i in range(500):
		dungeon.next_u64()

	var hero_after: Array[int] = []
	var hero_stream_again := SeedManager.get_stream("HERO", 1)
	for i in range(12):
		hero_after.append(hero_stream_again.next_u64())
	eq(hero_after, hero_before, "HERO stream is unchanged by 500 TOWER draws")
	not_eq(SeedManager.derive_key("HERO", 1), SeedManager.derive_key("HERO", 2), "stream keys differ by index")
	not_eq(SeedManager.derive_key("HERO", 1), SeedManager.derive_key("ATLAS", 1), "stream keys differ by tag")

	# Same seed, different difficulty -> keys may differ only through seed; initialization is deterministic.
	SeedManager.initialize(0x5EED1234, SeedManager.DIFFICULTY_HARDCORE)
	eq(SeedManager.get_stream("HERO", 1).next_u64(), hero_before[0], "same seed reproduces the same stream after re-initialize")
	eq(SeedManager.difficulty, SeedManager.DIFFICULTY_HARDCORE, "difficulty is stored on SeedManager")
	SeedManager.initialize(0x5EED1234, "not-a-difficulty")
	eq(SeedManager.difficulty, SeedManager.DIFFICULTY_STANDARD, "unknown difficulty falls back to Standard")

	var exported := SeedManager.export_state()
	SeedManager.initialize(1, SeedManager.DIFFICULTY_UNMEASURABLE)
	SeedManager.import_state(exported)
	eq(SeedManager.account_seed, 0x5EED1234 & 0x7FFFFFFFFFFFFFFF, "SeedManager export/import round-trips the account seed")
	eq(SeedManager.get_stream("HERO", 1).next_u64(), hero_before[0], "restored SeedManager reproduces streams")


func _test_hero_data() -> void:
	section("HeroData contract")
	var hero := HeroData.new()
	hero.hero_id = "H1"
	hero.hero_name = "Test Subject"
	hero.star_rank = 1
	hero.archetype = "melee"
	hero.strength = 10.0
	hero.stamina = 10.0
	hero.persistent_injuries = ["Fractured Rib"]
	hero.skill_proficiencies = {"sword_exp": 5}
	hero.skill_levels = {"basic_swordsmanship": 2}
	hero.artisan_aptitudes = {"smithing": 40}
	hero.visual_dna = {"palette": ["#fff", "#000"], "look": {"body": 1}}
	eq(HeroData.level_cap_for_star(1), 10, "1-star level cap is 10")
	eq(HeroData.level_cap_for_star(4), 70, "4-star level cap is 70")
	eq(HeroData.level_cap_for_star(7), 999, "7-star Exceed cap is open-ended")

	# 1-star needs 58 XP for level 2 (36 + 22*1).
	var gained: int = hero.add_experience(58)
	eq(gained, 1, "58 XP levels a level-1 hero up once")
	eq(hero.level, 2, "hero level becomes 2")
	approx(hero.strength, 11.6, 0.001, "melee level-up grants +1.6 strength")
	approx(hero.stamina, 11.2, 0.001, "melee level-up grants +1.2 stamina")
	var capped: int = hero.add_experience(100000)
	eq(hero.level, 10, "XP cannot push a 1-star hero past its star cap")
	eq(capped, 8, "remaining 8 level-ups were applied")

	var copy := hero.duplicate_hero()
	eq(copy.to_dict(), hero.to_dict(), "HeroData round-trips through dictionaries")
	copy.persistent_injuries.append("Concussion")
	eq(hero.persistent_injuries.size(), 1, "duplicated hero does not share injury arrays")
	eq(copy.get_skill_level("basic_swordsmanship"), 2, "from_dict restores skill levels")
	eq(copy.get_aptitude("smithing"), 40, "from_dict restores artisan aptitudes")
	eq(copy.injury_hp_penalty(), 28.0, "each injury costs 14 HP worth of penalty")


func _test_data_contracts() -> void:
	section("Externalized JSON data")
	for path in ["res://data/skills.json", "res://data/engravings.json", "res://data/facilities.json", "res://data/floors_1_20.json"]:
		check(FileAccess.file_exists(path), "data file exists: %s" % path)
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		check(parsed is Dictionary, "data file parses as a JSON object: %s" % path)

	var skills: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills.json"))
	var skill_list: Array = skills.get("skills", [])
	var recipe_list: Array = skills.get("recipes", [])
	check(skill_list.size() >= 10, "skills.json declares at least 10 base skills")
	check(recipe_list.size() >= 8, "skills.json declares at least 8 fusion/achievement recipes")
	var skill_ids: Dictionary = {}
	for entry in skill_list:
		skill_ids[str(entry.get("id", ""))] = true
	var recipe_ids: Dictionary = {}
	var recipe_refs_ok: bool = true
	for recipe in recipe_list:
		var rid: String = str(recipe.get("id", ""))
		recipe_ids[rid] = true
		var reqs: Dictionary = recipe.get("requirements", {})
		for req_id in reqs.keys():
			if not skill_ids.has(str(req_id)) and not recipe_ids.has(str(req_id)):
				# Recipes may reference earlier recipes; order in the file matters.
				recipe_refs_ok = false
	check(recipe_refs_ok, "recipe requirements only reference known skills or earlier recipes")
	check(recipe_ids.has("exceed"), "Exceed recipe is present")
	check(recipe_ids.has("sword_shield_technique"), "Sword-Shield Technique recipe is present")

	var floors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/floors_1_20.json"))
	var floor_list: Array = floors.get("floors", [])
	var monsters: Dictionary = floors.get("monsters", {})
	check(floor_list.size() == 20, "floors_1_20.json defines exactly 20 floors")
	var by_floor: Dictionary = {}
	for entry in floor_list:
		by_floor[int(entry.get("floor_number", 0))] = entry
	eq(str((by_floor.get(1, {}) as Dictionary).get("mission_mode", "")), "Annihilation", "Floor 1 is Annihilation")
	eq(str((by_floor.get(2, {}) as Dictionary).get("mission_mode", "")), "Annihilation", "Floor 2 is Annihilation")
	eq(str((by_floor.get(3, {}) as Dictionary).get("mission_mode", "")), "Boss", "Floor 3 is the Chieftain boss floor")
	for boss_floor in [5, 10, 15, 20]:
		eq(str((by_floor.get(boss_floor, {}) as Dictionary).get("mission_mode", "")), "Boss", "Floor %d is a Boss floor" % boss_floor)
	var floor3: Dictionary = by_floor.get(3, {})
	var floor3_enemies: Array = floor3.get("enemies", [])
	var has_chieftain: bool = false
	for enemy in floor3_enemies:
		if str((enemy as Dictionary).get("template", "")) == "hobgoblin_chieftain":
			has_chieftain = true
	check(has_chieftain, "Floor 3 fields the Hobgoblin Chieftain")
	var templates_ok: bool = true
	for entry in floor_list:
		for enemy in (entry as Dictionary).get("enemies", []):
			if not monsters.has(str((enemy as Dictionary).get("template", ""))):
				templates_ok = false
	check(templates_ok, "every floor enemy template exists in monsters")

	var facilities: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/facilities.json"))
	var facility_list: Array = facilities.get("facilities", [])
	check(facility_list.size() >= 10, "facilities.json declares the citadel halls")
	var built_ids: Dictionary = {}
	for entry in facility_list:
		built_ids[str(entry.get("id", ""))] = true
	for required_id in ["summoning_plaza", "rookie_barracks", "training_yard", "memorial_archive", "mess_hall", "smithy", "synthesis_chamber", "promotion_chamber", "composition_altar"]:
		check(built_ids.has(required_id), "facility declared: %s" % required_id)


func _test_floor_blueprint() -> void:
	section("DimensionData / FloorBlueprint")
	var dim := DimensionData.new()
	dim.dimension_id = 1935
	dim.world_name = "Townia"
	dim.magic_system = "Spatial Rifts"
	dim.catastrophe_type = "Celestial Harvest"
	dim.collapse_clock_ticks = 80
	dim.naming_phonemes = PackedStringArray(["ash", "vel", "tor"])
	dim.palette_lut_seed = 77
	eq(DimensionData.from_dict(dim.to_dict()).to_dict(), dim.to_dict(), "DimensionData round-trips")

	var bp := FloorBlueprint.new()
	bp.floor_number = 3
	bp.mission_mode = "Boss"
	bp.enemy_squad_definitions = [{"template": "hobgoblin_chieftain", "count": 1}]
	bp.room_nav_graph = {"1": [2], "2": [3]}
	bp.rewards = {"gold": 480, "xp": 120}
	var roundtrip_dict: Dictionary = bp.to_dict()
	eq(int(roundtrip_dict.get("floor_number", 0)), 3, "FloorBlueprint keeps floor number")
	eq(str(roundtrip_dict.get("mission_mode", "")), "Boss", "FloorBlueprint keeps mission mode")
	eq((roundtrip_dict.get("enemy_squad_definitions", []) as Array).size(), 1, "FloorBlueprint keeps enemy squads")
