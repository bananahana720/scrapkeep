extends SceneTree
# guards: src/combat/plated_brute.gd _fling_plate
# guards: src/combat/plated_brute.gd _struck_spot
# guards: src/combat/brute_mask.gd _leg
# guards: src/presentation/enemy_clips.gd _roll_hulk

# The armoured brute once its armour is off: the armour leaves in the shape it was struck in and keeps it and its size,
# the pot stays joined to its boots in every pose of its slam, and a hit does not turn its feet white. The last blow knocks it over in front of the lens.
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")
# In the body's own measure: the pot is 1.4 wide.
const APART := 0.1
const ASIDE := 0.3

var _game: Game
var _t := T.new("bare_brute_test")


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
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	await _armour_lies_down()
	await _armour_keeps_its_shape()
	await _stands_on_its_boots()
	await _feet_stay_dark()
	# Headless seats no moving rig by itself.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	await _goes_down_at_once()
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _brute(away := 12.0) -> Node3D:
	var at: Vector3 = _game.player.shown_position() + Vector3(away, 0.0, 0.0)
	var enemy: Node3D = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))
	enemy.set("hp", 100000.0)
	return enemy


func _phase(enemy: Node3D) -> int:
	return int(enemy.get("phase"))


# Every point of a skinned mesh, in the world, as its joints hold it now.
func _drawn(view: MeshInstance3D) -> PackedVector3Array:
	var rig := view.get_node_or_null(view.skeleton) as Skeleton3D if not view.skeleton.is_empty() else null
	var out := PackedVector3Array()
	for surface in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var poses: Array[Transform3D] = []
		for bind in view.skin.get_bind_count() if rig != null else 0:
			var bone := view.skin.get_bind_bone(bind)
			if bone < 0:
				bone = rig.find_bone(view.skin.get_bind_name(bind))
			poses.append(rig.get_bone_global_pose(bone) * view.skin.get_bind_pose(bind))
		for i in points.size():
			var at := points[i] if poses.is_empty() else Vector3.ZERO
			for slot in range(i * 4, i * 4 + 4):
				if not poses.is_empty() and weights[slot] > 0.0:
					at += poses[binds[slot]] * points[i] * weights[slot]
			out.append(view.global_transform * at)
	return out


# How far its points are from its own middle: the same as long as nothing of it bends or shrinks.
static func _spread(points: PackedVector3Array) -> PackedFloat32Array:
	var middle := Vector3.ZERO
	for point in points:
		middle += point / points.size()
	var out := PackedFloat32Array()
	for point in points:
		out.append(point.distance_to(middle))
	return out


static func _most_changed(from: PackedFloat32Array, to: PackedFloat32Array) -> float:
	var most := 0.0
	for i in from.size():
		most = maxf(most, absf(from[i] - to[i]))
	return most


# Torn off anywhere in the slam, the armour comes to rest low and on a side that holds up its middle.
func _armour_lies_down() -> void:
	for share: float in [0.0, 0.6, 0.8, 0.95]:
		var enemy := _brute()
		await _frames(60)
		enemy.call("trigger_affix_warn", Vector3.LEFT * 4.0)
		await _frames(ceili(float(enemy.get("warn_seconds")) * share * Engine.physics_ticks_per_second))
		enemy.call("strip_outer_plate")
		var flung := root.find_child("FlungBrutePlate*", true, false) as Node3D
		var shard := flung.find_child("PlateShard", true, false) as MeshInstance3D
		var was := Transform3D.IDENTITY
		var still := 0
		var ticks := 0
		while still < 6 and ticks < 3 * Engine.physics_ticks_per_second:
			await physics_frame
			ticks += 1
			still = still + 1 if shard.global_transform.is_equal_approx(was) else 0
			was = shard.global_transform
		var points := _drawn(shard)
		var low := INF
		var high := -INF
		for point in points:
			low = minf(low, point.y)
			high = maxf(high, point.y)
		var foothold := PackedVector2Array()
		for point in points:
			if point.y < low + 0.05:
				foothold.append(Vector2(point.x, point.z))
		var middle := _middle(points)
		var held := Geometry2D.is_point_in_polygon(Vector2(middle.x, middle.z), Geometry2D.convex_hull(foothold))
		_t.check("torn off at %.0f %% of the warning, the armour lies low" % (share * 100.0), still >= 6 and high - low <= 3.2, "%.2f m high after %d ticks" % [high - low, ticks])
		_t.check("torn off at %.0f %%, its middle is over its foothold" % (share * 100.0), held, "%d points down" % foothold.size())
		flung.free()
		enemy.free()


# Struck with its arms up.
func _armour_keeps_its_shape() -> void:
	var enemy := _brute()
	await _frames(60)
	enemy.call("trigger_affix_warn", Vector3.LEFT * 4.0)
	await _frames(ceili(float(enemy.get("warn_seconds")) * 0.8 * Engine.physics_ticks_per_second))
	var plate := enemy.get_node("ReactionPivot/BrutePlates") as MeshInstance3D
	var worn := _spread(_drawn(plate))
	enemy.call("strip_outer_plate")
	var flung := root.find_child("FlungBrutePlate*", true, false) as Node3D
	if not _t.check("the armour comes off", flung != null):
		return
	var shard := flung.find_child("PlateShard", true, false) as MeshInstance3D
	_t.check("it leaves in the shape it was struck in", _most_changed(worn, _spread(_drawn(shard))) < 0.01,
		"%.2f m at the most" % _most_changed(worn, _spread(_drawn(shard))))
	var changed := 0.0
	var ticks := 0
	var top := INF
	while is_instance_valid(flung) and not flung.is_queued_for_deletion() and ticks < 1200:
		await physics_frame
		ticks += 1
		if not is_instance_valid(flung) or flung.is_queued_for_deletion():
			break
		if ticks % 9 == 0:
			changed = maxf(changed, _most_changed(worn, _spread(_drawn(shard))))
			top = -INF
			for point in _drawn(shard):
				top = maxf(top, point.y - float(_game.ctx.terrain.height(point.x, point.z)))
	_t.check("and keeps it and its size until it is gone", changed < 0.02, "%.2f m at the most in %d ticks" % [changed, ticks])
	_t.check("it goes down into the ground and does not vanish on it", top < 1.0, "its top was %.2f m over it" % top)
	enemy.free()


