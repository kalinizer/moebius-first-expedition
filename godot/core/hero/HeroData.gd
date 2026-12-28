class_name HeroData
extends RefCounted
## Canonical hero record (GDD Part IX.2): combat/growth, artisan labour and
## the unified five-attribute psychological model.

const STAR_LEVEL_CAPS: Array[int] = [10, 25, 45, 70, 90, 99, 999]
const STAR_RANK_MIN: int = 1
const STAR_RANK_MAX: int = 7

# --- Identity & origin -----------------------------------------------------
var hero_id: String = ""
var hero_name: String = ""
var epithet: String = ""
var home_dimension_id: int = 0
var home_world_name: String = ""
var faction_polarity: String = "Exile" # "Loyalist" | "Rebel" | "Exile"
var star_rank: int = 1
var growth_ceiling: int = 1
var level: int = 1
var experience: int = 0
var is_anomaly: bool = false

# --- Class & kit -----------------------------------------------------------
var profession: String = ""
var archetype: String = "melee" # "melee" | "ranged" | "magic" | "support"
var hero_class: String = "novice"
var background: String = ""
var bio: String = ""
var equipped_weapon: String = "Rusty Dagger"
var weapon_maker: String = "Unknown"
var equipped_weapon_durability: float = 100.0
var weapon_forge_bonus: float = 0.0

# --- Core attributes -------------------------------------------------------
var strength: float = 6.0
var dexterity: float = 6.0
var intelligence: float = 6.0
var stamina: float = 6.0

# --- Unified Five-Attribute Psychological Model ----------------------------
var loyalty: float = 50.0 # 0..100 trust in the Master
var stress: float = 0.0 # 0..100 acute strain
var composure: float = 50.0 # 0..100 tactical focus
var sanity: float = 100.0 # 100..0 long-term integrity
var origin_memory: float = 0.0 # 0.0..1.0 awakened pre-summon identity

# --- Injuries, traits, hidden potential ------------------------------------
var persistent_injuries: Array[String] = []
var personality_traits: Array[String] = []
var dormant_engraving: String = ""
var awakened_engraving: String = ""
var artisan_lineage_hook: String = ""
var artisan_aptitudes: Dictionary = {} # aptitude id (String) -> int 0..100
var skill_proficiencies: Dictionary = {} # counter id -> int
var skill_levels: Dictionary = {} # skill id -> level (base + fused/achievement)
var acquired_skills: Array[String] = [] # fused/achievement ids in acquisition order

# --- Roster / social / presentation ---------------------------------------
var station: String = "idle"
var terrace: int = 1
var alive: bool = true
var bonded_with: String = ""
var sworn_enemy: String = ""
var hunger: float = 0.0
var fatigue: float = 0.0
var visual_dna: Dictionary = {} # palette, look: {body,hair,mark}
var death_floor: int = 0
var killer_name: String = ""


static func level_cap_for_star(star: int) -> int:
	var index: int = clampi(star, STAR_RANK_MIN, STAR_RANK_MAX) - 1
	return STAR_LEVEL_CAPS[index]


func level_cap() -> int:
	return level_cap_for_star(star_rank)


func is_exceed() -> bool:
	return star_rank >= 7


func xp_to_next() -> int:
	## Same curve as the web prototype: 36 + 22 * level.
	return 36 + level * 22


## Adds XP and resolves level-ups (up to the star cap) with deterministic
## archetype-weighted stat growth. Returns the number of levels gained.
func add_experience(amount: int) -> int:
	if amount <= 0 or not alive:
		return 0
	experience += amount
	var gained: int = 0
	var cap: int = level_cap()
	while level < cap and experience >= xp_to_next():
		experience -= xp_to_next()
		level += 1
		gained += 1
		_apply_level_growth()
	return gained


