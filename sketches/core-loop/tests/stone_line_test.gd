extends SceneTree

# smoke: solo fixed-fps=90 timeout=280s
# Stones climb to the Warden of the Islands, and he drops them between his ropes. After the first cut the ride on the west
# wheel leads through their line and cuts it. The ball rides on as fast as before, no drawn stone is ever where it is. Line
# and stones run down into the cloud in front of the rider, the mountain jerks, and from then on he throws only ropes, with no longer pause than before. A ball
# that passes beside the line cuts nothing. In the whole game, at 60, 90 and 120 Hz.
# PLANT --plant-behind -> [the stones fall where the rider looks]
# PLANT --plant-high -> [the ride cuts the line]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const STAGE := 5
const StoneLine := preload("res://src/world/stone_line.gd")
const Ballast := preload("res://src/combat/island_ballast.gd")
const MOUTH := Vector3(-140, 50, 492)
const UP_THE_WHEEL := Vector3(-85, 14, -17)
const RIDE_S := 14.0
const BESIDE_M := 9.0
# So near and so straight ahead of the ride a falling stone is seen, and so soon after the hit.
const SEEN_M := 60.0
const AHEAD := 0.8
const SEEN_S := 1.6
const MIDDLE := Vector3(0, 0, 520)
const LISTENS_S := 22.0
# The most time that may pass between two threats.
const QUIET_S := 8.0

var t := T.new("stone_line_test")
var _g
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null or _g.hud == null:
		await physics_frame
	_g.ctx.calm = true
	_g.flow.force_warden = true
	_g.player.source = _source
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_source.hold = {}
		_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
		_g.run.set_max_hp(99999.0)
		for i in hz:
			await physics_frame
		var line = _g.world.stone_line
		if T.plant_active("--plant-high"):
			line.position.y = 20.0
		await _climbs(line, hz)
		await _passes_beside(line, hz)
		var with := await _listen(hz)
		t.check("with stones he takes turns, %d Hz" % hz, with.kinds.contains("RSR") and with.quiet <= QUIET_S, "%s, longest pause %.1f s" % [with.kinds, with.quiet])
		await _rides(line, hz)
		if line.feeds():
			continue
		var without := await _listen(hz)
		t.check("without stones he throws only ropes, %d Hz" % hz, without.kinds.length() >= 3 and not without.kinds.contains("S") and without.quiet <= QUIET_S,
			"%s, longest pause %.1f s" % [without.kinds, without.quiet])
		t.eq("line and stones are gone, %d Hz" % hz, line.stones().size(), 0)
	Engine.physics_ticks_per_second = 90
	quit(t.verdict())


func _climbs(line: Node3D, hz: int) -> void:
	var was: Array = line.stones()
	for i in roundi(hz * 0.5):
		await physics_frame
	var up := 0
	for i in was.size():
		up += int(line.stones()[i].y > was[i].y)
	# One may have just reached the rock and started again below.
	t.check("stones climb to him, %d Hz" % hz, was.size() == StoneLine.STONES and up >= was.size() - 1, "%d of %d" % [up, was.size()])


func _passes_beside(line: Node3D, hz: int) -> void:
	_g.player.reset_to(line.crossing() + Vector3(-20, BESIDE_M, 0), Vector3.RIGHT * 40.0)
	for i in hz:
		await physics_frame
	t.check("a ball that passes beside it cuts nothing, %d Hz" % hz, line.feeds())


# After the cut of the rope that the first west ride leads to, the next one leads through the line.
func _rides(line: Node3D, hz: int) -> void:
	var driver = _g.flow.warden.mount_driver
	driver.gone.assign([false, false, true])
	driver.hits = 1
	driver.run_cables(_g.world.contraptions[STAGE])
	_source.hold = {}
	_g.player.reset_to(MOUTH - UP_THE_WHEEL.normalized() * 3.0, UP_THE_WHEEL.normalized() * 24.0)
	var cut_at := -1.0
	var before := 0.0
	var slowest := INF
	var near := INF
	var ahead := 0
	var lean: float = driver.island_tilt_deg
	var jerked := 0.0
	for tick in roundi(RIDE_S * hz):
		if line.feeds():
			before = _g.player.state.velocity.length()
		await physics_frame
		if cut_at < 0.0 and not line.feeds():
			cut_at = float(tick) / hz
		if cut_at >= 0.0 and float(tick) / hz < cut_at + 0.5:
			slowest = minf(slowest, _g.player.state.velocity.length())
		var ball: Vector3 = _g.player.shown_position()
		var way: Vector3 = _g.player.state.velocity.normalized() * (-1.0 if T.plant_active("--plant-behind") else 1.0)
		var seen := false
		for stone: Vector3 in line.stones():
			near = minf(near, stone.distance_to(ball))
			seen = seen or (stone.distance_to(ball) < SEEN_M and ball.direction_to(stone).dot(way) > AHEAD)
		if cut_at >= 0.0 and float(tick) / hz < cut_at + SEEN_S:
			ahead += int(seen)
			jerked = maxf(jerked, absf(driver.island_tilt_deg - lean))
	t.check("the ride cuts the line, %d Hz" % hz, cut_at > 0.0, "after %.1f s" % cut_at)
	t.check("the ball rides on as fast, %d Hz" % hz, slowest >= before * 0.95, "%.1f m/s before, %.1f after" % [before, slowest])
	t.check("the stones fall where the rider looks, %d Hz" % hz, ahead > 0.4 * hz, "%.2f s" % (float(ahead) / hz))
	t.check("the mountain jerks, %d Hz" % hz, jerked > 2.0, "%.1f degrees" % jerked)
	var touch: float = Ballast.RADIUS * StoneLine.STONE_SCALE + _g.player.tuning.RADIUS
	t.check("no stone is where the ball is, %d Hz" % hz, near > touch, "%.1f m, they touch at %.1f" % [near, touch])


# One rope is cut and paid for. The ball rolls round the bowl, and this is what he does, "R" or "S".
func _listen(hz: int) -> Dictionary:
	var driver = _g.flow.warden.mount_driver
	driver.gone.assign([false, false, true])
	driver.hits = 1
	_g.player.reset_to(_g.world.terrain.drop_point(0, 480, 1.2), Vector3.RIGHT * 20.0)
	var ropes: int = driver.plucks
	var stones: int = driver.stones
	var out := {"kinds": "", "quiet": 0.0}
	var last := -1.0
	_source.hold = {"move": Vector2(0, 1)}
	for tick in roundi(LISTENS_S * hz):
		var round_it: Vector3 = (_g.player.shown_position() - MIDDLE).slide(Vector3.UP).normalized().rotated(Vector3.UP, 1.75)
		_g.player.drive_basis = Basis.looking_at(round_it)
		await physics_frame
		if driver.plucks == ropes and driver.stones == stones:
			continue
		out.kinds += "R" if driver.plucks > ropes else "S"
		ropes = driver.plucks
		stones = driver.stones
		var now := float(tick) / hz
		if last >= 0.0:
			out.quiet = maxf(out.quiet, now - last)
		last = now
	_source.hold = {}
	return out
