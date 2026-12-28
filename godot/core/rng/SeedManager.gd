extends Node
## Autoload: root of the deterministic seed tree (SplitMix64).
## Every subsystem asks for an isolated stream by tag + index:
##   SeedManager.get_stream("TOWER", floor_number)
## Streams are pure functions of (account_seed, tag, index) — using one
## stream never advances or shifts another.

const DIFFICULTY_STANDARD: String = "Standard"
const DIFFICULTY_HARDCORE: String = "Hardcore"
const DIFFICULTY_UNMEASURABLE: String = "Unmeasurable"
const DIFFICULTIES: Array[String] = [
	DIFFICULTY_STANDARD,
	DIFFICULTY_HARDCORE,
	DIFFICULTY_UNMEASURABLE,
]

const _DOMAIN_SALT: int = 0x6A09E667F3BCC909
const _MASK63: int = 0x7FFFFFFFFFFFFFFF

var account_seed: int = 0
var difficulty: String = DIFFICULTY_STANDARD
var is_initialized: bool = false


func _ready() -> void:
	# Autoloads must be usable before initialize(); tests call initialize().
	if not is_initialized:
		reset_defaults()


func reset_defaults() -> void:
	account_seed = 0
	difficulty = DIFFICULTY_STANDARD
	is_initialized = false


func initialize(seed_value: int, p_difficulty: String = DIFFICULTY_STANDARD) -> void:
	var normalized: int = seed_value & _MASK63
	if normalized == 0:
		normalized = 1
	account_seed = normalized
	difficulty = p_difficulty if DIFFICULTIES.has(p_difficulty) else DIFFICULTY_STANDARD
	is_initialized = true


## Pure derivation hash(account_seed, tag, index) -> 63-bit positive key.
func derive_key(tag: String, index: int = 0) -> int:
	var h: int = DeterministicStream.mix64((account_seed ^ _DOMAIN_SALT) & _MASK63)
	h = DeterministicStream.mix64((h ^ (tag.hash() & 0xFFFFFFFF)) & _MASK63)
	h = DeterministicStream.mix64((h ^ (index & _MASK63)) & _MASK63)
	if h == 0:
		h = 1
	return h


## Fresh isolated stream. Calling again with the same arguments returns the
## same sequence; callers own the returned stream's cursor.
func get_stream(tag: String, index: int = 0) -> DeterministicStream:
	return DeterministicStream.new(derive_key(tag, index))


func get_stream_for(owner_seed: int, tag: String, index: int = 0) -> DeterministicStream:
	## Escape hatch for per-entity keys (e.g. combat tick + unit index) that
	## still depend on the account seed.
	var h: int = DeterministicStream.mix64((owner_seed ^ _DOMAIN_SALT) & _MASK63)
	h = DeterministicStream.mix64((h ^ (tag.hash() & 0xFFFFFFFF)) & _MASK63)
	h = DeterministicStream.mix64((h ^ (index & _MASK63)) & _MASK63)
	if h == 0:
		h = 1
	return DeterministicStream.new(h)


func export_state() -> Dictionary:
	return {
		"account_seed": account_seed,
		"difficulty": difficulty,
		"is_initialized": is_initialized,
	}


func import_state(state: Dictionary) -> void:
	var seed_value: int = int(state.get("account_seed", 0))
	var diff: String = str(state.get("difficulty", DIFFICULTY_STANDARD))
	initialize(seed_value, diff)
	if not bool(state.get("is_initialized", true)):
		reset_defaults()