func _apply_level_growth() -> void:
	## Per-level growth, deterministic: primary stat +1.6, stamina +0.9–1.4,
	## one secondary +0.4. Civilians keep growing toward their ceiling class.
	match archetype:
		"melee":
			strength += 1.6
			stamina += 1.2
			dexterity += 0.4
		"ranged":
			dexterity += 1.6
			stamina += 0.8
			strength += 0.4
		"magic":
			intelligence += 1.6
			stamina += 0.8
			dexterity += 0.4
		"support":
			stamina += 1.4
			intelligence += 1.0
			strength += 0.4
		_:
			stamina += 1.0
			strength += 0.8
			dexterity += 0.4
	clamp_psych()


func clamp_psych() -> void:
	loyalty = clampf(loyalty, 0.0, 100.0)
	stress = clampf(stress, 0.0, 100.0)
	composure = clampf(composure, 0.0, 100.0)
	sanity = clampf(sanity, 0.0, 100.0)
	origin_memory = clampf(origin_memory, 0.0, 1.0)
	equipped_weapon_durability = clampf(equipped_weapon_durability, 0.0, 100.0)


func add_proficiency(counter: StringName, amount: int = 1) -> void:
	var key: String = String(counter)
	skill_proficiencies[key] = int(skill_proficiencies.get(key, 0)) + amount


func get_proficiency(counter: String) -> int:
	return int(skill_proficiencies.get(counter, 0))


func get_skill_level(skill_id: String) -> int:
	return int(skill_levels.get(skill_id, 0))


func has_injury(injury_name: String) -> bool:
	return persistent_injuries.has(injury_name)


func get_aptitude(aptitude_id: String) -> int:
	return int(artisan_aptitudes.get(aptitude_id, 0))


func injury_hp_penalty() -> float:
	return float(persistent_injuries.size()) * 14.0


func is_weapon_broken() -> bool:
	return equipped_weapon_durability <= 0.0


## Deep copy via round-trip serialization (no shared references).
func duplicate_hero() -> HeroData:
	return HeroData.from_dict(to_dict())


func to_dict() -> Dictionary:
	var apt: Dictionary = {}
	for key in artisan_aptitudes.keys():
		apt[String(key)] = int(artisan_aptitudes[key])
	var prof: Dictionary = {}
	for key in skill_proficiencies.keys():
		prof[String(key)] = int(skill_proficiencies[key])
	var levels: Dictionary = {}
	for key in skill_levels.keys():
		levels[String(key)] = int(skill_levels[key])
	return {
		"hero_id": hero_id,
		"hero_name": hero_name,
		"epithet": epithet,
		"home_dimension_id": home_dimension_id,
		"home_world_name": home_world_name,
		"faction_polarity": faction_polarity,
		"star_rank": star_rank,
		"growth_ceiling": growth_ceiling,
		"level": level,
		"experience": experience,
		"is_anomaly": is_anomaly,
		"profession": profession,
		"archetype": archetype,
		"hero_class": hero_class,
		"background": background,
		"bio": bio,
		"equipped_weapon": equipped_weapon,
		"weapon_maker": weapon_maker,
		"equipped_weapon_durability": equipped_weapon_durability,
		"weapon_forge_bonus": weapon_forge_bonus,
		"strength": strength,
		"dexterity": dexterity,
		"intelligence": intelligence,
		"stamina": stamina,
		"loyalty": loyalty,
		"stress": stress,
		"composure": composure,
		"sanity": sanity,
		"origin_memory": origin_memory,
		"persistent_injuries": persistent_injuries.duplicate(),
		"personality_traits": personality_traits.duplicate(),
		"dormant_engraving": dormant_engraving,
		"awakened_engraving": awakened_engraving,
		"artisan_lineage_hook": artisan_lineage_hook,
		"artisan_aptitudes": apt,
		"skill_proficiencies": prof,
		"skill_levels": levels,
		"acquired_skills": acquired_skills.duplicate(),
		"station": station,
		"terrace": terrace,
		"alive": alive,
		"bonded_with": bonded_with,
		"sworn_enemy": sworn_enemy,
		"hunger": hunger,
		"fatigue": fatigue,
		"visual_dna": visual_dna.duplicate(true),
		"death_floor": death_floor,
		"killer_name": killer_name,
	}


