class_name MultiverseGenerator
extends RefCounted
## Stream 1 ("ATLAS") — procedural Multiverse Atlas: 32–64 dying worlds, each
## with a culture-specific phoneme grammar, a dominant magic paradigm, one of
## the six GDD apocalypses, a collapse clock (40–120 ticks), visual pigment,
## sky description and lore fragment.
##
## Every value is a pure function of (account_seed, "ATLAS", index): the same
## seed always rebuilds the same atlas, and consuming any other stream never
## disturbs it. Invariant: zero duplicate dimension ids and zero duplicate
## world names (later collisions are disambiguated deterministically).

const DEFAULT_ATLAS_SIZE: int = 48
const MIN_ATLAS_SIZE: int = 1
const MAX_ATLAS_SIZE: int = 64
const DIMENSION_ID_MIN: int = 1000
const DIMENSION_ID_MAX: int = 9999
const DIMENSION_ID_SPAN: int = 9000
const DIMENSION_ID_PROBE_STEP: int = 17
const COLLAPSE_TICKS_MIN: int = 40
const COLLAPSE_TICKS_MAX: int = 120
const COLLAPSE_TICKS_SPAN: int = 81

## The six apocalypses that consume a dying dimension (GDD Part XV.2).
const CATASTROPHES: Array[String] = [
	"Abyssal Rift",
	"Dragon Civil War",
	"Eternal Blizzard",
	"Clockwork Plague",
	"Mana Drought",
	"Celestial Harvest",
]

## The six dominant magic paradigms.
const MAGICS: Array[String] = [
	"Mana Circuits",
	"Aura Breathing",
	"Spirit Pacts",
	"Runic Alchemy",
	"Bloodline Arts",
	"Spatial Rifts",
]

## Six short pigment words. Hero palettes key off these, not random hex.
const PIGMENTS: Array[String] = ["ash", "frost", "ochre", "ink", "bone", "moss"]

const FACTIONS: Array[String] = ["Loyalist", "Rebel", "Exile"]

## Culture-specific syllable grammars. Unknown keys fall back to "ash".
const PHONEME_KEYS: Array[String] = ["ash", "nord", "river", "sand", "veil", "iron"]
const DEFAULT_PHONEME_KEY: String = "ash"

const WORLD_SUFFIX: Array[String] = ["Reach", "Hall", "Mere", "Spire", "Waste", "Fen", "March", "Vault"]

const PHONEME_SETS: Dictionary = {
	"ash": {
		"onset": ["k", "v", "s", "m", "r", "t", "n", "l"],
		"vowel": ["a", "e", "i", "o", "au", "ei", "ou", "y"],
		"coda": ["n", "r", "th", "l", "s", "m", "sh", ""],
	},
	"nord": {
		"onset": ["br", "sk", "h", "f", "g", "dr", "v", "j"],
		"vowel": ["a", "o", "u", "ei", "au", "i", "y", "ae"],
		"coda": ["rn", "ld", "k", "g", "n", "r", "st", ""],
	},
	"river": {
		"onset": ["l", "n", "s", "m", "y", "sh", "w", "p"],
		"vowel": ["a", "e", "i", "oi", "ae", "u", "ia", "o"],
		"coda": ["n", "l", "r", "s", "th", "m", "nn", ""],
	},
	"sand": {
		"onset": ["q", "z", "s", "k", "h", "t", "b", "d"],
		"vowel": ["a", "i", "u", "aa", "e", "o", "ai", "ou"],
		"coda": ["r", "n", "sh", "d", "l", "m", "z", ""],
	},
	"veil": {
		"onset": ["th", "v", "s", "n", "l", "m", "r", "f"],
		"vowel": ["e", "i", "ae", "y", "a", "ei", "o", "u"],
		"coda": ["n", "th", "l", "s", "r", "m", "ss", ""],
	},
	"iron": {
		"onset": ["k", "g", "t", "d", "b", "p", "r", "st"],
		"vowel": ["a", "o", "e", "u", "i", "au", "oe", "y"],
		"coda": ["n", "k", "r", "d", "m", "l", "t", ""],
	},
}

