extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/patterns/march/march_crowd.gd _meet_ball
# guards: src/combat/patterns/march/march_crowd.gd falter
# guards: src/combat/patterns/march/march_crowd.gd _waits
# guards: src/combat/patterns/march/march_crowd.gd dangers
# The marching crowd's rules, driven by hand on flat ground with no game: what cuts, what is mown, when the figure may
# turn, and that a blade told by dangers() is there when its time comes. The ball is only a point and a speed here.
# PLANT --plant-behind -> [a blade met head on cuts once]
# PLANT --plant-no-hold -> [the figure does not turn while a ball is inside]

const Danger := preload("res://src/combat/patterns/danger.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const MarchCrowd := preload("res://src/combat/patterns/march/march_crowd.gd")
const T := preload("res://tests/support/t.gd")

const STEP := 1.0 / 60.0
const WAY := Vector3.FORWARD
const PACE := 20.0
const RADIUS := 1.0
# High over the figure: touches nothing.
const AWAY := Vector3(0.0, 60.0, 500.0)

var t: T
var _fallen_told := 0
var _cuts_told := 0


func _initialize() -> void:
	t = T.new("march_rules_test")
	if t.refused:
		return
	_head_on()
	_from_behind()
	_from_the_side()
	_raised()
	_faltered()
	_holds()
	_told_ahead()
	quit(t.verdict())


static func _flat(points: PackedVector2Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var _sized := out.resize(points.size())
	return out


# A crowd in files, just after the beat `local` of the figure has fallen.
func _crowd(local: int) -> MarchCrowd:
	var crowd := MarchCrowd.new()
	crowd.setup(_flat, null, RADIUS)
	var _a := crowd.mown.connect(func(_at: Vector3, count: int, _speed: float) -> void: _fallen_told += count)
	var _b := crowd.cut.connect(func(_from: Vector3) -> void: _cuts_told += 1)
	crowd.muster(Figures.FILES, Vector3.ZERO, WAY)
	while crowd.clock.count < MarchCrowd.GATHER + local:
		crowd.step(STEP, AWAY, Vector3.ZERO)
	_fallen_told = 0
	_cuts_told = 0
	return crowd


# The first machine of the first file. It looks at the coming ball.
static func _machine(local: int) -> Vector3:
	var post := Figures.post(Figures.FILES, 0, local)
	var right := Vector3(-WAY.z, 0.0, WAY.x)
	return right * post.x + WAY * post.y + Vector3.UP * RADIUS


# A ball in front of its blade, rolling into it.
func _meet_head_on(crowd: MarchCrowd, local: int) -> void:
	var side := 1.0 if T.plant_active("--plant-behind") else -1.0
	crowd.step(STEP, _machine(local) + WAY * side * 2.05, WAY * -side * PACE)


func _head_on() -> void:
	var crowd := _crowd(2)
	var many := crowd.alive()
	_meet_head_on(crowd, 2)
	_meet_head_on(crowd, 2)
	var _c := t.check("a blade met head on cuts once", crowd.cuts == 1 and _cuts_told == 1 and crowd.alive() == many - 1,
		"cuts %d, told %d, gone %d" % [crowd.cuts, _cuts_told, many - crowd.alive()])
	crowd.free()


func _from_behind() -> void:
	var crowd := _crowd(2)
	var many := crowd.alive()
	crowd.step(STEP, _machine(2) + WAY * 1.2, -WAY * PACE)
	var _c := t.check("a machine met from behind is mown and cuts nothing", crowd.cuts == 0 and crowd.alive() == many - 1 and _fallen_told == 1,
		"cuts %d, gone %d, told %d" % [crowd.cuts, many - crowd.alive(), _fallen_told])
	crowd.free()


# The ball runs into the end of the blade, along its edge.
func _from_the_side() -> void:
	var crowd := _crowd(2)
	var right := Vector3(-WAY.z, 0.0, WAY.x)
	crowd.step(STEP, _machine(2) - WAY * MarchCrowd.BLADE_AHEAD_M - right * 1.8, right * PACE)
	var _c := t.check("a blade met from the side cuts nothing", crowd.cuts == 0, "cuts %d" % crowd.cuts)
	crowd.free()


func _raised() -> void:
	var crowd := _crowd(0)
	var many := crowd.alive()
	# Through the raised blade and into the body.
	crowd.step(STEP, _machine(0) - WAY * 2.05, WAY * PACE)
	crowd.step(STEP, _machine(0) - WAY * 1.2, WAY * PACE)
	var _c := t.check("raised blades cut nothing", crowd.cuts == 0 and crowd.alive() == many - 1,
		"cuts %d, gone %d" % [crowd.cuts, many - crowd.alive()])
	crowd.free()


func _faltered() -> void:
	var crowd := _crowd(2)
	crowd.falter()
	var told := crowd.dangers(2.0, _machine(2) - WAY * 10.0, WAY * PACE).size()
	var cuts := 0
	# Over two whole rounds of the figure.
	for beat: int in 16:
		var count := crowd.clock.count
		while crowd.clock.count == count:
			crowd.step(STEP, AWAY, Vector3.ZERO)
		if crowd.blades_down():
			cuts += 1
	_meet_head_on(crowd, 2)
	var _c := t.check("after falter nothing cuts", crowd.cuts == 0 and cuts == 0 and told == 0,
		"cuts %d, beats with blades down %d, dangers %d" % [crowd.cuts, cuts, told])
	crowd.free()


# Beats on which the blades came up, out of twelve, with the ball at `ball`.
func _turns(ball: Vector3) -> int:
	var crowd := _crowd(2)
	var raised := 0
	for beat: int in 12:
		var count := crowd.clock.count
		while crowd.clock.count == count:
			crowd.step(STEP, ball, Vector3.ZERO)
		raised += int(not crowd.blades_down())
	crowd.free()
	return raised


func _holds() -> void:
	var inside := AWAY if T.plant_active("--plant-no-hold") else Vector3(0.0, 60.0, 0.0)
	var held := _turns(inside)
	var free := _turns(AWAY)
	var _c := t.check("the figure does not turn while a ball is inside", held == 0 and free > 0,
		"beats raised: %d with a ball inside, %d without" % [held, free])


# A blade that is told for later, and on the move, is where it was said to be when the ball gets there.
func _told_ahead() -> void:
	var crowd := _crowd(2)
	var found: Danger = null
	for one: Danger in crowd.dangers(2.0, _machine(2) - WAY * 20.0, WAY * PACE):
		if one.id == 0 and one.live_from > 0.3 and not one.velocity.is_zero_approx():
			found = one
			break
	if not t.check("dangers tells a blade on the move before it gets there", found != null):
		crowd.free()
		return
	var steps := int((found.live_until - 0.02) / STEP)
	for i: int in steps - 1:
		crowd.step(STEP, AWAY, Vector3.ZERO)
	var edge := (found.a + found.b) * 0.5 + found.velocity * (steps * STEP)
	# A danger goes at an even pace and the step it stands for does not, so the ball comes well inside the reach.
	crowd.step(STEP, Vector3(edge.x, RADIUS, edge.z) - WAY * 0.4, WAY * PACE)
	var _c := t.check("a blade that dangers tells really cuts", crowd.cuts == 1,
		"live %.2f to %.2f s, cuts %d" % [found.live_from, found.live_until, crowd.cuts])
	crowd.free()
