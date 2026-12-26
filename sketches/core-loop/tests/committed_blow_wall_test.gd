extends SceneTree
# smoke: fixed-fps=90

# A machine that meets a wall square in its way goes round it, but not in the middle of a marked blow: a Rogue's haul
# and the Drop Hammer's charge stay in the lane they have drawn, and end at the wall.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# How far from the machine the ball lies, and the wall in between.
const BALL_AT := 20.0
const WALL_AT := 11.0
const WAIT_S := 20.0
const ASIDE_M := 0.6
# The state in which each draws its lane, and the one in which it runs down it. The Drop Hammer slams first.
const BLOWS := {"rogue_skip": ["wind", "strike"], "miniboss": ["charge_brace", "charge"]}

var _t := T.new("committed_blow_wall_test")
var _game
var _ball := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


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
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_ball = _game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kind: String in BLOWS:
			await _blow(hz, kind)
	_game.free()
	quit(_t.verdict())


func _blow(hz: int, kind: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _frames(hz / 2)
	var terrain = _game.ctx.terrain
	var from := _ball + Vector3.BACK * BALL_AT
	var unit = _game.combat.spawn_enemy(kind, terrain.drop_point(from.x, from.z, 4.0))
	unit.hp = 1000000.0
	var tag := "%d Hz, %s: " % [hz, kind]
	var wall: StaticBody3D = null
	var home := Vector3.ZERO
	var way := Vector3.ZERO
	var farthest := 0.0
	var aside := 0.0
	var struck := 0
	for tick in int(WAIT_S * hz):
		await _frames(1)
		var lane = unit.telegraph()
		if wall == null and lane != null and unit.state_name() == BLOWS[kind][0]:
			home = unit.global_position
			way = Vector3(lane.dir.x, 0.0, lane.dir.z).normalized()
			wall = _wall(home + way * WALL_AT, way)
		if wall != null and unit.state_name() == BLOWS[kind][1]:
			struck += 1
			var gone: Vector3 = unit.global_position - home
			farthest = maxf(farthest, gone.dot(way))
			aside = maxf(aside, absf(gone.dot(way.cross(Vector3.UP))))
		elif struck > 0:
			break
	_t.check(tag + "the blow runs up against the wall", struck > 0 and farthest > 3.0 and farthest < WALL_AT, "%d ticks, %.1f m" % [struck, farthest])
	_t.check(tag + "and stays in its lane", struck > 0 and aside < ASIDE_M, "%.2f m aside" % aside)
	unit.free()
	if wall != null:
		wall.free()


func _wall(at: Vector3, facing: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40.0, 40.0, 1.0)
	body.add_child(shape)
	root.add_child(body)
	body.global_transform = Transform3D(Basis.looking_at(facing), at)
	return body
