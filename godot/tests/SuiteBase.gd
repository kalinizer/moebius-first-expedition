class_name SuiteBase
extends RefCounted
## Shared assertion + reporting base for every HeadlessSuite module.
## `run(tree)` must be a coroutine with at least one `await tree.process_frame`
## so HeadlessSuite can await it uniformly.

var results: Array[Dictionary] = []


func section(title: String) -> void:
	print("  -- %s" % title)


func check(condition: bool, test_name: String, detail: String = "") -> bool:
	results.append({"name": test_name, "passed": condition, "detail": detail})
	if condition:
		print("  [PASS] %s" % test_name)
	else:
		var suffix: String = (" — " + detail) if detail != "" else ""
		print("  [FAIL] %s%s" % [test_name, suffix])
	return condition


func eq(actual: Variant, expected: Variant, test_name: String) -> bool:
	if actual == expected:
		return check(true, test_name)
	return check(false, test_name, "expected %s (%s), got %s (%s)" % [str(expected), type_string(typeof(expected)), str(actual), type_string(typeof(actual))])


func not_eq(actual: Variant, unexpected: Variant, test_name: String) -> bool:
	if actual != unexpected:
		return check(true, test_name)
	return check(false, test_name, "did not expect %s" % str(unexpected))


func approx(actual: float, expected: float, tolerance: float, test_name: String) -> bool:
	var ok: bool = absf(actual - expected) <= tolerance
	return check(ok, test_name, "expected %.4f ± %.4f, got %.4f" % [expected, tolerance, actual])


func is_true(condition: bool, test_name: String, detail: String = "") -> bool:
	return check(condition == true, test_name, detail)


func is_false(condition: bool, test_name: String, detail: String = "") -> bool:
	return check(condition == false, test_name, detail)


func summary() -> Dictionary:
	var passed: int = 0
	for entry in results:
		if bool(entry.get("passed", false)):
			passed += 1
	return {"passed": passed, "failed": results.size() - passed, "total": results.size()}


func run(_tree: SceneTree) -> void:
	pass
