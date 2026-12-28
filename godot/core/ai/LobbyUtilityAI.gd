class_name LobbyUtilityAI
extends RefCounted
## Citadel lobby AI: utility scores for idle heroes and the 8-in-world-hour
## shift resolver (rations, rest, stations, skill counters, overcrowding).

const HOURS_PER_SHIFT: float = 8.0
const RATION_GOLD_PER_HERO: float = 22.0
const MAX_RATION_DISCOUNT: float = 0.25
const RATION_DISCOUNT_PER_LEVEL: float = 0.05
const OVERCROWDING_PANIC: float = 12.0
const HUNGRY_STRESS: float = 10.0
const HUNGRY_LOYALTY_HIT: float = 4.0
const FED_STRESS_RELIEF: float = 7.0
const MESS_EXTRA_RELIEF_PER_LEVEL: float = 1.0
const TERRACE_ONE_STRESS: float = 1.0
const TERRACE_THREE_LOYALTY_VANGUARD: float = 2.0
const TERRACE_THREE_LOYALTY_BASE: float = 1.0
const TRAINING_XP_BASE: float = 22.0
const TRAINING_STRENGTH_DIVISOR: float = 4.0
const YARD_MULT_PER_LEVEL: float = 0.15
const DRILL_COUNTER_AMOUNT: int = 2
const SMITHY_DURABILITY_REPAIR: float = 20.0
const MESS_STATION_STRESS: float = 8.0
const MESS_STATION_LOYALTY: float = 2.0
const ALCHEMY_STATION_STRESS: float = 12.0
const TACTICS_STATION_COMPOSURE: float = 2.0
const TREAT_STRESS_RELIEF: float = 14.0
const TREAT_LOYALTY_GAIN: float = 2.0


## Utility scores for a hero's off-duty inclinations.
## Keys: train, craft, eat, rest, duel, mourn (all >= 0).
static func score_actions(hero: HeroData, citadel: CitadelState) -> Dictionary:
	var train: float = 30.0
	var craft: float = 24.0
	var eat: float = 20.0
	var rest: float = 20.0
	var duel: float = 14.0
	var mourn: float = 10.0
	if hero == null:
		return {"train": train, "craft": craft, "eat": eat, "rest": rest, "duel": duel, "mourn": mourn}
	var yard: int = citadel.facility_level("training_yard") if citadel != null else 0
	var smithy: int = citadel.facility_level("smithy") if citadel != null else 0
	var alchemy: int = citadel.facility_level("woodworking_alchemy") if citadel != null else 0
	var altar: int = citadel.facility_level("composition_altar") if citadel != null else 0
	var mess: int = citadel.facility_level("mess_hall") if citadel != null else 0
	var arena: int = citadel.facility_level("sparring_arena") if citadel != null else 0
	var archive_level: int = citadel.facility_level("memorial_archive") if citadel != null else 0
	var lobby: float = citadel.lobby_stress if citadel != null else 0.0

	# Aptitude pull toward artisan labour.
	var best_apt: int = 0
	for apt_id in ["smithing", "carpentry", "alchemy", "cooking"]:
		best_apt = maxi(best_apt, hero.get_aptitude(apt_id))
	craft += float(best_apt) * 0.2 + float(smithy + alchemy) * 4.0 + float(altar) * 2.0
	train += float(yard) * 5.0
	eat += float(mess) * 4.0 + hero.hunger * 0.8
	rest += float(mess) * 2.0 + float(hero.persistent_injuries.size()) * 12.0
	duel += float(arena) * 8.0
	mourn += float(archive_level) * 3.0

	# Terrace identity.
	match hero.terrace:
		1:
			train += float(yard) * 4.0
		2:
			craft += 6.0
		3:
			rest += 5.0
			duel += 8.0 + float(arena) * 6.0
			eat += 3.0

	# Psychological state.
	if hero.stress >= 50.0:
		var excess: float = hero.stress - 40.0
		rest += excess * 0.9
		eat += excess * 0.3
		mourn += excess * 0.15
		train -= excess * 0.25
	if hero.stress > 78.0 and hero.composure < 42.0:
		rest += 60.0
		eat += 35.0
		mourn += 20.0
		duel -= 25.0
		train -= 25.0
	if hero.sanity < 50.0:
		mourn += (50.0 - hero.sanity) * 0.8
		duel -= 8.0
	if hero.loyalty < 35.0:
		train -= 10.0
		mourn += 8.0
		rest += 6.0
	if lobby > 40.0:
		var panic_excess: float = lobby - 30.0
		mourn += panic_excess * 0.5
		rest += panic_excess * 0.2
		eat += panic_excess * 0.15
		duel -= panic_excess * 0.3
		train -= panic_excess * 0.1
	if hero.archetype == "support" or hero.profession.to_lower().contains("cook"):
		eat += 8.0
	return {
		"train": maxf(0.0, snappedf(train, 0.01)),
		"craft": maxf(0.0, snappedf(craft, 0.01)),
		"eat": maxf(0.0, snappedf(eat, 0.01)),
		"rest": maxf(0.0, snappedf(rest, 0.01)),
		"duel": maxf(0.0, snappedf(duel, 0.01)),
		"mourn": maxf(0.0, snappedf(mourn, 0.01)),
	}


