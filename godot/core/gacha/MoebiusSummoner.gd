class_name MoebiusSummoner
extends RefCounted
## Summoning Plaza — deterministic, zero-clone gacha.
##
## Pull N uses two isolated streams keyed by the monotonic summon index:
##   star roll     SeedManager.get_stream("BANNER", N)
##   hero creation SeedManager.get_stream("HERO", N)
## so every pull is reproducible and never shifts another pull's rolls.
##
## The summoner has no wallet: pull() reports cost_gold / cost_gems and the
## caller (GameController + CitadelState) checks gold/gems and housing and
## deducts the reported cost. The only refusal pull() itself makes is an
## unknown banner.

const NORMAL_COST_GOLD: int = 1000
const NORMAL_COST_GEMS: int = 0
const ADVANCED_COST_GOLD: int = 0
const ADVANCED_COST_GEMS: int = 500
const BANNERS: Array[String] = ["normal", "advanced"]
const DEFAULT_DIFFICULTY: String = "Standard"

## Star-rank weights for 1★..4★ (GDD Part IX.1).
const RATES: Dictionary = {
	"Standard": {
		"normal": [0.84, 0.149, 0.01, 0.001],
		"advanced": [0.55, 0.32, 0.11, 0.02],
	},
	"Hardcore": {
		"normal": [0.88, 0.114, 0.0058, 0.0002],
		"advanced": [0.65, 0.28, 0.065, 0.005],
	},
	"Unmeasurable": {
		"normal": [0.94, 0.0589, 0.001, 0.0001],
		"advanced": [0.78, 0.195, 0.0245, 0.0005],
	},
}

const FACTIONS: Array[String] = ["Loyalist", "Rebel", "Exile"]

## 16 professions across 1★–4★ (GDD Part XV.3: civilians, marginals,
## professionals, legends). Skill ids match res://data/skills.json.
const PROFESSIONS: Array[Dictionary] = [
	{"name": "Furrow Hand", "star_min": 1, "star_max": 1, "archetype": "support", "weapon": "Billhook", "trait": "Harvest Patience", "skill": "focus_breathing", "lineage": "tenant furrow kin"},
	{"name": "Mud Levy", "star_min": 1, "star_max": 2, "archetype": "melee", "weapon": "Pitchfork", "trait": "Pack Shoulder", "skill": "basic_spear", "lineage": "conscript ditch line"},
	{"name": "Hedge Cutter", "star_min": 1, "star_max": 2, "archetype": "melee", "weapon": "Pruning Knife", "trait": "Low Thrust", "skill": "basic_dagger", "lineage": "orchard knife clan"},
	{"name": "Fen Slinger", "star_min": 1, "star_max": 2, "archetype": "ranged", "weapon": "Sling Staff", "trait": "Mud Eye", "skill": "basic_archery", "lineage": "fen walker blood"},
	{"name": "Palisade Private", "star_min": 2, "star_max": 2, "archetype": "melee", "weapon": "Tower Shield", "trait": "Gate Brace", "skill": "basic_shield", "lineage": "garrison levy house"},
	{"name": "Kiln Hand", "star_min": 2, "star_max": 3, "archetype": "support", "weapon": "Smith Hammer", "trait": "Heat Memory", "skill": "indomitability", "lineage": "kiln-hand smith line"},
	{"name": "Road Fletcher", "star_min": 2, "star_max": 3, "archetype": "ranged", "weapon": "Ash Longbow", "trait": "Wind Notch", "skill": "basic_archery", "lineage": "border fletcher house"},
	{"name": "Vein Striker", "star_min": 2, "star_max": 3, "archetype": "melee", "weapon": "Pick-Sword", "trait": "Stone Lung", "skill": "basic_swordsmanship", "lineage": "deep-vein smith kin"},
	{"name": "Night Courier", "star_min": 2, "star_max": 3, "archetype": "ranged", "weapon": "Cloak Dagger", "trait": "Soft Step", "skill": "stealthy_movements", "lineage": "market shadow lineage"},
	{"name": "Banner Sergeant", "star_min": 3, "star_max": 4, "archetype": "support", "weapon": "Standard Spear", "trait": "Steady Voice", "skill": "basic_spear", "lineage": "officer banner house"},
	{"name": "Pyre Chanter", "star_min": 3, "star_max": 4, "archetype": "magic", "weapon": "Ember Staff", "trait": "Ash Tongue", "skill": "lower_fire_magic", "lineage": "pyre cloister"},
	{"name": "Formula Adept", "star_min": 3, "star_max": 4, "archetype": "magic", "weapon": "Spell Slate", "trait": "Ink Burn", "skill": "mana_circulation", "lineage": "scriptorium collegium"},
	{"name": "Glass Oath Knight", "star_min": 3, "star_max": 4, "archetype": "melee", "weapon": "Glass-Edged Sword", "trait": "Oath Fracture", "skill": "basic_swordsmanship", "lineage": "oath-sworn glass line"},
	{"name": "Breath Warden", "star_min": 4, "star_max": 6, "archetype": "ranged", "weapon": "Hollow Spear", "trait": "Held Breath", "skill": "focus_breathing", "lineage": "high-spire duelists"},
	{"name": "Chapel Shield Saint", "star_min": 4, "star_max": 5, "archetype": "support", "weapon": "Relic Kite", "trait": "Unbroken Guard", "skill": "basic_shield", "lineage": "chapel smith-saints"},
	{"name": "Mere Archmage", "star_min": 4, "star_max": 7, "archetype": "magic", "weapon": "Tide Circlet", "trait": "Still Formula", "skill": "mana_circulation", "lineage": "mere arch-collegium"},
]

