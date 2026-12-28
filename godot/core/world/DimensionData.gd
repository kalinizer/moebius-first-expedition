class_name DimensionData
extends RefCounted
## One dying world of the save's Multiverse Atlas (Stream 1 / "ATLAS").

var dimension_id: int = 0
var world_name: String = ""
var magic_system: String = ""
var catastrophe_type: String = "" # e.g. "Dragon Civil War", "Eternal Blizzard"
var collapse_clock_ticks: int = 0
var naming_phonemes: PackedStringArray = PackedStringArray()
var palette_lut_seed: int = 0

# Additive fields used by the generator / atlas / lore codex.
var phoneme_key: String = "ash"
var pigment: String = "ash"
var faction_bias: String = "Exile"
var sky_description: String = ""
var codex_fragment: String = ""


func to_dict() -> Dictionary:
	return {
		"dimension_id": dimension_id,
		"world_name": world_name,
		"magic_system": magic_system,
		"catastrophe_type": catastrophe_type,
		"collapse_clock_ticks": collapse_clock_ticks,
		"naming_phonemes": Array(naming_phonemes),
		"palette_lut_seed": palette_lut_seed,
		"phoneme_key": phoneme_key,
		"pigment": pigment,
		"faction_bias": faction_bias,
		"sky_description": sky_description,
		"codex_fragment": codex_fragment,
	}


static func from_dict(data: Dictionary) -> DimensionData:
	var dim := DimensionData.new()
	dim.dimension_id = int(data.get("dimension_id", 0))
	dim.world_name = str(data.get("world_name", ""))
	dim.magic_system = str(data.get("magic_system", ""))
	dim.catastrophe_type = str(data.get("catastrophe_type", ""))
	dim.collapse_clock_ticks = int(data.get("collapse_clock_ticks", 0))
	var phonemes: PackedStringArray = PackedStringArray()
	var raw_phonemes: Variant = data.get("naming_phonemes", [])
	if raw_phonemes is Array or raw_phonemes is PackedStringArray:
		for item in raw_phonemes:
			phonemes.append(str(item))
	dim.naming_phonemes = phonemes
	dim.palette_lut_seed = int(data.get("palette_lut_seed", 0))
	dim.phoneme_key = str(data.get("phoneme_key", "ash"))
	dim.pigment = str(data.get("pigment", "ash"))
	dim.faction_bias = str(data.get("faction_bias", "Exile"))
	dim.sky_description = str(data.get("sky_description", ""))
	dim.codex_fragment = str(data.get("codex_fragment", ""))
	return dim
