## Base dei test unitari (framework minimo, senza addon).
## Ogni file tests/unit/**/test_*.gd estende TestCase e definisce metodi test_*().
## Esempio:
##   extends TestCase
##   func test_somma() -> void:
##       assert_eq(1 + 1, 2, "somma base")
class_name TestCase
extends RefCounted

var _failures: PackedStringArray = []
var _current: String = ""


## Chiamato prima di ogni test (opzionale).
func before_each() -> void:
	pass


func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		_fail("atteso true. " + msg)


func assert_false(cond: bool, msg: String = "") -> void:
	if cond:
		_fail("atteso false. " + msg)


func assert_eq(got: Variant, expected: Variant, msg: String = "") -> void:
	if typeof(got) != typeof(expected) and not (_is_num(got) and _is_num(expected)):
		_fail("tipi diversi: %s (%s) vs %s (%s). %s" % [got, type_string(typeof(got)), expected, type_string(typeof(expected)), msg])
	elif got != expected:
		_fail("ottenuto %s, atteso %s. %s" % [got, expected, msg])


func assert_almost(got: float, expected: float, tolerance: float = 0.001, msg: String = "") -> void:
	if absf(got - expected) > tolerance:
		_fail("ottenuto %f, atteso %f (±%f). %s" % [got, expected, tolerance, msg])


func assert_not_null(v: Variant, msg: String = "") -> void:
	if v == null:
		_fail("atteso non null. " + msg)


func assert_null(v: Variant, msg: String = "") -> void:
	if v != null:
		_fail("atteso null, ottenuto %s. %s" % [v, msg])


func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


func _fail(msg: String) -> void:
	_failures.append("%s: %s" % [_current, msg])


## Usato dal runner.
func run_all() -> PackedStringArray:
	var results: PackedStringArray = []
	for m in get_method_list():
		var n: String = m["name"]
		if not n.begins_with("test_"):
			continue
		_current = n
		_failures.clear()
		before_each()
		call(n)
		if _failures.is_empty():
			results.append("OK|" + n)
		else:
			for f in _failures:
				results.append("FAIL|" + f)
	return results
