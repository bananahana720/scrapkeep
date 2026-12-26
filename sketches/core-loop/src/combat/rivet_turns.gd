extends Node

const ClassDef := preload("res://src/core/class_def.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const MovementTuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Weapons := preload("res://src/combat/weapons.gd")

# Rivet's later turns. They live from the sprint and from rides: on a rail, on a cable, or along the taut line.
# - "own_rail": a straight stretch of sprint leaves a rail where the ball rolled. The last few stay, and a sprint
#   does not run out on them.
# - "burn_road": the way a sprint took burns for a while.
# - "ride_train": on a ride the ball hits every machine beside it, and the end of the ride sends a wave out.
# - "sprint_gears": every machine rammed or broken in a sprint makes it faster and longer, until it ends.
# - "ride_cart": where a ride ends, a cart races on the same way and hits what stands there.
# - "sprint_sides": in a sprint guns fire to the left and to the right by themselves.

const SAMPLE_M := 2.0
const RAIL_GAUGE := 0.42
const RAIL_OVER := 0.10
const TIE_EVERY := 2.4
const CART_LIFT := 0.75
const CART_STEP_UP := 3.0
const CART_DROP := 8.0
const ROAD_LAYER := "rivet_road_%d"

var ctx
var combat
var _way := PackedVector3Array()
var _rails: Array[Dictionary] = []
var _laid := 0
var _road: Array[Dictionary] = []
var _road_from := Vector3.INF
var _pieces := 0
var _burnt := {}
var _flattened := {}
var _was_riding := false
var _sides_rest := 0.0
# The machines hit in this sprint, and whether each has shifted up.
var _met := {}
var _cart := {}


func setup(ctx_ref, combat_ref) -> void:
	name = "RivetTurns"
	ctx = ctx_ref
	combat = combat_ref
	_kit().ride_over.connect(_on_ride_over)
	ctx.player.ran_through.connect(_shift_on)
	ctx.events.enemy_struck.connect(_on_struck)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): reset())
	ctx.events.stage_content_cleared.connect(func(_reason: String): reset())
	ctx.events.player_died.connect(reset)


func reset() -> void:
	_way.clear()
	while not _rails.is_empty():
		_take_up()
	while not _road.is_empty():
		_put_out()
	_road_from = Vector3.INF
	_burnt.clear()
	_flattened.clear()
	_was_riding = false
	_met.clear()
	_end_cart(false)


func rails() -> Array:
	return _rails.map(func(row): return row["rail"])


func road() -> Array:
	return _road.duplicate()


func cart_at() -> Vector3:
	return _cart["at"] if not _cart.is_empty() else Vector3.INF


func step(delta: float) -> void:
	var tree = ctx.player.tree
	var sprint: bool = ctx.player.kit.sprinting
	_step_own_rail(sprint and tree.knob("own_rail"))
	_step_road(delta, sprint and tree.knob("burn_road"))
	_step_train(delta, tree.knob("ride_train"))
	_step_sides(delta, sprint and tree.knob("sprint_sides"))
	_step_gears(sprint and tree.knob("sprint_gears"))
	_step_cart(delta)


func _kit():
	return combat.get_node("RivetKit")


func _force() -> float:
	return combat.damage_mod(Weapons.RAPID_LASER)


func _strike(enemy: Node3D, damage: float, way: Vector3, knock: float) -> void:
	combat.apply_kit_hit(enemy, "runner", damage * _force(), way, {"knock": knock, "source": "special", "impact": "overdrive"})


func _burst(at: Vector3, reach: float, damage: float, knock: float) -> void:
	for enemy in combat.nearest_enemies(at, reach + 2.5, 24):
		if not DamageDoor.dead(enemy) and at.distance_to(enemy.global_position) <= reach + combat.enemy_hull(enemy):
			_strike(enemy, damage, enemy.global_position - at, knock)
	combat.effects.shockwave(at, reach, ClassDef.RIVET_COLOR)


# --- shifting up


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if not ctx.player.kit.sprinting or not ctx.player.tree.knob("sprint_gears"):
		return
	if kind == "ram":
		_shift_on(enemy)
	elif not _met.has(enemy.get_instance_id()):
		_met[enemy.get_instance_id()] = {"body": enemy, "shifted": false}