const SKY_DESCRIPTIONS: Dictionary = {
	"ash": [
		"An ash-grey ceiling hangs over a copper horizon.",
		"Slow grey mote-fall never quite reaches the ground.",
	],
	"nord": [
		"A pale sun stays pinned low over a frozen sea.",
		"Green fire ripples across a long twilight sky.",
	],
	"river": [
		"Two moons drift through warm river mist.",
		"A wet silver haze hangs over the reed plains.",
	],
	"sand": [
		"A white sun bleaches a brass-coloured sky.",
		"Dry stars wheel through a cloudless indigo night.",
	],
	"veil": [
		"A violet veil of static hides the stars.",
		"Thin luminous fog drifts between black towers.",
	],
	"iron": [
		"Smokestacks bruise an orange dusk sky.",
		"A hammered-steel sky reflects furnace glow.",
	],
}

## One lore fragment per apocalypse; `%s` receives (world_name, magic_system).
const CODEX_FRAGMENTS: Dictionary = {
	"Abyssal Rift": [
		"%s split along its horizon when the Abyssal Rift opened; its %s adepts still argue whether the wound can be sewn shut.",
	],
	"Dragon Civil War": [
		"%s burned when the Dragon Civil War turned kin against kin; the %s colleges keep the last true names of the dead.",
	],
	"Eternal Blizzard": [
		"%s has not seen a thaw since the Eternal Blizzard began; its %s keepers say the ice is only sleeping.",
	],
	"Clockwork Plague": [
		"%s is being rewound hour by hour by the Clockwork Plague; its %s adepts hear the gears counting down.",
	],
	"Mana Drought": [
		"%s ran dry when the Mana Drought drank the wells; the last %s relics are rationed like bread.",
	],
	"Celestial Harvest": [
		"%s awaits the next Celestial Harvest, when the sky reaps what the %s orders planted.",
	],
}


static func get_catastrophes() -> Array[String]:
	var copy: Array[String] = CATASTROPHES.duplicate()
	return copy


static func get_magics() -> Array[String]:
	var copy: Array[String] = MAGICS.duplicate()
	return copy


static func get_pigments() -> Array[String]:
	var copy: Array[String] = PIGMENTS.duplicate()
	return copy


static func get_factions() -> Array[String]:
	var copy: Array[String] = FACTIONS.duplicate()
	return copy


static func get_phoneme_keys() -> Array[String]:
	var copy: Array[String] = PHONEME_KEYS.duplicate()
	return copy


static func get_phoneme_table(phoneme_key: String) -> PackedStringArray:
	return _phoneme_table(phoneme_key)


