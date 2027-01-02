extends SceneTree
# smoke: timeout=360s
# guards: src/combat/off_shift.gd _weigh _lie

# A beaten heavy machine can be told from a living one by its shape alone: one
# side gives way, it lies on the ground, something hangs from it, nothing on it
# is lit, and it keeps its shadow. The same for every kind that stays.
# Rammed right before the lens, where it is hidden, each of them is drawn again.
# PLANT --plant=lists -> [and all of its body is drawn] (only what the machine still lists is given back).
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Roster := preload("res://src/combat/roster.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const NearLensWreck := preload("res://tests/near_lens_wreck_test.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const Augments := preload("res://src/movement/augments.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const TICK_RATES := [60, 90, 120]
const DOWN_S := 0.85
const REST_S := 3.6
# It touches the ground over this much of its own width at least.
const RESTS_M := 0.7
const TOUCHES_M := 0.05
# What touches the ground stands round the middle of the body, or no farther from under it than this.
const CARRIED_M := 0.15
# The middle of one that fell flat is no higher than this. On top of what it carries it would stand, not lie.
const LOW_M := 1.6
# What it stood on while it was upright: this much of it from below. None of that hangs higher than HANGS_M.
const SOLES_M := 0.3
const HANGS_M := 0.7
# Made to dig in: these may go deeper than the rest. They hold no machine up, but they keep it from tipping over.
const DIGS_IN := ["Flukes"]
# The way down into the channel.
const SLOPE := Vector2(128.0, -430.0)

var game
var ball: Vector3
var t := T.new("wreck_pose_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(0.1)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(1.0)
	ball = game.player.shown_position()
	var heavy: Array = Roster.ROWS.keys().filter(func(kind: String) -> bool: return OffShift.manner_of(kind) != "")
	t.check("there are heavy machines to look at", heavy.size() >= 8, str(heavy))
	# For a quick look: -- --kinds=a,b
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kinds="):
			heavy = Array(arg.trim_prefix("--kinds=").split(","))
	for kind: String in heavy:
		await _goes_down(kind)
	for kind: String in heavy:
		await _drawn_again(kind)
	for kind: String in heavy:
		if OffShift.manner_of(kind) == "grounded":
			await _lies_on_both_sides(kind)
	await _same_at_every_rate()
	await _boom_comes_down()
	await _nearest_cast_shadows()
	await _on_a_slope()
	EnemyClips.headless = false
	EnemyMotion.headless_idle = false
	quit(t.verdict())


# Which side it falls on depends on where the blow came from, and each side has a shape of its own. It turns to
# the ball, so the ball comes round it faster than it can turn.
func _lies_on_both_sides(kind: String) -> void:
	var sides := {}
	for from: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if sides.size() == 2:
			break
		OffShift.clear(self)
		await _frames(0.05)
		var body := await _beat(kind, Vector3(12.0, 0.0, 0.0), from * 12.0)
		if body == null:
			continue
		await _frames(REST_S)
		if sides.has(body.fell_on_face()):
			continue
		sides[body.fell_on_face()] = true
		_rests(body, "%s on its %s" % [kind, "face" if body.fell_on_face() else "back"])
	t.eq("%s was seen on both sides" % kind, sides.size(), 2)


func _beat(kind: String, off := Vector3(12.0, 0.0, 0.0), blow_from := Vector3.ZERO) -> Node3D:
	var before := OffShift.standing(self)
	game.player.reset_to(ball)
	var enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + off.x, ball.z + off.z, 1.5))
	await _frames(0.9)
	if blow_from != Vector3.ZERO:
		game.player.reset_to(enemy.global_position + blow_from)
		await physics_frame
		await physics_frame
	enemy.take_damage(enemy.hp + 99999.0)
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		for node in OffShift.standing(self):
			if not before.has(node):
				return node
	return null


