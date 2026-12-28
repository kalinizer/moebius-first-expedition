extends Node
## Autoload observer. Simulation modules emit; UI and tests listen.
## Never store game state here.

signal hero_summoned(hero: HeroData)
signal hero_died(hero: HeroData, floor_num: int, killer_name: String)
signal skill_fused(hero: HeroData, fused_skill_name: String)
signal order_refused(hero: HeroData, reason_tag: String)
signal promotion_completed(hero: HeroData, success: bool, new_star_rank: int)
signal collapse_clock_expired(dimension_id: int)

# Supporting signals (non-canonical, additive).
signal hero_synthesized(host: HeroData, fodder: HeroData)
signal floor_cleared(floor_num: int)
signal trial_telemetry(tick: Dictionary)
signal lobby_panic_changed(value: float)
signal day_advanced(day: int, hour: float)
signal state_changed()
signal expedition_finished(debrief: Dictionary)
