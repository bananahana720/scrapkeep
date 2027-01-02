extends SceneTree
# smoke: fixed-fps=90

# Machines stop at the rim of a sky deck, but a bridge that climbs from it is a way on: a pack goes up it to the ball,
# on a gentle bridge as on a steep one.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 5
const DECK := Vector2(60.0, -60.0)
const RATES := [60, 90, 120]
const CLIMBS := [10.0, 32.0]
const LONG := 14.0
const PACK := 4
const WAIT_S := 12.0

var _t := T.new("bridge_climb_test")
var _game
var _ball := Vector3.ZERO
var _sky := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


func _over_deck(at: Vector2) -> bool:
	return _game.ctx.terrain.height(at.x, at.y) >= _sky


# Nothing solid from above the decks down to the net.
func _open_sky(at: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 220.0, at.y), Vector3(at.x, _sky, at.y), 1)
	return root.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# A rim with open sky on both sides of the way out, as long as the bridge and its landing.
func _find_rim() -> Dictionary:
	for turn in 48:
		var way := Vector2.from_angle(TAU * turn / 48.0)
		for step in range(2, 120):
			if _over_deck(DECK + way * step * 2.0):
				continue
			var rim := DECK + way * (step - 1) * 2.0
			var clear := true
			for out in range(4, int(LONG) + 16, 3):
				for side in [-7.0, 0.0, 7.0]:
					clear = clear and _open_sky(rim + way * out + way.orthogonal() * side)
			if clear:
				return {"rim": rim, "way": way}
			break
	return {}


func _slab(at: Transform3D, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_transform = at
	return body


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_ball = _game.ctx.terrain.drop_point(DECK.x, DECK.y, 1.05)
	await _frames(60)
	_sky = _game.ctx.terrain.map().sky_below()
	var place := _find_rim()
	_t.check("the deck has a rim over open sky", not place.is_empty(), str(place))
	if not place.is_empty():
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			for climb: float in CLIMBS:
				await _cross(hz, climb, place.rim, place.way)
	_game.free()
	quit(_t.verdict())


func _cross(hz: int, climb: float, rim: Vector2, way: Vector2) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var land = _game.ctx.terrain
	var out := Vector3(way.x, 0.0, way.y)
	var up := deg_to_rad(climb)
	var foot := Vector3(rim.x, land.height(rim.x, rim.y), rim.y) - out * 2.0
	var along := out * cos(up) + Vector3.UP * sin(up)
	var tilt := Basis.looking_at(along)
	var ramp := _slab(Transform3D(tilt, foot + along * LONG * 0.5 - tilt.y * 0.5), Vector3(10.0, 1.0, LONG))
	var top := foot + along * LONG
	var landing := _slab(Transform3D(Basis.looking_at(out), top + out * 7.0 + Vector3.DOWN * 0.5), Vector3(14.0, 1.0, 14.4))
	_ball = top + out * 7.0 + Vector3.UP * 1.05
	var pack := []
	for i in PACK:
		var stand := rim - way * (8.0 + 3.0 * (i / 2)) + way.orthogonal() * (3.0 * (i % 2) - 1.5)
		var unit = _game.combat.spawn_enemy("chaser", land.drop_point(stand.x, stand.y, 1.8))
		unit.hp = 1000000.0
		pack.append(unit)
	var over := {}
	for tick in int(WAIT_S * hz):
		await _frames(1)
		for i in PACK:
			if is_instance_valid(pack[i]) and not pack[i].is_dead() and (pack[i].global_position - top).dot(out) > 0.0:
				over[i] = true
		if over.size() == PACK:
			break
	_t.eq("%d Hz: the pack goes up a bridge of %.0f degrees" % [hz, climb], over.size(), PACK)
	for unit in pack:
		if is_instance_valid(unit):
			unit.free()
	ramp.free()
	landing.free()
