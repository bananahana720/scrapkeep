extends SceneTree

# A hidden room's front opens for a ball shut in behind it, however slowly it rolls, and still opens
# from outside. Every room with a front on every park:
#   - a ball outside the room (beside it, on its roof, behind it, slow against the front, fast past
#     the corner) leaves it standing and is paid nothing;
#   - a ball lying inside, clear of the front, leaves it standing;
#   - steered at the front it opens it, rolls out, and the loose pieces fly away from it;
#   - the park entered again, a ram from outside opens it, and the pieces fly into the room.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")

const PARKS := 6
const MUST_HOLD := ["brick_infill", "crust_wall", "barred_window", "caisson_plate"]

var _t := T.new("front_inside_test")
var _game
var _src := Intent.Scripted.new()
var _opened_facts := 0


func _initialize() -> void:
	_run.call_deferred()


func _rooms() -> Array:
	var out := []
	for node in _game.find_children("*", "Node3D", true, false):
		if node.has_meta("front_state") and String(node.get_meta("front", "")) != "own" and not node.is_queued_for_deletion():
			out.append(node)
	return out


func _enter(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for n in 10:
		await physics_frame


func _stick(wish: Vector3) -> Vector2:
	var yaw: float = _game.camera.yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var rgt := Vector3(cos(yaw), 0.0, -sin(yaw))
	return Vector2(wish.dot(rgt), wish.dot(fwd)).normalized()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


# The mean depth of the loose pieces in the room's frame; positive is in front of the room.
func _pieces_z(room: Node3D) -> float:
	var rubble := room.get_node_or_null("FrontLoose")
	var sum := 0.0
	var count := 0
	if rubble != null:
		for child in rubble.get_children():
			if not child is MultiMeshInstance3D:
				sum += (child as Node3D).position.z
				count += 1
	return sum / count if count > 0 else INF


func _place(room: Node3D, z: float, velocity: Vector3) -> void:
	var at := room.to_global(Vector3(0.0, 0.0, z))
	var floor_y: float = room.global_position.y - float((room.get_meta("front_state") as Dictionary).get("sink", 0.0))
	at.y = maxf(floor_y, _game.ctx.terrain.height(at.x, at.z)) + Tuning.RADIUS + 0.1
	_game.player.reset_to(at, velocity)


# Holds the stick towards `wish` until the front opens; the fastest the ball went until then.
func _drive(state: Dictionary, wish: Vector3, seconds: float) -> float:
	_game.camera.snap(wish)
	var top := 0.0
	for tick in int(seconds * Engine.physics_ticks_per_second):
		_src.hold = {"move": _stick(wish)}
		await physics_frame
		if bool(state.get("opened", false)):
			break
		top = maxf(top, _game.player.planar_velocity().length())
	_src.hold = {}
	return top


# Balls outside the room, each left to the physics for a while: the front stands and nothing is paid.
func _outside_rows(room: Node3D, name: String) -> void:
	var state: Dictionary = room.get_meta("front_state")
	var sz: Vector3 = state["size"]
	var half := sz.z * 0.5
	var side := sz.x * 0.5 + 1.4
	var back := -absf((state["board_pos"] as Vector3).z) - 1.8
	var roof := sz.y - float(state.get("sink", 0.0)) + 2.0
	var mouth := half + 1.6
	var home: Dictionary = SecretFronts.HOUSINGS.get(String(state.get("housing", "")), {})
	if not home.is_empty():
		side = (home["solid_max"] as Vector3).x + 1.1
		back = (home["solid_min"] as Vector3).z - 1.1
		roof = (home["solid_max"] as Vector3).y + 1.5
		mouth = maxf(mouth, (home["solid_max"] as Vector3).z + 1.1)
	var basis := room.global_basis.orthonormalized()
	# [what, where in the room's frame (y is above the ground), velocity in the room's frame]
	var rows := [
		["along the left side", Vector3(-side, 0.0, -half - 1.0), Vector3(0.0, 0.0, -6.0)],
		["along the right side", Vector3(side, 0.0, -half - 1.0), Vector3(0.0, 0.0, 6.0)],
		["over the roof and lying on it", Vector3(0.0, roof, -half - 1.0), Vector3.ZERO],
		["rolling over the roof", Vector3(0.0, roof, -half - 1.0), Vector3(0.0, 0.0, 8.0)],
		["along the back wall", Vector3(-2.0, 0.0, back), Vector3(6.0, 0.0, 0.0)],
		["slowly against the outer face", Vector3(0.0, 0.0, half + 2.5), Vector3(0.0, 0.0, -7.0)],
		["at 40 m/s past the front's corner", Vector3(sz.x * 0.5 + 5.0, 0.0, mouth), Vector3(-40.0, 0.0, 0.0)],
	]
	_opened_facts = 0
	for row: Array in rows:
		var local: Vector3 = row[1]
		var at := room.to_global(Vector3(local.x, 0.0, local.z))
		var floor_y := maxf(room.global_position.y - float(state.get("sink", 0.0)), _game.ctx.terrain.height(at.x, at.z))
		at.y = floor_y + Tuning.RADIUS + 0.1 if local.y <= 0.0 else room.global_position.y + local.y
		_game.player.reset_to(at, basis * (row[2] as Vector3))
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
		_t.check("%s: stands for a ball %s" % [name, row[0]], not bool(state.get("opened", false)),
			"ball at %s" % room.to_local(_game.player.ball_position()))
		if bool(state.get("opened", false)):
			break
	_t.check("%s: and pays nothing for any of them" % name, _opened_facts == 0 and room.get("done") != true,
		"%d openings" % _opened_facts)


func _from_inside(room: Node3D, name: String) -> void:
	var state: Dictionary = room.get_meta("front_state")
	var half: float = (state["size"] as Vector3).z * 0.5
	var out := _flat(room.global_basis.z)
	_src.hold = {}
	_place(room, -half - 1.9, Vector3.ZERO)
	for tick in Engine.physics_ticks_per_second / 2:
		await physics_frame
	_t.check("%s: stands while the ball lies clear of it inside" % name, not bool(state.get("opened", false)))
	_opened_facts = 0
	var top := await _drive(state, out, 4.0)
	_t.check("%s: opens for a ball steered at it from inside" % name, bool(state.get("opened", false)),
		"fastest %.1f m/s, ball at %s" % [top, room.to_local(_game.player.ball_position())])
	var before := _pieces_z(room)
	for tick in Engine.physics_ticks_per_second * 2:
		_src.hold = {"move": _stick(out)}
		await physics_frame
		if room.to_local(_game.player.ball_position()).z > half + 1.0:
			break
	_src.hold = {}
	_t.check("%s: the ball rolls out" % name, room.to_local(_game.player.ball_position()).z > half,
		"ball at %s" % room.to_local(_game.player.ball_position()))
	var after := _pieces_z(room)
	if after != INF:
		_t.check("%s: the pieces fly out, away from the ball" % name, after > before + 0.2 or after > half + 0.2,
			"depth %.2f then %.2f" % [before, after])
	_t.check("%s: says it opened once at most" % name, _opened_facts <= 1, "%d times" % _opened_facts)


func _from_outside(room: Node3D, name: String) -> void:
	var state: Dictionary = room.get_meta("front_state")
	var half: float = (state["size"] as Vector3).z * 0.5
	var into := _flat(-room.global_basis.z)
	_place(room, half + 8.0, into * 24.0)
	await _drive(state, into, 3.0)
	_t.check("%s: a ram from outside still opens it" % name, bool(state.get("opened", false)))
	var before := _pieces_z(room)
	for tick in Engine.physics_ticks_per_second / 2:
		await physics_frame
	var after := _pieces_z(room)
	if after != INF:
		_t.check("%s: and the pieces fly into the room" % name, after < before - 0.2 or after < -half - 0.2,
			"depth %.2f then %.2f" % [before, after])


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _src
	_game.ctx.events.world_fact.connect(func(fact: String, _at): _opened_facts += 1 if fact == "wall_crumbled" else 0)
	_game.flow.press_start()
	_game.flow.choose_class(0)

	var held := {}
	for stage in range(1, PARKS + 1):
		await _enter(stage)
		var names := []
		for room in _rooms():
			names.append(String(room.name))
		print("front_inside_test: stage %d rooms %s" % [stage, names])
		for name: String in names:
			var room := _named(name)
			if room == null:
				continue
			held[String(room.get_meta("front"))] = true
			await _outside_rows(room, "stage %d %s (%s)" % [stage, name, room.get_meta("front")])
			await _from_inside(room, "stage %d %s (%s)" % [stage, name, room.get_meta("front")])
		# Entered afresh for the other side; two entries, as the same stage twice may keep its state.
		await _enter(stage % PARKS + 1)
		await _enter(stage)
		for name: String in names:
			var room := _named(name)
			if room == null or bool((room.get_meta("front_state") as Dictionary).get("opened", false)):
				continue
			await _from_outside(room, "stage %d %s (%s)" % [stage, name, room.get_meta("front")])
	print("front_inside_test: fronts tried %s" % [held.keys()])
	for id: String in MUST_HOLD:
		_t.check("a room with %s was tried" % id, held.has(id))
	_game.free()
	quit(_t.verdict())


func _named(name: String) -> Node3D:
	for room in _rooms():
		if String(room.name) == name:
			return room
	return null
