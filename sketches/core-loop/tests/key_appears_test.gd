extends SceneTree

# A key hint shows what the key does right now, so it has to come at once: at most 0.1 s after the deed is possible.
# With no key on the screen the hints look only every few steps, which is where this could be lost.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Intent := preload("res://src/movement/intent.gd")

const MOST_S := 0.1
const QUIET_S := 0.7
const ROUNDS := 3
# High over the park: nothing to hook, nothing to grip, whatever is built below.
const CLEAR_M := 150.0

var _t := T.new("key_appears_test")
var _late := T.plant_active("--plant-late-key")
var _wall := StaticBody3D.new()
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The first roll is learned, so its lesson leaves the hints their turn.
	for _i in 20:
		_game.hud.profile.add_use("roll")
	_build_wall()
	for row in Parks.DEFS:
		if row.stage > 1:
			_game.flow.enter_stage(row.stage, Vector3.ZERO, false)
		while not _game.flow.in_play() or not _game.ctx.terrain.is_ready(row.stage):
			await physics_frame
		var at: Vector3 = _game.player.shown_position() + Vector3.UP * CLEAR_M
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			var worst := 0.0
			for i in ROUNDS:
				# A different step of the look every time.
				await _hold(at, roundi(QUIET_S * hz) + i, false)
				_t.eq("%s, %d Hz, round %d: no key while no wall is in reach" % [row.map, hz, i], _game.hud.key_glyphs.shown_verbs(), [])
				worst = maxf(worst, await _until_shown(at, hz))
			_t.check("%s, %d Hz: the key comes within %.1f s" % [row.map, hz, MOST_S], worst <= MOST_S + 0.0001, "%.3f s at the latest" % worst)
	_game.free()
	quit(_t.verdict())


func _build_wall() -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20.0, 20.0, 1.0)
	_wall.add_child(shape)
	_game.add_child(_wall)


# The ball stands still, with the wall beside it or far out of reach.
func _hold(at: Vector3, steps: int, wall_here: bool) -> void:
	_wall.global_position = at + Vector3(0.0, 0.0, 2.5 if wall_here else 400.0)
	for _i in steps:
		_game.player.reset_to(at)
		await physics_frame


# How long the wall is already in reach before the key for it is up.
func _until_shown(at: Vector3, hz: int) -> float:
	for n in hz:
		await _hold(at, 1, true)
		if "interact" in _game.hud.key_glyphs.shown_verbs() and n >= (hz * 0.2 if _late else 0.0):
			return (n + 1) / float(hz)
	return INF