static func from_dict(data: Dictionary) -> HeroData:
	var hero := HeroData.new()
	hero.hero_id = str(data.get("hero_id", ""))
	hero.hero_name = str(data.get("hero_name", "Unnamed"))
	hero.epithet = str(data.get("epithet", ""))
	hero.home_dimension_id = int(data.get("home_dimension_id", 0))
	hero.home_world_name = str(data.get("home_world_name", ""))
	hero.faction_polarity = str(data.get("faction_polarity", "Exile"))
	hero.star_rank = clampi(int(data.get("star_rank", 1)), STAR_RANK_MIN, STAR_RANK_MAX)
	hero.growth_ceiling = clampi(int(data.get("growth_ceiling", hero.star_rank)), STAR_RANK_MIN, STAR_RANK_MAX)
	hero.level = maxi(1, int(data.get("level", 1)))
	hero.experience = maxi(0, int(data.get("experience", 0)))
	hero.is_anomaly = bool(data.get("is_anomaly", false))
	hero.profession = str(data.get("profession", ""))
	hero.archetype = str(data.get("archetype", "melee"))
	hero.hero_class = str(data.get("hero_class", "novice"))
	hero.background = str(data.get("background", ""))
	hero.bio = str(data.get("bio", ""))
	hero.equipped_weapon = str(data.get("equipped_weapon", "Rusty Dagger"))
	hero.weapon_maker = str(data.get("weapon_maker", "Unknown"))
	hero.equipped_weapon_durability = float(data.get("equipped_weapon_durability", 100.0))
	hero.weapon_forge_bonus = float(data.get("weapon_forge_bonus", 0.0))
	hero.strength = float(data.get("strength", 6.0))
	hero.dexterity = float(data.get("dexterity", 6.0))
	hero.intelligence = float(data.get("intelligence", 6.0))
	hero.stamina = float(data.get("stamina", 6.0))
	hero.loyalty = float(data.get("loyalty", 50.0))
	hero.stress = float(data.get("stress", 0.0))
	hero.composure = float(data.get("composure", 50.0))
	hero.sanity = float(data.get("sanity", 100.0))
	hero.origin_memory = float(data.get("origin_memory", 0.0))
	hero.persistent_injuries = _string_array(data.get("persistent_injuries", []))
	hero.personality_traits = _string_array(data.get("personality_traits", []))
	hero.dormant_engraving = str(data.get("dormant_engraving", ""))
	hero.awakened_engraving = str(data.get("awakened_engraving", ""))
	hero.artisan_lineage_hook = str(data.get("artisan_lineage_hook", ""))
	hero.artisan_aptitudes = _int_dict(data.get("artisan_aptitudes", {}))
	hero.skill_proficiencies = _int_dict(data.get("skill_proficiencies", {}))
	hero.skill_levels = _int_dict(data.get("skill_levels", {}))
	hero.acquired_skills = _string_array(data.get("acquired_skills", []))
	hero.station = str(data.get("station", "idle"))
	hero.terrace = clampi(int(data.get("terrace", 1)), 1, 3)
	hero.alive = bool(data.get("alive", true))
	hero.bonded_with = str(data.get("bonded_with", ""))
	hero.sworn_enemy = str(data.get("sworn_enemy", ""))
	hero.hunger = float(data.get("hunger", 0.0))
	hero.fatigue = float(data.get("fatigue", 0.0))
	var dna: Variant = data.get("visual_dna", {})
	hero.visual_dna = dna.duplicate(true) if dna is Dictionary else {}
	hero.death_floor = int(data.get("death_floor", 0))
	hero.killer_name = str(data.get("killer_name", ""))
	hero.clamp_psych()
	return hero


static func _string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value:
			result.append(str(item))
	return result


static func _int_dict(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if value is Dictionary:
		for key in value.keys():
			result[str(key)] = int(value[key])
	return result