# Each machine shifts up once, whether it was rammed, run through or shot to pieces.
func _shift_on(enemy: Node3D) -> void:
	if not ctx.player.kit.sprinting:
		return
	var id := enemy.get_instance_id()
	if _met.has(id) and _met[id]["shifted"]:
		return
	_met[id] = {"body": enemy, "shifted": true}
	ctx.player.shift_up()


func _step_gears(on: bool) -> void:
	if not on:
		_met.clear()
		return
	for id: int in _met:
		if not _met[id]["shifted"] and (not is_instance_valid(_met[id]["body"]) or DamageDoor.dead(_met[id]["body"])):
			_met[id]["shifted"] = true
			ctx.player.shift_up()


# --- the rail of one's own


func _step_own_rail(on: bool) -> void:
	if _kit().riding():
		_way.clear()
		if _rails.any(func(row): return row["rail"]["id"] == _kit().ridden_rail()):
			ctx.player.kit.sprint_left = maxf(ctx.player.kit.sprint_left, Weapons.OWN_RAIL_FEED_S)
			ctx.player.keep_chain()
		return
	if not on or not ctx.player.state.grounded:
		_lay()
		return
	var at: Vector3 = ctx.player.ball_position() - Vector3.UP * MovementTuning.RADIUS
	if not _way.is_empty() and _way[-1].distance_to(at) < SAMPLE_M:
		return
	if not _way.is_empty() and not _straight(at):
		var last := _way[-1]
		_lay()
		_way.append(last)
	_way.append(at)
	if _way[0].distance_to(at) >= Weapons.OWN_RAIL_MOST:
		_lay()
		_way.append(at)


func _straight(to: Vector3) -> bool:
	for at in _way:
		if at.distance_to(Geometry3D.get_closest_point_to_segment(at, _way[0], to)) > Weapons.OWN_RAIL_OFF:
			return false
	return true


func _lay() -> void:
	var way := _way
	_way = PackedVector3Array()
	if way.size() < 2 or way[0].distance_to(way[-1]) < Weapons.OWN_RAIL_LEAST:
		return
	_laid += 1
	var rail := {"id": "own_rail_%d" % _laid, "kind": "rail", "from": way[0], "to": way[-1], "floor": 18.0, "width": 2.5,
		"half": Vector2(RAIL_GAUGE, 0.0)}
	_rails.append({"rail": rail, "view": _rail_view(way[0], way[-1])})
	_kit().lay_rail(rail)
	combat.effects.beam(way[0], way[-1], ClassDef.RIVET_COLOR, 0.4)
	if _rails.size() > Weapons.OWN_RAILS:
		_take_up()


func _take_up() -> void:
	var row: Dictionary = _rails.pop_front()
	_kit().lift_rail(row["rail"]["id"])
	row["view"].queue_free()


func _rail_view(from: Vector3, to: Vector3) -> Node3D:
	var view := Node3D.new()
	add_child(view)
	var length := from.distance_to(to)
	view.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), (from + to) * 0.5 + Vector3.UP * RAIL_OVER)
	var steel := PropMeshes.weathered_material(ClassDef.RIVET_COLOR, 0.35, 0.6, 0.7, "rivet_own_rail", false)
	for side in [-1.0, 1.0]:
		_part(view, Vector3(0.12, 0.12, length), Vector3(side * RAIL_GAUGE, 0.0, 0.0), steel)
	var ties := MultiMesh.new()
	ties.transform_format = MultiMesh.TRANSFORM_3D
	ties.mesh = PropMeshes.bevel_prop_box(Vector3(1.4, 0.08, 0.26))
	ties.instance_count = maxi(2, int(length / TIE_EVERY))
	for i in ties.instance_count:
		ties.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.08, lerpf(-0.5, 0.5, (i + 0.5) / ties.instance_count) * length)))
	var field := MultiMeshInstance3D.new()
	field.multimesh = ties
	field.material_override = PropMeshes.weathered_material(Palette.CHARCOAL, 0.7, 0.3)
	view.add_child(field)
	return view


