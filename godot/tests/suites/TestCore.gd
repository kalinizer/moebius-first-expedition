extends SuiteBase
## godot-core suite: deterministic streams, 48-world atlas + phoneme grammar,
## engraving registry, gacha (rates, costs, anomaly, zero clones, 1,000-pull
## audit), ironman serializer, 1:3 dilation clock, and the feature-gated
## post-prototype endgame scaffolds (RiftRaidManager, ReverseHeavenQuest).

const TEST_SAVE_PATH: String = "user://test_core_ironman.sav"
const NESTED_SAVE_PATH: String = "user://test_core_nested/deep/save.sav"

const EXPECTED_PALETTE_FIRST: Dictionary = {
	"ash": "#c4a484",
	"frost": "#e7d3c4",
	"ochre": "#d4a574",
	"ink": "#8d6e63",
	"bone": "#f3e5d0",
	"moss": "#c4b39a",
}

const DOCTRINES: Array[String] = [
	"P2W Tyrant",
	"Synthesis Grinder",
	"1★ Purist",
	"Tactician",
	"Cautious Veteran",
	"Whale Synthesis Abuser",
]


func run(tree: SceneTree) -> void:
	await tree.process_frame
	var started_msec: int = Time.get_ticks_msec()

	_test_stream_isolation_and_determinism()
	_test_atlas()
	_test_phonemes()
	_test_engravings()
	_test_gacha_rates_config()
	_test_gacha_pull_contract()
	_test_gacha_hero_generation()
	_test_gacha_zero_clones()
	_test_gacha_anomaly()
	_test_gacha_determinism_and_persistence()
	_test_gacha_rate_sanity()
	_test_serializer()
	_test_dilation_clock()
	_test_rift_raid_manager()
	_test_reverse_heaven_quest()
	_cleanup_globals()

	var elapsed_msec: int = Time.get_ticks_msec() - started_msec
	print("  [info] TestCore runtime: %d ms" % elapsed_msec)


# --- Helpers ---------------------------------------------------------------

func _new_summoner(seed_value: int, difficulty: String = "Standard") -> MoebiusSummoner:
	SeedManager.initialize(seed_value, difficulty)
	var atlas: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var summoner := MoebiusSummoner.new()
	summoner.setup(difficulty, atlas)
	return summoner


func _make_hero(hero_id: String, star_rank: int, level: int, alive: bool = true) -> HeroData:
	var hero := HeroData.new()
	hero.hero_id = hero_id
	hero.hero_name = "Test %s" % hero_id
	hero.star_rank = star_rank
	hero.growth_ceiling = clampi(star_rank, 1, 6)
	hero.level = level
	hero.alive = alive
	return hero


func _new_citadel(master_level: int = 1) -> CitadelState:
	var citadel := CitadelState.new()
	citadel.setup("Standard")
	citadel.master_level = master_level
	return citadel


func _flag(counters: Dictionary, key: String) -> void:
	counters[key] = int(counters.get(key, 0)) + 1


func _detail(counters: Dictionary) -> String:
	var parts: Array[String] = []
	for key in counters.keys():
		parts.append("%s×%d" % [str(key), int(counters[key])])
	return ", ".join(parts)


func _has_digit(text: String) -> bool:
	for i in range(10):
		if text.contains(str(i)):
			return true
	return false


