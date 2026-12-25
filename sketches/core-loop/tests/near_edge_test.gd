extends SceneTree
# smoke: timeout=60s
# A machine about to strike is only an outline near the lens. The outline is a line there too: a flat side close to the
# lens must not turn into a red plate over the picture, and a round one must keep its line. Computed with the numbers of
# the shader itself, for a picture 1600 by 900.
# PLANT --plant-flat-line -> [a flat side beside the lens is no red plate]
# PLANT --plant-no-round -> [a round side keeps its line]

const T := preload("res://tests/support/t.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const RULE := "res://assets/shaders/near_edge.gdshaderinc"
const SIZE := Vector2(1600.0, 900.0)
const FOV := 75.0
const STEP := 4
# Before the rule a side like these filled up to a sixth of the picture.
const MOST := 0.02

var t := T.new("near_edge_test")
var facing_most := 0.0
var flat_m := Vector2.ZERO
var pixels := 0.0


func _initialize() -> void:
	var code := FileAccess.get_file_as_string(RULE)
	facing_most = _numbers(code, "NEAR_EDGE_FACING")[0]
	var far := _numbers(code, "NEAR_EDGE_FLAT_M")
	flat_m = Vector2(far[0], far[1])
	pixels = _numbers(code, "NEAR_EDGE_PIXELS")[0]
	if T.plant_active("--plant-flat-line"):
		flat_m = Vector2(0.0, 0.01)
	if T.plant_active("--plant-no-round"):
		pixels = 0.0
	for source: String in [ModelKit.SIGHT_FRAGMENT, FileAccess.get_file_as_string("res://assets/shaders/worn_surface.gdshader")]:
		t.check("the paint draws its outline by this rule", source.contains("near_edge_line(") and not source.contains("dot(normalize(NORMAL), VIEW))))"))
	var most := 0.0
	var at := ""
	for beside: float in [0.2, 0.4, 0.8, 1.5]:
		for starts: float in [0.3, 0.6, 1.5, 3.0]:
			var share := _flat(beside, starts)
			if share > most:
				most = share
				at = "%.1f m beside the lens, from %.1f m on" % [beside, starts]
	t.check("a flat side beside the lens is no red plate", most <= MOST, "%.1f %% of the picture, %s" % [most * 100.0, at])
	# A thin pipe far off never had a whole pixel. It keeps what it had.
	var least := INF
	var thin := false
	for away: float in [0.6, 1.0, 2.0, 4.0]:
		for radius: float in [0.05, 0.15, 0.4]:
			var wide := _round(away, radius)
			least = minf(least, wide)
			thin = thin or wide < minf(1.0, _round(away, radius, true))
	t.check("a round side keeps its line", not thin, "%.1f pixels wide at the thinnest" % least)
	var whole := _line(4.5, facing_most - 0.01, 0.0)
	t.check("from 4.5 m on a flat side seen edge on is line as before", whole)
	quit(t.verdict())


func _numbers(code: String, named: String) -> PackedFloat64Array:
	var found := RegEx.create_from_string(named + " = (?:vec2\\()?([0-9., ]+)").search(code)
	return found.get_string(1).split_floats(",") if found != null else PackedFloat64Array([0.0, 0.0])


# The shader's near_edge_line().
func _line(away: float, facing: float, turns: float) -> bool:
	return facing < maxf(facing_most * smoothstep(flat_m.x, flat_m.y, away), minf(facing_most, turns * pixels))


func _look(x: float, y: float) -> Vector3:
	var high := tan(deg_to_rad(FOV) * 0.5) * 2.0 / SIZE.y
	return Vector3((x - SIZE.x * 0.5) * high, (SIZE.y * 0.5 - y) * high, -1.0).normalized()


# How much of the picture is line on an upright plate 3 m long and 2 m high that runs away from the lens.
func _flat(beside: float, starts: float) -> float:
	var hits := 0
	for y in range(0, int(SIZE.y), STEP):
		for x in range(int(SIZE.x * 0.5) + STEP, int(SIZE.x), STEP):
			var look := _look(x, y)
			var at := look * (beside / look.x)
			if -at.z < starts or -at.z > starts + 3.0 or absf(at.y) > 1.0:
				continue
			var turns := absf(_look(x + 1, y).x - look.x) + absf(_look(x, y + 1).x - look.x)
			hits += int(_line(at.length(), look.x, turns))
	return hits * STEP * STEP / (SIZE.x * SIZE.y)


# How many pixels wide the line is at the side of an upright pipe right ahead, or everything that is seen nearly edge on.
func _round(away: float, radius: float, all := false) -> float:
	var hits := 0
	const FINE := 0.25
	for i in range(int(SIZE.x * 0.5 / FINE), int(SIZE.x / FINE)):
		var here := _pipe(i * FINE, away, radius)
		var next := _pipe(i * FINE + 1.0, away, radius)
		if here.x < 0.0:
			break
		# On the last pixel the graphics chip goes on with the same side past its end.
		var turns := absf(here.x - next.x) if next.x >= 0.0 else absf(here.x - _pipe(i * FINE - 1.0, away, radius).x)
		hits += int(here.x < facing_most if all else _line(here.y, here.x, turns))
	return hits * FINE


# How far the pipe looks at the lens there and how far off it is. Below 0: past it.
func _pipe(x: float, away: float, radius: float) -> Vector2:
	var look := _look(x, SIZE.y * 0.5)
	var middle := Vector3(0.0, 0.0, -away - radius)
	var along := middle.dot(look)
	var under := along * along - middle.length_squared() + radius * radius
	if under < 0.0:
		return Vector2(-1.0, 0.0)
	var off := along - sqrt(under)
	return Vector2(absf((look * off - middle).normalized().dot(look)), off)
