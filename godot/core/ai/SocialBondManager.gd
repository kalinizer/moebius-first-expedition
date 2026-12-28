class_name SocialBondManager
extends RefCounted
## Bonds and feuds between living heroes: shared homeworlds forge loyalties
## (and rivalries); comfort, pacts, spars and bereavement flow through here.

const COMFORT_COST: int = 30
const PACT_COST: int = 120
const COMFORT_STRESS_RELIEF: float = 12.0
const COMFORT_LOYALTY_GAIN: float = 4.0
const JEALOUS_PARTNER_STRESS: float = 4.0
const PACT_LOYALTY_GAIN: float = 8.0
const PACT_STRESS_RELIEF: float = 6.0
const SPAR_STRESS_RELIEF: float = 8.0
const SPAR_LOYALTY_GAIN: float = 3.0
const BEREAVED_PARTNER_SANITY_LOSS: float = 10.0
const BEREAVED_PARTNER_STRESS: float = 25.0
const WITNESS_STRESS: float = 4.0
const LOBBY_STRESS_PER_DEATH: float = 5.0


static func _pair_key(a: String, b: String) -> String:
	if a < b:
		return "%s:%s" % [a, b]
	return "%s:%s" % [b, a]


static func _living(citadel: CitadelState) -> Array[HeroData]:
	var out: Array[HeroData] = []
	if citadel == null:
		return out
	for hero in citadel.roster:
		if hero != null and hero.alive:
			out.append(hero)
	return out


static func _are_opposed(a: String, b: String) -> bool:
	return (a == "Loyalist" and b == "Rebel") or (a == "Rebel" and b == "Loyalist")


## Pairs living heroes from the same homeworld: opposing Loyalist/Rebel become
## sworn enemies; same-faction unbound pairs become bonded. No self-links.
static func link_bonds(citadel: CitadelState) -> void:
	var living: Array[HeroData] = _living(citadel)
	var by_id: Dictionary = {}
	for hero in living:
		by_id[hero.hero_id] = hero
	# Clear dangling links left by the dead.
	for hero in living:
		if hero.bonded_with != "":
			var partner: HeroData = by_id.get(hero.bonded_with) as HeroData
			if partner == null or partner == hero or partner.bonded_with != hero.hero_id:
				hero.bonded_with = ""
		if hero.sworn_enemy != "":
			var enemy: HeroData = by_id.get(hero.sworn_enemy) as HeroData
			if enemy == null or enemy == hero or enemy.sworn_enemy != hero.hero_id:
				hero.sworn_enemy = ""
	for i in range(living.size()):
		var a: HeroData = living[i]
		for j in range(i + 1, living.size()):
			var b: HeroData = living[j]
			if a.home_dimension_id != b.home_dimension_id:
				continue
			if _are_opposed(a.faction_polarity, b.faction_polarity):
				if a.sworn_enemy == "" and b.sworn_enemy == "":
					a.sworn_enemy = b.hero_id
					b.sworn_enemy = a.hero_id
			elif a.faction_polarity == b.faction_polarity:
				if a.bonded_with == "" and b.bonded_with == "":
					a.bonded_with = b.hero_id
					b.bonded_with = a.hero_id


static func comfort(citadel: CitadelState, hero_id: String) -> Dictionary:
	var hero: HeroData = citadel.get_hero(hero_id) if citadel != null else null
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "No one there to comfort.", "line": ""}
	if citadel.gold < COMFORT_COST:
		return {"ok": false, "reason": "A quiet meal costs %d gold." % COMFORT_COST, "line": ""}
	citadel.gold -= COMFORT_COST
	hero.stress = clampf(hero.stress - COMFORT_STRESS_RELIEF, 0.0, 100.0)
	hero.loyalty = clampf(hero.loyalty + COMFORT_LOYALTY_GAIN, 0.0, 100.0)
	var line: String = "%s eats without being ordered to." % hero.hero_name
	var partner_id: String = ""
	if hero.bonded_with != "":
		var partner: HeroData = citadel.get_hero(hero.bonded_with)
		if partner != null and partner.alive:
			partner_id = partner.hero_id
			partner.stress = clampf(partner.stress + JEALOUS_PARTNER_STRESS, 0.0, 100.0)
			citadel.relation_notes[_pair_key(hero.hero_id, partner.hero_id)] = "jealous"
			line = "%s watches %s get the better bowl." % [partner.hero_name, hero.hero_name]
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "line": line, "partner_id": partner_id}