## Gold needed to feed the roster for one shift: 22 per living hero, reduced
## by 5% per Mess Hall level (capped at 25%).
static func ration_cost(citadel: CitadelState) -> int:
	if citadel == null:
		return 0
	var living: int = citadel.living_count()
	if living <= 0:
		return 0
	var mess_level: int = maxi(0, citadel.facility_level("mess_hall"))
	var discount: float = minf(MAX_RATION_DISCOUNT, RATION_DISCOUNT_PER_LEVEL * float(mess_level))
	return int(round(RATION_GOLD_PER_HERO * float(living) * (1.0 - discount)))


## Removes the last injury, eases stress and buys a little loyalty.
static func treat_one(hero: HeroData) -> void:
	if hero == null:
		return
	if not hero.persistent_injuries.is_empty():
		hero.persistent_injuries.pop_back()
	hero.stress = clampf(hero.stress - TREAT_STRESS_RELIEF, 0.0, 100.0)
	hero.loyalty = clampf(hero.loyalty + TREAT_LOYALTY_GAIN, 0.0, 100.0)


static func _grant_and_announce(hero: HeroData, counter: String, amount: int, events: Array[String]) -> void:
	var gained: Array[String] = SkillFusionGraph.grant_counter(hero, counter, amount)
	for fused_name in gained:
		events.append("%s awakens %s." % [hero.hero_name, fused_name])
		EventBus.skill_fused.emit(hero, fused_name)