## Visual DNA palettes, keyed by the home dimension's pigment word.
const PALETTES: Dictionary = {
	"ash": ["#c4a484", "#4a3b32", "#6b7280", "#d6d3d1"],
	"frost": ["#e7d3c4", "#dbeafe", "#38bdf8", "#94a3b8"],
	"ochre": ["#d4a574", "#7c4a1e", "#b45309", "#fbbf24"],
	"ink": ["#8d6e63", "#111827", "#1f2937", "#a78bfa"],
	"bone": ["#f3e5d0", "#e7e5e4", "#d6d3d1", "#f43f5e"],
	"moss": ["#c4b39a", "#3f6212", "#4d7c0f", "#34d399"],
}

const ANOMALY_PROFESSION: String = "Fallen Ranker"
const ANOMALY_EPITHET: String = "Self-Aware Anomaly"
const ANOMALY_TRAIT: String = "Appraisal Eye"
const ANOMALY_WEAPON: String = "Notched Longsword"
const ANOMALY_LINEAGE: String = "collapsed lobby"
const ANOMALY_LOYALTY: float = 62.0
const ANOMALY_COMPOSURE: float = 78.0
const ANOMALY_GROWTH_CEILING: int = 6
const MAX_GROWTH_CEILING: int = 6
const APTITUDE_KEYS: Array[String] = ["smithing", "carpentry", "alchemy", "cooking", "tactics"]
const FACTION_BIAS_CHANCE: float = 0.72

const SKILLS_PATH: String = "res://data/skills.json"

static var _skill_meta_cache: Dictionary = {}

var difficulty: String = DEFAULT_DIFFICULTY
var atlas: Array[DimensionData] = []
var summon_index: int = 0
var anomaly_consumed: bool = false

## Bookkeeping for zero-clone names: every hero name ever issued this save.
var _used_names: Dictionary = {}


## Binds the summoner to a difficulty and atlas and resets pull state.
func setup(p_difficulty: String, p_atlas: Array[DimensionData]) -> void:
	difficulty = normalize_difficulty(p_difficulty)
	atlas = p_atlas
	summon_index = 0
	anomaly_consumed = false
	_used_names.clear()


static func normalize_difficulty(value: String) -> String:
	var cleaned: String = value.strip_edges()
	if RATES.has(cleaned):
		return cleaned
	for key in RATES.keys():
		if str(key).to_lower() == cleaned.to_lower():
			return str(key)
	return DEFAULT_DIFFICULTY


static func normalize_banner(banner: String) -> String:
	var cleaned: String = banner.strip_edges().to_lower()
	if cleaned == "advanced":
		return "advanced"
	return "normal"


static func is_valid_banner(banner: String) -> bool:
	return BANNERS.has(banner.strip_edges().to_lower())


## Configured [1★, 2★, 3★, 4★] weights for a difficulty + banner.
static func rates_for(p_difficulty: String, banner: String) -> Array[float]:
	var diff_key: String = normalize_difficulty(p_difficulty)
	var table: Dictionary = RATES[diff_key]
	var raw: Array = table[normalize_banner(banner)]
	var out: Array[float] = []
	for value in raw:
		out.append(float(value))
	return out


func get_rates(banner: String) -> Array[float]:
	return rates_for(difficulty, banner)