# near_lens_wreck_test.gd moves the models by itself. Here the machine goes the way it goes in the game: it is freed by the
# blow, and off_shift.gd has taken its model over by then.
func _drawn_again(kind: String) -> void:
	OffShift.clear(self)
	await _frames(0.05)
	var before = game.combat.near_lens
	var lens := NearLensWreck.Watch.new()
	before.clear()
	game.combat.near_lens = lens
	game.player.reset_to(ball)
	var enemy = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(ball.x + 12.0, ball.z, 1.5))
	lens.near_at = Vector2(200.0, 201.0)
	await _frames(0.9)
	var hidden: Array = enemy.drawn_parts().filter(func(part) -> bool: return lens.hides(part)).map(func(part: Node) -> int: return part.get_instance_id())
	t.check("%s: before the lens it is gone" % kind, lens.gone(enemy) and not hidden.is_empty(), "%d parts" % hidden.size())
	enemy.take_damage(enemy.hp + 99999.0)
	lens.near_at = NearLens.NEAR
	await _frames(1.5)
	var left := OffShift.standing(self)
	t.check("%s: beaten there it stays" % kind, left.size() == 1)
	if left.size() == 1:
		var undrawn := _skin(left[0]).filter(func(view: GeometryInstance3D) -> bool:
			var id := view.get_instance_id()
			var kept: Variant = view.get_instance_shader_parameter(NearLens.VALUE)
			return lens.hides(view) or (hidden.has(id) and not lens.drawn.has(id)) or (kept != null and kept != Vector2(1.0, 0.0)))
		t.eq("%s: and all of its body is drawn" % kind, undrawn.map(func(view: Node) -> String: return view.name), [])
	lens.clear()
	lens.drawn.clear()
	game.combat.near_lens = before


