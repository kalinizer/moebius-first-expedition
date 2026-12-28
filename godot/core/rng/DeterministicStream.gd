class_name DeterministicStream
extends RefCounted
## SplitMix64 stream (63-bit positive state) used by every deterministic roll.
## Streams are derived from keys by SeedManager, never consumed across tags.

const MASK63: int = 0x7FFFFFFFFFFFFFFF
const GOLDEN_GAMMA: int = -7046029254386353131 # 0x9E3779B97F4A7C15
const MIX_A: int = -4658895280553007687 # 0xBF58476D1CE4E5B9
const MIX_B: int = -7723592293110705685 # 0x94D049BB133111EB
const FLOAT_DENOMINATOR: float = 9007199254740992.0 # 2^53

var state: int = 1


func _init(seed_value: int = 0) -> void:
	set_state(seed_value)


func set_state(new_state: int) -> void:
	state = new_state & MASK63
	if state == 0:
		state = 1


func get_state() -> int:
	return state


func clone() -> DeterministicStream:
	return DeterministicStream.new(state)


static func mix64(z_in: int) -> int:
	var z: int = z_in & MASK63
	z = ((z ^ (z >> 30)) * MIX_A) & MASK63
	z = ((z ^ (z >> 27)) * MIX_B) & MASK63
	z = (z ^ (z >> 31)) & MASK63
	return z


## Returns a positive 63-bit integer.
func next_u64() -> int:
	state = (state + GOLDEN_GAMMA) & MASK63
	return mix64(state)


## Uniform float in [0, 1). next_u64() is 63-bit; >> 10 yields 53 bits.
func next_float() -> float:
	return float(next_u64() >> 10) / FLOAT_DENOMINATOR


## Uniform float in [a, b).
func next_range(a: float, b: float) -> float:
	return a + next_float() * (b - a)


## Inclusive integer in [min_value, max_value].
func next_int(min_value: int, max_value: int) -> int:
	if max_value <= min_value:
		return min_value
	var span: int = max_value - min_value + 1
	return min_value + (next_u64() % span)


func chance(probability: float) -> bool:
	return next_float() < probability


## Index into an array. Empty arrays return -1.
func pick_index(size: int) -> int:
	if size <= 0:
		return -1
	return next_int(0, size - 1)


func pick(items: Array) -> Variant:
	var index: int = pick_index(items.size())
	if index < 0:
		return null
	return items[index]


## Weighted index over non-negative weights. Zero/empty weights return -1.
func weighted_index(weights: Array) -> int:
	var total: float = 0.0
	for weight in weights:
		total += maxf(0.0, float(weight))
	if total <= 0.0:
		return -1
	var roll: float = next_float() * total
	for i in range(weights.size()):
		roll -= maxf(0.0, float(weights[i]))
		if roll < 0.0:
			return i
	return weights.size() - 1


## Returns a Fisher-Yates shuffled copy; the input array is not modified.
func shuffled(items: Array) -> Array:
	var copy: Array = items.duplicate()
	for i in range(copy.size() - 1, 0, -1):
		var j: int = next_int(0, i)
		var tmp: Variant = copy[i]
		copy[i] = copy[j]
		copy[j] = tmp
	return copy
