class_name ReverseHeavenQuest
extends RefCounted
## Post-prototype expansion scaffold: the Book of Reverse Heaven questline and
## 7★ Sovereign ascension (GDD Part XV / Post-Prototype Expansion Roadmap).
##
## Feature-gated OFF for Prototype 0.1. `feature_enabled` defaults to
## FEATURE_ENABLED (false); tests flip it to exercise the unlocked path.
## Ascension rules once enabled: clear Floor 100 (claiming the Book) and offer
## a living 6★ hero at Lv. 99. The 7★ "Exceed" rank then opens the 999 level
## cap (HeroData.STAR_LEVEL_CAPS).

const FEATURE_ENABLED: bool = false
const REQUIRED_FLOOR: int = 100
const REQUIRED_STAR: int = 6
const REQUIRED_LEVEL: int = 99
const ASCENDED_STAR: int = 7
const LOCKED_REASON: String = "Post-Prototype Expansion"
const EXCEED_SKILL_ID: String = "exceed"

## Mutable gate (defaults to FEATURE_ENABLED).
static var feature_enabled: bool = FEATURE_ENABLED


## Restores the Prototype 0.1 default (locked).
static func reset_defaults() -> void:
	feature_enabled = FEATURE_ENABLED


static func is_locked() -> bool:
	return not feature_enabled


## Quest status for the Book of Reverse Heaven.
## Returns {unlocked, reason, floors_cleared, floors_required, book_unlocked}.
##   unlocked      — the questline is available (feature enabled)
##   book_unlocked — Floor 100 has been cleared and the Book claimed
static func status(citadel: CitadelState, highest_floor: int) -> Dictionary:
	var floors: int = maxi(0, highest_floor)
	if not feature_enabled:
		return {
			"unlocked": false,
			"reason": LOCKED_REASON,
			"floors_cleared": floors,
			"floors_required": REQUIRED_FLOOR,
			"book_unlocked": false,
		}
	return {
		"unlocked": true,
		"reason": "",
		"floors_cleared": floors,
		"floors_required": REQUIRED_FLOOR,
		"book_unlocked": floors >= REQUIRED_FLOOR,
	}


## Whether `hero` may ascend to 7★ Sovereign. Returns {ok, reason}.
## Requires the feature gate, a cleared Floor 100, a living 6★ hero at Lv. 99.
static func can_ascend(citadel: CitadelState, hero: HeroData) -> Dictionary:
	if not feature_enabled:
		return {"ok": false, "reason": LOCKED_REASON}
	if hero == null:
		return {"ok": false, "reason": "Hero not found."}
	if not hero.alive:
		return {"ok": false, "reason": "Only a living hero can ascend."}
	if hero.star_rank >= ASCENDED_STAR:
		return {"ok": false, "reason": "Already a %d★ Sovereign." % ASCENDED_STAR}
	var floors: int = citadel.highest_floor if citadel != null else 0
	if floors < REQUIRED_FLOOR:
		return {"ok": false, "reason": "Clear Floor %d to claim the Book of Reverse Heaven." % REQUIRED_FLOOR}
	if hero.star_rank < REQUIRED_STAR:
		return {"ok": false, "reason": "Requires a %d★ hero at Lv. %d." % [REQUIRED_STAR, REQUIRED_LEVEL]}
	if hero.level < REQUIRED_LEVEL:
		return {"ok": false, "reason": "Requires Lv. %d (current Lv. %d)." % [REQUIRED_LEVEL, hero.level]}
	return {"ok": true, "reason": ""}


## Performs 7★ ascension when can_ascend() allows it. Returns {ok, reason, hero}.
## Grants the Exceed achievement skill and opens the star-7 growth ceiling.
static func ascend(citadel: CitadelState, hero: HeroData) -> Dictionary:
	var eligibility: Dictionary = can_ascend(citadel, hero)
	if not bool(eligibility.get("ok", false)):
		return {"ok": false, "reason": str(eligibility.get("reason", LOCKED_REASON)), "hero": hero}
	hero.star_rank = ASCENDED_STAR
	hero.growth_ceiling = maxi(hero.growth_ceiling, ASCENDED_STAR)
	hero.skill_levels[EXCEED_SKILL_ID] = maxi(1, hero.get_skill_level(EXCEED_SKILL_ID))
	if not hero.acquired_skills.has(EXCEED_SKILL_ID):
		hero.acquired_skills.append(EXCEED_SKILL_ID)
	hero.clamp_psych()
	EventBus.state_changed.emit()
	return {"ok": true, "reason": "", "hero": hero}