func _part(parent: Node3D, size: Vector3, at: Vector3, stuff: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = PropMeshes.bevel_prop_box(size)
	part.material_override = stuff
	part.position = at
	parent.add_child(part)
	return part


# --- the road that burns


func _step_road(delta: float, on: bool) -> void:
	var now: float = combat.sim_clock()
	while not _road.is_empty() and now >= float(_road[0]["until"]):
		_put_out()
	if on:
		ctx.player.kit.sprint_left -= Weapons.ROAD_DRAIN * delta
	if not on or not ctx.player.state.grounded:
		_road_from = Vector3.INF
	else:
		var at: Vector3 = combat.floor_at(ctx.player.ball_position())
		if _road_from == Vector3.INF:
			_road_from = at
		elif _road_from.distance_to(at) >= Weapons.ROAD_PIECE:
			_set_alight(_road_from, at, now + Weapons.ROAD_S)
			_road_from = at
	if _road.is_empty():
		_burnt.clear()
		return
	for piece in _road:
		var a := Vector2(piece["from"].x, piece["from"].z)
		var b := Vector2(piece["to"].x, piece["to"].z)
		var middle: Vector3 = (piece["from"] + piece["to"]) * 0.5
		for enemy in combat.nearest_enemies(middle, a.distance_to(b) * 0.5 + Weapons.ROAD_HALF + 3.0, 16):
			var id: int = enemy.get_instance_id()
			var spot := Vector2(enemy.global_position.x, enemy.global_position.z)
			if DamageDoor.dead(enemy) or now < float(_burnt.get(id, -INF)) \
					or spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, a, b)) > Weapons.ROAD_HALF + combat.enemy_hull(enemy):
				continue
			_burnt[id] = now + Weapons.ROAD_TICK
			_strike(enemy, Weapons.ROAD_DAMAGE, Vector3.UP, 0.0)
			combat.effects.spark(enemy.global_position, Palette.AMBER)


func _set_alight(from: Vector3, to: Vector3, until: float) -> void:
	_pieces += 1
	var layer := ROAD_LAYER % _pieces
	_road.append({"from": from, "to": to, "until": until, "layer": layer})
	ctx.player.indicator.set_shape(layer, ctx.player.my_strike({"kind": "line", "from": from, "to": to, "width": Weapons.ROAD_HALF * 2.0}))


func _put_out() -> void:
	ctx.player.indicator.clear(_road.pop_front()["layer"])


# --- the train


func _step_train(delta: float, on: bool) -> void:
	var riding: bool = on and _kit().riding()
	if on and not riding and ctx.player.kit.sprinting:
		ctx.player.kit.sprint_left -= Weapons.TRAIN_DRAIN * delta
	if not riding:
		_flattened.clear()
		return
	var ball: Vector3 = ctx.player.ball_position()
	var way: Vector3 = ctx.player.planar_velocity().normalized()
	for enemy in combat.nearest_enemies(ball, Weapons.TRAIN_REACH + 3.0, 16):
		var off: Vector3 = enemy.global_position - ball
		if DamageDoor.dead(enemy) or _flattened.has(enemy.get_instance_id()) or off.length() > Weapons.TRAIN_REACH + combat.enemy_hull(enemy):
			continue
		_flattened[enemy.get_instance_id()] = true
		var side := off - way * off.dot(way)
		_strike(enemy, Weapons.TRAIN_DAMAGE, side if side.length() > 0.3 else way, Weapons.TRAIN_KNOCK)
		combat.effects.bow_wave(enemy.global_position, way if way != Vector3.ZERO else combat.flat_aim(), Weapons.RAM_WAVE, ClassDef.RIVET_COLOR, Palette.LEDGER_CREAM)
		ctx.player.keep_chain()


func _on_ride_over(at: Vector3, way: Vector3, speed: float, seconds: float) -> void:
	if ctx.player.tree.knob("ride_train") and seconds >= Weapons.CART_RIDE_S:
		_burst(at, Weapons.TRAIN_WAVE, Weapons.TRAIN_WAVE_DAMAGE, Weapons.TRAIN_KNOCK)
	if ctx.player.tree.knob("ride_cart") and seconds >= Weapons.CART_RIDE_S:
		_send_cart(at, way, speed)


# --- the guns to both sides


