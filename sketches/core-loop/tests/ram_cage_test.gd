extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RescueSites := preload("res://src/world/rescue_site.gd")

# A hit opens what E opens. On the launch table, at 60, 90 and 120 Hz, a ball set coasting at the
# Dam's cage:
#   touch    under the hit speed it stays locked, sways, and the ball comes back off the bars;
#   hit      it opens in the frame of the contact, the rescue fires once, and the ball keeps
#            its speed: what it loses across the cage is what it loses over open ground.
# Planted faults, each must fail: "plant_deaf" raises the cage's own hit speed out of reach,
# "plant_stop" leaves a second wall where the bars are.
# Every wait is counted in physics frames; none reads the wall clock.

const RATES := [60, 90, 120]
const HIT_MPS := 14.0
const TOUCH_MPS := 4.0
const BALL_Y := 1.05
# Speed the ball may lose across the cage beyond what the same coast loses a step earlier.
const LOSS_MPS := 0.35

var _t := preload("res://tests/support/t.gd").new("ram_cage_test")
var _game
var _rescued: Array = []


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _planar() -> float:
	var v: Vector3 = _game.player.state.velocity
	return Vector2(v.x, v.z).length()


# A fresh Dam with its cage locked.
func _fresh():
	_game.world.rescue.forget()
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(Engine.physics_ticks_per_second)
	return _game.world.rescue.cage("rivet")


# Set the ball `run` metres before the cage on its face's line, rolling at `speed`. Returns the
# planar speed at each tick and the tick the ball came within reach of the bars.
func _roll(cage, speed: float, run: float) -> Dictionary:
	var face: Vector3 = cage.global_basis.z
	var into := Vector3(-face.x, 0.0, -face.z).normalized()
	var start: Vector3 = cage.global_position - into * run
	start.y = _game.ctx.terrain.height(start.x, start.z) + BALL_Y
	_game.camera.snap(into)
	_game.player.reset_to(start, into * speed)
	_game.player.body().global_position = start
	var speeds: Array = []
	var contact := -1
	var least_away := INF
	var back := false
	var swayed := 0.0
	var ticks := int(Engine.physics_ticks_per_second * (run / speed + 0.8))
	for tick in ticks:
		await physics_frame
		var ball: Vector3 = _game.player.ball_position()
		var away: float = (ball - cage.global_position).dot(-into)
		least_away = minf(least_away, away)
		back = back or away > least_away + 0.15
		var shell := cage.find_child("Shell", true, false) as Node3D
		swayed = maxf(swayed, shell.transform.basis.y.angle_to(Vector3.UP))
		speeds.append(_planar())
		if contact < 0 and away <= 2.8:
			contact = tick
	return {"speeds": speeds, "contact": contact, "least_away": least_away, "back": back, "swayed": swayed}


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.rescue_completed.connect(func(quest: String): _rescued.append(quest))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true

	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		var cage = await _fresh()
		if cage == null:
			_t.check("the Dam stands Rivet's cage at %d Hz" % rate, false)
			continue
		if _t.plant_active("plant_deaf"):
			cage.spec["hard"] = 1000.0
		if _t.plant_active("plant_stop"):
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = RescueSites.SOLID_HALF * 2.0
			shape.shape = box
			wall.add_child(shape)
			wall.position = Vector3.UP * RescueSites.SOLID_HALF.y
			cage.add_child(wall)
		_rescued.clear()

		var touch := await _roll(cage, TOUCH_MPS, 6.0)
		_t.check("a touch at %d Hz leaves the cage locked" % rate, not cage.spent and _rescued.is_empty(), "spent %s" % cage.spent)
		_t.check("a touch at %d Hz sways it" % rate, touch.swayed > 0.01, "%.3f rad" % touch.swayed)
		_t.check("a touch at %d Hz comes back off the bars" % rate, touch.back and touch.least_away > 2.3, "nearest %.2f m" % touch.least_away)

		var hit := await _roll(cage, HIT_MPS, 14.0)
		_t.check("a hit at %d Hz opens the cage" % rate, cage.spent and cage.find_child("Wreck", true, false) != null, "spent %s" % cage.spent)
		_t.eq("a hit at %d Hz frees the runner once" % rate, _rescued, ["rivet"])
		var c: int = hit.contact
		if c < 0:
			_t.check("the ball reaches the cage at %d Hz" % rate, false, "nearest %.2f m" % hit.least_away)
			continue
		var span := int(rate * 0.25)
		var before: float = hit.speeds[c - 2]
		var after: float = hit.speeds[c - 2 + span]
		var open_ground: float = maxf(0.0, hit.speeds[maxi(c - 2 - span, 0)] - before)
		_t.check("a hit at %d Hz costs the ball no speed" % rate, before - after <= open_ground + LOSS_MPS,
			"%.2f to %.2f m/s, open ground takes %.2f" % [before, after, open_ground])

	Engine.physics_ticks_per_second = 90
	_game.free()
	quit(_t.verdict())