static func seal_pact(citadel: CitadelState, hero_id: String) -> Dictionary:
	var hero: HeroData = citadel.get_hero(hero_id) if citadel != null else null
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "No one there to swear a pact.", "line": ""}
	var partner: HeroData = citadel.get_hero(hero.bonded_with) if hero.bonded_with != "" else null
	if partner == null or not partner.alive or partner.bonded_with != hero.hero_id:
		return {"ok": false, "reason": "No compatriot to swear with.", "line": ""}
	if citadel.gold < PACT_COST:
		return {"ok": false, "reason": "A pact costs %d gold." % PACT_COST, "line": ""}
	citadel.gold -= PACT_COST
	for member in [hero, partner]:
		var h: HeroData = member as HeroData
		h.loyalty = clampf(h.loyalty + PACT_LOYALTY_GAIN, 0.0, 100.0)
		h.stress = clampf(h.stress - PACT_STRESS_RELIEF, 0.0, 100.0)
	citadel.relation_notes[_pair_key(hero.hero_id, partner.hero_id)] = "pact"
	EventBus.state_changed.emit()
	return {
		"ok": true,
		"reason": "",
		"line": "%s and %s seal a pact. Orders that split them will be refused." % [hero.hero_name, partner.hero_name],
		"partner_id": partner.hero_id,
	}


static func spar(citadel: CitadelState, hero_id: String) -> Dictionary:
	var hero: HeroData = citadel.get_hero(hero_id) if citadel != null else null
	if hero == null or not hero.alive:
		return {"ok": false, "reason": "No one there to spar.", "line": ""}
	var enemy: HeroData = citadel.get_hero(hero.sworn_enemy) if hero.sworn_enemy != "" else null
	if enemy == null or not enemy.alive or enemy.sworn_enemy != hero.hero_id:
		return {"ok": false, "reason": "No sworn enemy to settle with.", "line": ""}
	hero.sworn_enemy = ""
	enemy.sworn_enemy = ""
	for member in [hero, enemy]:
		var h: HeroData = member as HeroData
		h.stress = clampf(h.stress - SPAR_STRESS_RELIEF, 0.0, 100.0)
		h.loyalty = clampf(h.loyalty + SPAR_LOYALTY_GAIN, 0.0, 100.0)
	citadel.relation_notes[_pair_key(hero.hero_id, enemy.hero_id)] = "sparring"
	EventBus.state_changed.emit()
	return {
		"ok": true,
		"reason": "",
		"line": "%s and %s settle their feud in the sparring ring." % [hero.hero_name, enemy.hero_name],
		"partner_id": enemy.hero_id,
	}


## Called after a hero death (combat, failed promotion — never synthesis).
## A living bonded partner reels: sanity -10, stress +25; in a boss fight the
## partner's "bonded_ally_deaths" counter increments (Exceed trigger).
## Every other living hero gains +4 stress; the lobby gains +5 stress.
static func on_hero_died(citadel: CitadelState, dead_hero: HeroData, in_boss: bool = false) -> Dictionary:
	var result: Dictionary = {"partner_id": "", "ally_deaths_for_exceed": false}
	if citadel == null or dead_hero == null:
		return result
	var boss_fight: bool = in_boss or citadel.current_expedition_is_boss
	var partner: HeroData = null
	if dead_hero.bonded_with != "":
		partner = citadel.get_hero(dead_hero.bonded_with)
		if partner != null and (not partner.alive or partner.hero_id == dead_hero.hero_id):
			partner = null
	if partner != null:
		result["partner_id"] = partner.hero_id
		partner.sanity = clampf(partner.sanity - BEREAVED_PARTNER_SANITY_LOSS, 0.0, 100.0)
		partner.stress = clampf(partner.stress + BEREAVED_PARTNER_STRESS, 0.0, 100.0)
		partner.bonded_with = ""
		if boss_fight:
			partner.skill_proficiencies["bonded_ally_deaths"] = int(partner.skill_proficiencies.get("bonded_ally_deaths", 0)) + 1
			result["ally_deaths_for_exceed"] = true
	for hero in _living(citadel):
		if hero == partner:
			continue
		hero.stress = clampf(hero.stress + WITNESS_STRESS, 0.0, 100.0)
	citadel.lobby_stress = clampf(citadel.lobby_stress + LOBBY_STRESS_PER_DEATH, 0.0, 100.0)
	EventBus.lobby_panic_changed.emit(citadel.lobby_stress)
	return result


## Living bonds / feuds for the UI: [{"kind","a","b","a_name","b_name"}].
static func get_relations(citadel: CitadelState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if citadel == null:
		return out
	var living: Array[HeroData] = _living(citadel)
	var seen: Dictionary = {}
	for hero in living:
		if hero.bonded_with != "":
			var partner: HeroData = citadel.get_hero(hero.bonded_with)
			if partner != null and partner.alive:
				var key: String = _pair_key(hero.hero_id, partner.hero_id)
				if not seen.has(key):
					seen[key] = true
					out.append({
						"kind": str(citadel.relation_notes.get(key, "bond")),
						"a": hero.hero_id,
						"b": partner.hero_id,
						"a_name": hero.hero_name,
						"b_name": partner.hero_name,
					})
		if hero.sworn_enemy != "":
			var enemy: HeroData = citadel.get_hero(hero.sworn_enemy)
			if enemy != null and enemy.alive:
				var key2: String = _pair_key(hero.hero_id, enemy.hero_id)
				if not seen.has("feud:" + key2):
					seen["feud:" + key2] = true
					out.append({
						"kind": "feud",
						"a": hero.hero_id,
						"b": enemy.hero_id,
						"a_name": hero.hero_name,
						"b_name": enemy.hero_name,
					})
	return out