## Pure star roll for a given summon index: uses stream ("BANNER", index).
static func roll_star(p_difficulty: String, banner: String, index: int) -> int:
	var stream: DeterministicStream = SeedManager.get_stream("BANNER", index)
	return roll_star_with_stream(stream, rates_for(p_difficulty, banner))


## Rolls the star the NEXT pull would receive without consuming anything.
func roll_star_only(banner: String) -> int:
	return roll_star(difficulty, banner, summon_index + 1)


## Star rank 1..4 from one uniform draw against cumulative weights.
static func roll_star_with_stream(stream: DeterministicStream, rates: Array[float]) -> int:
	var roll: float = stream.next_float()
	var cumulative: float = 0.0
	for i in range(rates.size()):
		cumulative += rates[i]
		if roll < cumulative:
			return i + 1
	return rates.size()


## One summon. Returns {ok, hero, reason, cost_gold, cost_gems}. The cost is
## reported for the caller to charge; it is never deducted here.
func pull(banner: String, free: bool = false) -> Dictionary:
	var banner_key: String = banner.strip_edges().to_lower()
	if not BANNERS.has(banner_key):
		return {
			"ok": false,
			"hero": null,
			"reason": "Unknown banner: %s" % banner,
			"cost_gold": 0,
			"cost_gems": 0,
		}

	var cost_gold: int = 0
	var cost_gems: int = 0
	if not free:
		if banner_key == "normal":
			cost_gold = NORMAL_COST_GOLD
			cost_gems = NORMAL_COST_GEMS
		else:
			cost_gold = ADVANCED_COST_GOLD
			cost_gems = ADVANCED_COST_GEMS

	var next_index: int = summon_index + 1
	var star: int = roll_star(difficulty, banner_key, next_index)
	var anomaly: bool = (normalize_difficulty(difficulty) == "Unmeasurable" and next_index == 1 and not anomaly_consumed)
	if anomaly:
		# "The Townia Experience": the first Unmeasurable summon is always the
		# 1★ Self-Aware Anomaly, whatever the banner roll produced.
		star = 1

	var hero: HeroData = _generate_hero(next_index, star, anomaly)
	summon_index = next_index
	if anomaly:
		anomaly_consumed = true
	EventBus.hero_summoned.emit(hero)

	return {
		"ok": true,
		"hero": hero,
		"reason": "",
		"cost_gold": cost_gold,
		"cost_gems": cost_gems,
	}


## Deterministically reserves a unique hero name: first use returns the name,
## later collisions append a roman numeral (II, III, IV, ...).
func make_unique_name(base_name: String) -> String:
	var clean: String = base_name.strip_edges()
	if clean == "":
		clean = "Unnamed"
	if not _used_names.has(clean):
		_used_names[clean] = true
		return clean
	var suffix: int = 2
	var candidate: String = "%s %s" % [clean, roman_numeral(suffix)]
	while _used_names.has(candidate):
		suffix += 1
		candidate = "%s %s" % [clean, roman_numeral(suffix)]
	_used_names[candidate] = true
	return candidate