func _bones_points(view: MeshInstance3D, wanted: Array[int], below := INF) -> PackedVector3Array:
	var drawn := _drawn(view)
	var out := PackedVector3Array()
	var at := 0
	for surface in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface)
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			for slot in range(i * 4, i * 4 + 4):
				if weights[slot] > 0.5 and binds[slot] in wanted and points[i].y < below:
					out.append(view.global_transform.affine_inverse() * drawn[at + i])
		at += points.size()
	return out


static func _middle(points: PackedVector3Array) -> Vector3:
	var out := Vector3.ZERO
	for point in points:
		out += point / points.size()
	return out


func _stands_on_its_boots() -> void:
	var enemy := _brute()
	enemy.call("strip_outer_plate")
	var body := enemy.get_node("ReactionPivot/BruteBody") as MeshInstance3D
	var bare := enemy.get_node("ReactionPivot/BruteEars") as MeshInstance3D
	_t.check("the bare body is shown", bare.is_visible_in_tree())
	await _frames(60)
	var calm := _phase(enemy)
	enemy.call("trigger_affix_warn", Vector3.LEFT * 4.0)
	var apart := 0.0
	var aside := 0.0
	var phases := {}
	var back := 0
	# From the warning to well after the blow.
	while back < 60:
		await _frames(3)
		phases[_phase(enemy)] = true
		back = back + 3 if _phase(enemy) == calm else 0
		for boot: int in [4, 5]:
			var foot := _middle(_bones_points(body, [boot]))
			var pot := _middle(_bones_points(body, [1], -0.5))
			var leg := _bones_points(bare, [boot])
			var hip := _bones_points(bare, [1], 0.0)
			# The leg begins in the boot and ends in the pot.
			apart = maxf(apart, INF if leg.is_empty() or hip.is_empty() else Vector2(_middle(leg).x - foot.x, _middle(leg).z - foot.z).length())
			if not hip.is_empty():
				apart = maxf(apart, _middle(hip).distance_to(pot) - 0.6)
			aside = maxf(aside, pot.z - foot.z)
	_t.check("it did slam", phases.size() > 2, str(phases.keys()))
	_t.check("a leg joins the pot to each boot in every pose of the slam", apart < APART, "%.2f off" % apart)
	_t.check("the pot never slides forward off its boots", aside < ASIDE, "%.2f in front of them" % aside)
	enemy.free()


func _feet_stay_dark() -> void:
	for stripped: bool in [false, true]:
		var enemy := _brute(4.0)
		if stripped:
			enemy.call("strip_outer_plate")
		await _frames(60)
		# A ball on the ground strikes it at the height of its boots.
		_game.ctx.spawner.strike(enemy, "ram", 9.0)
		var spot: Vector3 = enemy.call("cream_spot")
		var wide: float = enemy.call("hit_cream_reach")
		var body := enemy.get_node("ReactionPivot/BruteBody") as MeshInstance3D
		var near := INF
		for point in _bones_points(body, [4, 5]):
			near = minf(near, (body.global_transform * point).distance_to(spot))
		var who := "bare" if stripped else "armoured"
		_t.check("a hit marks the %s brute" % who, float(enemy.call("crowd_flash")) > 0.0 and wide > 0.3 * float(enemy.get("half_height")), "%.2f m wide" % wide)
		_t.check("and leaves the feet of the %s one dark" % who, near > wide * 0.98, "the nearest is %.2f m off, the cream reaches %.2f" % [near, wide])
		enemy.free()


# At speed the ball is past it a quarter of a second after the blow. Beaten, it has to be seen going down before that,
# away from the ball's road.
func _goes_down_at_once() -> void:
	var road := Vector3.BACK
	for side: float in [1.0, -1.0]:
		var home: Vector3 = _game.player.shown_position()
		var spot: Vector3 = _game.ctx.terrain.drop_point(home.x + 0.6 * side, home.z + 3.4, 1.5)
		var enemy: Node3D = _game.combat.spawn_enemy("plated_brute", spot)
		enemy.call("strip_outer_plate")
		await _frames(60)
		var body := enemy.get_node("ReactionPivot") as Node3D
		_game.player.reset_to(home, road * 28.0)
		enemy.call("take_damage", 99999.0)
		_game.combat.bowl_hulk(enemy, road, 28.0)
		await _frames(ceili(0.22 * Engine.physics_ticks_per_second))
		var up := body.global_basis.y.normalized()
		var tipped := rad_to_deg(up.angle_to(Vector3.UP))
		var where := "on the %s of the road" % ("left" if side > 0.0 else "right")
		_t.check("struck %s it is seen going down" % where, tipped > 30.0, "%.0f degrees after 0.22 s" % tipped)
		_t.check("and falls out of the ball's road %s" % where, up.x * side > 0.2, "its top is %.2f to that side" % (up.x * side))
		await _frames(ceili(0.8 * Engine.physics_ticks_per_second))
		up = body.global_basis.y.normalized()
		_t.check("struck %s it lies flat within a second" % where, up.y < 0.4, "%.0f degrees" % rad_to_deg(up.angle_to(Vector3.UP)))
		_game.player.reset_to(home)
		await _frames(30)