func _write_text(absolute_path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(absolute_path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func _expect_save_rejected(label: String, text: String) -> void:
	_write_text(ProjectSettings.globalize_path(TEST_SAVE_PATH), text)
	eq(IronmanSerializer.load_snapshot(TEST_SAVE_PATH), {}, "%s → load_snapshot returns {}" % label)
	check(not IronmanSerializer.has_valid_snapshot(TEST_SAVE_PATH), "%s → has_valid_snapshot is false" % label)


# --- Streams ---------------------------------------------------------------

func _test_stream_isolation_and_determinism() -> void:
	section("Seed streams — ATLAS / BANNER / HERO isolation")
	SeedManager.initialize(0x0C0FFEE1, SeedManager.DIFFICULTY_STANDARD)
	var atlas_first: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var atlas_snapshot: Array = []
	for dim in atlas_first:
		atlas_snapshot.append(dim.to_dict())

	# Consuming gacha streams must not disturb the atlas stream.
	var summoner := MoebiusSummoner.new()
	summoner.setup("Standard", atlas_first)
	for i in range(25):
		var banner: String = "advanced" if i % 2 == 0 else "normal"
		summoner.pull(banner, true)
	var atlas_again: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var atlas_again_snapshot: Array = []
	for dim in atlas_again:
		atlas_again_snapshot.append(dim.to_dict())
	eq(atlas_again_snapshot, atlas_snapshot, "25 pulls leave the ATLAS stream untouched")

	# Fresh seed state: the first pull is reproducible from fresh streams.
	SeedManager.initialize(0x0C0FFEE1, SeedManager.DIFFICULTY_STANDARD)
	var fresh_atlas: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var fresh := MoebiusSummoner.new()
	fresh.setup("Standard", fresh_atlas)
	var first_pull: Dictionary = fresh.pull("normal", true)
	var hero1: HeroData = first_pull.get("hero") as HeroData
	check(hero1 != null, "first free pull returns a hero")
	if hero1 == null:
		return
	eq(hero1.star_rank, MoebiusSummoner.roll_star("Standard", "normal", 1), "first pull's star equals the pure BANNER stream roll at index 1")
	eq(fresh.summon_index, 1, "summon_index advances to 1")

	# Draw 30 unrelated streams, then replay the pull on a new summoner.
	for i in range(30):
		SeedManager.get_stream("TOWER", i).next_u64()
		SeedManager.get_stream("HERO", 900 + i).next_u64()
	var replay := MoebiusSummoner.new()
	replay.setup("Standard", fresh_atlas)
	var replay_pull: Dictionary = replay.pull("normal", true)
	eq((replay_pull.get("hero") as HeroData).to_dict(), hero1.to_dict(), "first pull is identical when replayed after unrelated stream draws")

	# Which hero is pulled depends only on the account seed.
	SeedManager.initialize(0x0C0FFEE2, SeedManager.DIFFICULTY_STANDARD)
	var other_atlas: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var atlas_differs: bool = false
	for i in range(other_atlas.size()):
		if other_atlas[i].world_name != atlas_first[i].world_name or other_atlas[i].dimension_id != atlas_first[i].dimension_id:
			atlas_differs = true
			break
	check(atlas_differs, "a different account seed produces a different atlas")
	var other := MoebiusSummoner.new()
	other.setup("Standard", other_atlas)
	var other_hero: HeroData = other.pull("normal", true).get("hero") as HeroData
	check(other_hero.to_dict() != hero1.to_dict(), "a different account seed produces a different first hero")


# --- Atlas -----------------------------------------------------------------

func _test_atlas() -> void:
	section("MultiverseGenerator — 48-world atlas")
	eq(MultiverseGenerator.get_catastrophes(), ["Abyssal Rift", "Dragon Civil War", "Eternal Blizzard", "Clockwork Plague", "Mana Drought", "Celestial Harvest"], "exactly the six GDD apocalypses are exposed")
	eq(MultiverseGenerator.get_magics(), ["Mana Circuits", "Aura Breathing", "Spirit Pacts", "Runic Alchemy", "Bloodline Arts", "Spatial Rifts"], "six magic paradigms are exposed")
	eq(MultiverseGenerator.get_pigments(), ["ash", "frost", "ochre", "ink", "bone", "moss"], "six pigments are exposed")
	eq(MultiverseGenerator.get_factions(), ["Loyalist", "Rebel", "Exile"], "three faction polarities are exposed")
	var keys: Array[String] = MultiverseGenerator.get_phoneme_keys()
	eq(keys, ["ash", "nord", "river", "sand", "veil", "iron"], "six phoneme keys are exposed")

	SeedManager.initialize(1234, SeedManager.DIFFICULTY_STANDARD)
	var atlas: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	eq(atlas.size(), 48, "default atlas holds 48 dying worlds")
	var atlas_again: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var same: bool = true
	for i in range(48):
		if atlas_again[i].to_dict() != atlas[i].to_dict():
			same = false
			break
	check(same, "atlas generation is deterministic for the same seed")

	var magics_list: Array[String] = MultiverseGenerator.get_magics()
	var catastrophes_list: Array[String] = MultiverseGenerator.get_catastrophes()
	var pigments_list: Array[String] = MultiverseGenerator.get_pigments()
	var factions_list: Array[String] = MultiverseGenerator.get_factions()
	var ids: Dictionary = {}
	var names: Dictionary = {}
	var magics: Dictionary = {}
	var catastrophes: Dictionary = {}
	var pigments: Dictionary = {}
	var factions: Dictionary = {}
	var invalid: Array[String] = []
	var empty_strings: int = 0
	var round_trip_ok: bool = true
	var coverage: Dictionary = {}
	for dim in atlas:
		ids[dim.dimension_id] = int(ids.get(dim.dimension_id, 0)) + 1
		names[dim.world_name] = int(names.get(dim.world_name, 0)) + 1
		magics[dim.magic_system] = true
		catastrophes[dim.catastrophe_type] = true
		pigments[dim.pigment] = true
		factions[dim.faction_bias] = true
		coverage["%s|%s" % [dim.phoneme_key, dim.magic_system]] = true
		if dim.dimension_id < 1000 or dim.dimension_id > 9999:
			invalid.append("id:%d" % dim.dimension_id)
		if not keys.has(dim.phoneme_key):
			invalid.append("phoneme_key:%s" % dim.phoneme_key)
		if not magics_list.has(dim.magic_system):
			invalid.append("magic:%s" % dim.magic_system)
		if not catastrophes_list.has(dim.catastrophe_type):
			invalid.append("catastrophe:%s" % dim.catastrophe_type)
		if not pigments_list.has(dim.pigment):
			invalid.append("pigment:%s" % dim.pigment)
		if not factions_list.has(dim.faction_bias):
			invalid.append("faction:%s" % dim.faction_bias)
		if dim.collapse_clock_ticks < 40 or dim.collapse_clock_ticks > 120:
			invalid.append("ticks:%d" % dim.collapse_clock_ticks)
		if dim.naming_phonemes != MultiverseGenerator.get_phoneme_table(dim.phoneme_key):
			invalid.append("phoneme_table:%s" % dim.world_name)
		if dim.palette_lut_seed <= 0:
			invalid.append("palette_seed:%d" % dim.palette_lut_seed)
		for text_value in [dim.world_name, dim.magic_system, dim.catastrophe_type, dim.phoneme_key, dim.pigment, dim.faction_bias, dim.sky_description, dim.codex_fragment]:
			if str(text_value).strip_edges() == "":
				empty_strings += 1
		if DimensionData.from_dict(dim.to_dict()).to_dict() != dim.to_dict():
			round_trip_ok = false

	eq(ids.size(), 48, "48 unique dimension ids (zero duplicates)")
	eq(names.size(), 48, "48 unique world names (zero duplicates)")
	check(invalid.is_empty(), "every dimension has a valid id, phoneme key, magic, apocalypse, collapse clock (40–120), phoneme table and palette seed", ", ".join(invalid.slice(0, 6)))
	eq(empty_strings, 0, "no dimension has an empty name, magic, apocalypse, pigment, faction, sky or codex fragment")
	check(round_trip_ok, "every dimension round-trips through to_dict/from_dict")
	eq(magics.size(), 6, "all six magic paradigms appear in the atlas")
	eq(catastrophes.size(), 6, "all six apocalypses appear in the atlas")
	eq(pigments.size(), 6, "all six pigments appear in the atlas")
	eq(factions.size(), 3, "all three factions appear in the atlas")
	eq(coverage.size(), 36, "each phoneme culture appears with all six magic paradigms (36 culture×magic pairs)")
	check(atlas[0].codex_fragment.contains(atlas[0].world_name), "codex fragment names its own world")

	var ticks_ok: bool = true
	for dim in atlas:
		if dim.collapse_clock_ticks < 40 or dim.collapse_clock_ticks > 120:
			ticks_ok = false
	check(ticks_ok, "collapse clock ticks stay within 40..120")

	var atlas_32: Array[DimensionData] = MultiverseGenerator.generate_atlas(32)
	eq(atlas_32.size(), 32, "generate_atlas(32) yields 32 worlds")
	var unique_32: Dictionary = {}
	for dim in atlas_32:
		unique_32[dim.world_name] = true
	eq(unique_32.size(), 32, "32-world atlas has unique names")
	var atlas_64: Array[DimensionData] = MultiverseGenerator.generate_atlas(64)
	eq(atlas_64.size(), 64, "generate_atlas(64) yields 64 worlds")
	var unique_64_names: Dictionary = {}
	var unique_64_ids: Dictionary = {}
	for dim in atlas_64:
		unique_64_names[dim.world_name] = true
		unique_64_ids[dim.dimension_id] = true
	eq(unique_64_names.size(), 64, "64-world atlas has unique names")
	eq(unique_64_ids.size(), 64, "64-world atlas has unique ids")


# --- Phonemes --------------------------------------------------------------

func _test_phonemes() -> void:
	section("MultiverseGenerator — phoneme-composed names")
	var keys: Array[String] = MultiverseGenerator.get_phoneme_keys()
	var produced: Dictionary = {}
	for key in keys:
		var name_a: String = MultiverseGenerator.compose_name(DeterministicStream.new(777), key)
		var name_b: String = MultiverseGenerator.compose_name(DeterministicStream.new(777), key)
		var world_a: String = MultiverseGenerator.compose_world(DeterministicStream.new(4242), key)
		var world_b: String = MultiverseGenerator.compose_world(DeterministicStream.new(4242), key)
		var ok: bool = name_a == name_b and world_a == world_b
		ok = ok and name_a.find(" ") > 0 and world_a != ""
		ok = ok and name_a.substr(0, 1) == name_a.substr(0, 1).to_upper()
		ok = ok and world_a.substr(0, 1) == world_a.substr(0, 1).to_upper()
		ok = ok and not name_a.contains("  ") and not world_a.contains("  ")
		check(ok, "compose_name/compose_world are deterministic and well-formed for '%s'" % key, "%s / %s" % [name_a, world_a])
		produced[name_a] = true
	check(produced.size() >= 5, "the six phoneme grammars produce distinct names for the same stream seed", str(produced.keys()))

	var fallback_name: String = MultiverseGenerator.compose_name(DeterministicStream.new(777), "unknown-key")
	var ash_name: String = MultiverseGenerator.compose_name(DeterministicStream.new(777), "ash")
	eq(fallback_name, ash_name, "unknown phoneme key falls back to the ash grammar")
	var fallback_world: String = MultiverseGenerator.compose_world(DeterministicStream.new(4242), "nope")
	var ash_world: String = MultiverseGenerator.compose_world(DeterministicStream.new(4242), "ash")
	eq(fallback_world, ash_world, "compose_world falls back to ash for unknown keys")

	var malformed: int = 0
	var sample_detail: String = ""
	for key in keys:
		for i in range(20):
			var hero_name: String = MultiverseGenerator.compose_name(DeterministicStream.new(9000 + i), key)
			var parts: PackedStringArray = hero_name.split(" ", false)
			var part_ok: bool = parts.size() == 2
			if part_ok:
				for part in parts:
					if part == "" or part.substr(0, 1) != part.substr(0, 1).to_upper():
						part_ok = false
			if not part_ok or _has_digit(hero_name) or hero_name.contains("  "):
				malformed += 1
				sample_detail = hero_name
	check(malformed == 0, "120 sampled hero names are two capitalised words with no digits or double spaces", sample_detail)

	var table: PackedStringArray = MultiverseGenerator.get_phoneme_table("iron")
	eq(table.size(), 24, "iron phoneme table exposes 8 onsets + 8 vowels + 8 codas")
	check(table.has("st") and table.has("au") and table.has("oe"), "iron table contains its signature sounds")
	eq(MultiverseGenerator.get_phoneme_table("unknown"), MultiverseGenerator.get_phoneme_table("ash"), "unknown phoneme table falls back to ash")


# --- Engravings ------------------------------------------------------------

func _test_engravings() -> void:
	section("EngravingData — registry, grades, weighted rolls")
	var all: Dictionary = EngravingData.load_all()
	check(all.size() >= 8, "engraving table loads at least 8 entries (found %d)" % all.size())
	check(EngravingData.load_all() == all, "repeated load_all returns the same cached registry")

	var entries_ok: bool = true
	var bad_detail: String = ""
	var grades_present: Dictionary = {}
	for key in all.keys():
		var engraving: EngravingData = all[key] as EngravingData
		if engraving == null:
			entries_ok = false
			bad_detail += "%s:null " % str(key)
			continue
		grades_present[engraving.grade] = true
		if engraving.id != str(key) or engraving.id == "" or engraving.name == "" or not EngravingData.GRADES.has(engraving.grade) or engraving.trigger_tags.is_empty() or engraving.effects.is_empty() or engraving.description == "":
			entries_ok = false
			bad_detail += "%s " % str(key)
	check(entries_ok, "every engraving has id, name, grade, trigger tags, effects and description", bad_detail)
	for grade in ["C", "B", "A", "S"]:
		check(grades_present.has(grade), "engraving table contains grade %s" % grade)

	var wind: EngravingData = EngravingData.get_engraving("wind_arrow")
	check(wind != null, "get_engraving finds wind_arrow")
	if wind != null:
		eq(wind.name, "Blessing of the Wind Arrow", "wind_arrow name")
		eq(wind.grade, "A", "wind_arrow grade is A")
		check(wind.trigger_tags.has("near_death"), "wind_arrow triggers on near_death")
		approx(float(wind.effects.get("dexterity_mult", 0.0)), 1.25, 1e-9, "wind_arrow effect dexterity_mult is 1.25")
		var copy: EngravingData = EngravingData.from_dict(wind.to_dict())
		eq(copy.to_dict(), wind.to_dict(), "EngravingData round-trips through to_dict/from_dict")
		var pillaged: Dictionary = wind.to_dict()
		(pillaged["trigger_tags"] as Array).append("tampered")
		check(not wind.trigger_tags.has("tampered"), "to_dict returns copies that cannot mutate the cached engraving")
	eq(EngravingData.get_engraving("wind_arrow"), wind, "get_engraving returns the cached instance")
	eq(EngravingData.name_of("wind_arrow"), "Blessing of the Wind Arrow", "name_of resolves known ids")
	eq(EngravingData.name_of("no_such_engraving"), "", "name_of returns '' for unknown ids")
	check(EngravingData.get_engraving("no_such_engraving") == null, "get_engraving returns null for unknown ids")
	var golden: EngravingData = EngravingData.get_engraving("golden_bloodline")
	check(golden != null and golden.grade == "S", "golden_bloodline is S grade")

	var weights_ok: bool = true
	var monotonic: bool = true
	var prev_score: float = -1.0
	var weight_detail: String = ""
	for stars in range(1, 8):
		var weights: Dictionary = EngravingData.grade_weights_for_star(stars)
		if weights.size() != 4 or not (weights.has("S") and weights.has("A") and weights.has("B") and weights.has("C")):
			weights_ok = false
		var total: float = 0.0
		for key in weights.keys():
			total += float(weights[key])
			if float(weights[key]) < 0.0:
				weights_ok = false
		if absf(total - 1.0) > 1e-9:
			weights_ok = false
		var score: float = 1.0 * float(weights.get("B", 0.0)) + 2.0 * float(weights.get("A", 0.0)) + 3.0 * float(weights.get("S", 0.0))
		if score < prev_score - 1e-9:
			monotonic = false
		prev_score = score
		weight_detail += "%d★:S=%.2f C=%.2f avg=%.2f " % [stars, float(weights.get("S", 0.0)), float(weights.get("C", 0.0)), score]
	check(weights_ok, "grade weights are complete, non-negative and sum to 1.0 for 1★–7★")
	check(monotonic, "expected grade value rises monotonically with star rank", weight_detail)
	var w1: Dictionary = EngravingData.grade_weights_for_star(1)
	var w4: Dictionary = EngravingData.grade_weights_for_star(4)
	var w6: Dictionary = EngravingData.grade_weights_for_star(6)
	check(float(w4["S"]) > float(w1["S"]) and float(w4["C"]) < float(w1["C"]), "higher stars favour better grades (S up, C down)")
	approx(float(w6["C"]), 0.0, 1e-9, "6★ cannot roll a C-grade engraving")
	eq(EngravingData.grade_weights_for_star(0), EngravingData.grade_weights_for_star(1), "star rank below 1 clamps to the 1★ table")
	eq(EngravingData.grade_weights_for_star(99), EngravingData.grade_weights_for_star(7), "star rank above 7 clamps to the 7★ table")

	var deterministic: bool = true
	var valid_ids: bool = true
	var invalid_id: String = ""
	for stars in range(1, 8):
		for i in range(150):
			var id_a: String = EngravingData.random_id(DeterministicStream.new(5000 + i), stars)
			var id_b: String = EngravingData.random_id(DeterministicStream.new(5000 + i), stars)
			if id_a != id_b:
				deterministic = false
			if not all.has(id_a):
				valid_ids = false
				invalid_id = id_a
	check(deterministic, "random_id is deterministic for a given stream + stars")
	check(valid_ids, "random_id always returns a known engraving id", invalid_id)

	var star1_grades: Dictionary = {}
	var star6_grades: Dictionary = {}
	var star1_ids: Dictionary = {}
	for i in range(3000):
		var id1: String = EngravingData.random_id(DeterministicStream.new(100000 + i), 1)
		var grade1: String = (all[id1] as EngravingData).grade
		star1_grades[grade1] = int(star1_grades.get(grade1, 0)) + 1
		star1_ids[id1] = true
		var id6: String = EngravingData.random_id(DeterministicStream.new(100000 + i), 6)
		var grade6: String = (all[id6] as EngravingData).grade
		star6_grades[grade6] = int(star6_grades.get(grade6, 0)) + 1
	var sample_total: float = 3000.0
	check(float(star1_grades.get("C", 0)) / sample_total > 0.5, "1★ rolls are mostly C grade", str(star1_grades))
	check(float(star1_grades.get("S", 0)) / sample_total < 0.05, "1★ S-grade rolls stay rare", str(star1_grades))
	eq(int(star6_grades.get("C", 0)), 0, "6★ rolls never produce C grade")
	check(float(star6_grades.get("S", 0)) > float(star6_grades.get("B", 0)), "6★ rolls favour S over B", str(star6_grades))
	check(star1_ids.size() >= 8, "1★ rolls across 3,000 draws reach at least 8 distinct engravings", str(star1_ids.keys()))


# --- Gacha: configuration --------------------------------------------------

func _test_gacha_rates_config() -> void:
	section("MoebiusSummoner — configured rates and costs")
	var expected: Dictionary = {
		"Standard|normal": [0.84, 0.149, 0.01, 0.001],
		"Standard|advanced": [0.55, 0.32, 0.11, 0.02],
		"Hardcore|normal": [0.88, 0.114, 0.0058, 0.0002],
		"Hardcore|advanced": [0.65, 0.28, 0.065, 0.005],
		"Unmeasurable|normal": [0.94, 0.0589, 0.001, 0.0001],
		"Unmeasurable|advanced": [0.78, 0.195, 0.0245, 0.0005],
	}
	var all_ok: bool = true
	var detail: String = ""
	for key in expected.keys():
		var parts: PackedStringArray = str(key).split("|")
		var actual: Array[float] = MoebiusSummoner.rates_for(parts[0], parts[1])
		var want: Array = expected[key]
		if actual.size() != 4:
			all_ok = false
			detail += "%s:size " % str(key)
			continue
		var total: float = 0.0
		for s in range(4):
			total += actual[s]
			if absf(actual[s] - float(want[s])) > 1e-12:
				all_ok = false
				detail += "%s[%d]=%.5f " % [str(key), s, actual[s]]
		if absf(total - 1.0) > 1e-9:
			all_ok = false
			detail += "%s:sum=%.6f " % [str(key), total]
	check(all_ok, "all six rate vectors match GDD Part IX.1 and sum to 1.0", detail)
	check(MoebiusSummoner.RATES.has("Standard") and MoebiusSummoner.RATES.has("Hardcore") and MoebiusSummoner.RATES.has("Unmeasurable"), "RATES is keyed by the three GDD difficulties")
	eq(MoebiusSummoner.rates_for("Unknown", "normal"), MoebiusSummoner.rates_for("Standard", "normal"), "unknown difficulty falls back to Standard rates")
	eq(MoebiusSummoner.rates_for("standard", "NORMAL"), MoebiusSummoner.rates_for("Standard", "normal"), "difficulty and banner lookup is case-insensitive")
	eq(MoebiusSummoner.rates_for("Hardcore", "weird"), MoebiusSummoner.rates_for("Hardcore", "normal"), "unknown banner falls back to normal rates")
	eq(MoebiusSummoner.NORMAL_COST_GOLD, 1000, "NORMAL_COST_GOLD is 1000")
	eq(MoebiusSummoner.NORMAL_COST_GEMS, 0, "NORMAL_COST_GEMS is 0")
	eq(MoebiusSummoner.ADVANCED_COST_GOLD, 0, "ADVANCED_COST_GOLD is 0")
	eq(MoebiusSummoner.ADVANCED_COST_GEMS, 500, "ADVANCED_COST_GEMS is 500")

	var summoner := _new_summoner(4242, "Hardcore")
	eq(summoner.get_rates("normal"), MoebiusSummoner.rates_for("Hardcore", "normal"), "get_rates('normal') uses the summoner's difficulty")
	eq(summoner.get_rates("advanced"), MoebiusSummoner.rates_for("Hardcore", "advanced"), "get_rates('advanced') uses the summoner's difficulty")
	var mutated: Array[float] = summoner.get_rates("normal")
	mutated[0] = 0.0
	approx(float(MoebiusSummoner.rates_for("Hardcore", "normal")[0]), 0.88, 1e-12, "get_rates returns a copy that cannot corrupt RATES")


# --- Gacha: pull contract --------------------------------------------------

func _test_gacha_pull_contract() -> void:
	section("MoebiusSummoner — pull contract, costs, hero_summoned")
	var summoner := _new_summoner(4242, "Standard")
	var emitted: Array[HeroData] = []
	var listener: Callable = func(hero: HeroData) -> void: emitted.append(hero)
	EventBus.hero_summoned.connect(listener)

	var free: Dictionary = summoner.pull("normal", true)
	var free_hero: HeroData = free.get("hero") as HeroData
	check(bool(free.get("ok", false)), "free normal pull succeeds")
	check(free_hero != null and free_hero.hero_id == "H1", "free pull yields hero H1")
	eq(int(free.get("cost_gold", -1)), 0, "free pull reports 0 gold")
	eq(int(free.get("cost_gems", -1)), 0, "free pull reports 0 gems")
	eq(str(free.get("reason", "x")), "", "successful pull has an empty reason")
	eq(summoner.summon_index, 1, "summon_index is 1 after the first pull")
	eq(emitted.size(), 1, "hero_summoned is emitted once")
	if emitted.size() == 1:
		check(emitted[0] == free_hero, "hero_summoned carries the pulled hero")

	var free_advanced: Dictionary = summoner.pull("advanced", true)
	eq(int(free_advanced.get("cost_gold", -1)), 0, "free advanced pull reports 0 gold")
	eq(int(free_advanced.get("cost_gems", -1)), 0, "free advanced pull reports 0 gems")
	eq((free_advanced.get("hero") as HeroData).hero_id, "H2", "second pull is H2")

	var paid_normal: Dictionary = summoner.pull("normal", false)
	eq(int(paid_normal.get("cost_gold", -1)), 1000, "paid normal pull reports 1000 gold")
	eq(int(paid_normal.get("cost_gems", -1)), 0, "paid normal pull reports 0 gems")
	eq((paid_normal.get("hero") as HeroData).hero_id, "H3", "third pull is H3")

	var paid_advanced: Dictionary = summoner.pull("advanced", false)
	eq(int(paid_advanced.get("cost_gold", -1)), 0, "paid advanced pull reports 0 gold")
	eq(int(paid_advanced.get("cost_gems", -1)), 500, "paid advanced pull reports 500 gems")
	eq((paid_advanced.get("hero") as HeroData).hero_id, "H4", "fourth pull is H4")
	eq(emitted.size(), 4, "hero_summoned is emitted for each successful pull")

	var before_bad: int = summoner.summon_index
	var bad: Dictionary = summoner.pull("mythic", false)
	check(not bool(bad.get("ok", true)), "unknown banner is rejected")
	check(bad.get("hero") == null, "rejected pull carries no hero")
	check(str(bad.get("reason", "")) != "", "rejected pull explains why")
	eq(int(bad.get("cost_gold", -1)), 0, "rejected pull costs no gold")
	eq(int(bad.get("cost_gems", -1)), 0, "rejected pull costs no gems")
	eq(summoner.summon_index, before_bad, "rejected pull does not consume a summon index")
	eq(emitted.size(), 4, "rejected pull emits nothing")

	EventBus.hero_summoned.disconnect(listener)

	var empty_summoner := MoebiusSummoner.new()
	eq(empty_summoner.summon_index, 0, "a summoner without setup starts at index 0")
	var fallback: Dictionary = empty_summoner.pull("normal", true)
	var fallback_hero: HeroData = fallback.get("hero") as HeroData
	check(bool(fallback.get("ok", false)) and fallback_hero != null, "pull works even without an atlas (Townia fallback)")
	if fallback_hero != null:
		eq(fallback_hero.home_world_name, "Townia", "fallback hero hails from Townia")
		check(fallback_hero.profession != "", "fallback hero still has a profession")


# --- Gacha: hero generation ------------------------------------------------

func _test_gacha_hero_generation() -> void:
	section("MoebiusSummoner — hero generation rules")
	var skill_meta: Dictionary = {}
	var skills_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills.json"))
	if skills_doc is Dictionary:
		var raw_skills: Variant = (skills_doc as Dictionary).get("skills", [])
		if raw_skills is Array:
			for entry in raw_skills:
				if entry is Dictionary and str((entry as Dictionary).get("id", "")) != "":
					skill_meta[str((entry as Dictionary).get("id", ""))] = entry
	check(skill_meta.size() >= 15, "skills.json parsed for proficiency consistency checks")

	var professions: Array[Dictionary] = MoebiusSummoner.PROFESSIONS
	check(professions.size() >= 12, "at least 12 professions are declared (found %d)" % professions.size())
	var by_name: Dictionary = {}
	var archetypes: Dictionary = {}
	var by_star: Dictionary = {1: {}, 2: {}, 3: {}, 4: {}}
	var skills_exist: bool = true
	var missing_skill: String = ""
	var star_bands_ok: bool = true
	for prof in professions:
		var prof_name: String = str(prof.get("name", ""))
		by_name[prof_name] = prof
		archetypes[str(prof.get("archetype", ""))] = true
		var skill_id: String = str(prof.get("skill", ""))
		if not skill_meta.has(skill_id) or skill_id == "composure" or skill_id == "pain_tolerance":
			skills_exist = false
			missing_skill = skill_id
		for s in range(1, 5):
			if int(prof.get("star_min", 0)) <= s and s <= int(prof.get("star_max", 0)):
				(by_star[s] as Dictionary)[prof_name] = true
		if int(prof.get("star_min", 0)) < 1 or int(prof.get("star_max", 0)) < int(prof.get("star_min", 0)):
			star_bands_ok = false
		for field in ["weapon", "trait", "lineage"]:
			if str(prof.get(field, "")) == "":
				star_bands_ok = false
	check(skills_exist, "every profession's starting skill exists in data/skills.json and does not collide with pain_tolerance/composure", missing_skill)
	check(star_bands_ok, "professions declare valid star bands (starting at 1★–4★), weapon, trait and lineage")
	eq(archetypes.size(), 4, "professions cover all four archetypes")
	for s in [1, 2, 3, 4]:
		check((by_star[s] as Dictionary).size() >= 3, "star %d has at least 3 eligible professions" % s)

	var summoner := _new_summoner(0x51A7, "Standard")
	var atlas_by_id: Dictionary = {}
	for dim in summoner.atlas:
		atlas_by_id[dim.dimension_id] = dim
	var engravings: Dictionary = EngravingData.load_all()
	var bad: Dictionary = {}
	var total: int = 300
	var stars_seen: Dictionary = {}
	for i in range(total):
		var banner: String = "advanced" if i % 3 == 0 else "normal"
		var result: Dictionary = summoner.pull(banner, true)
		var hero: HeroData = result.get("hero") as HeroData
		if hero == null:
			_flag(bad, "hero_null")
			continue
		var star: int = hero.star_rank
		stars_seen[star] = int(stars_seen.get(star, 0)) + 1
		if hero.hero_id != "H%d" % (i + 1):
			_flag(bad, "hero_id_sequence")
		if star < 1 or star > 4:
			_flag(bad, "star_range")
		if hero.level != 1 or hero.experience != 0 or not hero.alive or hero.terrace != 1 or hero.station != "idle" or hero.hero_class != "novice":
			_flag(bad, "initial_fields")
		if hero.weapon_maker != "Unknown" or absf(hero.equipped_weapon_durability - 100.0) > 1e-9 or hero.equipped_weapon == "":
			_flag(bad, "weapon_fields")
		if hero.hero_name.strip_edges() == "" or hero.hero_name.contains("  "):
			_flag(bad, "hero_name")
		if hero.epithet == "" or hero.personality_traits.size() != 1 or str(hero.personality_traits[0]) == "":
			_flag(bad, "epithet_or_traits")

		# Origin bindings.
		var dim: DimensionData = atlas_by_id.get(hero.home_dimension_id) as DimensionData
		if dim == null or hero.home_world_name != dim.world_name:
			_flag(bad, "home_dimension_binding")
		if hero.faction_polarity != "Loyalist" and hero.faction_polarity != "Rebel" and hero.faction_polarity != "Exile":
			_flag(bad, "faction")
		if hero.bio == "" or (dim != null and not hero.bio.contains(dim.world_name)):
			_flag(bad, "bio")

		# Profession, archetype and star band.
		var prof: Dictionary = by_name.get(hero.profession, {}) as Dictionary
		if prof.is_empty():
			_flag(bad, "profession_unknown")
			continue
		if int(prof["star_min"]) > star or star > int(prof["star_max"]):
			_flag(bad, "profession_star_band")
		if hero.archetype != str(prof["archetype"]) or not archetypes.has(hero.archetype):
			_flag(bad, "profession_archetype")
		if hero.equipped_weapon != str(prof["weapon"]) or hero.personality_traits[0] != str(prof["trait"]):
			_flag(bad, "profession_kit")
		if hero.artisan_lineage_hook != str(prof["lineage"]) or hero.background != str(prof["lineage"]):
			_flag(bad, "lineage_hook")

		# Stats: base 6 + star*3 + 0..6, +4 primary (+3 stamina support).
		var stat_base: float = float(6 + star * 3)
		var primary: String = ""
		var bonus: float = 4.0
		match hero.archetype:
			"melee":
				primary = "strength"
			"ranged":
				primary = "dexterity"
			"magic":
				primary = "intelligence"
			"support":
				primary = "stamina"
				bonus = 3.0
		for stat_name in ["strength", "dexterity", "intelligence", "stamina"]:
			var value: float = float(hero.get(stat_name))
			var low: float = stat_base + (bonus if stat_name == primary else 0.0)
			var high: float = stat_base + (bonus if stat_name == primary else 0.0) + 6.0
			if value < low - 1e-6 or value > high + 1e-6:
				_flag(bad, "stat_%s" % stat_name)

		# Aptitudes.
		var apt: Dictionary = hero.artisan_aptitudes
		if apt.size() != 5:
			_flag(bad, "aptitude_keys")
		var lineage_lower: String = hero.artisan_lineage_hook.to_lower()
		var smith_bonus: bool = lineage_lower.contains("smith") or lineage_lower.contains("kiln")
		for key in ["smithing", "carpentry", "alchemy", "cooking", "tactics"]:
			if not apt.has(key):
				_flag(bad, "aptitude_missing_%s" % key)
				continue
			var apt_value: int = int(apt[key])
			if key == "smithing":
				var low_smith: int = 38 if smith_bonus else 8
				var high_smith: int = 70 if smith_bonus else 40
				if apt_value < low_smith or apt_value > high_smith:
					_flag(bad, "aptitude_smithing_range")
			elif apt_value < 8 or apt_value > 40:
				_flag(bad, "aptitude_%s_range" % key)

		# Skill levels and seeded proficiency consistency.
		var prof_skill: String = str(prof["skill"])
		if hero.get_skill_level(prof_skill) != star * 3 + 2:
			_flag(bad, "skill_profession_level")
		if hero.get_skill_level("pain_tolerance") != 1 + star:
			_flag(bad, "skill_pain_tolerance_level")
		if hero.get_skill_level("composure") != 1 + star:
			_flag(bad, "skill_composure_level")
		if hero.skill_levels.size() != 3:
			_flag(bad, "skill_levels_size")
		var meta: Dictionary = skill_meta.get(prof_skill, {}) as Dictionary
		var counter: String = str(meta.get("counter", ""))
		var uses: int = int(meta.get("uses_per_level", 0))
		if counter == "" or uses <= 0:
			_flag(bad, "skill_meta_missing")
		else:
			var expected_counter: int = (star * 3 + 1) * uses
			if hero.get_proficiency(counter) != expected_counter:
				_flag(bad, "skill_proficiency_seed")
			if 1 + hero.get_proficiency(counter) / uses != hero.get_skill_level(prof_skill):
				_flag(bad, "skill_proficiency_consistency")

		# Engraving: dormant below 4★, awakened at 4★+.
		var sigil: String = ""
		if star >= 4:
			if hero.awakened_engraving == "" or hero.dormant_engraving != "":
				_flag(bad, "engraving_awake_slot")
			sigil = hero.awakened_engraving
		else:
			if hero.dormant_engraving == "" or hero.awakened_engraving != "":
				_flag(bad, "engraving_dormant_slot")
			sigil = hero.dormant_engraving
		if not engravings.has(sigil):
			_flag(bad, "engraving_unknown")

		# Hidden potential and psychology.
		if hero.growth_ceiling < star or hero.growth_ceiling > 6:
			_flag(bad, "growth_ceiling")
		if hero.loyalty < 40.0 or hero.loyalty > 60.0:
			_flag(bad, "loyalty")
		if hero.stress < 0.0 or hero.stress > 8.0:
			_flag(bad, "stress")
		var comp_low: float = float(35 + star * 8)
		if hero.composure < comp_low or hero.composure > comp_low + 7.0:
			_flag(bad, "composure")
		if absf(hero.sanity - 100.0) > 1e-9:
			_flag(bad, "sanity")
		var expected_memory: float = 0.45 if star >= 3 else 0.0
		if absf(hero.origin_memory - expected_memory) > 1e-9:
			_flag(bad, "origin_memory")
		if hero.is_anomaly:
			_flag(bad, "unexpected_anomaly")

		# Visual DNA.
		var dna: Dictionary = hero.visual_dna
		var palette: Variant = dna.get("palette", null)
		if not (palette is Array) or (palette as Array).size() != 4:
			_flag(bad, "palette_size")
		else:
			for color in (palette as Array):
				if not (color is String) or not str(color).begins_with("#") or str(color).length() != 7:
					_flag(bad, "palette_color")
			if dim != null and EXPECTED_PALETTE_FIRST.has(dim.pigment) and str((palette as Array)[0]) != str(EXPECTED_PALETTE_FIRST[dim.pigment]):
				_flag(bad, "palette_pigment")
		var look: Variant = dna.get("look", null)
		if not (look is Dictionary):
			_flag(bad, "look_missing")
		else:
			var look_dict: Dictionary = look as Dictionary
			if look_dict.size() != 3:
				_flag(bad, "look_keys")
			for key in ["body", "hair", "mark"]:
				if not look_dict.has(key) or int(look_dict[key]) < 0 or int(look_dict[key]) > 4:
					_flag(bad, "look_%s" % key)

	check(bad.is_empty(), "all %d generated heroes obey every generation rule" % total, _detail(bad))
	check(stars_seen.size() >= 3, "300 pulls across both banners exercise at least 3 star ranks", str(stars_seen))


# --- Gacha: zero clones ----------------------------------------------------

func _test_gacha_zero_clones() -> void:
	section("MoebiusSummoner — zero clones across 1,000 pulls")
	SeedManager.initialize(0x1CE0100E, SeedManager.DIFFICULTY_STANDARD)
	var atlas: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var summoner := MoebiusSummoner.new()
	summoner.setup("Standard", atlas)
	var ids: Dictionary = {}
	var names: Dictionary = {}
	var name_origin: Dictionary = {}
	var null_heroes: int = 0
	var empty_names: int = 0
	var duplicate_names_after_collision: int = 0
	var first_name: String = ""
	for i in range(1000):
		var banner: String = "advanced" if i % 5 == 0 else "normal"
		var result: Dictionary = summoner.pull(banner, true)
		var hero: HeroData = result.get("hero") as HeroData
		if hero == null:
			null_heroes += 1
			continue
		if i == 0:
			first_name = hero.hero_name
		ids[hero.hero_id] = int(ids.get(hero.hero_id, 0)) + 1
		names[hero.hero_name] = int(names.get(hero.hero_name, 0)) + 1
		var pair_key: String = "%s|%s" % [hero.hero_name, hero.home_world_name]
		name_origin[pair_key] = int(name_origin.get(pair_key, 0)) + 1
		if hero.hero_name.strip_edges() == "":
			empty_names += 1
	eq(null_heroes, 0, "all 1,000 pulls returned a hero")
	eq(summoner.summon_index, 1000, "summon_index reaches 1000 after 1,000 pulls")
	eq(ids.size(), 1000, "1,000 unique hero_ids")
	eq(names.size(), 1000, "1,000 unique hero names (zero clones)")
	eq(name_origin.size(), 1000, "1,000 unique name + homeworld pairs")
	eq(empty_names, 0, "no hero has an empty name")
	check(ids.has("H1") and ids.has("H1000"), "hero ids follow the H<summon index> format from H1 to H1000")
	eq(int(ids.get("H1", 0)), 1, "H1 was issued exactly once")

	# Forced collision: asking for an already-issued name yields a fresh one.
	var collided: String = summoner.make_unique_name(first_name)
	check(collided != first_name and not names.has(collided), "forced collision returns a fresh disambiguated name", "%s → %s" % [first_name, collided])
	duplicate_names_after_collision = int(names.get(collided, 0))
	eq(duplicate_names_after_collision, 0, "disambiguated name had never been issued before")

	var nano := MoebiusSummoner.new()
	eq(nano.make_unique_name("Vareth Kaldun"), "Vareth Kaldun", "fresh name is issued as-is")
	eq(nano.make_unique_name("Vareth Kaldun"), "Vareth Kaldun II", "first collision appends roman II")
	eq(nano.make_unique_name("Vareth Kaldun"), "Vareth Kaldun III", "second collision appends roman III")
	eq(nano.make_unique_name(""), "Unnamed", "empty base name falls back to 'Unnamed'")
	eq(MoebiusSummoner.roman_numeral(4), "IV", "roman numeral 4 is IV")
	eq(MoebiusSummoner.roman_numeral(9), "IX", "roman numeral 9 is IX")
	eq(MoebiusSummoner.roman_numeral(14), "XIV", "roman numeral 14 is XIV")
	eq(MoebiusSummoner.roman_numeral(49), "XLIX", "roman numeral 49 is XLIX")


# --- Gacha: anomaly --------------------------------------------------------

func _test_gacha_anomaly() -> void:
	section("MoebiusSummoner — Unmeasurable anomaly (first summon only)")
	var standard := _new_summoner(777, "Standard")
	var std_hero: HeroData = standard.pull("normal", true).get("hero") as HeroData
	check(std_hero != null and not std_hero.is_anomaly, "Standard first summon is not an anomaly")
	check(not standard.anomaly_consumed, "Standard never consumes the anomaly")

	var unmeasurable := _new_summoner(777, "Unmeasurable")
	var first: Dictionary = unmeasurable.pull("normal", true)
	var anomaly: HeroData = first.get("hero") as HeroData
	check(anomaly != null, "Unmeasurable first summon returns a hero")
	if anomaly == null:
		return
	eq(anomaly.hero_id, "H1", "anomaly is hero H1")
	check(anomaly.is_anomaly, "first Unmeasurable summon is the Self-Aware Anomaly")
	eq(anomaly.star_rank, 1, "the anomaly is a guaranteed 1★")
	eq(anomaly.profession, "Fallen Ranker", "anomaly profession is Fallen Ranker")
	eq(anomaly.archetype, "melee", "anomaly archetype is melee")
	eq(anomaly.personality_traits, ["Appraisal Eye"], "anomaly trait is Appraisal Eye")
	eq(anomaly.growth_ceiling, 6, "anomaly growth ceiling is 6")
	approx(anomaly.loyalty, 62.0, 0.001, "anomaly loyalty is 62")
	approx(anomaly.composure, 78.0, 0.001, "anomaly composure is 78")
	eq(anomaly.equipped_weapon, "Notched Longsword", "anomaly weapon is the Notched Longsword")
	eq(anomaly.epithet, "Self-Aware Anomaly", "anomaly epithet")
	check(anomaly.alive, "anomaly is alive")
	check(unmeasurable.anomaly_consumed, "anomaly_consumed is set after the first summon")

	var second_anomaly: bool = false
	for i in range(60):
		var later_banner: String = "advanced" if i % 4 == 0 else "normal"
		var later: HeroData = unmeasurable.pull(later_banner, true).get("hero") as HeroData
		if later != null and later.is_anomaly:
			second_anomaly = true
	check(not second_anomaly, "no later summon (60 pulls, both banners) is an anomaly")
	eq(unmeasurable.summon_index, 61, "anomaly summon counted toward the monotonic index")

	var advanced := _new_summoner(777, "Unmeasurable")
	var adv_hero: HeroData = advanced.pull("advanced", true).get("hero") as HeroData
	check(adv_hero != null and adv_hero.is_anomaly, "the first Unmeasurable summon is the anomaly on the advanced banner too")
	check(adv_hero != null and adv_hero.star_rank == 1 and adv_hero.profession == "Fallen Ranker", "advanced-banner anomaly is still the 1★ Fallen Ranker")

	var normal_summoner := _new_summoner(777, "Unmeasurable")
	var n_hero: HeroData = normal_summoner.pull("normal", true).get("hero") as HeroData
	eq(n_hero.star_rank, 1, "normal-banner Unmeasurable first summon is 1★ even though the banner rolled 94% 1★")


# --- Gacha: determinism + persistence --------------------------------------

func _test_gacha_determinism_and_persistence() -> void:
	section("MoebiusSummoner — determinism, banner isolation, export/import")
	SeedManager.initialize(0xABCDEF12, "Hardcore")
	var atlas_a: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var a := MoebiusSummoner.new()
	a.setup("Hardcore", atlas_a)
	var b := MoebiusSummoner.new()
	b.setup("Hardcore", MultiverseGenerator.generate_atlas(48))
	eq(a.atlas[0].to_dict(), b.atlas[0].to_dict(), "same seed rebuilds the same atlas for two summoners")

	var sequence: Array = [["normal", false], ["advanced", false], ["normal", true], ["advanced", true], ["normal", false], ["advanced", false]]
	var heroes_a: Array = []
	var heroes_b: Array = []
	var costs_a: Array = []
	for entry in sequence:
		var ra: Dictionary = a.pull(str(entry[0]), bool(entry[1]))
		var rb: Dictionary = b.pull(str(entry[0]), bool(entry[1]))
		heroes_a.append((ra.get("hero") as HeroData).to_dict())
		heroes_b.append((rb.get("hero") as HeroData).to_dict())
		costs_a.append([int(ra.get("cost_gold", -1)), int(ra.get("cost_gems", -1))])
	eq(heroes_b, heroes_a, "two summoners on the same seed produce identical heroes for the same pull sequence")
	eq(b.export_state(), a.export_state(), "exported summoner states are identical after 6 pulls")
	eq(costs_a, [[1000, 0], [0, 500], [0, 0], [0, 0], [1000, 0], [0, 500]], "the pull sequence reports the expected gold/gem costs")
	eq(a.summon_index, 6, "six pulls consumed six indices")

	eq(a.roll_star_only("normal"), MoebiusSummoner.roll_star("Hardcore", "normal", 7), "roll_star_only previews the next index's BANNER roll")
	eq(a.summon_index, 6, "roll_star_only does not advance summon_index")
	var rolls_in_range: bool = true
	for i in range(200):
		var star_roll: int = MoebiusSummoner.roll_star("Hardcore", "normal", i + 1)
		if star_roll < 1 or star_roll > 4:
			rolls_in_range = false
	check(rolls_in_range, "roll_star only ever returns star ranks 1..4")

	# Banner choice changes only the star roll; the HERO stream at the same index is shared.
	SeedManager.initialize(0x13572468, "Standard")
	var atlas_n: Array[DimensionData] = MultiverseGenerator.generate_atlas(48)
	var normal_first := MoebiusSummoner.new()
	normal_first.setup("Standard", atlas_n)
	var advanced_first := MoebiusSummoner.new()
	advanced_first.setup("Standard", atlas_n)
	var hero_n: HeroData = normal_first.pull("normal", true).get("hero") as HeroData
	var hero_v: HeroData = advanced_first.pull("advanced", true).get("hero") as HeroData
	eq(hero_v.hero_name, hero_n.hero_name, "normal vs advanced at index 1 draw the same person from stream HERO,1")
	eq(hero_n.star_rank, MoebiusSummoner.roll_star("Standard", "normal", 1), "normal first star comes from stream BANNER,1 with normal rates")
	eq(hero_v.star_rank, MoebiusSummoner.roll_star("Standard", "advanced", 1), "advanced first star comes from stream BANNER,1 with advanced rates")

	# Export → import → identical continuation.
	SeedManager.initialize(0xABCDEF12, "Hardcore")
	var exported: Dictionary = a.export_state()
	var restored := MoebiusSummoner.new()
	restored.import_state(exported)
	eq(restored.summon_index, 6, "import restores summon_index")
	eq(restored.difficulty, "Hardcore", "import restores difficulty")
	eq(restored.atlas.size(), 48, "import restores the 48-world atlas")
	eq(restored.atlas[0].to_dict(), a.atlas[0].to_dict(), "imported atlas data matches")
	eq(restored.export_state(), exported, "export → import → export is stable")
	var next_a: Dictionary = a.pull("normal", false)
	var next_b: Dictionary = restored.pull("normal", false)
	eq((next_b.get("hero") as HeroData).to_dict(), (next_a.get("hero") as HeroData).to_dict(), "imported summoner continues with the identical next hero")
	eq(int(next_b.get("cost_gold", -1)), 1000, "restored summoner still reports normal costs")

	# JSON round trip (the path IronmanSerializer takes).
	var via_json: Variant = JSON.parse_string(JSON.stringify(exported))
	check(via_json is Dictionary, "summoner export is JSON-serialisable")
	var json_summoner := MoebiusSummoner.new()
	json_summoner.import_state(via_json as Dictionary)
	eq(json_summoner.summon_index, 6, "JSON round-trip keeps summon_index")
	eq(json_summoner.atlas.size(), 48, "JSON round-trip keeps the atlas")
	eq(json_summoner.atlas[3].dimension_id, int((exported["atlas"] as Array)[3]["dimension_id"]), "JSON round-trip restores integer dimension ids through DimensionData.from_dict")
	var json_next: Dictionary = json_summoner.pull("normal", false)
	eq((json_next.get("hero") as HeroData).to_dict(), (next_a.get("hero") as HeroData).to_dict(), "JSON round-tripped summoner continues identically")

	# Imported anomaly flag survives persistence.
	var anomaly_summoner := _new_summoner(99, "Unmeasurable")
	anomaly_summoner.pull("normal", true)
	var anomaly_export: Dictionary = anomaly_summoner.export_state()
	var stale := MoebiusSummoner.new()
	stale.import_state(anomaly_export)
	check(stale.anomaly_consumed, "import restores anomaly_consumed")
	var after_import: HeroData = stale.pull("normal", true).get("hero") as HeroData
	check(after_import != null and not after_import.is_anomaly, "imported anomaly_consumed prevents a second anomaly")


# --- Gacha: statistical rate sanity ----------------------------------------

func _test_gacha_rate_sanity() -> void:
	section("MoebiusSummoner — 20,000-roll rate sanity (6 difficulty × banner combos)")
	SeedManager.initialize(0x9A7E5EED, SeedManager.DIFFICULTY_STANDARD)
	var combos: Array = [
		["Standard", "normal"], ["Standard", "advanced"],
		["Hardcore", "normal"], ["Hardcore", "advanced"],
		["Unmeasurable", "normal"], ["Unmeasurable", "advanced"],
	]
	var samples: int = 20000
	var tolerance: float = 0.015
	for combo in combos:
		var difficulty: String = str(combo[0])
		var banner: String = str(combo[1])
		var rates: Array[float] = MoebiusSummoner.rates_for(difficulty, banner)
		var counts: Array[int] = [0, 0, 0, 0]
		var out_of_range: int = 0
		for i in range(1, samples + 1):
			var star: int = MoebiusSummoner.roll_star(difficulty, banner, i)
			if star >= 1 and star <= 4:
				counts[star - 1] += 1
			else:
				out_of_range += 1
		var within: bool = true
		var worst: float = 0.0
		var detail: String = ""
		for s in range(4):
			var observed: float = float(counts[s]) / float(samples)
			var delta: float = absf(observed - rates[s])
			worst = maxf(worst, delta)
			if delta > tolerance:
				within = false
			detail += "%d★ obs %.4f vs cfg %.4f  " % [s + 1, observed, rates[s]]
		check(within, "%s %s: 4 star frequencies within ±%.3f of configured rates (worst Δ %.4f)" % [difficulty, banner, tolerance, worst], detail)
		eq(out_of_range, 0, "%s %s: every roll lands on 1★–4★" % [difficulty, banner])


# --- IronmanSerializer -----------------------------------------------------

func _test_serializer() -> void:
	section("IronmanSerializer — checksum envelope and atomic save")
	eq(IronmanSerializer.SAVE_VERSION, 1, "SAVE_VERSION is 1")
	eq(IronmanSerializer.checksum("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "SHA-256('abc') matches the NIST vector")
	eq(IronmanSerializer.checksum(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "SHA-256('') matches the NIST vector")
	eq(IronmanSerializer.checksum("abc").length(), 64, "checksum is 64 hex characters")

	var path: String = TEST_SAVE_PATH
	var abs_path: String = ProjectSettings.globalize_path(path)
	IronmanSerializer.delete_snapshot(path)
	eq(IronmanSerializer.load_snapshot(path), {}, "missing save loads as {}")
	check(not IronmanSerializer.has_valid_snapshot(path), "missing save is not valid")

	var hero := _make_hero("H7", 3, 22)
	hero.hero_name = "Ysolde Kaldun"
	hero.epithet = "Pyre Chanter"
	hero.archetype = "magic"
	hero.profession = "Pyre Chanter"
	hero.weapon_maker = "Herself"
	hero.equipped_weapon = "Ember Staff"
	hero.dormant_engraving = "wind_arrow"
	hero.loyalty = 61.5
	hero.strength = 23.5
	hero.artisan_aptitudes = {"smithing": 22, "carpentry": 31, "alchemy": 40, "cooking": 12, "tactics": 27}
	hero.skill_levels = {"lower_fire_magic": 5, "pain_tolerance": 4, "composure": 4}
	hero.skill_proficiencies = {"fire_exp": 48}
	hero.visual_dna = {"palette": ["#c4a484", "#4a3b32", "#6b7280", "#d6d3d1"], "look": {"body": 1, "hair": 2, "mark": 3}}
	var snapshot: Dictionary = {
		"version": 1,
		"seed": 4812,
		"difficulty": "Standard",
		"gold": 5000,
		"gems": 1500,
		"ratio": 0.25,
		"flag": true,
		"roster": [hero.to_dict()],
		"nested": {"list": [1, 2, 3], "text": "line one\nline two \"quoted\" — unicode ✓", "empty": {}, "nothing": null},
	}
	check(IronmanSerializer.save_snapshot(path, snapshot), "save_snapshot writes a new save")
	check(FileAccess.file_exists(abs_path), "save file exists at the target path")
	check(not FileAccess.file_exists(abs_path + ".tmp"), "no .tmp file remains after an atomic save")
	check(IronmanSerializer.has_valid_snapshot(path), "has_valid_snapshot accepts the fresh save")

	var raw_text: String = FileAccess.get_file_as_string(abs_path)
	var envelope: Variant = JSON.parse_string(raw_text)
	check(envelope is Dictionary, "save file is a JSON object")
	var stored_checksum: String = ""
	if envelope is Dictionary:
		var env_dict: Dictionary = envelope as Dictionary
		eq(int(env_dict.get("version", 0)), 1, "envelope version is 1")
		stored_checksum = str(env_dict.get("checksum", ""))
		eq(stored_checksum, IronmanSerializer.checksum(JSON.stringify(snapshot)), "envelope checksum is the SHA-256 of the payload JSON")
		eq(stored_checksum.length(), 64, "envelope checksum is 64 hex characters")
		check(env_dict.get("payload", null) is Dictionary, "envelope carries the payload object")

	var loaded: Dictionary = IronmanSerializer.load_snapshot(path)
	eq(int(loaded.get("seed", 0)), 4812, "loaded payload keeps seed")
	eq(int(loaded.get("gold", 0)), 5000, "loaded payload keeps gold")
	approx(float(loaded.get("ratio", 0.0)), 0.25, 1e-12, "loaded payload keeps floats")
	eq(bool(loaded.get("flag", false)), true, "loaded payload keeps booleans")
	eq(str(loaded.get("difficulty", "")), "Standard", "loaded payload keeps strings")
	var loaded_nested: Dictionary = loaded.get("nested", {}) as Dictionary
	check(loaded_nested.has("nothing") and loaded_nested.get("nothing") == null, "loaded payload keeps nulls")
	eq(str(((loaded.get("nested", {}) as Dictionary).get("text", ""))), "line one\nline two \"quoted\" — unicode ✓", "loaded payload keeps escaped/unicode text")
	var nested_list: Variant = (loaded.get("nested", {}) as Dictionary).get("list", [])
	check(nested_list is Array and (nested_list as Array).size() == 3, "loaded payload keeps nested arrays")
	var loaded_roster: Variant = loaded.get("roster", [])
	check(loaded_roster is Array and (loaded_roster as Array).size() == 1, "loaded payload keeps the roster array")
	if loaded_roster is Array and (loaded_roster as Array).size() == 1:
		var round_hero: HeroData = HeroData.from_dict((loaded_roster as Array)[0] as Dictionary)
		# JSON numbers arrive as floats, so the free-form visual_dna.look ints
		# come back as 1.0/2.0/3.0; HeroData.from_dict casts every typed field.
		var expected_hero_dict: Dictionary = hero.to_dict()
		var expected_dna: Dictionary = expected_hero_dict["visual_dna"]
		expected_dna["look"] = {"body": 1.0, "hair": 2.0, "mark": 3.0}
		eq(round_hero.to_dict(), expected_hero_dict, "hero survives JSON save → load → HeroData.from_dict unchanged (only JSON float literals in visual_dna.look differ)")
		var twice_hero: HeroData = HeroData.from_dict(JSON.parse_string(JSON.stringify(round_hero.to_dict())) as Dictionary)
		eq(twice_hero.to_dict(), round_hero.to_dict(), "hero dict is stable across further save/load cycles")
	check(raw_text.begins_with("{\"version\":1,\"checksum\":\"%s\",\"payload\":{" % stored_checksum), "file is a minified {version, checksum, payload} envelope")
	eq(IronmanSerializer.load_snapshot(path), loaded, "loading is repeatable")

	# A stale .tmp from an interrupted save never affects the committed save.
	var stale_tmp: FileAccess = FileAccess.open(abs_path + ".tmp", FileAccess.WRITE)
	stale_tmp.store_string("{\"interrupted\":true}")
	stale_tmp.close()
	eq(int(IronmanSerializer.load_snapshot(path).get("seed", 0)), 4812, "a stale .tmp file never affects the committed save")
	check(IronmanSerializer.has_valid_snapshot(path), "a stale .tmp file does not invalidate has_valid_snapshot")
	var second_snapshot: Dictionary = {"version": 1, "seed": 99, "difficulty": "Hardcore", "gold": 42}
	check(IronmanSerializer.save_snapshot(path, second_snapshot), "save_snapshot overwrites an existing save")
	check(not FileAccess.file_exists(abs_path + ".tmp"), "overwrite cleans up the temp file")
	eq(int(IronmanSerializer.load_snapshot(path).get("seed", 0)), 99, "overwritten save loads the new payload")
	eq(str(IronmanSerializer.load_snapshot(path).get("difficulty", "")), "Hardcore", "overwritten save keeps the new difficulty")
	check(IronmanSerializer.save_snapshot(path, snapshot), "restore the rich snapshot for corruption tests")

	# --- Envelopes from alternative writers ---
	var external_payload: Dictionary = {"gold": 77, "name": "External", "nested": {"ok": true}}
	var external_payload_json: String = JSON.stringify(external_payload)
	var external_raw: String = "{\"version\":1,\"checksum\":\"%s\",\"payload\":%s}" % [IronmanSerializer.checksum(external_payload_json), external_payload_json]
	_write_text(abs_path, external_raw)
	eq(int(IronmanSerializer.load_snapshot(path).get("gold", 0)), 77, "accepts an envelope whose checksum covers the raw payload JSON text")
	var parsed_payload: Dictionary = JSON.parse_string(external_payload_json) as Dictionary
	var canonical_raw: String = JSON.stringify({"version": 1, "checksum": IronmanSerializer.checksum(JSON.stringify(parsed_payload)), "payload": parsed_payload})
	_write_text(abs_path, canonical_raw)
	eq(str(IronmanSerializer.load_snapshot(path).get("name", "")), "External", "accepts an envelope whose checksum covers the canonical re-serialised payload")
	check(IronmanSerializer.has_valid_snapshot(path), "canonical-checksum envelope reports has_valid_snapshot")
	check(IronmanSerializer.save_snapshot(path, snapshot), "restore the rich snapshot for corruption tests")

	# --- Corruption rejection ---
	var payload_json: String = JSON.stringify(snapshot)
	var good_checksum: String = IronmanSerializer.checksum(payload_json)
	_expect_save_rejected("tampered payload value", raw_text.replace("4812", "4813"))
	_expect_save_rejected("tampered checksum", raw_text.replace(good_checksum, ("0" if good_checksum.substr(0, 1) != "0" else "1") + good_checksum.substr(1)))
	var wrong_version: String = "{\"version\":2,\"checksum\":\"%s\",\"payload\":%s}" % [good_checksum, payload_json]
	_expect_save_rejected("wrong version", wrong_version)
	var version_string: String = "{\"version\":\"1\",\"checksum\":\"%s\",\"payload\":%s}" % [good_checksum, payload_json]
	_expect_save_rejected("non-numeric version", version_string)
	_expect_save_rejected("truncated file", raw_text.substr(0, raw_text.length() - 12))
	_expect_save_rejected("garbage text", "this is not a save file")
	_expect_save_rejected("broken JSON", "{\"version\":1,\"checksum\":")
	_expect_save_rejected("empty file", "")
	_expect_save_rejected("envelope without payload key", "{\"version\":1,\"checksum\":\"%s\",\"data\":%s}" % [good_checksum, payload_json])
	_expect_save_rejected("JSON array envelope", "[1,2,3]")
	var array_payload: String = "[1,2,3]"
	var array_envelope: String = "{\"version\":1,\"checksum\":\"%s\",\"payload\":%s}" % [IronmanSerializer.checksum(array_payload), array_payload]
	_expect_save_rejected("non-dictionary payload", array_envelope)
	_expect_save_rejected("payload re-formatted (whitespace)", raw_text.replace("\"gold\":5000", "\"gold\": 5000"))
	_expect_save_rejected("payload escaped differently", raw_text.replace("\\n", "\\u000a"))
	check(not FileAccess.file_exists(abs_path + ".tmp"), "rejected loads never create temp files")
	check(IronmanSerializer.save_snapshot(path, snapshot), "a valid save still succeeds after rejected loads")
	eq(int(IronmanSerializer.load_snapshot(path).get("seed", 0)), 4812, "fresh valid save loads after corruption tests")

	# --- Path handling, delete, nested directories ---
	check(not IronmanSerializer.save_snapshot("", snapshot), "empty path is rejected")
	check(not IronmanSerializer.save_snapshot("user://", snapshot), "saving onto a directory path fails cleanly")
	check(not FileAccess.file_exists(ProjectSettings.globalize_path("user://") + ".tmp"), "failed directory save leaves no temp file")
	IronmanSerializer.delete_snapshot(path)
	eq(IronmanSerializer.load_snapshot(path), {}, "delete_snapshot removes the save")
	check(not FileAccess.file_exists(abs_path), "deleted save is gone from disk")
	check(not FileAccess.file_exists(abs_path + ".tmp"), "deleted save leaves no temp file")
	IronmanSerializer.delete_snapshot(path)
	check(true, "delete_snapshot on a missing save is a safe no-op")

	IronmanSerializer.delete_snapshot(NESTED_SAVE_PATH)
	check(IronmanSerializer.save_snapshot(NESTED_SAVE_PATH, {"version": 1, "ok": true, "depth": 3}), "save_snapshot creates missing parent directories")
	check(IronmanSerializer.has_valid_snapshot(NESTED_SAVE_PATH), "nested save is valid")
	eq(int(IronmanSerializer.load_snapshot(NESTED_SAVE_PATH).get("depth", 0)), 3, "nested save loads its payload")
	IronmanSerializer.delete_snapshot(NESTED_SAVE_PATH)
	var nested_abs: String = ProjectSettings.globalize_path(NESTED_SAVE_PATH)
	DirAccess.remove_absolute(nested_abs.get_base_dir())
	DirAccess.remove_absolute(nested_abs.get_base_dir().get_base_dir())


# --- DilationClock ---------------------------------------------------------

func _test_dilation_clock() -> void:
	section("DilationClock — 1:3 time dilation, shifts, offline cap")
	approx(DilationClock.IN_WORLD_SECONDS_PER_REAL_SECOND, 3.0, 0.0, "constant: 1 real second = 3 in-world seconds")
	approx(DilationClock.OFFLINE_CAP_REAL_HOURS, 24.0, 0.0, "constant: offline cap is 24 real hours")
	approx(DilationClock.SHIFT_IN_WORLD_HOURS, 8.0, 0.0, "constant: a shift is 8 in-world hours")

	var clock := DilationClock.new()
	eq(clock.day, 1, "clock starts on Day 1")
	approx(clock.hour, 6.0, 0.0, "clock starts at 06:00")
	approx(clock.total_in_world_hours, 6.0, 0.0, "total in-world hours starts at 6.0")
	eq(clock.get_clock_label(), "Day 1 · 06:00", "initial label is 'Day 1 · 06:00'")

	var one_second: Dictionary = clock.advance_real_seconds(1.0)
	approx(float(one_second.get("in_world_seconds", 0.0)), 3.0, 1e-9, "1 real second becomes 3 in-world seconds")
	eq(int(one_second.get("shifts_due", -1)), 0, "1 real second is not a shift")
	eq(int(one_second.get("day", 0)), 1, "1 real second stays on Day 1")
	approx(float(one_second.get("hour", 0.0)), 6.0 + 3.0 / 3600.0, 1e-9, "hour advances by 3 in-world seconds")
	approx(clock.total_in_world_hours, 6.0 + 3.0 / 3600.0, 1e-9, "total_in_world_hours tracks the 1:3 advance")

	var hourly := DilationClock.new()
	var one_hour: Dictionary = hourly.advance_real_seconds(3600.0)
	approx(float(one_hour.get("in_world_seconds", 0.0)), 10800.0, 1e-6, "1 real hour = 10,800 in-world seconds")
	approx(float(one_hour.get("hour", 0.0)), 9.0, 1e-9, "06:00 + 1 real hour = 09:00")
	eq(int(one_hour.get("shifts_due", -1)), 0, "3 in-world hours is not yet a full shift")
	eq(int(one_hour.get("day", 0)), 1, "1 real hour stays on Day 1")

	var daily := DilationClock.new()
	var one_day: Dictionary = daily.advance_real_seconds(86400.0)
	approx(float(one_day.get("in_world_seconds", 0.0)), 259200.0, 1e-3, "1 real day = 259,200 in-world seconds")
	eq(int(one_day.get("shifts_due", -1)), 9, "1 real day = 9 shifts")
	eq(int(one_day.get("day", 0)), 4, "1 real day (72 in-world hours) moves Day 1 → Day 4")
	approx(float(one_day.get("hour", 0.0)), 6.0, 1e-9, "hour returns to 06:00 after 24 in-world hours")
	approx(daily.total_in_world_hours, 78.0, 1e-9, "total in-world hours is 6 + 72")
	eq(daily.get_clock_label(), "Day 4 · 06:00", "label after one real day")

	var eighter := DilationClock.new()
	var eight_hours: Dictionary = eighter.advance_real_seconds(8.0 * 3600.0)
	eq(int(eight_hours.get("shifts_due", -1)), 3, "8 real hours = 24 in-world hours = 3 shifts")
	eq(int(eight_hours.get("day", 0)), 2, "8 real hours moves Day 1 → Day 2")
	approx(float(eight_hours.get("hour", 0.0)), 6.0, 1e-9, "8 real hours returns the hour to 06:00")

	var half_day := DilationClock.new()
	var twelve_hours: Dictionary = half_day.advance_real_seconds(12.0 * 3600.0)
	eq(int(twelve_hours.get("shifts_due", -1)), 4, "12 real hours = 36 in-world hours = 4 complete shifts")
	eq(int(twelve_hours.get("day", 0)), 2, "06:00 + 36 in-world hours lands on Day 2")
	approx(float(twelve_hours.get("hour", 0.0)), 18.0, 1e-9, "06:00 + 36 in-world hours = 18:00 (1:3 ratio)")

	# advance_in_world_hours: 8h shifts from Day 1 06:00.
	var shifter := DilationClock.new()
	var s1: Dictionary = shifter.advance_in_world_hours(8.0)
	approx(float(s1.get("hours", 0.0)), 8.0, 0.0, "shift result reports 8 hours")
	eq(int(s1.get("shifts_due", -1)), 1, "8 in-world hours = 1 shift")
	eq(int(s1.get("day", 0)), 1, "06:00 + 8h stays on Day 1")
	approx(float(s1.get("hour", 0.0)), 14.0, 1e-9, "06:00 + 8h = 14:00")
	var s2: Dictionary = shifter.advance_in_world_hours(8.0)
	approx(float(s2.get("hour", 0.0)), 22.0, 1e-9, "14:00 + 8h = 22:00")
	eq(int(s2.get("day", 0)), 1, "22:00 is still Day 1")
	eq(int(s2.get("shifts_due", -1)), 1, "second 8h shift reports one shift due")
	var s3: Dictionary = shifter.advance_in_world_hours(8.0)
	eq(int(s3.get("day", 0)), 2, "22:00 + 8h wraps to Day 2")
	approx(float(s3.get("hour", 0.0)), 6.0, 1e-9, "22:00 + 8h wraps to 06:00")
	eq(int(s3.get("shifts_due", -1)), 1, "third 8h shift reports one shift due")
	eq(shifter.get_clock_label(), "Day 2 · 06:00", "label after three shifts: 'Day 2 · 06:00'")
	var partial: Dictionary = shifter.advance_in_world_hours(4.0)
	eq(int(partial.get("shifts_due", -1)), 0, "4 in-world hours is not a full shift")
	approx(float(partial.get("hour", 0.0)), 10.0, 1e-9, "06:00 + 4h = 10:00")
	var multi: Dictionary = shifter.advance_in_world_hours(24.5)
	eq(int(multi.get("shifts_due", -1)), 3, "24.5 in-world hours = 3 shifts due")
	eq(int(multi.get("day", 0)), 3, "10:00 + 24.5h = Day 3")
	approx(float(multi.get("hour", 0.0)), 10.5, 1e-9, "10:00 + 24.5h = 10:30")
	eq(shifter.get_clock_label(), "Day 3 · 10:00", "label floors minutes: 'Day 3 · 10:00'")
	var zero_advance: Dictionary = shifter.advance_in_world_hours(0.0)
	eq(int(zero_advance.get("shifts_due", -1)), 0, "0 in-world hours = 0 shifts")
	eq(int(zero_advance.get("day", 0)), 3, "0 in-world hours does not move the day")
	approx(float(zero_advance.get("hour", 0.0)), 10.5, 1e-9, "0 in-world hours does not move the hour")

	var guard := DilationClock.new()
	var neg_real: Dictionary = guard.advance_real_seconds(-50.0)
	approx(float(neg_real.get("in_world_seconds", -1.0)), 0.0, 0.0, "negative real seconds clamp to zero")
	eq(int(neg_real.get("shifts_due", -1)), 0, "negative real seconds give 0 shifts")
	var neg_hours: Dictionary = guard.advance_in_world_hours(-3.0)
	approx(float(neg_hours.get("hours", -1.0)), 0.0, 0.0, "negative in-world hours clamp to zero")
	eq(int(neg_hours.get("shifts_due", -1)), 0, "negative in-world hours give 0 shifts")
	eq(guard.day, 1, "negative advances never move the day")
	approx(guard.hour, 6.0, 0.0, "negative advances never move the hour")
	approx(guard.total_in_world_hours, 6.0, 0.0, "negative advances never move the total")
	var infinite_real: Dictionary = guard.advance_real_seconds(INF)
	approx(float(infinite_real.get("in_world_seconds", -1.0)), 0.0, 0.0, "non-finite real seconds are ignored")
	var nan_hours: Dictionary = guard.advance_in_world_hours(NAN)
	eq(int(nan_hours.get("shifts_due", -1)), 0, "non-finite in-world hours are ignored")
	eq(guard.day, 1, "non-finite advances never move the day")
	approx(guard.total_in_world_hours, 6.0, 0.0, "non-finite advances never move the total")
	var infinite_offline: Dictionary = guard.catch_up_offline(INF)
	eq(int(infinite_offline.get("shifts", -1)), 0, "non-finite offline seconds yield 0 shifts")
	eq(bool(infinite_offline.get("was_capped", true)), false, "non-finite offline seconds are not a capped catch-up")

	# --- Offline catch-up ---
	var offline := DilationClock.new()
	var none: Dictionary = offline.catch_up_offline(0.0)
	approx(float(none.get("capped_real_seconds", -1.0)), 0.0, 0.0, "0s offline caps at 0s")
	approx(float(none.get("in_world_hours", -1.0)), 0.0, 0.0, "0s offline is 0 in-world hours")
	eq(int(none.get("shifts", -1)), 0, "0s offline is 0 shifts")
	eq(bool(none.get("was_capped", true)), false, "0s offline is not reported as capped")
	var ten_min: Dictionary = offline.catch_up_offline(600.0)
	approx(float(ten_min.get("in_world_hours", 0.0)), 0.5, 1e-9, "10 real minutes = 0.5 in-world hours")
	eq(int(ten_min.get("shifts", -1)), 0, "0.5 in-world hours = 0 shifts")
	var hour_off: Dictionary = offline.catch_up_offline(3600.0)
	approx(float(hour_off.get("in_world_hours", 0.0)), 3.0, 1e-9, "1 real hour offline = 3 in-world hours")
	eq(int(hour_off.get("shifts", -1)), 0, "3 in-world hours = 0 shifts")
	var seven_h: Dictionary = offline.catch_up_offline(7.0 * 3600.0)
	approx(float(seven_h.get("in_world_hours", 0.0)), 21.0, 1e-9, "7 real hours = 21 in-world hours")
	eq(int(seven_h.get("shifts", -1)), 2, "21 in-world hours = 2 shifts")
	var cap_exact: Dictionary = offline.catch_up_offline(86400.0)
	approx(float(cap_exact.get("capped_real_seconds", 0.0)), 86400.0, 1e-6, "24 real hours is accepted in full")
	approx(float(cap_exact.get("in_world_hours", 0.0)), 72.0, 1e-9, "24 real hours = 72 in-world hours")
	eq(int(cap_exact.get("shifts", -1)), 9, "24 real hours = 9 shifts")
	eq(bool(cap_exact.get("was_capped", true)), false, "exactly 24 real hours is not capped")
	var over: Dictionary = offline.catch_up_offline(10.0 * 86400.0)
	approx(float(over.get("capped_real_seconds", 0.0)), 86400.0, 1e-6, "10 real days cap at 24 real hours")
	approx(float(over.get("in_world_hours", 0.0)), 72.0, 1e-9, "capped catch-up is 72 in-world hours")
	eq(int(over.get("shifts", -1)), 9, "capped catch-up is 9 shifts")
	eq(bool(over.get("was_capped", false)), true, "over-cap catch-up reports was_capped")
	var over_by_one: Dictionary = offline.catch_up_offline(86401.0)
	eq(bool(over_by_one.get("was_capped", false)), true, "one second over 24h is reported as capped")
	eq(int(over_by_one.get("shifts", -1)), 9, "one second over 24h still yields 9 shifts")
	approx(float(over_by_one.get("capped_real_seconds", 0.0)), 86400.0, 1e-6, "one second over 24h is capped at 86,400s")
	var negative_offline: Dictionary = offline.catch_up_offline(-100.0)
	approx(float(negative_offline.get("capped_real_seconds", -1.0)), 0.0, 0.0, "negative offline seconds clamp to 0")
	eq(int(negative_offline.get("shifts", -1)), 0, "negative offline seconds give 0 shifts")

	# catch_up_offline never moves the clock or applies shifts itself.
	eq(offline.day, 1, "catch_up_offline does not advance the day")
	approx(offline.hour, 6.0, 0.0, "catch_up_offline does not advance the hour")
	approx(offline.total_in_world_hours, 6.0, 0.0, "catch_up_offline does not change total in-world hours")
	eq(offline.get_clock_label(), "Day 1 · 06:00", "catch_up_offline leaves the label untouched")

	# The GameController applies the 9 shifts itself: 9 × advance_in_world_hours(8).
	var applied: int = 0
	for i in range(int(over.get("shifts", 0))):
		var step: Dictionary = offline.advance_in_world_hours(DilationClock.SHIFT_IN_WORLD_HOURS)
		applied += int(step.get("shifts_due", 0))
	eq(applied, 9, "applying the 9 shifts reports 9 shifts due")
	eq(offline.day, 4, "9 shifts from Day 1 06:00 land on Day 4")
	approx(offline.hour, 6.0, 1e-9, "9 shifts land back on 06:00")
	eq(offline.get_clock_label(), "Day 4 · 06:00", "label after 9 applied shifts")

	# --- Export / import ---
	var exported: Dictionary = offline.export_state()
	var restored := DilationClock.new()
	restored.import_state(exported)
	eq(restored.day, offline.day, "import restores the day")
	approx(restored.hour, offline.hour, 1e-9, "import restores the hour")
	approx(restored.total_in_world_hours, offline.total_in_world_hours, 1e-9, "import restores total in-world hours")
	eq(restored.get_clock_label(), offline.get_clock_label(), "import restores the label")
	var out_a: Dictionary = offline.advance_in_world_hours(13.0)
	var out_b: Dictionary = restored.advance_in_world_hours(13.0)
	eq(out_b, out_a, "restored clock advances identically")

	var via_json: Variant = JSON.parse_string(JSON.stringify(exported))
	var json_clock := DilationClock.new()
	json_clock.import_state(via_json as Dictionary)
	eq(json_clock.day, 4, "JSON round-trip restores the day as an integer")
	approx(json_clock.hour, 6.0, 1e-9, "JSON round-trip restores the hour")
	approx(json_clock.total_in_world_hours, 78.0, 1e-9, "JSON round-trip restores the total")
	var expected_after_json: Dictionary = json_clock.advance_in_world_hours(13.0)
	eq(expected_after_json, out_a, "JSON-restored clock advances identically")

	var defaults := DilationClock.new()
	defaults.import_state({})
	eq(defaults.day, 1, "empty import resets to Day 1")
	approx(defaults.hour, 6.0, 0.0, "empty import resets to 06:00")
	approx(defaults.total_in_world_hours, 6.0, 0.0, "empty import resets the total")
	eq(DilationClock.format_label(3, 14.0), "Day 3 · 14:00", "label format matches 'Day 3 · 14:00'")
	eq(DilationClock.format_label(1, 0.0), "Day 1 · 00:00", "midnight label pads the hour to 00:00")
	eq(DilationClock.format_label(12, 7.99), "Day 12 · 07:00", "minutes are floored in the label")


# --- RiftRaidManager -------------------------------------------------------

func _test_rift_raid_manager() -> void:
	section("RiftRaidManager — rivals, feature gate, Trainee Dispatch guardrails")
	eq(RiftRaidManager.PROTOTYPE_EXPANSION_ENABLED, false, "PROTOTYPE_EXPANSION_ENABLED documents the Prototype 0.1 default (false)")
	eq(RiftRaidManager.UNLOCK_MASTER_LEVEL, 20, "unlock master level is 20")
	eq(RiftRaidManager.TRAINEE_DISPATCH_GEMS, 500, "trainee dispatch reward is 500 gems")
	eq(RiftRaidManager.TRAINEE_MIN_LEVEL, 15, "trainee minimum level is 15")
	eq(RiftRaidManager.TRAINEE_MIN_STAR, 2, "trainee minimum star is 2")
	eq(RiftRaidManager.DISPATCH_INTERVAL_IN_WORLD_DAYS, 3, "one contract per 3 in-world days")
	eq(RiftRaidManager.LOCKED_REASON, "Crack of Time & Space unlocks at Master Level 20 (post-prototype expansion)", "locked reason matches the contract text")
	RiftRaidManager.reset_defaults()
	eq(RiftRaidManager.expansion_enabled, false, "expansion gate defaults to locked")

	SeedManager.initialize(0x24A1F5, SeedManager.DIFFICULTY_STANDARD)
	var rivals: Array[Dictionary] = RiftRaidManager.generate_rivals(24)
	eq(rivals.size(), 24, "24 rival Masters are generated by default")
	eq(RiftRaidManager.generate_rivals(24), rivals, "rival generation is deterministic")
	eq(RiftRaidManager.generate_rivals(24)[0], rivals[0], "rivals are reproducible on repeat calls")
	var ids: Dictionary = {}
	var names: Dictionary = {}
	var doctrines: Dictionary = {}
	var shape_ok: bool = true
	var shape_detail: String = ""
	for rival in rivals:
		var rival_id: String = str(rival.get("rival_id", ""))
		var rival_name: String = str(rival.get("name", ""))
		var doctrine: String = str(rival.get("doctrine", ""))
		ids[rival_id] = true
		names[rival_name] = true
		doctrines[doctrine] = int(doctrines.get(doctrine, 0)) + 1
		if rival.size() != 5 or rival_id == "" or rival_name == "" or str(rival.get("emblem", "")) == "" or not DOCTRINES.has(doctrine) or int(rival.get("renown", 0)) <= 0:
			shape_ok = false
			shape_detail += "%s " % str(rival)
	eq(ids.size(), 24, "24 unique rival ids")
	eq(names.size(), 24, "24 unique rival names")
	check(shape_ok, "every rival has rival_id, name, emblem, doctrine and renown", shape_detail)
	eq(doctrines.size(), 6, "all six GDD doctrines appear among the 24 rivals")
	var balanced: bool = true
	for key in doctrines.keys():
		if int(doctrines[key]) != 4:
			balanced = false
	check(balanced, "the six doctrines are spread evenly (4 rivals each)", str(doctrines))
	eq(RiftRaidManager.generate_rivals(0).size(), 0, "count 0 yields an empty roster of rivals")
	eq(RiftRaidManager.generate_rivals(6).size(), 6, "count 6 yields 6 rivals")
	eq(RiftRaidManager.generate_rivals(24)[0].get("rival_id", ""), "RIVAL-01", "first rival id is RIVAL-01")
	SeedManager.initialize(0x24A1F6, SeedManager.DIFFICULTY_STANDARD)
	var other_rivals: Array[Dictionary] = RiftRaidManager.generate_rivals(24)
	check(other_rivals != rivals, "a different account seed produces a different rival roster")
	SeedManager.initialize(0x24A1F5, SeedManager.DIFFICULTY_STANDARD)

	# --- Locked in Prototype 0.1 ---
	var locked_citadel := _new_citadel(20)
	var eligible := _make_hero("H10", 2, 15)
	check(locked_citadel.add_hero(eligible), "eligible hero added to the locked-path citadel")
	var start_gems: int = locked_citadel.gems
	check(not RiftRaidManager.is_unlocked(locked_citadel), "locked by default even at Master Level 20")
	var locked_check: Dictionary = RiftRaidManager.can_dispatch_trainee(locked_citadel, eligible)
	check(not bool(locked_check.get("ok", true)), "can_dispatch_trainee is locked while the gate is off")
	eq(str(locked_check.get("reason", "")), RiftRaidManager.LOCKED_REASON, "can_dispatch_trainee returns the documented locked reason")
	var locked_dispatch: Dictionary = RiftRaidManager.dispatch_trainee(locked_citadel, "H10")
	check(not bool(locked_dispatch.get("ok", true)), "dispatch_trainee is locked while the gate is off")
	eq(str(locked_dispatch.get("reason", "")), RiftRaidManager.LOCKED_REASON, "dispatch_trainee returns the documented locked reason")
	eq(int(locked_dispatch.get("reward_gems", -1)), 0, "locked dispatch reports 0 reward gems")
	eq(locked_citadel.gems, start_gems, "locked dispatch does not change gems")
	check(locked_citadel.get_hero("H10") == eligible, "locked dispatch leaves the hero in the roster")
	var locked_raid: Dictionary = RiftRaidManager.start_rift_raid(locked_citadel, "RIVAL-01")
	check(not bool(locked_raid.get("ok", true)), "start_rift_raid is locked in Prototype 0.1")
	eq(str(locked_raid.get("reason", "")), RiftRaidManager.LOCKED_REASON, "start_rift_raid returns the documented locked reason")

	# --- Unlocked guardrails (test override only) ---
	RiftRaidManager.expansion_enabled = true
	check(not RiftRaidManager.is_unlocked(_new_citadel(19)), "Master Level 19 stays locked with the gate on")
	check(not RiftRaidManager.is_unlocked(_new_citadel(1)), "Master Level 1 is locked with the gate on")
	check(not RiftRaidManager.is_unlocked(null), "null citadel is locked")
	check(RiftRaidManager.is_unlocked(locked_citadel), "Master Level 20 unlocks with the gate on")

	var citadel := _new_citadel(20)
	eq(citadel.clock_hours, 6.0, "citadel clock starts at hour 6 (Day 1 06:00)")
	var low_level := _make_hero("L1", 2, 14)
	var low_star := _make_hero("S1", 1, 15)
	var boundary_ok := _make_hero("E1", 2, 15)
	var anomaly_ok := _make_hero("A1", 2, 40)
	anomaly_ok.is_anomaly = true
	var spare := _make_hero("E2", 3, 30)
	var dead := _make_hero("D1", 3, 30, false)
	for hero in [low_level, low_star, boundary_ok, anomaly_ok, spare]:
		check(citadel.add_hero(hero), "roster accepted %s" % hero.hero_id)
	check(not citadel.add_hero(dead), "dead heroes are not added to the roster")

	var lvl_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, low_level)
	check(not bool(lvl_check.get("ok", true)), "Lv. 14 trainee is refused")
	check(str(lvl_check.get("reason", "")).contains("Lv. 15"), "Lv. 14 refusal names the Lv. 15 requirement", str(lvl_check.get("reason", "")))
	var star_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, low_star)
	check(not bool(star_check.get("ok", true)), "1★ trainee is refused even at Lv. 15")
	check(str(star_check.get("reason", "")).contains("2★"), "1★ refusal names the 2★ requirement", str(star_check.get("reason", "")))
	var boundary_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, boundary_ok)
	check(bool(boundary_check.get("ok", false)), "Lv. 15, 2★ trainee is eligible (boundary)", str(boundary_check.get("reason", "")))
	var anomaly_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, anomaly_ok)
	check(bool(anomaly_check.get("ok", false)), "the Self-Aware Anomaly is allowed when otherwise eligible", str(anomaly_check.get("reason", "")))
	var dead_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, dead)
	check(not bool(dead_check.get("ok", true)), "a dead hero cannot be dispatched")
	var not_in_roster := _make_hero("N1", 2, 20)
	var stranger_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, not_in_roster)
	check(not bool(stranger_check.get("ok", true)), "a hero outside the roster is refused")
	var null_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, null)
	check(not bool(null_check.get("ok", true)), "null hero is refused")

	# First dispatch succeeds: 500 gems, permanent removal, timestamp.
	var start_gems_unlocked: int = citadel.gems
	eq(start_gems_unlocked, 1500, "citadel starts with 1500 gems")
	var dispatch_one: Dictionary = RiftRaidManager.dispatch_trainee(citadel, "E1")
	check(bool(dispatch_one.get("ok", false)), "eligible trainee dispatch succeeds", str(dispatch_one.get("reason", "")))
	eq(int(dispatch_one.get("reward_gems", 0)), 500, "dispatch reports a 500 gem reward")
	eq(citadel.gems, start_gems_unlocked + 500, "dispatch grants exactly 500 gems")
	check(citadel.get_hero("E1") == null, "dispatched hero is permanently removed from the roster")
	eq(citadel.roster.size(), 4, "roster shrank by one")
	check(not boundary_ok.alive, "dispatched hero is marked not alive")
	approx(citadel.last_dispatch_in_world_hour, 6.0, 1e-6, "dispatch stamps citadel.last_dispatch_in_world_hour with the current in-world hour")
	check(not citadel.add_hero(boundary_ok), "a dispatched hero cannot be re-added to the roster")
	var state_after_one: Dictionary = RiftRaidManager.export_state()
	eq(int(state_after_one.get("total_dispatched", 0)), 1, "export_state records 1 dispatch")
	eq(state_after_one.get("dispatched_ids", []), ["E1"], "export_state records the dispatched hero id")
	check(bool(state_after_one.get("expansion_enabled", false)), "export_state carries the gate flag")
	eq(int(dispatch_one.get("reward_gems", 0)), RiftRaidManager.TRAINEE_DISPATCH_GEMS, "reward matches TRAINEE_DISPATCH_GEMS")

	# Cooldown: same hour → blocked; +71h → blocked; +72h (3 in-world days) → allowed.
	var cooldown_check: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, spare)
	check(not bool(cooldown_check.get("ok", true)), "second contract in the same hour is refused")
	check(str(cooldown_check.get("reason", "")).to_lower().contains("cooldown"), "slot refusal explains the cooldown", str(cooldown_check.get("reason", "")))
	var blocked_dispatch: Dictionary = RiftRaidManager.dispatch_trainee(citadel, "E2")
	check(not bool(blocked_dispatch.get("ok", true)), "dispatch_trainee during the cooldown is refused")
	eq(int(blocked_dispatch.get("reward_gems", -1)), 0, "refused dispatch grants no gems")
	eq(citadel.gems, start_gems_unlocked + 500, "refused dispatch does not change gems")
	check(citadel.get_hero("E2") == spare, "refused dispatch leaves the hero in the roster")
	citadel.day = 3
	citadel.hour = 6.0
	check(not bool(RiftRaidManager.can_dispatch_trainee(citadel, spare).get("ok", true)), "47 in-world hours later the slot is still on cooldown")
	citadel.day = 4
	citadel.hour = 5.0
	check(not bool(RiftRaidManager.can_dispatch_trainee(citadel, spare).get("ok", true)), "71 in-world hours later the slot is still on cooldown")
	citadel.day = 4
	citadel.hour = 6.0
	var ready: Dictionary = RiftRaidManager.can_dispatch_trainee(citadel, spare)
	check(bool(ready.get("ok", false)), "72 in-world hours (3 in-world days) later the slot is available again", str(ready.get("reason", "")))
	var dispatch_two: Dictionary = RiftRaidManager.dispatch_trainee(citadel, "E2")
	check(bool(dispatch_two.get("ok", false)), "second contract after 3 in-world days succeeds", str(dispatch_two.get("reason", "")))
	eq(citadel.gems, start_gems_unlocked + 1000, "second dispatch grants another 500 gems")
	eq(int(RiftRaidManager.export_state().get("total_dispatched", 0)), 2, "export_state records 2 dispatches")
	eq(RiftRaidManager.export_state().get("dispatched_ids", []), ["E1", "E2"], "export_state keeps every dispatched id in order")

	citadel.day = 7
	citadel.hour = 6.0
	var dispatch_three: Dictionary = RiftRaidManager.dispatch_trainee(citadel, "A1")
	check(bool(dispatch_three.get("ok", false)), "the anomaly dispatches once the slot is free", str(dispatch_three.get("reason", "")))
	check(not anomaly_ok.alive, "dispatched anomaly is marked not alive")
	eq(int(RiftRaidManager.export_state().get("total_dispatched", 0)), 3, "export_state records 3 dispatches")

	# Persisted dispatch state survives save/load even when the citadel stamp is fresh.
	var persisted: Dictionary = RiftRaidManager.export_state()
	var fresh_citadel := _new_citadel(20)
	fresh_citadel.day = 7
	fresh_citadel.hour = 6.0
	var late := _make_hero("E3", 2, 20)
	fresh_citadel.add_hero(late)
	RiftRaidManager.reset_defaults()
	eq(RiftRaidManager.expansion_enabled, false, "reset_defaults turns the gate back off")
	check(not bool(RiftRaidManager.can_dispatch_trainee(fresh_citadel, late).get("ok", true)), "after reset the gate is locked again")
	var cleared_state: Dictionary = RiftRaidManager.export_state()
	eq(int(cleared_state.get("total_dispatched", -1)), 0, "reset_defaults clears dispatch history")
	eq((cleared_state.get("dispatched_ids", ["x"]) as Array).size(), 0, "reset_defaults clears dispatched ids")
	RiftRaidManager.import_state(persisted)
	check(RiftRaidManager.expansion_enabled, "import_state restores the gate flag")
	eq(int(RiftRaidManager.export_state().get("total_dispatched", 0)), 3, "import_state restores dispatch history")
	var local_cooldown: Dictionary = RiftRaidManager.can_dispatch_trainee(fresh_citadel, late)
	check(not bool(local_cooldown.get("ok", true)), "imported dispatch timestamp enforces the slot cooldown on a fresh citadel")
	fresh_citadel.day = 10
	fresh_citadel.hour = 5.0
	check(not bool(RiftRaidManager.can_dispatch_trainee(fresh_citadel, late).get("ok", true)), "fresh citadel 71h after the imported dispatch is still blocked")
	fresh_citadel.hour = 6.0
	check(bool(RiftRaidManager.can_dispatch_trainee(fresh_citadel, late).get("ok", false)), "fresh citadel 72h after the imported dispatch is allowed")

	var via_json: Variant = JSON.parse_string(JSON.stringify(persisted))
	RiftRaidManager.reset_defaults()
	RiftRaidManager.import_state(via_json as Dictionary)
	check(RiftRaidManager.expansion_enabled, "JSON round-trip keeps the gate flag")
	eq(int(RiftRaidManager.export_state().get("total_dispatched", 0)), 3, "JSON round-trip keeps the dispatch count")
	eq(RiftRaidManager.export_state().get("dispatched_ids", []), ["E1", "E2", "A1"], "JSON round-trip keeps dispatched ids")

	# Rift raid briefing once unlocked (still test-only override).
	SeedManager.initialize(0x24A1F5, SeedManager.DIFFICULTY_STANDARD)
	var raid: Dictionary = RiftRaidManager.start_rift_raid(fresh_citadel, "RIVAL-01")
	check(bool(raid.get("ok", false)), "start_rift_raid returns a briefing for a known rival once unlocked", str(raid.get("reason", "")))
	eq(str(raid.get("rival_id", "")), "RIVAL-01", "briefing echoes the rival id")
	var raid_rival: Variant = raid.get("rival", {})
	check(raid_rival is Dictionary and str((raid_rival as Dictionary).get("doctrine", "")) != "", "briefing carries the rival record")
	if raid_rival is Dictionary:
		eq((raid_rival as Dictionary).get("rival_id", ""), rivals[0].get("rival_id", ""), "briefing rival matches the generated rival")
		eq((raid_rival as Dictionary).get("name", ""), rivals[0].get("name", ""), "briefing rival name matches the generated rival")
	check(raid.has("rift_key") and int(raid.get("rift_key", 0)) != 0, "briefing carries a deterministic non-zero rift key")
	var active: Variant = RiftRaidManager.export_state().get("active_rift", {})
	check(active is Dictionary and str((active as Dictionary).get("rival_id", "")) == "RIVAL-01", "active rift is recorded in export_state")
	var bad_raid: Dictionary = RiftRaidManager.start_rift_raid(fresh_citadel, "RIVAL-99")
	check(not bool(bad_raid.get("ok", true)), "unknown rival id is refused once unlocked")

	RiftRaidManager.reset_defaults()
	eq(RiftRaidManager.expansion_enabled, false, "reset_defaults restores the locked default")
	check(not bool(RiftRaidManager.start_rift_raid(fresh_citadel, "RIVAL-01").get("ok", true)), "reset_defaults re-locks rifts")