## Resolves one 8-in-world-hour shift for the whole living roster.
static func resolve_shift(citadel: CitadelState) -> Dictionary:
	var events: Array[String] = []
	if citadel == null:
		return {"rations_cost": 0, "hungry": false, "events": events, "hours": HOURS_PER_SHIFT}
	var living: Array[HeroData] = []
	for hero in citadel.roster:
		if hero != null and hero.alive:
			living.append(hero)
	if living.is_empty():
		return {"rations_cost": 0, "hungry": false, "events": events, "hours": HOURS_PER_SHIFT}

	var mess_level: int = maxi(0, citadel.facility_level("mess_hall"))
	var yard_level: int = maxi(0, citadel.facility_level("training_yard"))
	var vanguard_built: bool = citadel.facility_level("vanguard_quarters") >= 1
	var cost: int = ration_cost(citadel)
	var hungry: bool = false

	if citadel.gold < cost:
		hungry = true
		for hero in living:
			hero.stress = clampf(hero.stress + HUNGRY_STRESS, 0.0, 100.0)
			hero.loyalty = clampf(hero.loyalty - HUNGRY_LOYALTY_HIT, 0.0, 100.0)
			hero.hunger = clampf(hero.hunger + 25.0, 0.0, 100.0)
			hero.clamp_psych()
		events.append("The mess runs dry. %d heroes go hungry (-%d loyalty, +%d stress each)." % [living.size(), int(HUNGRY_LOYALTY_HIT), int(HUNGRY_STRESS)])
	else:
		citadel.gold -= cost
		var relief: float = FED_STRESS_RELIEF + maxf(0.0, float(mess_level - 1)) * MESS_EXTRA_RELIEF_PER_LEVEL
		var yard_mult: float = 1.0 + YARD_MULT_PER_LEVEL * float(maxi(0, yard_level - 1))
		for hero in living:
			hero.stress = clampf(hero.stress - relief, 0.0, 100.0)
			hero.hunger = clampf(hero.hunger - 40.0, 0.0, 100.0)
			if hero.terrace == 3:
				hero.loyalty = clampf(hero.loyalty + (TERRACE_THREE_LOYALTY_VANGUARD if vanguard_built else TERRACE_THREE_LOYALTY_BASE), 0.0, 100.0)
			elif hero.terrace == 1:
				hero.stress = clampf(hero.stress + TERRACE_ONE_STRESS, 0.0, 100.0)
			match hero.station:
				"training":
					var xp_gain: int = int(round((TRAINING_XP_BASE + floor(hero.strength / TRAINING_STRENGTH_DIVISOR)) * yard_mult))
					var levels: int = hero.add_experience(xp_gain)
					events.append("%s drills for %d XP." % [hero.hero_name, xp_gain])
					if levels > 0:
						events.append("%s reaches level %d." % [hero.hero_name, hero.level])
					var weapon_counter: String = _weapon_counter_for(hero.archetype)
					if weapon_counter != "":
						_grant_and_announce(hero, weapon_counter, DRILL_COUNTER_AMOUNT, events)
					_grant_and_announce(hero, "training_drills", DRILL_COUNTER_AMOUNT, events)
				"smithy":
					var before: float = hero.equipped_weapon_durability
					hero.equipped_weapon_durability = clampf(hero.equipped_weapon_durability + SMITHY_DURABILITY_REPAIR, 0.0, 100.0)
					if hero.equipped_weapon_durability > before:
						events.append("%s hammers the dents out of %s." % [hero.hero_name, hero.equipped_weapon])
				"mess":
					hero.stress = clampf(hero.stress - MESS_STATION_STRESS, 0.0, 100.0)
					hero.loyalty = clampf(hero.loyalty + MESS_STATION_LOYALTY, 0.0, 100.0)
				"alchemy":
					hero.stress = clampf(hero.stress - ALCHEMY_STATION_STRESS, 0.0, 100.0)
				"tactics":
					hero.composure = clampf(hero.composure + TACTICS_STATION_COMPOSURE, 0.0, 100.0)
				"infirmary":
					if not hero.persistent_injuries.is_empty():
						treat_one(hero)
						events.append("%s's injuries are dressed in the infirmary." % hero.hero_name)
				_:
					pass
			hero.clamp_psych()

	if citadel.roster.size() > citadel.housing_cap():
		citadel.lobby_stress = clampf(citadel.lobby_stress + OVERCROWDING_PANIC, 0.0, 100.0)
		events.append("Overcrowded barracks: %d heroes share %d beds. Lobby stress +%d." % [citadel.roster.size(), citadel.housing_cap(), int(OVERCROWDING_PANIC)])

	return {"rations_cost": cost, "hungry": hungry, "events": events, "hours": HOURS_PER_SHIFT}


static func _weapon_counter_for(archetype: String) -> String:
	match archetype:
		"melee":
			return "sword_exp"
		"ranged":
			return "bow_exp"
		"magic":
			return "fire_exp"
		"support":
			return "shield_exp"
	return ""
