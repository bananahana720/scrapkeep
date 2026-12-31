extends SceneTree

# PLANT --plant-hasty -> [eight seconds in which nothing happens]
# PLANT --plant-one-weight -> [a heavier ball comes through as well, and weighs nothing from there on]
# PLANT --plant-straight -> [out through the middle of the light, from wherever they stood]

const GreatRest := preload("res://src/world/great_rest.gd")
const T := preload("res://tests/support/t.gd")
const UNDER := Vector3(0, 60, 446)
# The middle of the stone above the ground, and how near a ball can come to it.
const STONE_UP := 7.0
const TOUCH := 9.0
const GRAVITY := 26.0
const HEAVY := 34.0
var t := T.new("great_rest_test")


# Runs `secs` with the ball at `at` and lists what was said, and when. The ball stands still until it is thrown, then it flies.
func _run(rest: GreatRest, rate: int, secs: float, at: Vector3, flies := true, weight := GRAVITY) -> Dictionary:
	var out := {"said": [], "when": [], "throws": [], "most": 0.0, "early": 0.0, "through": -1.0, "near": INF}
	var now := [0.0]
	var v := [Vector3.ZERO]
	var note := func(what: String) -> void:
		out.said.append(what)
		out.when.append(now[0])
	rest.daylight.connect(note.bind("light"))
	rest.drew_breath.connect(note.bind("breath"))
	rest.gone_up.connect(note.bind("through"))
	rest.thrown.connect(func(speed: Vector3) -> void:
		note.call("throw")
		out.throws.append(speed)
		v[0] = speed)
	if rest.state == GreatRest.WAITING:
		rest.begin(UNDER)
	var tick := 1.0 / rate
	for i in int(secs * rate):
		now[0] = (i + 1.0) / rate
		var was := rest.state
		var pull := rest.step(tick * (1.6 if T.plant_active("--plant-hasty") else 1.0), at, v[0])
		if was != GreatRest.RISING:
			out.most = maxf(out.most, pull.length())
			if now[0] < 7.9:
				out.early = maxf(out.early, pull.length())
		if not flies or out.throws.is_empty():
			continue
		if rest.state == GreatRest.GONE:
			if out.through < 0.0:
				out.through = Vector2(at.x - UNDER.x, at.z - UNDER.z).length()
			break
		if T.plant_active("--plant-straight"):
			pull = Vector3(0.0, pull.y, 0.0)
		v[0] += (pull + Vector3.DOWN * weight) * tick
		at += v[0] * tick
		out.near = minf(out.near, at.distance_to(UNDER + Vector3.UP * STONE_UP))
	for s: Signal in [rest.daylight, rest.drew_breath, rest.thrown, rest.gone_up]:
		for row in s.get_connections():
			s.disconnect(row.callable)
	return out


func _initialize() -> void:
	var near := UNDER + Vector3(12, 1, -9)
	var ends: Array[float] = []
	for rate: int in [60, 90, 120]:
		var row := _run(GreatRest.new(), rate, 20.0, near)
		ends.append(row.when[3] if row.when.size() == 4 else -1.0)
		if rate != 90:
			continue
		t.eq("the light, the breath, the throw, and through the hole, each once", row.said, ["light", "breath", "throw", "through"])
		t.check("eight seconds in which nothing happens", row.when[0] == 0.0 and absf(row.when[1] - 8.0) < 0.05 and row.early == 0.0, str(row.when))
		t.check("the breath is felt and holds nobody", row.most > 1.0 and row.most <= GreatRest.PULL)
	t.check("the same at 60, 90 and 120 ticks a second", ends.min() > 0.0 and absf(ends[0] - ends[1]) < 0.05 and absf(ends[2] - ends[1]) < 0.05, str(ends))
	var off: Array[float] = []
	var beside: Array[float] = []
	# Leaning on the stone, a step from it, on the ring, and as far off as it reaches.
	for metres: float in [6.75, 8.0, 11.0, 18.0, 25.9]:
		var row := _run(GreatRest.new(), 90, 16.0, UNDER + Vector3(0.6, 0, -0.8) * metres + Vector3.UP)
		off.append(row.through)
		beside.append(row.near)
	t.check("out through the middle of the light, from wherever they stood", off.min() >= 0.0 and off.max() < GreatRest.HOLE_M - 1.0, str(off))
	t.check("and nobody is driven into the stone, not even who leaned on it", beside.min() > TOUCH - 0.1, str(beside))
	var rest := GreatRest.new()
	var away := _run(rest, 90, 30.0, UNDER + Vector3(0, -10, -66))
	t.check("whoever rolled off is not thrown and not pulled", "throw" not in away.said and away.most == 0.0 and away.said.count("breath") >= 3, str(away.said))
	var held := _run(rest, 90, 14.0, near, false)
	t.check("it waits, and whoever falls past the hole is thrown again", held.said.count("throw") >= 2, str(held.said))
	var back := _run(rest, 90, 8.0, near)
	t.check("then it is over", back.said.count("through") == 1 and _run(rest, 90, 10.0, near).said.is_empty(), str(back.said))
	var heavy := GreatRest.new()
	if not T.plant_active("--plant-one-weight"):
		heavy.gravity = HEAVY
	var lifted := _run(heavy, 90, 14.0, near, true, HEAVY)
	var said: Array = lifted.said
	var _r1 := t.check("a heavier ball comes through as well, and weighs nothing from there on", said.count("throw") == 1 and said.count("through") == 1
		and absf(heavy.step(1.0 / 90, UNDER, Vector3.ZERO).y - HEAVY) < 0.01, str(lifted.said))
	quit(t.verdict())