# --- ReverseHeavenQuest ----------------------------------------------------

func _test_reverse_heaven_quest() -> void:
	section("ReverseHeavenQuest — locked in Prototype 0.1, gated 7★ ascension")
	ReverseHeavenQuest.reset_defaults()
	eq(ReverseHeavenQuest.FEATURE_ENABLED, false, "FEATURE_ENABLED documents the Prototype 0.1 default (false)")
	eq(ReverseHeavenQuest.REQUIRED_FLOOR, 100, "the Book of Reverse Heaven requires Floor 100")
	eq(ReverseHeavenQuest.feature_enabled, false, "feature gate defaults to off")
	check(ReverseHeavenQuest.is_locked(), "is_locked() is true by default")

	var citadel := _new_citadel(20)
	citadel.highest_floor = 57
	var locked_status: Dictionary = ReverseHeavenQuest.status(citadel, 57)
	eq(locked_status, {"unlocked": false, "reason": "Post-Prototype Expansion", "floors_cleared": 57, "floors_required": 100, "book_unlocked": false}, "locked status matches the contract shape exactly")
	var locked_status_100: Dictionary = ReverseHeavenQuest.status(citadel, 100)
	eq(bool(locked_status_100.get("unlocked", true)), false, "even 100 floors do not unlock the quest while the gate is off")
	eq(bool(locked_status_100.get("book_unlocked", true)), false, "the Book stays locked while the gate is off")
	eq(str(locked_status_100.get("reason", "")), "Post-Prototype Expansion", "locked status reason")
	eq(int(locked_status_100.get("floors_cleared", 0)), 100, "status reports floors cleared")
	eq(int(locked_status_100.get("floors_required", 0)), 100, "status reports floors required")

	var sovereign := _make_hero("H20", 6, 99)
	citadel.highest_floor = 100
	check(citadel.add_hero(sovereign), "6★ Lv. 99 hero added to the citadel")
	var locked_ascend: Dictionary = ReverseHeavenQuest.can_ascend(citadel, sovereign)
	check(not bool(locked_ascend.get("ok", true)), "6★ Lv. 99 hero cannot ascend while the gate is off")
	eq(str(locked_ascend.get("reason", "")), "Post-Prototype Expansion", "locked ascension returns the Post-Prototype Expansion reason")
	var locked_do: Dictionary = ReverseHeavenQuest.ascend(citadel, sovereign)
	check(not bool(locked_do.get("ok", true)), "ascend() is refused while the gate is off")
	eq(sovereign.star_rank, 6, "refused ascension leaves the star rank at 6")
	check(not sovereign.is_exceed(), "refused ascension does not grant Exceed")

	# --- Unlocked path (test override only) ---
	ReverseHeavenQuest.feature_enabled = true
	check(not ReverseHeavenQuest.is_locked(), "is_locked() is false when the gate is enabled")
	var status_99: Dictionary = ReverseHeavenQuest.status(citadel, 99)
	check(bool(status_99.get("unlocked", false)), "questline is available when enabled")
	check(not bool(status_99.get("book_unlocked", true)), "the Book is not unlocked at 99 floors")
	eq(str(status_99.get("reason", "x")), "", "enabled questline has no lock reason")
	eq(int(status_99.get("floors_cleared", 0)), 99, "status echoes floors cleared (99)")
	var status_100: Dictionary = ReverseHeavenQuest.status(citadel, 100)
	check(bool(status_100.get("book_unlocked", false)), "the Book unlocks at 100 floors")
	check(bool(status_100.get("unlocked", false)), "questline is unlocked at 100 floors")
	eq(int(status_100.get("floors_required", 0)), 100, "status reports 100 floors required")
	var status_over: Dictionary = ReverseHeavenQuest.status(citadel, 130)
	eq(int(status_over.get("floors_cleared", 0)), 130, "status echoes floors cleared above 100")
	check(bool(status_over.get("book_unlocked", false)), "the Book stays unlocked above 100 floors")

	citadel.highest_floor = 99
	var floor_check: Dictionary = ReverseHeavenQuest.can_ascend(citadel, sovereign)
	check(not bool(floor_check.get("ok", true)), "Floor 99 is not enough to ascend")
	check(str(floor_check.get("reason", "")).contains("Floor 100"), "floor refusal names Floor 100", str(floor_check.get("reason", "")))
	citadel.highest_floor = 100

	var five_star := _make_hero("H21", 5, 99)
	citadel.add_hero(five_star)
	var five_check: Dictionary = ReverseHeavenQuest.can_ascend(citadel, five_star)
	check(not bool(five_check.get("ok", true)), "5★ Lv. 99 hero cannot ascend")
	check(str(five_check.get("reason", "")).contains("6★"), "star refusal names the 6★ requirement", str(five_check.get("reason", "")))
	var low_level := _make_hero("H22", 6, 98)
	citadel.add_hero(low_level)
	var level_check: Dictionary = ReverseHeavenQuest.can_ascend(citadel, low_level)
	check(not bool(level_check.get("ok", true)), "6★ Lv. 98 hero cannot ascend")
	check(str(level_check.get("reason", "")).contains("Lv. 99"), "level refusal names Lv. 99", str(level_check.get("reason", "")))
	var dead_six := _make_hero("H23", 6, 99, false)
	var dead_check: Dictionary = ReverseHeavenQuest.can_ascend(citadel, dead_six)
	check(not bool(dead_check.get("ok", true)), "dead 6★ Lv. 99 hero cannot ascend")
	var null_check: Dictionary = ReverseHeavenQuest.can_ascend(citadel, null)
	check(not bool(null_check.get("ok", true)), "null hero cannot ascend")

	var can: Dictionary = ReverseHeavenQuest.can_ascend(citadel, sovereign)
	check(bool(can.get("ok", false)), "living 6★ Lv. 99 hero with Floor 100 cleared can ascend", str(can.get("reason", "")))
	var asc: Dictionary = ReverseHeavenQuest.ascend(citadel, sovereign)
	check(bool(asc.get("ok", false)), "ascend() succeeds when eligible", str(asc.get("reason", "")))
	eq(sovereign.star_rank, 7, "ascension raises the hero to 7★")
	eq(sovereign.growth_ceiling, 7, "ascension opens the 7★ growth ceiling")
	eq(sovereign.get_skill_level("exceed"), 1, "ascension grants the Exceed skill")
	check(sovereign.acquired_skills.has("exceed"), "Exceed is recorded in acquired_skills")
	check(sovereign.alive, "ascended hero remains alive")
	check(sovereign.is_exceed(), "ascended hero reports is_exceed()")
	eq(sovereign.level_cap(), 999, "7★ opens the 999 level cap")
	var again: Dictionary = ReverseHeavenQuest.can_ascend(citadel, sovereign)
	check(not bool(again.get("ok", true)), "a 7★ hero cannot ascend again")
	check(str(again.get("reason", "")).contains("Already"), "repeat ascension explains it is already a Sovereign", str(again.get("reason", "")))

	ReverseHeavenQuest.reset_defaults()
	eq(ReverseHeavenQuest.feature_enabled, false, "reset_defaults restores the locked default")
	check(not bool(ReverseHeavenQuest.status(citadel, 100).get("unlocked", true)), "status is locked again after reset")
	check(not bool(ReverseHeavenQuest.can_ascend(citadel, five_star).get("ok", true)), "can_ascend is locked again after reset")


# --- Cleanup ---------------------------------------------------------------

func _cleanup_globals() -> void:
	RiftRaidManager.reset_defaults()
	ReverseHeavenQuest.reset_defaults()
	IronmanSerializer.delete_snapshot(TEST_SAVE_PATH)
	IronmanSerializer.delete_snapshot(NESTED_SAVE_PATH)
	SeedManager.initialize(0x5EEDC0DE, SeedManager.DIFFICULTY_STANDARD)
