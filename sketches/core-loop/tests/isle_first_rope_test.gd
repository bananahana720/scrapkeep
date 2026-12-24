# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# The foot of the first rope stands in the cloud, 26 m under the bowl. The rope that whips from there meets the ball in the
# bowl all the same, and a ball that jumps it goes free. Real balls on the real ground, with the fight's own mark.
# PLANT --plant-cliff -> [a ball in the lane is struck (ball 1 at 60 Hz)]: the mark ends at the cliff under the bowl
# PLANT --plant-no-jump -> [a ball that jumps goes free (ball 1 at 60 Hz)]
const T := preload("res://tests/support/t.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const JUMP_S := 0.4
# Where bots were when this rope was thrown at them, and how fast. The last one stands.
const BALLS := [
	[Vector2(-62.4, 513.0), Vector2(-15.5, -4.0)],
	[Vector2(-45.1, 537.4), Vector2(-16.6, -1.9)],
	[Vector2(-50.3, 529.2), Vector2(-12.4, -5.0)],
	[Vector2(0.0, 450.0), Vector2(0.0, 24.0)],
	[Vector2(0.0, 520.0), Vector2.ZERO],
]

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

var t := T.new("isle_first_rope_test")
var _world: Node3D
var _land
var _player: PlayerBall


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	physics_interpolation = false
	_land = Terrain.new(Park.new())
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	_land.build(_world)
	_land.use(1)
	while not _land.is_ready(1) or not _land.rows_ready(1):
		await physics_frame
	_land.finish_scatter(1)
	var events := GameEvents.new()
	_world.add_child(events)
	_player = PlayerBall.new()
	_world.add_child(_player)
	_player.source = Intent.Scripted.new()
	_player.setup(Tuning.new(), events, _land.spawn_point(1))
	_player.set_process(false)
	var foot: Vector3 = Islands.FEET[0]
	t.check("the first foot is far below the bowl", _land.height(foot.x, foot.z) < _land.height(0.0, 520.0) - 10.0,
			"%.1f and %.1f" % [_land.height(foot.x, foot.z), _land.height(0.0, 520.0)])
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for k in BALLS.size():
			t.check("a ball in the lane is struck (ball %d at %d Hz)" % [k + 1, hz], await _struck(BALLS[k], hz, false))
			t.check("a ball that jumps goes free (ball %d at %d Hz)" % [k + 1, hz], not await _struck(BALLS[k], hz, true))
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _struck(ball: Array, hz: int, jumps: bool) -> bool:
	var at := Vector3(ball[0].x, 0.0, ball[0].y)
	at.y = _land.height(at.x, at.z) + Tuning.RADIUS * 1.05
	var v := Vector3(ball[1].x, 0.0, ball[1].y)
	_player.source.hold = {"move": Vector2(0, 1)} if v.length() > 1.0 else {}
	_player.drive_basis = Basis.looking_at(v if v.length() > 1.0 else Vector3.BACK)
	_player.reset_to(at, v)
	await physics_frame
	var mark := Islands.whip_mark(_world, _land, 0, _player.shown_position(), _player.state.velocity)
	if T.plant_active("--plant-cliff"):
		mark.tall = false
	for tick in ceili(Islands.PLUCK_WARN * hz):
		if jumps and tick == roundi(JUMP_S * hz) and not T.plant_active("--plant-no-jump"):
			_player.source.press = {"jump_pressed": true}
			_player.source.hold = _player.source.hold.merged({"jump_held": true})
		await physics_frame
	var met: bool = mark.contains(_player.shown_position())
	mark.free()
	return met