func _goes_down(kind: String) -> void:
	OffShift.clear(self)
	await _frames(0.05)
	var body := await _beat(kind)
	t.check("%s stays" % kind, body != null)
	if body == null:
		return
	var art := body.get_node("Tilt").get_child(0) as Node3D
	var upright := art.global_basis.y.normalized()
	# One that was beaten in the air comes down first.
	var seat := INF
	while absf(body.global_position.y - seat) > 0.001:
		seat = body.global_position.y
		await physics_frame
	await _frames(DOWN_S)
	var down := upright.angle_to(art.global_basis.y.normalized())
	var skin := _skin(body)
	t.check("%s: everything on it is dark" % kind, not skin.is_empty() and skin.all(func(view: GeometryInstance3D) -> bool:
		return view.get_instance_shader_parameter(&"inst_lamp") == -1.0 and (view.get_instance_shader_parameter(&"inst_dim") == 1.0)))
	t.eq("%s: and nothing on it can shine by itself" % kind, skin.filter(_shines).map(func(view: Node) -> String: return view.name), [])
	await _frames(REST_S - DOWN_S)
	var rest := upright.angle_to(art.global_basis.y.normalized())
	# What flew has nothing left to stand on: it goes all the way over.
	var flat: bool = OffShift.MANNERS[body.manner].falls
	t.check("%s goes over to one side" % kind, rest > 1.3 if flat else rest > 0.24 and rest < 0.8, "%.0f degrees" % rad_to_deg(rest))
	t.check("%s is down within a second" % kind, down > rest * 0.85, "%.0f of %.0f degrees" % [rad_to_deg(down), rad_to_deg(rest)])
	var slack: Array = body.slack()
	t.check("%s: something hangs from it" % kind, slack.any(func(part: Dictionary) -> bool: return absf(part.get("goal", 0.0)) > 0.15 and _is_drawn(part)),
		str(slack.map(func(part: Dictionary) -> String: return "%.2f%s" % [part.get("goal", 0.0), "" if _is_drawn(part) else " but it has come off"])))
	t.check("%s: and has come to rest" % kind, slack.all(func(part: Dictionary) -> bool: return part.get("still", false)))
	_on_its_pin(kind, slack)
	var low := _over_ground(body)
	t.check("%s lies on the ground" % kind, low > -0.75 and low < 0.15, "%.2f m over it" % low)
	_rests(body, kind)
	t.check("%s has its shadow" % kind, skin.any(func(view: GeometryInstance3D) -> bool: return view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
	if OffShift.loses_paint(kind):
		_number(kind, skin)
	var lamp := body.find_child("BreakLamp", true, false) as MeshInstance3D
	if lamp != null:
		t.check("%s: its lamp is not the ball's orange" % kind, (lamp.material_override as StandardMaterial3D).albedo_color.s < 0.2)
		var near := INF
		for point in _drawn(body):
			near = minf(near, point.distance_to(lamp.global_position))
		t.check("%s: its lamp sits on it" % kind, near < 0.3, "%.2f m off" % near)


func _skin(body: Node3D) -> Array[Node]:
	return body.get_node("Tilt").get_child(0).find_children("*", "GeometryInstance3D", true, false).filter(func(view: Node) -> bool: return view.is_visible_in_tree())


func _shines(view: Node) -> bool:
	if view is MeshInstance3D and view.mesh != null:
		for surface in view.mesh.get_surface_count():
			var paint := view.get_active_material(surface) as BaseMaterial3D
			if paint != null and (paint.emission_enabled or paint.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED):
				return true
	return view is MultiMeshInstance3D and not view.material_override is ShaderMaterial


func _number(kind: String, skin: Array[Node]) -> void:
	var marked := skin.filter(func(view: Node) -> bool: return view.get_instance_shader_parameter(&"inst_stencil") is Vector4 and view.get_instance_shader_parameter(&"inst_stencil").w > 0.0)
	var own := skin.any(func(view: Node) -> bool: return view.get_instance_shader_parameter(&"inst_number") is int)
	if own:
		t.check("%s: shows the number it has, and no second one" % kind, marked.is_empty())
		return
	t.eq("%s: its old number is on one part of it" % kind, marked.size(), 1)
	if marked.size() == 1:
		var number: Vector3 = marked[0].get_instance_shader_parameter(&"inst_number")
		var at: Vector4 = marked[0].get_instance_shader_parameter(&"inst_stencil")
		var box: AABB = marked[0].get_aabb()
		t.check("%s: two digits, in the surface" % kind, number.x >= 10 and number.x < 100 and box.has_point(Vector3(at.x, at.y, at.z))
			and at.w > 0.0 and int(number.y - 1) % 3 != int(number.z - 1) % 3, "%s %s" % [number, at])


# A part that has come off leaves its bone behind, far too small to see.
func _is_drawn(part: Dictionary) -> bool:
	if part.has("rig"):
		var rig: Skeleton3D = part.rig
		var bone: int = part.bone
		return rig.get_bone_global_pose(bone).basis.get_scale().x > 0.1
	var node: Node3D = part.node
	return node.is_visible_in_tree()


# The lowest point that is really drawn, bones and all, over the ground right under it.
func _over_ground(body: Node3D) -> float:
	return _heights(_drawn(body, _dug_in(body)))[0]


func _dug_in(body: Node3D) -> Array:
	return _skin(body).filter(func(view: Node) -> bool: return String(view.name) in DIGS_IN).map(func(view: Node) -> Dictionary: return {"node": view})


# What hangs by a pin turns about that and nothing else, whichever way its carrier was turned. What reaches out to a side
# hangs down along that carrier.
func _on_its_pin(kind: String, slack: Array) -> void:
	for row: Dictionary in OffShift.SLACK[kind]:
		if not row.has("pin"):
			continue
		var found := false
		for part: Dictionary in slack:
			if not part.has("rig"):
				continue
			var rig: Skeleton3D = part.rig
			var bone: int = part.bone
			if rig.get_bone_name(bone) != row.name:
				continue
			found = true
			var pin: Vector3 = row.pin
			var struck: Transform3D = part.rest
			var over := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.orthonormalized()
			var way := over * pin.normalized()
			var off := rad_to_deg((rig.get_bone_global_pose(bone).basis.orthonormalized() * struck.basis.orthonormalized().inverse() * way).angle_to(way))
			var _ok := t.check("%s: %s hangs on its pin" % [kind, row.name], off < 2.0, "%.0f degrees off it" % off)
			if absf(pin.y) > 0.0:
				# The kit's bones keep their own axes: z is up.
				var out_along := Vector3(signf(rig.get_bone_rest(bone).origin.x), 0.0, 0.0)
				var down := (rig.get_bone_pose_rotation(bone) * out_along).z
				_ok = t.check("%s: %s hangs down along what carries it" % [kind, row.name], down < -0.9, "%.2f" % down)
		var _there := t.check("%s: %s is there to hang" % [kind, row.name], found)


# One corner on the ground is not enough: a good part of the body has to be down there with it.
func _rests(body: Node3D, kind: String) -> void:
	# What only hangs from it does not hold it up, whether it moved or not.
	var drawn := _drawn(body, body.slack() + _dug_in(body))
	var wide := _touching(drawn)
	t.check("%s does not stand on one corner" % kind, wide > RESTS_M, "it touches the ground over %.2f m" % wide)
	if OffShift.MANNERS[body.manner].falls:
		var off := _off_its_feet(_drawn(body, body.slack()))
		t.check("%s: what touches the ground carries it" % kind, off < CARRIED_M, "its middle is %.2f m outside" % off)
		var middle := (body.get_node("Tilt") as Node3D).global_position
		var up: float = middle.y - game.ctx.terrain.height(middle.x, middle.z)
		t.check("%s: the body itself lies low" % kind, up < LOW_M, "its middle is %.2f m up" % up)
		return
	var hangs := _hangs(body, drawn)
	t.check("%s: its raised side is not up in the air" % kind, hangs < HANGS_M, "%.2f m at the most" % hangs)
	if kind == "boom_tender":
		for i in drawn.size():
			drawn[i].y += 1.0
		t.check("a body that hangs in the air is found out", _touching(drawn) < RESTS_M, "%.2f m" % _touching(drawn))
		var tilt := body.get_node("Tilt") as Node3D
		var lies := tilt.transform
		tilt.position.y += 0.5
		hangs = _hangs(body, _drawn(body, body.slack()))
		tilt.transform = lies
		t.check("and so is a side that is up in the air", hangs > HANGS_M, "%.2f m" % hangs)


# How much air there is at the most under what it stood on. A point that was a
# little higher than its soles while it was upright has that much less under it.
func _hangs(body: Node3D, points: PackedVector3Array) -> float:
	var into := (body.get_node("Tilt") as Node3D).global_transform.affine_inverse()
	var lowest := INF
	for at in points:
		lowest = minf(lowest, (into * at).y)
	var most := -INF
	for at in points:
		var own := (into * at).y - lowest
		if own < SOLES_M:
			most = maxf(most, at.y - float(game.ctx.terrain.height(at.x, at.z)) - own)
	return most


# How far apart the farthest two of its points on the ground are, seen from above.
func _touching(points: PackedVector3Array) -> float:
	var down := PackedVector2Array()
	for at in points:
		if at.y - float(game.ctx.terrain.height(at.x, at.z)) < TOUCHES_M:
			down.append(Vector2(at.x, at.z))
	var wide := 0.0
	for turn in 8:
		var way := Vector2.RIGHT.rotated(PI * turn / 8.0)
		var from := INF
		var to := -INF
		for at in down:
			from = minf(from, at.dot(way))
			to = maxf(to, at.dot(way))
		wide = maxf(wide, to - from) if not down.is_empty() else 0.0
	return wide


# How far the middle of it, seen from above, lies outside of all that touches the ground. On the tip of one arm, or
# on a single edge, a body would fall over.
func _off_its_feet(points: PackedVector3Array) -> float:
	var down := PackedVector2Array()
	var box := AABB(points[0], Vector3.ZERO)
	for at in points:
		box = box.expand(at)
		if at.y - float(game.ctx.terrain.height(at.x, at.z)) < TOUCHES_M:
			down.append(Vector2(at.x, at.z))
	var middle := Vector2(box.get_center().x, box.get_center().z)
	var most := -INF
	for turn in 32:
		var way := Vector2.RIGHT.rotated(TAU * turn / 32.0)
		var reach := -INF
		for at in down:
			reach = maxf(reach, at.dot(way))
		most = maxf(most, middle.dot(way) - reach)
	return most


func _heights(points: PackedVector3Array) -> PackedFloat32Array:
	var up := PackedFloat32Array()
	for at in points:
		up.append(at.y - float(game.ctx.terrain.height(at.x, at.z)))
	up.sort()
	return up


# without: rows of what hangs from it, to be left out.
func _drawn(body: Node3D, without: Array = []) -> PackedVector3Array:
	var out := PackedVector3Array()
	for view: GeometryInstance3D in body.get_node("Tilt").get_child(0).find_children("*", "GeometryInstance3D", true, false):
		if not view.is_visible_in_tree() or without.any(func(part: Dictionary) -> bool: return part.has("node") and (part.node == view or part.node.is_ancestor_of(view))):
			continue
		if view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.mesh != null:
			var many: MultiMesh = view.multimesh
			for i in many.instance_count if many.visible_instance_count < 0 else many.visible_instance_count:
				# An assembly knows its own poses. Without drawing the batch forgets them: every arm would lie in the middle.
				var at: Transform3D = view.pose(i) if view.has_method("pose") else many.get_instance_transform(i)
				if at.basis.x.length() > 0.01:
					out.append_array(view.global_transform * at * many.mesh.get_faces())
		if not view is MeshInstance3D or view.mesh == null:
			continue
		var rig := view.get_node_or_null(view.skeleton) as Skeleton3D
		for surface in view.mesh.get_surface_count():
			var arrays: Array = view.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if rig != null and arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var per := bones.size() / maxi(points.size(), 1)
			for i in range(0, points.size(), 3):
				var at: Vector3 = view.global_transform * points[i]
				if per > 0 and view.skin != null:
					var bind := bones[i * per]
					var bone: int = view.skin.get_bind_bone(bind)
					if bone < 0:
						bone = rig.find_bone(view.skin.get_bind_name(bind))
					var pose := rig.get_bone_global_pose(bone)
					if pose.basis.x.length() < 0.01 or without.any(func(part: Dictionary) -> bool: return part.has("rig") and part.rig == rig and part.bone == bone):
						continue
					at = rig.global_transform * pose * view.skin.get_bind_pose(bind) * points[i]
				out.append(at)
	return out


func _same_at_every_rate() -> void:
	var before := Engine.physics_ticks_per_second
	var at_half := []
	for hz in TICK_RATES:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		OffShift.clear(self)
		await _frames(0.05)
		var body := await _beat("boom_tender")
		var art := body.get_node("Tilt").get_child(0) as Node3D
		var upright := art.global_basis.y.normalized()
		var from: float = body.age()
		while body.age() - from < 0.4:
			await physics_frame
		at_half.append(upright.angle_to(art.global_basis.y.normalized()))
	Engine.physics_ticks_per_second = before
	await process_frame
	t.check("it goes over as fast at every tick rate", at_half.max() - at_half.min() < 0.05, str(at_half))


# The long boom does not stay up stiff: its far end lies on the ground.
func _boom_comes_down() -> void:
	OffShift.clear(self)
	await _frames(0.05)
	var body := await _beat("boom_tender")
	await _frames(REST_S)
	_boom_end(body, "on level ground")


func _nearest_cast_shadows() -> void:
	OffShift.clear(self)
	await _frames(0.05)
	for i in OffShift.SHADOWS + 3:
		await _beat("plated_brute", Vector3(8.0 + 2.0 * i, 0.0, 4.0 * (i % 3 - 1)))
	await _frames(1.0)
	var standing := OffShift.standing(self)
	standing.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(ball) < b.global_position.distance_squared_to(ball))
	var casts := standing.map(func(body: Node3D) -> bool:
		return _skin(body).any(func(view: GeometryInstance3D) -> bool: return view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
	var want := range(standing.size()).map(func(i: int) -> bool: return i < OffShift.SHADOWS)
	t.check("only the nearest few cast a shadow", standing.size() == OffShift.SHADOWS + 3 and casts == want, str(casts))
	OffShift.clear(self)


# On a slope it slides down, brakes and goes over all the same, and its boom lies along the ground.
func _on_a_slope() -> void:
	var flat := ball
	# The anchor crew carries its drum behind it, so it is struck from both sides.
	for struck: Array in [["plated_brute", Vector3.ZERO], ["boom_tender", Vector3.ZERO], ["anchor_crew", Vector3.FORWARD],
			["anchor_crew", Vector3.BACK], ["ballast_heavy", Vector3.ZERO]]:
		var kind: String = struck[0]
		OffShift.clear(self)
		await _frames(0.05)
		ball = game.ctx.terrain.drop_point(SLOPE.x, SLOPE.y - 12.0, 1.05)
		# Left alone it would roll down after the machine and push it on.
		game.player.set_frozen(true)
		var body := await _beat(kind, Vector3(0.0, 0.0, 12.0), struck[1] * 12.0)
		await _frames(REST_S)
		var normal: Vector3 = body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			body.global_position + Vector3.UP, body.global_position + Vector3.DOWN * 4.0, Augments.WORLD_MASK)).get("normal", Vector3.UP)
		t.check("the slope is one" , normal.y < 0.97, str(normal))
		t.check("%s stops on a slope" % kind, body.velocity == Vector3.ZERO, str(body.velocity))
		var up := (body.get_node("Tilt").get_child(0) as Node3D).global_basis.y.normalized()
		t.check("%s goes over on a slope" % kind, up.angle_to(normal) > 0.24, "%.0f degrees" % rad_to_deg(up.angle_to(normal)))
		var low := _over_ground(body)
		t.check("%s lies on the slope" % kind, low > -1.0 and low < 0.25, "%.2f m over it" % low)
		_rests(body, "%s on its %s on the slope" % [kind, "face" if body.fell_on_face() else "back"] if OffShift.MANNERS[body.manner].falls else kind + " on the slope")
		var blot := body.get_node("GroundBlot") as MeshInstance3D
		var under: float = blot.global_position.y - game.ctx.terrain.height(blot.global_position.x, blot.global_position.z)
		t.check("%s darkens the ground under it" % kind, blot.visible and blot.global_basis.x.length() > body.radius and under > 0.0 and under < 0.3, "%.2f m over it" % under)
		if kind == "boom_tender":
			_boom_end(body, "on the slope too")
	ball = flat
	game.player.set_frozen(false)
	game.player.reset_to(ball)


func _boom_end(body: Node3D, where: String) -> void:
	var floats := body.find_child("Boom", true, false).get_node("BoomFloats") as MultiMeshInstance3D
	var end := floats.global_transform * floats.multimesh.get_instance_transform(floats.multimesh.instance_count - 1).origin
	var up: float = end.y - game.ctx.terrain.height(end.x, end.z)
	t.check("the end of the boom lies on the ground, %s" % where, up > -0.8 and up < 1.0, "%.2f m over it" % up)