static func roman_numeral(value: int) -> String:
	if value <= 0:
		return ""
	if value >= 4000:
		return str(value)
	var table: Array = [
		[1000, "M"], [900, "CM"], [500, "D"], [400, "CD"],
		[100, "C"], [90, "XC"], [50, "L"], [40, "XL"],
		[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"],
	]
	var out: String = ""
	var remaining: int = value
	for pair in table:
		var amount: int = int(pair[0])
		var numeral: String = str(pair[1])
		while remaining >= amount:
			out += numeral
			remaining -= amount
	return out


func export_state() -> Dictionary:
	var names: Array[String] = []
	for key in _used_names.keys():
		names.append(str(key))
	names.sort()
	var atlas_data: Array = []
	for dimension in atlas:
		if dimension != null:
			atlas_data.append(dimension.to_dict())
	return {
		"difficulty": difficulty,
		"summon_index": summon_index,
		"anomaly_consumed": anomaly_consumed,
		"used_names": names,
		"atlas": atlas_data,
	}


func import_state(data: Dictionary) -> void:
	difficulty = normalize_difficulty(str(data.get("difficulty", DEFAULT_DIFFICULTY)))
	if data.has("atlas") and data["atlas"] is Array:
		var restored: Array[DimensionData] = []
		for entry in data["atlas"]:
			if entry is Dictionary:
				restored.append(DimensionData.from_dict(entry))
		atlas = restored
	summon_index = maxi(0, int(data.get("summon_index", 0)))
	anomaly_consumed = bool(data.get("anomaly_consumed", false))
	_used_names.clear()
	var raw_names: Variant = data.get("used_names", [])
	if raw_names is Array:
		for entry in raw_names:
			_used_names[str(entry)] = true


# --- Hero generation -------------------------------------------------------

func _generate_hero(index: int, star: int, anomaly: bool) -> HeroData:
	var rng: DeterministicStream = SeedManager.get_stream("HERO", index)
	var dimension: DimensionData = _pick_dimension(rng)
	var profession: Dictionary = _profession_for_star(rng, star)
	var engraving_id: String = EngravingData.random_id(rng, star)
	var faction: String = _roll_faction(rng, dimension)
	var archetype: String = "melee" if anomaly else str(profession["archetype"])
	var profession_skill: String = str(profession["skill"])
	var lineage: String = str(profession["lineage"])

	var hero := HeroData.new()
	hero.hero_id = "H%d" % index
	hero.star_rank = star
	hero.is_anomaly = anomaly
	hero.hero_class = "novice"
	hero.level = 1
	hero.experience = 0
	hero.alive = true
	hero.terrace = 1
	hero.station = "idle"
	hero.weapon_maker = "Unknown"
	hero.equipped_weapon_durability = 100.0

	# Origin.
	hero.home_dimension_id = dimension.dimension_id
	hero.home_world_name = dimension.world_name
	hero.faction_polarity = faction

	# Class & kit.
	hero.profession = ANOMALY_PROFESSION if anomaly else str(profession["name"])
	hero.epithet = ANOMALY_EPITHET if anomaly else str(profession["name"])
	hero.archetype = archetype
	hero.equipped_weapon = ANOMALY_WEAPON if anomaly else str(profession["weapon"])
	hero.background = ANOMALY_LINEAGE if anomaly else lineage
	hero.artisan_lineage_hook = ANOMALY_LINEAGE if anomaly else lineage
	var traits: Array[String] = [ANOMALY_TRAIT if anomaly else str(profession["trait"])]
	hero.personality_traits = traits

	# Core stats: 6 + star*3 + rng(0..6), +4 primary (+3 stamina for support).
	var stat_base: int = 6 + star * 3
	var strength: float = float(stat_base + rng.next_int(0, 6))
	var dexterity: float = float(stat_base + rng.next_int(0, 6))
	var intelligence: float = float(stat_base + rng.next_int(0, 6))
	var stamina: float = float(stat_base + rng.next_int(0, 6))
	match archetype:
		"melee":
			strength += 4.0
		"ranged":
			dexterity += 4.0
		"magic":
			intelligence += 4.0
		"support":
			stamina += 3.0
	hero.strength = strength
	hero.dexterity = dexterity
	hero.intelligence = intelligence
	hero.stamina = stamina

	# Artisan aptitudes: 8..40, +30 smithing for smith/kiln lineages.
	var smithing: int = 8 + rng.next_int(0, 32)
	var carpentry: int = 8 + rng.next_int(0, 32)
	var alchemy: int = 8 + rng.next_int(0, 32)
	var cooking: int = 8 + rng.next_int(0, 32)
	var tactics: int = 8 + rng.next_int(0, 32)
	var lineage_lower: String = lineage.to_lower()
	if lineage_lower.contains("smith") or lineage_lower.contains("kiln"):
		smithing = mini(100, smithing + 30)
	hero.artisan_aptitudes = {
		"smithing": smithing,
		"carpentry": carpentry,
		"alchemy": alchemy,
		"cooking": cooking,
		"tactics": tactics,
	}

	# Starting skills and consistent proficiency counter for the base skill.
	var profession_level: int = star * 3 + 2
	hero.skill_levels = {
		profession_skill: profession_level,
		"pain_tolerance": 1 + star,
		"composure": 1 + star,
	}
	var seeded_counter: int = _seeded_proficiency(profession_skill, profession_level)
	if seeded_counter > 0:
		var meta: Dictionary = _skill_meta(profession_skill)
		var counter: String = str(meta.get("counter", ""))
		if counter != "":
			hero.skill_proficiencies[counter] = seeded_counter

	# Hidden potential and engraving.
	if anomaly:
		hero.growth_ceiling = ANOMALY_GROWTH_CEILING
	else:
		hero.growth_ceiling = clampi(star + rng.next_int(0, 2), star, MAX_GROWTH_CEILING)
	if star >= 4:
		hero.awakened_engraving = engraving_id
		hero.dormant_engraving = ""
	else:
		hero.dormant_engraving = engraving_id
		hero.awakened_engraving = ""

	# Five-attribute psychology.
	hero.loyalty = ANOMALY_LOYALTY if anomaly else float(40 + rng.next_int(0, 20))
	hero.stress = float(rng.next_int(0, 8))
	hero.composure = ANOMALY_COMPOSURE if anomaly else float(clampi(35 + star * 8 + rng.next_int(0, 7), 0, 100))
	hero.sanity = 100.0
	hero.origin_memory = 0.45 if star >= 3 else 0.0

	# Unique name + visual DNA.
	hero.hero_name = make_unique_name(MultiverseGenerator.compose_name(rng, dimension.phoneme_key))
	var palette: Array = []
	for color in _palette_for(dimension.pigment):
		palette.append(str(color))
	hero.visual_dna = {
		"palette": palette,
		"look": {
			"body": rng.next_int(0, 4),
			"hair": rng.next_int(0, 4),
			"mark": rng.next_int(0, 4),
		},
	}

	if anomaly:
		hero.bio = "A ranker who woke inside a 1★ body, torn from a lobby that no longer exists. Home echo: %s." % dimension.world_name
	else:
		hero.bio = "%s of %s, pulled mid-life during the %s." % [str(profession["name"]), dimension.world_name, dimension.catastrophe_type]

	hero.clamp_psych()
	return hero


func _pick_dimension(rng: DeterministicStream) -> DimensionData:
	if not atlas.is_empty():
		var pick: int = rng.pick_index(atlas.size())
		if pick >= 0 and atlas[pick] != null:
			return atlas[pick]
	return _fallback_dimension()


func _profession_for_star(rng: DeterministicStream, star: int) -> Dictionary:
	var pool: Array[int] = []
	for i in range(PROFESSIONS.size()):
		var entry: Dictionary = PROFESSIONS[i]
		if int(entry["star_min"]) <= star and star <= int(entry["star_max"]):
			pool.append(i)
	if pool.is_empty():
		for i in range(PROFESSIONS.size()):
			pool.append(i)
	var pick: int = rng.pick_index(pool.size())
	if pick < 0:
		return PROFESSIONS[0]
	return PROFESSIONS[pool[pick]]


func _roll_faction(rng: DeterministicStream, dimension: DimensionData) -> String:
	var roll: float = rng.next_float()
	if roll < FACTION_BIAS_CHANCE:
		if FACTIONS.has(dimension.faction_bias):
			return dimension.faction_bias
		return "Exile"
	var pick: int = rng.pick_index(FACTIONS.size())
	if pick < 0:
		return "Exile"
	return FACTIONS[pick]


func _seeded_proficiency(skill_id: String, level: int) -> int:
	var meta: Dictionary = _skill_meta(skill_id)
	var uses_per_level: int = int(meta.get("uses_per_level", 0))
	if uses_per_level <= 0 or level <= 1:
		return 0
	return (level - 1) * uses_per_level


static func _skill_meta(skill_id: String) -> Dictionary:
	if _skill_meta_cache.is_empty():
		if FileAccess.file_exists(SKILLS_PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKILLS_PATH))
			if parsed is Dictionary:
				var skills: Variant = (parsed as Dictionary).get("skills", [])
				if skills is Array:
					for entry in skills:
						if entry is Dictionary:
							var id: String = str((entry as Dictionary).get("id", ""))
							if id != "":
								_skill_meta_cache[id] = entry
	if _skill_meta_cache.has(skill_id):
		return _skill_meta_cache[skill_id]
	return {}


static func _palette_for(pigment: String) -> Array:
	if PALETTES.has(pigment):
		return PALETTES[pigment]
	return PALETTES["ash"]


static func _fallback_dimension() -> DimensionData:
	## Only used when a summoner is pulled without an atlas (e.g. a degenerate
	## save). Mirrors the web prototype's Townia fallback so a hero is still a
	## complete person rather than an empty record.
	var dim := DimensionData.new()
	dim.dimension_id = 1935
	dim.world_name = "Townia"
	dim.magic_system = "Spatial Rifts"
	dim.catastrophe_type = "Celestial Harvest"
	dim.collapse_clock_ticks = 80
	dim.naming_phonemes = MultiverseGenerator.get_phoneme_table("ash")
	dim.palette_lut_seed = 1935
	dim.phoneme_key = "ash"
	dim.pigment = "ash"
	dim.faction_bias = "Exile"
	dim.sky_description = "An ash-grey ceiling hangs over a copper horizon."
	dim.codex_fragment = "Townia awaits the next Celestial Harvest, when the sky reaps what the Spatial Rifts orders planted."
	return dim
