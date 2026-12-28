extends Node
## Autoload: in-memory registry shared by the UI, the boot scene and tests.
## It holds no simulation rules itself; GameController owns the simulation.

var controller: RefCounted = null
var account_seed: int = 0
var difficulty: String = "Standard"
var is_initialized: bool = false


func register_controller(new_controller: RefCounted) -> void:
	controller = new_controller
	is_initialized = new_controller != null


func get_controller() -> RefCounted:
	return controller


func reset() -> void:
	controller = null
	account_seed = 0
	difficulty = "Standard"
	is_initialized = false
