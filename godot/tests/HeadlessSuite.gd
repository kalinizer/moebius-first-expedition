extends SceneTree
## Headless validation entry point.
## Required protocol (GDD Part XVI.3):
##   godot --headless --path . --import
##   godot --headless --path . --script res://tests/HeadlessSuite.gd
## Exit code 0 only when every executed suite passes with zero failures.
##
## NOTE: this top-level script runs before autoload singletons are registered
## as global identifiers, so it must never reference SeedManager / EventBus /
## GameState directly. Suite scripts are loaded at runtime and may use them.

const SUITE_PATHS: Array[String] = [
	"res://tests/suites/TestFoundation.gd",
	"res://tests/suites/TestCore.gd",
	"res://tests/suites/TestSimulation.gd",
	"res://tests/suites/TestUI.gd",
	"res://tests/suites/TestIntegration.gd",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	print("=== MOEBIUS HEADLESS SUITE ===")
	var total_passed: int = 0
	var total_failed: int = 0
	var suites_run: int = 0
	var suites_skipped: int = 0
	for path in SUITE_PATHS:
		if not ResourceLoader.exists(path):
			print("\n[suite] SKIP (missing): %s" % path)
			suites_skipped += 1
			continue
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			print("\n[suite] FAILED TO LOAD (compile error or missing script): %s" % path)
			total_failed += 1
			continue
		var suite: Variant = script.new()
		if suite == null or not (suite is SuiteBase):
			print("\n[suite] INVALID SUITE (must extend SuiteBase): %s" % path)
			total_failed += 1
			continue
		print("\n=== SUITE %s ===" % path.get_file())
		await suite.run(self)
		var summary: Dictionary = suite.summary()
		total_passed += int(summary.get("passed", 0))
		total_failed += int(summary.get("failed", 0))
		suites_run += 1
		print("[suite summary] %s: %d passed, %d failed" % [path.get_file(), int(summary.get("passed", 0)), int(summary.get("failed", 0))])
	print("\n=== RESULT: %d passed, %d failed across %d suites (%d skipped) ===" % [total_passed, total_failed, suites_run, suites_skipped])
	if total_failed > 0:
		print("HEADLESS SUITE FAILED")
		quit(1)
		return
	if suites_run == 0:
		print("HEADLESS SUITE FAILED: no suites executed")
		quit(1)
		return
	print("HEADLESS SUITE PASSED")
	quit(0)
