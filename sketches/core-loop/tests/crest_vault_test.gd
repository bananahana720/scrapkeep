# smoke: solo (it rides the real ball along the Dam's crest)
extends SceneTree

# The vault at the east end of the Dam's crest rail, in the running game. The striped rail leads up to its front.
# (a) a ball that rides the rail passes beside the vault, both ways: nothing painted leads into concrete. So does one
#     that rides 2 m beside its middle, on its edge, and rolls slowly off it;
# (b) a ball that comes along the crest in front of its door breaks the door, gets in and gets out again.
# `-- hz=60` takes one rate.
# PLANT --plant-on-the-rail -> [(a) 120 Hz, 26 m/s east, 0 m beside the middle: the rail passes the vault]: the vault stands at the rail's own end

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Secrets := preload("res://src/core/secrets.gd")
const T := preload("res://tests/support/t.gd")

const ID := "spillway_dam_vault"
const RATES: Array[int] = [60, 90, 120]
## The middle of the rail, and from where to where it is ridden: past the whole vault.
const RAIL_Z := 655.0
const RIDE_ASIDE: Array[float] = [0.0, 2.0]
const RIDE_X := Vector2(100.0, 172.0)
const SPEEDS: Array[float] = [26.0, 40.0]
## Of the speed the same ride has with no vault there. A coasting ball slows by itself, and the rail's end is a small rise.
const KEEPS_SHARE := 0.95
const DEEP_M := 60.0
const FROM_M := 40.0
## Across the door: its middle and near its two sides.
const DOOR_ASIDE: Array[float] = [-1.5, 0.0, 1.5]
const IN_M := -3.0
const OUT_M := 6.0

var _game: Node
var _source := Intent.Scripted.new()
var _t := T.new("crest_vault_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rates: Array[int] = RATES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			rates = [int(arg.trim_prefix("hz="))]
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		await _enter()
		for speed in SPEEDS:
			for way: float in [1.0, -1.0]:
				for aside in RIDE_ASIDE:
					var kept: float = await _along_the_rail(speed, way, aside)
					_vault().global_position.y -= DEEP_M
					kept /= await _along_the_rail(speed, way, aside)
					_vault().global_position.y += DEEP_M
					_t.check("(a) %d Hz, %.0f m/s %s, %.0f m beside the middle: the rail passes the vault" % [hz, speed, "east" if way > 0.0 else "west", aside],
						kept >= KEEPS_SHARE, "%.0f %% of its speed without the vault" % (kept * 100.0))
		for aside in DOOR_ASIDE:
			await _enter()
			var got := await _through_the_door(26.0, aside)
			_t.check("(b) %d Hz, %+.1f m off the door's middle: in and out again" % [hz, aside], got.x <= IN_M and got.y >= OUT_M,
				"%.1f m inside, then %.1f m in front" % [-got.x, got.y])
	Engine.physics_ticks_per_second = 90
	quit(_t.verdict())


func _vault() -> Node3D:
	for s in _game.world.activities.sites:
		if is_instance_valid(s) and not s.is_queued_for_deletion() and String(s.name).begins_with("Secret_" + ID):
			return s
	return null


func _enter() -> void:
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	if T.plant_active("--plant-on-the-rail"):
		_vault().global_position.z = RAIL_Z
		await physics_frame


## The least share of its speed a ball keeps that rides the rail with no key held.
func _along_the_rail(speed: float, way: float, aside: float) -> float:
	var from := RIDE_X.x if way > 0.0 else RIDE_X.y
	_source.hold = {}
	_game.player.reset_to(_game.ctx.terrain.drop_point(from, RAIL_Z + aside, 1.05), Vector3(way * speed, 0.0, 0.0))
	_game.camera.snap(Vector3(way, 0.0, 0.0))
	var least := 1.0
	for i in int((RIDE_X.y - RIDE_X.x) / speed * Engine.physics_ticks_per_second):
		await physics_frame
		least = minf(least, _game.player.state.velocity.length() / speed)
	return least


## x: how far in front of the door the ball is at its deepest, less than 0 inside. y: how far it then gets out.
func _through_the_door(speed: float, aside: float) -> Vector2:
	var vault := _vault()
	var front := vault.global_basis.z
	var from := vault.global_position + front * FROM_M + vault.global_basis.x * aside
	_source.hold = {}
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05), -front * speed)
	_game.camera.snap(-front)
	var got := Vector2(FROM_M, -FROM_M)
	for part: Array in [[4.0, 1.0], [5.0, -1.0]]:
		_source.hold = {"move": Vector2(0.0, part[1])}
		for i in int(part[0] * Engine.physics_ticks_per_second):
			await physics_frame
			var off: float = (_game.player.ball_position() - vault.global_position).dot(front)
			if part[1] > 0.0:
				got.x = minf(got.x, off)
			else:
				got.y = maxf(got.y, off)
	return got