static func generate_atlas(count: int = DEFAULT_ATLAS_SIZE) -> Array[DimensionData]:
	var total: int = clampi(count, MIN_ATLAS_SIZE, MAX_ATLAS_SIZE)
	var dimensions: Array[DimensionData] = []
	var used_ids: Dictionary = {}
	var used_names: Dictionary = {}

	for i in range(total):
		var stream: DeterministicStream = SeedManager.get_stream("ATLAS", i)
		var dim := DimensionData.new()

		# Dimension id in 1000..9999, linear-probed deterministically on collision.
		var raw_id: int = DIMENSION_ID_MIN + stream.next_int(0, DIMENSION_ID_SPAN - 1)
		var id: int = raw_id
		while used_ids.has(id):
			id = DIMENSION_ID_MIN + ((id - DIMENSION_ID_MIN + DIMENSION_ID_PROBE_STEP) % DIMENSION_ID_SPAN)
		used_ids[id] = true
		dim.dimension_id = id

		# Culture: phoneme grammar, pigment and sky are bound together so two
		# recruits from the same world share dress and naming patterns.
		var key_index: int = i % PHONEME_KEYS.size()
		var round_index: int = i / PHONEME_KEYS.size()
		var phoneme_key: String = PHONEME_KEYS[key_index]
		dim.phoneme_key = phoneme_key
		dim.pigment = PIGMENTS[key_index]
		dim.faction_bias = FACTIONS[(key_index + round_index) % FACTIONS.size()]

		# Latin-square cycles keep the six paradigms/apocalypses spread evenly
		# across the atlas without locking them to one culture.
		dim.magic_system = MAGICS[(key_index + round_index) % MAGICS.size()]
		dim.catastrophe_type = CATASTROPHES[(key_index + 5 * round_index + 1) % CATASTROPHES.size()]

		var base_name: String = compose_world(stream, phoneme_key)
		var world_name: String = base_name
		if used_names.has(world_name):
			world_name = "%s %d" % [base_name, id]
			var bump: int = 2
			while used_names.has(world_name):
				world_name = "%s %d-%d" % [base_name, id, bump]
				bump += 1
		used_names[world_name] = true
		dim.world_name = world_name

		dim.collapse_clock_ticks = COLLAPSE_TICKS_MIN + stream.next_int(0, COLLAPSE_TICKS_SPAN - 1)
		dim.naming_phonemes = _phoneme_table(phoneme_key)
		dim.palette_lut_seed = stream.next_int(1, 2147483646)

		var skies: Array = SKY_DESCRIPTIONS.get(phoneme_key, SKY_DESCRIPTIONS[DEFAULT_PHONEME_KEY])
		dim.sky_description = str(skies[stream.pick_index(skies.size())])

		var fragments: Array = CODEX_FRAGMENTS.get(dim.catastrophe_type, [])
		if not fragments.is_empty():
			var fragment: String = str(fragments[stream.pick_index(fragments.size())])
			dim.codex_fragment = fragment % [world_name, dim.magic_system]

		dimensions.append(dim)

	return dimensions


## First + family name from the culture's syllable grammar, e.g. "Vareth Kaldun".
static func compose_name(stream: DeterministicStream, phoneme_key: String) -> String:
	var set_data: Dictionary = _set_for(phoneme_key)
	var first_chunks: int = 2 if stream.chance(0.45) else 1
	var first: String = _word(stream, set_data, first_chunks)
	var family: String = _word(stream, set_data, 2)
	return "%s %s" % [first, family]


## World name from the culture's syllable grammar, e.g. "Skarnveld Reach".
static func compose_world(stream: DeterministicStream, phoneme_key: String) -> String:
	var set_data: Dictionary = _set_for(phoneme_key)
	var stem: String = _word(stream, set_data, 2)
	if stream.chance(0.55):
		var suffix: String = str(WORLD_SUFFIX[stream.pick_index(WORLD_SUFFIX.size())])
		return "%s %s" % [stem, suffix]
	return stem


static func _set_for(phoneme_key: String) -> Dictionary:
	if PHONEME_SETS.has(phoneme_key):
		return PHONEME_SETS[phoneme_key]
	return PHONEME_SETS[DEFAULT_PHONEME_KEY]


static func _phoneme_table(phoneme_key: String) -> PackedStringArray:
	var set_data: Dictionary = _set_for(phoneme_key)
	var table := PackedStringArray()
	for field in ["onset", "vowel", "coda"]:
		var entries: Array = set_data[field]
		for entry in entries:
			table.append(str(entry))
	return table


static func _syllable(stream: DeterministicStream, set_data: Dictionary) -> String:
	var onsets: Array = set_data["onset"]
	var vowels: Array = set_data["vowel"]
	var codas: Array = set_data["coda"]
	var onset: String = str(onsets[stream.pick_index(onsets.size())])
	var vowel: String = str(vowels[stream.pick_index(vowels.size())])
	var coda: String = str(codas[stream.pick_index(codas.size())])
	return onset + vowel + coda


static func _word(stream: DeterministicStream, set_data: Dictionary, chunks: int) -> String:
	var out: String = ""
	for i in range(chunks):
		out += _syllable(stream, set_data)
	if out == "":
		return out
	return out.substr(0, 1).to_upper() + out.substr(1)