func _step_sides(delta: float, on: bool) -> void:
	_sides_rest = maxf(0.0, _sides_rest - delta)
	if not on:
		return
	ctx.player.kit.sprint_left -= Weapons.SIDES_DRAIN * delta
	if _sides_rest > 0.0:
		return
	var ball: Vector3 = ctx.player.ball_position()
	var way: Vector3 = ctx.player.planar_velocity()
	way = way.normalized() if way.length() > 1.0 else combat.flat_aim()
	var right := way.cross(Vector3.UP)
	var fired := {}
	for enemy in combat.nearest_enemies(ball, Weapons.SIDES_REACH, 12):
		var side := signf((enemy.global_position - ball).dot(right))
		if DamageDoor.dead(enemy) or fired.has(side) or _behind_wall(ball, enemy.global_position):
			continue
		fired[side] = true
		combat.effects.bolt(ball + right * side * 1.1, enemy.global_position, ClassDef.RIVET_COLOR, 0.2)
		_strike(enemy, Weapons.SIDES_DAMAGE, enemy.global_position - ball, 0.0)
	if not fired.is_empty():
		_sides_rest = Weapons.SIDES_EVERY


func _behind_wall(from: Vector3, to: Vector3) -> bool:
	return not _ray(from, to).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Hitscan.WORLD))


# --- the cart


func _send_cart(at: Vector3, way: Vector3, speed: float) -> void:
	_end_cart(false)
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() < 0.01:
		return
	_cart = {"at": combat.floor_at(at) + Vector3.UP * CART_LIFT, "way": flat.normalized(), "speed": maxf(Weapons.CART_LEAST, speed + Weapons.CART_FASTER),
		"left": Weapons.CART_WAY, "struck": {}, "view": _cart_view()}
	_place_cart()


func _step_cart(delta: float) -> void:
	if _cart.is_empty():
		return
	var from: Vector3 = _cart["at"]
	var way: Vector3 = _cart["way"]
	var gone: float = minf(float(_cart["speed"]) * delta, float(_cart["left"]))
	_cart["left"] -= gone
	var to := from + way * gone
	var floor_y: float = combat.floor_at(to + Vector3.UP * CART_STEP_UP).y + CART_LIFT
	if float(_cart["left"]) <= 0.0 or absf(floor_y - from.y) > CART_DROP or _behind_wall(from + Vector3.UP * 0.6, to + way + Vector3.UP * 0.6):
		_end_cart(true)
		return
	to.y = floor_y
	_cart["at"] = to
	_place_cart()
	for enemy in combat.nearest_enemies(to, Weapons.CART_REACH + 3.0, 12):
		if DamageDoor.dead(enemy) or _cart["struck"].has(enemy.get_instance_id()) or to.distance_to(enemy.global_position) > Weapons.CART_REACH + combat.enemy_hull(enemy):
			continue
		_cart["struck"][enemy.get_instance_id()] = true
		_strike(enemy, Weapons.CART_DAMAGE, way, Weapons.CART_KNOCK)
		combat.effects.bow_wave(enemy.global_position, way, Weapons.RAM_WAVE, ClassDef.RIVET_COLOR, Palette.LEDGER_CREAM)
		ctx.player.keep_chain()


func _end_cart(burst: bool) -> void:
	if _cart.is_empty():
		return
	var at: Vector3 = _cart["at"]
	_cart["view"].queue_free()
	_cart = {}
	if burst:
		_burst(at, Weapons.CART_BURST, Weapons.TRAIN_WAVE_DAMAGE, Weapons.CART_KNOCK)


func _place_cart() -> void:
	_cart["view"].global_transform = Transform3D(Basis.looking_at(_cart["way"], Vector3.UP), _cart["at"])


# A mine cart with a ram plate on its nose, about as broad as the ball.
func _cart_view() -> Node3D:
	var view := Node3D.new()
	add_child(view)
	var body := PropMeshes.weathered_material(ClassDef.RIVET_COLOR, 0.5, 0.5, 0.5, "rivet_cart", false)
	var dark := PropMeshes.weathered_material(Palette.CHARCOAL, 0.6, 0.5)
	_part(view, Vector3(1.7, 1.0, 2.4), Vector3(0.0, 0.35, 0.0), body)
	_part(view, Vector3(1.4, 0.2, 2.1), Vector3(0.0, 0.88, 0.0), dark)
	_part(view, Vector3(2.0, 0.9, 0.25), Vector3(0.0, 0.2, -1.4), PropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.5, 0.4))
	for x in [-0.8, 0.8]:
		for z in [-0.75, 0.75]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.38
			wheel.bottom_radius = 0.38
			wheel.height = 0.2
			wheel.radial_segments = 14
			var part := MeshInstance3D.new()
			part.mesh = wheel
			part.material_override = dark
			part.position = Vector3(x, -0.35, z)
			part.rotation.z = PI * 0.5
			view.add_child(part)
	return view
