extends SceneTree

# A hit's lit edge fades out near the lens, corner by corner. A triangle that lies across that distance must
# never leave its own outline on the screen: the shader's own rule for a faded corner is read out of its code
# and worked through. A body with no edge at all is thrown out whole, which needs no rule per corner.

const T := preload("res://tests/support/t.gd")
const HitEdge := preload("res://src/combat/hit_edge.gd")

const FIXED_SPOT := "POSITION = vec4(2.0, 2.0, 2.0, 1.0);"
const BEHIND := "POSITION.z = -2.0 * POSITION.w;"

var t := T.new("hit_edge_fade_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var code: String = HitEdge.material().shader.code
	var stray := _stray(code)
	t.check("a body across the hit edge's fade keeps the light inside its outline", stray == 0.0,
		"leaves it by %.2f of the screen" % stray)
	var planted := code.replace(BEHIND, FIXED_SPOT)
	t.check("the check sees a corner thrown to one fixed spot", planted != code and _stray(planted) > 0.5,
		"%.2f" % _stray(planted))
	var whole := code.get_slice(FIXED_SPOT, 0).get_slice("if (IN_SHADOW_PASS", 1)
	t.check("only what holds for the whole body is thrown to one spot", whole != "" and not whole.contains("lit <= 0.0"), whole)
	quit(t.verdict())


# How far, in clip space, what is left of a triangle across the fade reaches beyond that triangle's own corners.
func _stray(code: String) -> float:
	var branch := code.get_slice("lit <= 0.0) {", 1).get_slice("}", 0)
	var worst := 0.0
	for gone in [[true, false, false], [true, true, false], [false, true, true]]:
		var corners: Array[Vector4] = []
		var own := Rect2()
		for i in 3:
			var depth: float = HitEdge.HIT_DARK_M + (-1.0 if gone[i] else 1.0)
			var at := Vector4([-4.0, 5.0, 1.0][i], [-3.0, -2.0, 6.0][i], 0.05, depth)
			var spot := Vector2(at.x, at.y) / at.w
			own = Rect2(spot, Vector2.ZERO) if i == 0 else own.expand(spot)
			corners.append(_faded(branch, at) if gone[i] else at)
		for spot in _clipped(corners):
			worst = maxf(worst, spot.distance_to(spot.clamp(own.position, own.end)))
	return worst if worst > 1e-4 else 0.0


# What the shader's own lines make of a faded corner.
func _faded(branch: String, at: Vector4) -> Vector4:
	for line in branch.split("\n"):
		var text := line.strip_edges()
		if text.begins_with("POSITION = vec4("):
			var parts := text.get_slice("(", 1).get_slice(")", 0).split_floats(",")
			at = Vector4(parts[0], parts[1], parts[2], parts[3])
		elif text.begins_with("POSITION.z = ") and text.ends_with(" * POSITION.w;"):
			at.z = float(text.trim_prefix("POSITION.z = ").get_slice(" ", 0)) * at.w
		elif text.begins_with("POSITION"):
			t.check("the check can read the shader's rule for a faded corner", false, text)
	return at


# The triangle's corners on the screen after the depth range 0 to w has cut it.
func _clipped(corners: Array[Vector4]) -> Array[Vector2]:
	var left := corners
	for side: Callable in [func(at: Vector4) -> float: return at.z, func(at: Vector4) -> float: return at.w - at.z]:
		var kept: Array[Vector4] = []
		for i in left.size():
			var a := left[i]
			var b := left[(i + 1) % left.size()]
			var da: float = side.call(a)
			var db: float = side.call(b)
			if da >= 0.0:
				kept.append(a)
			if (da >= 0.0) != (db >= 0.0):
				kept.append(a + (b - a) * (da / (da - db)))
		left = kept
	var out: Array[Vector2] = []
	for at in left:
		out.append(Vector2(at.x, at.y) / at.w)
	return out
