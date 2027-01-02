extends SceneTree

const T := preload("res://tests/support/t.gd")
const Augments := preload("res://src/movement/augments.gd")
const ChainState := preload("res://src/combat/chain.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const GrappleRig := preload("res://src/presentation/grapple_rig.gd")
const GrappleSockets := preload("res://src/presentation/grapple_sockets.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Items := preload("res://src/build/items.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Parts := preload("res://src/build/parts.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# W47-GRAPPLE-CODE: Proves G0 (single ChainState + universal HOOK-CHAIN), G1 (4-part hardware
# rig binding on existing line skills + drive-turn actuation + actuator bone motion), Tally
# copper alligator-clamp/patch-lead look alongside shell_tally, and TADR-008 committed geometry.

var _dt := 1.0 / Engine.physics_ticks_per_second

var t := T.new("grapple_rigs_test")


class ErrorLog extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors.append(code + rationale)


class SocketRows extends Node3D:
	func park_rows(_stage: int) -> Node:
		return self


class StubPlayer extends Node3D:
	var class_def: Resource
	var kit := preload("res://src/movement/augment_kit.gd").new()
	var chain := ChainState.new()
	var dunk := preload("res://src/combat/dunk.gd").new()
	var pos := Vector3(0.0, 2.0, 0.0)
	var vel := Vector3.ZERO

	func setup_class(def: Resource) -> void:
		class_def = def
		kit.enabled[Augments.GRAPPLE] = true
		kit.drop_line("reset")
		chain.reset()

	func shown_position() -> Vector3:
		return pos

	func grapple_range() -> float:
		return 36.0

	func ball_position() -> Vector3:
		return pos

	func active_line_id() -> String:
		return String(class_def.line_id) if class_def != null else "line_reel"

	func grapple_rig_state() -> Dictionary:
		return {
			"class_id": String(class_def.id) if class_def != null else "",
			"line_id": active_line_id(),
			"hooked": kit.hooked,
			"on_body": kit.on_body,
			"winching": kit.winching,
			"rope": kit.rope,
			"anchor": kit.anchor,
			"anchor_body": kit.anchor_body,
			"anchor_normal": kit.anchor_normal,
			"aim": kit.aim,
			"line_state": kit.line_state,
			"shown_position": pos,
			"velocity": vel,
			"chain": chain.snapshot(),
		}


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_check_g0_single_chain_and_universal_hook_chain()
	_check_g1_pilot_rig_contracts()
	_check_drive_turn_payout_and_rewind()
	_check_actuator_bones_for_all_pilots()
	_check_actuator_world_space_directions()
	_check_tally_copper_palette_law()
	_check_tadr008_committed_geometry_before_hit()
	_check_real_player_ball_snapshot()
	await _check_socket_target()
	await _check_parks()
	_check_teardown()
	_check_fittings()
	for rate in [60, 90, 120]:
		_check_cast(rate)
		_check_mobile(rate)
		_check_kest_empty_throw(rate)
	quit(t.verdict())


func _check_parks() -> void:
	var rows := SocketRows.new()
	root.add_child(rows)
	var sockets := GrappleSockets.new()
	root.add_child(sockets)
	var events := GameEvents.new()
	sockets.setup(rows, events)
	var stub := StubPlayer.new()
	stub.setup_class(_class_by_id("runner_gunner"))
	# A park can have no fields. Exercise every park that has one and every post kit.
	var fields := {}
	var kits := {}
	for spec in ParkDefs.PARKS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % spec.map))
		var first := true
		for entry: Dictionary in data.park_rows:
			if entry.element == "anchor_field" and (first or not kits.has(entry.recipe)):
				fields["%s/%s" % [spec.map, entry.id]] = entry
				kits[entry.recipe] = true
				first = false
	t.check("the parks supply real anchor fields", not fields.is_empty())
	for kit in ParkRecipes.ANCHOR_KITS:
		t.check("%s has a real field to grapple" % kit, kits.has(kit))
	for park in fields:
		var row: Dictionary = fields[park]
		var point := Vector2(row.at[0], row.at[1])
		events.stage_entered.emit(1, false)
		var post := ParkRecipes.place_anchor_field(row, rows, Callable(), [], ParkRecipes.ANCHOR_PITCH_M, PackedVector2Array([point]))
		await physics_frame
		# A field draws its posts as one batch, or as the plants its recipe names.
		var posts := post.get_node_or_null("Posts") as MultiMeshInstance3D
		var stand: Node3D = posts if posts != null else post.get_node("Flora")
		var peak: Vector3
		if posts == null:
			peak = stand.crowns()[0]
		else:
			var bounds := posts.multimesh.mesh.get_aabb()
			var places: Array = posts.get_meta("post_places")
			peak = posts.global_transform * places[0] * (bounds.get_center() + Vector3.UP * bounds.size.y * 0.5)
		stub.kit.aim = Augments.no_aim()
		stub.pos = peak + Vector3.UP * 67.0
		sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
		var signals := sockets.get_node_or_null("PerchSignals") as MultiMeshInstance3D
		t.check("%s one vane pair per crown before lock" % park, signals != null and signals.multimesh.visible_instance_count == 1 \
			and signals.multimesh.mesh.get_aabb().size.x > 6.0 and not sockets.has_node("FieldSocket"))
		if signals != null:
			var counts := []
			for distance: float in [73.0, 79.0, 73.0, 67.0]:
				stub.pos = peak + Vector3.BACK * distance
				sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
				counts.append(signals.multimesh.visible_instance_count)
			t.eq("%s long distance signal hysteresis" % park, counts, [1, 0, 0, 1])
		var centre := post.global_position + Vector3.UP * 1.5
		stub.pos = centre + Vector3.BACK * 12.0
		var space := rows.get_world_3d().direct_space_state
		var aim := Harpoon.target(stub.kit, Tuning.new(), space, [], stub.pos, stub.pos.direction_to(centre), stub.pos)
		stub.kit.aim = aim
		sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
		var field := sockets.get_node_or_null("FieldSocket") as Node3D
		t.check("%s real post receives an aligned socket" % park, field != null and field.global_position.is_equal_approx(aim.point) \
			and field.global_basis.z.normalized().is_equal_approx(aim.normal), str(aim))
		if field != null:
			var jaw := field.get_node("Starboard") as MeshInstance3D
			stub.pos = aim.point + Vector3.BACK * 37.0
			sockets.step(0.4, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			stub.kit.aim = Augments.no_aim()
			sockets.step(0.1, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.check("%s stays open across range and aim jitter" % park, field.visible and jaw.position.x > 0.1)
			sockets.step(0.3, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.check("%s retires a lost lock" % park, not field.visible)
			stub.kit.aim = Augments.no_aim().merged({"beyond": {"far": 0.4, "point": aim.point, "normal": aim.normal}})
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.check("%s a post past the rope wears the broken ring" % park, field.visible and field.far)
			stub.kit.aim = aim
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.check("%s in reach it closes again" % park, field.visible and not field.far)
			stub.pos = centre + Vector3.BACK * 12.0
			Augments.attach(stub.kit, stub.pos, aim.point, aim.normal)
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.check("%s reopens in flight" % park, jaw.position.x > 0.1)
			sockets.step(0.11, stub.grapple_rig_state(), stub.grapple_range(), aim.point, false)
			t.check("%s closes on contact" % park, field.visible and is_zero_approx(jaw.position.x))
		# A dropped stage is freed piece by piece, so a post batch can go before its mount does.
		if signals != null:
			stub.pos = peak + Vector3.UP * 67.0
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			var shown := signals.multimesh.visible_instance_count
			stand.free()
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.eq("%s a freed post batch drops its signals" % park, [shown, signals.multimesh.visible_instance_count], [1, 0])
		events.stage_content_cleared.emit("test")
		sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
		t.eq("%s unload retires sockets despite stale aim" % park, sockets.get_child_count(), 0)
		stub.kit.drop_line()
		post.free()
	await _check_planted(rows, sockets, events, stub)
	stub.free()
	sockets.free()
	rows.free()
	events.free()


# Every field drawn as plants, whole: a vane pair over each crown, and none over a plant the ball has broken.
func _check_planted(rows: Node, sockets: Node3D, events, stub) -> void:
	var seen := 0
	for spec in ParkDefs.PARKS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % spec.map))
		for row: Dictionary in data.park_rows:
			if row.element != "anchor_field" or not ParkRecipes.ROWS.get(row.recipe, {}).has("plants"):
				continue
			var park := "%s/%s" % [spec.map, row.id]
			events.stage_entered.emit(1, false)
			var post := ParkRecipes.place_anchor_field(row, rows)
			await physics_frame
			var stand := post.get_node_or_null("Flora")
			if stand == null:		# a dense field is a batch, asked above
				post.free()
				continue
			seen += 1
			var crowns: PackedVector3Array = stand.crowns()
			t.eq("%s every planted post has a crown" % park, crowns.size(), int(post.get_meta("anchor_posts")))
			# Beside the first crown, high enough to be clear of all of them.
			stub.kit.aim = Augments.no_aim()
			stub.pos = crowns[0] + Vector3.UP * 20.0
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			var near := Array(crowns).filter(func(top: Vector3) -> bool: return stub.pos.distance_to(top) <= GrappleSockets.SIGNAL_SHOW).size()
			t.eq("%s one vane pair per crown in reach" % park, _vanes(sockets), near)
			# Planted fault: the ball takes the first plant down to a stump, and the guard must see one crown fewer.
			var height := crowns[0].y
			while stand.roll_through(Vector3(crowns[0].x, height, crowns[0].z), 1.0, Vector3(12.0, 0.0, 0.0)).is_empty() and height > crowns[0].y - 15.0:
				height -= 0.5
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			t.eq("%s a broken post wears no vanes" % park, [stand.crowns().size(), _vanes(sockets)], [crowns.size() - 1, near - 1])
			events.stage_content_cleared.emit("test")
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
			post.free()
	t.check("the parks supply planted fields", seen > 0)


func _vanes(sockets: Node3D) -> int:
	var signals := sockets.get_node_or_null("PerchSignals") as MultiMeshInstance3D
	return 0 if signals == null else signals.multimesh.visible_instance_count


# Whatever leaves the rows while the sockets listen, a mount or a plain Node, raises no error and leaves no signal.
func _check_teardown() -> void:
	var rows := SocketRows.new()
	root.add_child(rows)
	var sockets := GrappleSockets.new()
	root.add_child(sockets)
	var events := GameEvents.new()
	sockets.setup(rows, events)
	events.stage_entered.emit(1, false)
	var stub := StubPlayer.new()
	stub.setup_class(_class_by_id("runner_gunner"))
	stub.kit.aim = Augments.no_aim()
	var log := ErrorLog.new()
	OS.add_logger(log)
	for stepped in [false, true]:
		var mounts: Array[Node] = [Node3D.new(), _post_mount(), _post_mount(), Node.new()]
		for mount in mounts:
			rows.add_child(mount)
		if stepped:
			sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
		for mount in mounts:
			mount.free()
		sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
		var when := "after a step" if stepped else "before the first step"
		t.eq("mounts freed %s raise no error" % when, log.errors, [])
		var signals := sockets.get_node_or_null("PerchSignals") as MultiMeshInstance3D
		t.check("mounts freed %s leave no signal behind" % when, signals == null or signals.multimesh.visible_instance_count == 0)
	OS.remove_logger(log)
	rows.add_child(_post_mount())
	sockets.step(0.2, stub.grapple_rig_state(), stub.grapple_range(), Vector3.INF, false)
	var lit := sockets.get_node_or_null("PerchSignals") as MultiMeshInstance3D
	t.check("a post that stands still gets its signal", lit != null and lit.multimesh.visible_instance_count == 1)
	stub.free()
	sockets.free()
	rows.free()
	events.free()


func _post_mount() -> Node3D:
	var mount := Node3D.new()
	mount.set_meta("anchor_posts", true)
	var posts := MultiMeshInstance3D.new()
	posts.name = "Posts"
	posts.multimesh = MultiMesh.new()
	posts.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	posts.multimesh.mesh = BoxMesh.new()
	posts.multimesh.instance_count = 1
	posts.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	posts.set_meta("post_places", [Transform3D.IDENTITY])
	mount.add_child(posts)
	return mount


func _check_fittings() -> void:
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(_class_by_id("pylon_engineer"))
	var events := GameEvents.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	var view := LineView.new()
	root.add_child(view)
	view.setup(stub, camera, events)
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, events, null, view)
	var profiles := {}
	for pilot in ClassDef.all():
		stub.setup_class(pilot)
		rig.step(_dt)
		var profile := hash(view.get_node("BridleSwage").mesh.get_faces())
		t.check("%s has a distinct bridle profile" % pilot.line_id, not profiles.has(profile))
		profiles[profile] = pilot.line_id
	var jacket: Texture2D = view.cable.material_override.albedo_texture
	Augments.attach(stub.kit, stub.pos, Vector3(0, 6, -24), Vector3.BACK)
	for item in Items.GRAPPLE_MUTATION_MAP:
		var row := Parts.grapple_mutation(item)
		rig.set_mutation(item)
		t.eq("%s fits its hardware slot" % item, rig.active_mutations.get(row.swaps), Items.GRAPPLE_MUTATION_MAP[item])
		view.step(_dt)
		t.eq("%s carries hot wire ridges only when active" % item, view.cable.material_override.albedo_texture != jacket, row.id == "hot_wire")
		var bands := view.find_children("CordBand*", "MeshInstance3D", false, false)
		t.eq("%s seats only its active cord bands" % item, bands.filter(func(band): return band.visible).size(), int(row.get("max_nodes", 0)) if row.id == "det_cord" else 0)
	rig.free()
	view.free()
	camera.free()
	events.free()
	stub.free()


func _check_mobile(rate: int) -> void:
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(_class_by_id("line_splicer"))
	var events := GameEvents.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 2, 6)
	var view := LineView.new()
	root.add_child(view)
	var chords := []
	view.setup(stub, camera, events, chords)
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, events, null, view)
	var target := Node3D.new()
	root.add_child(target)
	target.position = Vector3(0, 5, -22)
	var delta := 1.0 / rate
	Augments.attach(stub.kit, stub.pos, target.position, Vector3.BACK, target)
	stub.kit.rope += 6.0
	events.grapple_fired.emit(target.position)
	events.harpoon_bit.emit(target, target.position)
	var sparks := view.get_node("LoadSparks") as MeshInstance3D
	var joined := true
	var early := false
	var frames := 0
	while frames < rate and view.cast_progress < 1.0:
		target.position.x += 15.0 * delta
		stub.kit.anchor = target.position
		view.step(delta)
		rig.step(delta)
		joined = joined and rig.head_node.global_position.is_equal_approx(view.cable_tip)
		if view.cast_progress < 1.0:
			early = early or sparks.visible or view.bite_spark.visible or view.collar != null or rig.actuator_state().jaw_deg != 14.0
		frames += 1
	t.check("%d Hz Patch flies to a moving body before closing" % rate, not early and joined and frames >= rate * 0.18 and frames <= rate * 0.22)
	t.check("%d Hz Patch catches the current contact without erasing slack" % rate, view.collar != null and view.collar.visible \
		and view.bite_spark.visible and view.cable_tip == target.position and rig.actuator_state().jaw_deg == 4.0 and not view.cable_taut)
	t.check("%d Hz brass shower starts at the moving collar" % rate, sparks.visible and sparks.mesh.get_aabb().has_point(target.position) \
		and view.bite_spark.global_basis.x.length() > 2.8)
	stub.kit.reel_left = 0.25
	stub.kit.reel_body = target
	target.position.x += 3.0
	stub.kit.anchor = target.position
	stub.dunk.store(20.0, "arc", "line_splicer", Palette.TURQUOISE)
	view.step(delta)
	rig.step(delta)
	t.check("%d Hz haul pins spark and head under load" % rate, view.cable_taut and view.cable_tension == 1.0 \
		and view.bite_spark.global_position == target.position and rig.head_node.global_position.is_equal_approx(target.position))
	stub.kit.reel_left = 0.0
	stub.kit.grip = "pole"
	for frame in ceili(rate * 0.3):
		view.step(delta)
		rig.step(delta)
	t.check("%d Hz no continuous shower on a slack pole" % rate, not sparks.visible and not view.cable_taut)
	stub.kit.winching = true
	view.step(delta)
	rig.step(delta)
	t.check("%d Hz pole strain throws fresh sparks on take-up" % rate, sparks.visible and view.cable_taut and not view.bite_spark.visible)
	for frame in ceili(rate * 0.3):
		view.step(delta)
		rig.step(delta)
	t.check("%d Hz steady haul cannot retrigger strain" % rate, not sparks.visible)
	var runner := view.get_node("DunkRunner") as MeshInstance3D
	var before := runner.global_position.distance_to(target.position)
	stub.dunk.tick(1.5)
	view.step(delta)
	t.check("%d Hz stored dunk travels along the braid" % rate, runner.visible and runner.global_position.distance_to(target.position) < before - 2.0)
	stub.dunk.spend(target)
	view.step(delta)
	t.check("%d Hz dunk lands on the body" % rate, not runner.visible and view.pop.visible and view.pop.mesh.get_aabb().get_center().distance_to(target.position) < 0.05)
	t.check("%d Hz dunk strikes the seated collar" % rate, sparks.visible)
	stub.kit.drop_line("landed")
	events.line_state_changed.emit("smash_lands", target, stub.pos, "")
	for frame in roundi(rate * 0.075):
		view.step(delta)
		rig.step(delta)
	var straight := target.position.lerp(view.cable_origin, roundi(rate * 0.075) * delta / LineView.LET_GO_TIME)
	t.check("%d Hz impact whips the joined head back from the last contact" % rate, view.cable.visible and not view.cable_taut \
		and view.cable_tension == 0.0 and view.cable_solver.whip_direction < 0.0 and view.cable_solver.whip_energy > 0.0 \
		and (view.cable_tip - straight).is_equal_approx(Vector3.UP * (view.cable_tip.y - straight.y)) and view.cable_tip.y > straight.y + 1.0 \
		and rig.head_node.global_position.is_equal_approx(view.cable_tip))
	view.step(0.3)
	rig.step(0.3)
	events.line_state_changed.emit("smash_lands", null, stub.pos, "")
	view.step(delta)
	rig.step(delta)
	t.check("%d Hz no ghost cable on an unhooked landing" % rate, view.pop.visible and not view.cable.visible and not sparks.visible)
	stub.kit.empty_way = Vector3.FORWARD
	stub.kit.empty_reach = 46.0
	stub.kit.empty_age = 0.25
	view.step(delta)
	rig.step(delta)
	var head: Node3D = rig.head_node
	var size := GrappleRig.size_of(head)
	var wide := maxf(size.x, size.y) * head.scale.x / view.metres_per_px(head.global_position)
	# With its jaws open it is wider than the 42 px it has at rest.
	t.check("%d Hz a hook thrown at nothing is seen at the rope's end" % rate, wide > 34.0 and wide < 60.0 and head.global_position.is_equal_approx(view.cable_tip),
		"%.1f px wide, %.1f m out" % [wide, view.cable_tip.distance_to(stub.shown_position())])
	stub.kit.empty_age = -1.0
	var start := Vector3(-8, 5, -10)
	var finish := Vector3(8, 5, -10)
	var chord := {"from": start, "to": finish, "width": 2.0, "color": Palette.TURQUOISE, "tick": 0.15, "period": 0.25}
	chords.append(chord)
	view.step(delta)
	var braid := view.get_node("LiveBraid") as MeshInstance3D
	var wire := view.get_node("LiveWire") as MeshInstance3D
	var contacts: PackedVector3Array = wire.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var strip: PackedVector3Array = braid.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.check("%d Hz live splice bows between pinned ends" % rate, strip[0].lerp(strip[1], 0.5).is_equal_approx(start) \
		and strip[-1].lerp(strip[-2], 0.5).is_equal_approx(finish) and strip[8].lerp(strip[9], 0.5).y < start.y - 0.1 \
		and braid.get_node("LiveInk").mesh.get_surface_count() == 1)
	chord.left = 0.075
	view.step(delta)
	var kicked: PackedVector3Array = braid.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var spray: PackedVector3Array = wire.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.check("%d Hz terminal sparks and release wave stay pinned" % rate, spray.size() > contacts.size() and wire.mesh.get_aabb().size.x > 17.0 \
		and kicked[4].distance_to(strip[4]) > 0.5 and kicked[0].lerp(kicked[1], 0.5).is_equal_approx(start) \
		and kicked[-1].lerp(kicked[-2], 0.5).is_equal_approx(finish))
	var saved := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	view.step(delta)
	var still: PackedVector3Array = braid.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	t.eq("%d Hz reduced motion skips terminal sparks" % rate, wire.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), contacts.size())
	chord.left = 0.01
	chord.tick = 0.02
	view.step(delta)
	t.eq("%d Hz reduced motion holds the splice still" % rate, braid.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], still)
	MotionPrefs.reduced_motion = saved
	chords.clear()
	view.step(delta)
	t.check("%d Hz expired splice retires the braid and contacts" % rate, not braid.visible and not view.get_node("LiveWire").visible)
	target.free()
	rig.free()
	view.free()
	camera.free()
	events.free()
	stub.free()


func _check_socket_target() -> void:
	var mount := Node3D.new()
	mount.set_meta("park_recipe", "intake_headworks")
	mount.rotation.y = deg_to_rad(37.0)
	root.add_child(mount)
	var surface := StaticBody3D.new()
	mount.add_child(surface)
	var barrel := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 5.04)
	barrel.shape = box
	barrel.position.y = 19.33
	surface.add_child(barrel)
	var stub := StubPlayer.new()
	var tuning := Tuning.new()
	await physics_frame
	var space := mount.get_world_3d().direct_space_state
	for side in [-1.0, 1.0]:
		var ball := mount.to_global(Vector3(1.55, 18.72, side * 30.0))
		var contact := mount.to_global(Vector3(1.55, 18.72, side * 2.52))
		var socket := mount.to_global(Vector3(0, 19.33, side * 2.98))
		var aim := Harpoon.target(stub.kit, tuning, space, [], ball, ball.direction_to(contact), ball)
		t.check("rotated eye %s keeps the original physics hit" % side, contact.distance_to(aim.point) < 0.001, str(aim))
		t.check("rotated eye %s points to the raised centre" % side, socket.is_equal_approx(aim.get("socket", Vector3.ZERO)), str(aim))
	# A plain wall round the eye, so that a look beside it still ends on something.
	var wall := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(20.0, 6.0, 1.0)
	wall.add_child(plate)
	root.add_child(wall)
	wall.global_transform = mount.global_transform.translated_local(Vector3(0.0, 19.33, 2.0))
	await physics_frame
	var eye: Dictionary = Harpoon.CABLE_EYES["intake_headworks"]
	for past: bool in [false, true]:
		var beside := deg_to_rad(Harpoon.POINT_DEG + (0.2 if past else -0.2))
		var from := mount.to_global(Vector3(eye.radius + tan(beside) * (30.0 - eye.barrel), eye.centre.y, 30.0))
		var rim := Harpoon.target(stub.kit, tuning, space, [], from, -mount.global_basis.z, from)
		t.check("%.1f degrees beside the eye %s" % [rad_to_deg(beside), "retains free aim" if past else "still hooks it"],
			rim.state == Augments.AIM_REACH and rim.has("socket") != past, str(rim))
	wall.free()
	await physics_frame
	var blocker := CollisionShape3D.new()
	blocker.shape = BoxShape3D.new()
	blocker.position = Vector3(0.35, 19.17, 9.25)
	surface.add_child(blocker)
	await physics_frame
	var origin := mount.to_global(Vector3(1.55, 18.72, 30.0))
	var blocked := Harpoon.target(stub.kit, tuning, space, [], origin, -mount.global_basis.z, origin)
	t.check("socket behind cover retains free aim", blocked.state == Augments.AIM_REACH and not blocked.has("socket"), str(blocked))
	stub.free()
	mount.free()


# Folded, Kest's hook is no wider than the rope in front of it.
func _check_kest_empty_throw(rate: int) -> void:
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(_class_by_id("demolitions_caster"))
	var events := GameEvents.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 2, 6)
	var view := LineView.new()
	root.add_child(view)
	view.setup(stub, camera, events)
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, events, null, view)
	stub.kit.empty_way = Vector3.FORWARD
	stub.kit.empty_reach = 46.0
	stub.kit.empty_age = 0.25
	view.step(1.0 / rate)
	rig.step(1.0 / rate)
	t.near("%d Hz kest's hook flies open when it is thrown at nothing" % rate, float(rig.actuator_state()["fluke_deg"]), 0.0, 0.01)
	rig.free()
	view.free()
	camera.free()
	events.free()
	stub.free()


func _check_cast(rate: int) -> void:
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(_class_by_id("demolitions_caster"))
	stub.vel = Vector3(6, 0, 0)
	var events := GameEvents.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 2, 6)
	var view := LineView.new()
	root.add_child(view)
	view.setup(stub, camera, events)
	var rig := GrappleRig.new()
	root.add_child(rig)
	var rows := SocketRows.new()
	root.add_child(rows)
	rig.setup({"player": stub, "terrain": rows, "events": events}, null, view)
	var delta := 1.0 / rate
	var contact := Vector3(7, 10, -31)
	var socket := Vector3(6, 10.5, -30.54)
	var start := stub.pos
	events.stage_entered.emit(1, false)
	var mount := Node3D.new()
	mount.set_meta("park_recipe", "intake_headworks")
	rows.add_child(mount)
	mount.rotation.y = deg_to_rad(37.0)
	mount.position = socket - mount.basis * Vector3(0, 19.33, 2.98)
	var outward := mount.global_basis.z
	stub.pos = socket + outward * 37.0
	rig.step(0.5)
	var sockets := rig.get_node("GrappleSockets")
	t.eq("%d Hz streamed mount has two faces" % rate, sockets.get_child_count(), 2)
	var front := sockets.get_child(1) as Node3D
	var right := front.get_node("Starboard") as MeshInstance3D
	var left := front.get_node("Port") as MeshInstance3D
	var back := sockets.get_child(0).get_node("Starboard") as MeshInstance3D
	var glow := front.get_node("Glow") as MeshInstance3D
	var vane := front.get_node("VaneRight") as MeshInstance3D
	var first_pose := vane.basis
	rig.step(0.3)
	t.check("%d Hz untargeted semaphore scans above reach" % rate, vane.visible and not vane.basis.is_equal_approx(first_pose) and not glow.visible)
	t.check("%d Hz jaws share mesh on the rotated socket" % rate, front.global_position.is_equal_approx(socket) \
		and front.global_basis.z.is_equal_approx(mount.global_basis.z) and right.mesh == back.mesh and left.mesh == right.mesh)
	t.check("%d Hz never opens outside live reach" % rate, right.position.x == 0.0 and not glow.visible)
	stub.pos = socket + outward * 35.9
	for frame in roundi(rate * 0.2):
		rig.step(delta)
	t.check("%d Hz jaws moving apart halfway" % rate, right.position.x > 0.4 and right.position.x < 0.6 and left.position.x == -right.position.x)
	stub.pos = socket + outward * 38.9
	rig.step(0.5)
	var opened := right.position.x
	t.check("%d Hz holds through hide margin" % rate, opened > 1.0 and glow.visible and back.position.x == 0.0)
	stub.pos = socket + outward * 39.1
	rig.step(0.5)
	stub.pos = socket + outward * 36.1
	rig.step(0.5)
	t.check("%d Hz stays shut on return through margin" % rate, right.position.x == 0.0)
	stub.pos = start
	rig.step(0.5)
	stub.kit.aim = {"state": Augments.AIM_REACH, "point": contact, "socket": socket}
	events.line_state_changed.emit("locked", null, contact, "")
	view.step(delta)
	t.check("%d Hz centred lock" % rate, view.brackets.visible and view.brackets.mesh.get_aabb().get_center().is_equal_approx(socket))
	stub.kit.aim = {"state": Augments.AIM_REACH, "point": contact}
	view.step(delta)
	t.check("%d Hz a bare wall is marked by its ring alone, not a second cage" % rate, not view.brackets.visible)
	stub.kit.aim = {"state": Augments.AIM_REACH, "point": contact, "socket": socket}
	view.step(delta)
	Augments.attach(stub.kit, start, contact, outward)
	events.grapple_fired.emit(contact)
	events.line_state_changed.emit("latched_world", null, contact, "")
	stub.kit.aim = Augments.no_aim()
	var distance := start.distance_to(socket)
	var payout := true
	var joined := true
	var stayed_open := true
	var frames := 0
	while frames < rate and not view.post_ring.visible:
		frames += 1
		stub.pos += stub.vel * delta
		view.step(delta)
		rig.step(delta)
		var vertices: PackedVector3Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var end := (vertices[-2] + vertices[-1]) * 0.5
		joined = joined and end.distance_to(rig.head_node.global_position) < 0.001
		if not view.post_ring.visible:
			stayed_open = stayed_open and right.position.x == opened
			payout = payout and end.distance_to(socket) < distance and not end.is_equal_approx(socket) \
				and not view.bite_spark.visible and not view.cable_taut and view.brackets.visible \
				and view.brackets.mesh.get_aabb().get_center().is_equal_approx(socket) and rig.actuator_state().fluke_deg < 0.0
			distance = end.distance_to(socket)
	t.check("%d Hz head stays joined to cable mesh" % rate, joined)
	t.check("%d Hz jaws wait for flying tip" % rate, stayed_open and right.position.x > 0.0 and right.position.x < opened)
	t.check("%d Hz head travels with flukes folded until impact" % rate, payout)
	t.near("%d Hz long throw duration" % rate, frames * delta, 0.25, delta * 0.51)
	t.check("%d Hz bite seats head, spark and ring together" % rate, view.post_ring.visible and not view.brackets.visible \
		and view.post_ring.mesh.get_aabb().get_center().is_equal_approx(socket) and rig.head_node.global_position.is_equal_approx(socket) \
		and view.bite_spark.visible and view.bite_spark.global_position.is_equal_approx(socket) and rig.actuator_state().fluke_deg == 0.0)
	t.check("%d Hz throw leaves live physics alone" % rate, stub.kit.hooked and stub.kit.anchor == contact \
		and is_equal_approx(stub.kit.rope, start.distance_to(contact)) and stub.vel == Vector3(6, 0, 0))
	for frame in roundi(rate * 0.1) - 1:
		view.step(delta)
		rig.step(delta)
	t.check("%d Hz jaws seat in a tenth of a second" % rate, is_zero_approx(right.position.x) and is_zero_approx(left.position.x))
	t.check("%d Hz vanes fold on bite" % rate, vane.basis.x.y > 0.98)
	t.check("%d Hz catch flash reaches beyond the closed jaws" % rate, view.bite_spark.global_basis.x.length() * 0.48 > 2.68)
	stub.pos = socket - outward * 8.0 + Vector3.DOWN * 12.0
	view.step(delta)
	rig.step(0.5)
	t.check("%d Hz caught face stays bright past the swing" % rate, right.material_override == back.material_override and right.position.x == 0.0 and back.position.x > 1.0)
	var cable: PackedVector3Array = view.cable.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lip := (cable[-6] + cable[-5]) * 0.5 - socket
	t.check("%d Hz side load clears the jaw and ends at the socket" % rate, lip.dot(outward) > 0.5 and lip.y < -2.68 \
		and ((cable[-2] + cable[-1]) * 0.5).is_equal_approx(socket) and stub.kit.anchor == contact)
	for frame in rate / 2:
		view.step(delta)
		rig.step(delta)
	t.check("%d Hz a held cable eye wears its jaws and ring, never the wall's mark" % rate, view.post_ring.visible and not sockets.holding())
	stub.pos = start
	events.grapple_fired.emit(contact)
	view.step(delta)
	rig.step(delta)
	var flying := view.cable_tip
	stub.kit.drop_line()
	events.line_state_changed.emit("let_go", null, contact, "")
	view.step(delta)
	rig.step(delta)
	t.check("%d Hz release reels from the moving tip" % rate, view.cable_tip.distance_to(flying) < 1.0 \
		and view.cable_tip.is_equal_approx(rig.head_node.global_position))
	for frame in ceili(0.3 * rate):
		view.step(delta)
		rig.step(delta)
	t.check("%d Hz jaws reopen on release" % rate, right.position.x > 0.8 and right.position.x < opened)
	t.check("%d Hz no late impact after release" % rate, not view.cable.visible and not view.bite_spark.visible and not view.post_ring.visible)
	var saved := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	Augments.attach(stub.kit, stub.pos, contact, Vector3.BACK)
	events.grapple_fired.emit(contact)
	view.step(delta)
	rig.step(delta)
	t.check("%d Hz reduced motion snaps open on unrelated hit" % rate, right.position.x == opened)
	MotionPrefs.reduced_motion = saved
	t.check("%d Hz reduced motion seats immediately without stale socket" % rate, view.post_ring.visible and view.cable_tip == contact)
	for frame in rate / 2:
		view.step(delta)
		rig.step(delta)
	t.check("%d Hz once held on a wall, the closed ring alone marks the anchor" % rate, not view.post_ring.visible and sockets.holding())
	events.grapple_fired.emit(contact)
	view.step(delta)
	var target := Node3D.new()
	root.add_child(target)
	target.position = Vector3(0, 5, -12)
	Augments.attach(stub.kit, stub.pos, target.position, Vector3.BACK, target)
	events.grapple_fired.emit(target.position)
	events.harpoon_bit.emit(target, target.position)
	view.step(delta)
	rig.step(delta)
	t.check("%d Hz body bite interrupts a cast immediately" % rate, view.collar.visible and view.bite_spark.visible \
		and not view.brackets.visible and view.cable_tip == target.position and rig.head_node.global_position == target.position)
	rows.remove_child(mount)
	t.eq("%d Hz unloading mount removes both faces" % rate, sockets.find_children("Lens", "", true, false).size(), 0)
	rows.add_child(mount)
	var old_face := sockets.get_child(1)
	rig.step(0.5)
	events.stage_entered.emit(1, true)
	t.check("%d Hz retry rebuilds once at rest" % rate, sockets.get_child_count() == 2 and not is_instance_valid(old_face) \
		and is_zero_approx(sockets.get_child(1).get_node("Starboard").position.x))
	events.stage_content_cleared.emit("test")
	rows.add_child(mount.duplicate())
	t.eq("%d Hz no sockets after clear" % rate, sockets.get_child_count(), 0)
	rows.free()
	target.free()
	rig.free()
	view.free()
	camera.free()
	events.free()
	stub.free()


func _check_g0_single_chain_and_universal_hook_chain() -> void:
	t.eq("G0 ChainState.MAX_CHAINS_PER_PILOT == 1", ChainState.MAX_CHAINS_PER_PILOT, 1)
	var classes := ClassDef.all()
	var expected_lines := {
		"pylon_engineer": "bank_shot",
		"runner_gunner": "line_drive",
		"demolitions_caster": "cable_charge",
		"tarn": "claw_drag",
		"tally": "link_clips",
		"remembered_cannon": "cannon_lane_charge",
		"line_splicer": "jumper_splice",
	}
	t.eq("each pilot has a line", classes.size(), expected_lines.size())
	for def in classes:
		var cid := String(def.id)
		t.eq("pilot %s keeps live line_id" % cid, String(def.line_id), String(expected_lines.get(cid, "missing")))
		var stub := StubPlayer.new()
		root.add_child(stub)
		stub.setup_class(def)
		var ev := GameEvents.new()
		var rig := GrappleRig.new()
		root.add_child(rig)
		rig.setup_standalone(stub, ev)
		t.eq("G0 pilot %s owns strictly one hardware rig" % cid, int(rig.parts()["rig_count"]), 1)
		# Universal HOOK-CHAIN: anchor pivot + enemy link + enemy link climbs combo & multiplier.
		stub.chain.link(false, false)
		stub.chain.link(true, false)
		stub.chain.link(true, false)
		var snap: Dictionary = stub.chain.snapshot()
		t.check("G0 pilot %s universal HOOK-CHAIN active" % cid,
			bool(snap["active"]) and int(snap["links"]) == 2 and int(snap["pivots"]) == 1 and float(snap["multiplier"]) > 1.0,
			str(snap))
		rig.free()
		ev.free()
		stub.free()


func _check_g1_pilot_rig_contracts() -> void:
	var expected_frames := {
		"pylon_engineer": "Pod",
		"runner_gunner": "Pod/WeaponRing",
		"demolitions_caster": "Pod",
		"tarn": "Pod/WeaponRing",
		"tally": "Pod",
		"remembered_cannon": "Pod",
		"line_splicer": "Pod",
	}
	for def in ClassDef.all():
		var cid := String(def.id)
		var spec := GrappleRig.spec_for(cid, String(def.line_id))
		t.eq("spec frame for %s" % cid, String(spec["frame"]), String(expected_frames.get(cid, "missing")))
		var stub := StubPlayer.new()
		root.add_child(stub)
		stub.setup_class(def)
		var ev := GameEvents.new()
		var rig := GrappleRig.new()
		root.add_child(rig)
		rig.setup_standalone(stub, ev)
		var p := rig.parts()
		t.check("4 parts present for %s" % cid,
			p["mount"] != null and p["drive"] != null and p["line"] != null and p["head"] != null,
			str(p.keys()))
		t.check("3 sockets present for %s" % cid,
			p["socket_drive"] != null and p["socket_line"] != null and p["socket_head"] != null,
			"sockets bound")
		if String(spec["kind"]) == "glb":
			var paths := GrappleRig.glb_paths_for(String(spec["pilot"]))
			for part_key in ["mount", "drive", "line", "head"]:
				t.check("%s %s GLB exists" % [cid, part_key], ResourceLoader.exists(String(paths[part_key])), String(paths[part_key]))
			var mskel: Skeleton3D = p["mount_skeleton"]
			var hskel: Skeleton3D = p["head_skeleton"]
			t.check("%s has MountRig and HeadRig skeletons" % cid, mskel != null and hskel != null,
				"mount=%s head=%s" % [mskel != null, hskel != null])
			if mskel != null:
				t.check("%s mount bone %s found" % [cid, spec["mount_bone"]],
					mskel.find_bone(String(spec["mount_bone"])) >= 0, String(spec["mount_bone"]))
			if hskel != null:
				for hb in spec["head_bones"]:
					t.check("%s head bone %s found" % [cid, hb], hskel.find_bone(String(hb)) >= 0, String(hb))
		else:
			t.check("tally hardware has copper clamp jaws",
				(p["head"] as Node).find_child("JawTop", true, false) != null and (p["head"] as Node).find_child("JawBot", true, false) != null,
				"JawTop + JawBot")
		rig.free()
		ev.free()
		stub.free()


func _check_drive_turn_payout_and_rewind() -> void:
	var sable := _class_by_id("pylon_engineer")
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(sable)
	var ev := GameEvents.new()
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, ev)

	# Rest: line hidden, drive stationary.
	rig.step(_dt)
	t.check("line hidden at rest", not rig.line_node.visible, "visible=%s" % rig.line_node.visible)
	t.eq("drive idle at rest", rig.drive_direction, 0)

	# Hook & payout: anchor far away and paying out -> positive +X drive spin.
	var anchor := Vector3(0.0, 4.0, -14.0)
	Augments.attach(stub.kit, stub.pos, anchor, Vector3.BACK, null)
	ev.grapple_fired.emit(anchor)
	var before_angle := rig.drive_angle
	for _i in 6:
		stub.pos += Vector3(0.0, 0.0, 0.25)
		rig.step(_dt)
	t.check("line visible while hooked", rig.line_node.visible, "visible=%s" % rig.line_node.visible)
	t.check("payout turns drive positively about +X", rig.drive_angle > before_angle and rig.drive_direction == 1,
		"before=%.3f after=%.3f dir=%d rot_x=%.3f" % [before_angle, rig.drive_angle, rig.drive_direction, rig.drive_node.rotation.x])
	t.near("drive_node.rotation.x tracks drive_angle", rig.drive_node.rotation.x, rig.drive_angle, 0.001)

	# Rewind / winch: winching in -> negative -X drive spin.
	var peak_angle := rig.drive_angle
	stub.kit.winching = true
	for _i in 8:
		stub.pos = stub.pos.move_toward(anchor, 0.3)
		rig.step(_dt)
	t.check("winch/rewind turns drive negatively about -X", rig.drive_angle < peak_angle and rig.drive_direction == -1,
		"peak=%.3f after=%.3f dir=%d rot_x=%.3f" % [peak_angle, rig.drive_angle, rig.drive_direction, rig.drive_node.rotation.x])

	# Clean reset returns drive to 0 and hides line.
	stub.kit.drop_line("let_go")
	rig.reset()
	t.near("reset clears drive_angle", rig.drive_angle, 0.0, 0.0001)
	t.check("reset hides line", not rig.line_node.visible, "visible=%s" % rig.line_node.visible)

	rig.free()
	ev.free()
	stub.free()


func _check_actuator_bones_for_all_pilots() -> void:
	# 1. Sable: lever bites -18 deg on hook, latch opens on release.
	var sable_res := _drive_pilot("pylon_engineer")
	t.near("sable lever bites -18 deg", float(sable_res["hooked"]["lever_deg"]), -18.0, 0.01)
	t.check("sable latch opens on release", float(sable_res["released"]["latch_deg"]) > 10.0, str(sable_res["released"]))

	# 2. Rivet: toggle flips +90 deg on bite, guide traverses with drum spin.
	var rivet_res := _drive_pilot("runner_gunner")
	t.near("rivet toggle flips +90 deg on bite", float(rivet_res["hooked"]["toggle_deg"]), 90.0, 0.01)
	t.check("rivet guide traverses non-zero on drum turn", absf(float(rivet_res["hooked"]["guide_m"])) > 0.001, str(rivet_res["hooked"]))

	# 3. Kest: flukes fold -50 deg on dry-fire flight, open 0 deg on bite; trolley slides on cable_charge.
	var kest_res := _drive_pilot("demolitions_caster")
	t.near("kest flukes fold -50 deg in flight", float(kest_res["dry"]["fluke_deg"]), -50.0, 0.01)
	t.near("kest flukes open 0 deg on bite", float(kest_res["hooked"]["fluke_deg"]), 0.0, 0.01)
	t.check("kest trolley slides on cable_charge", float(kest_res["skill"]["trolley_m"]) > 0.01, str(kest_res["skill"]))

	# 4. Tarn: pawl lifts +20 deg while winding, talons clamp +35 deg on bite.
	var tarn_res := _drive_pilot("tarn")
	t.near("tarn pawl lifts +20 deg while winding", float(tarn_res["hooked"]["pawl_deg"]), 20.0, 0.01)
	t.near("tarn talons clamp +35 deg on bite", float(tarn_res["hooked"]["talon_deg"]), 35.0, 0.01)

	# 5. Cannon: lock turns -25 deg while hooked, cap pops +0.25 m on release.
	var cannon_res := _drive_pilot("remembered_cannon")
	t.near("cannon lock turns -25 deg while hooked", float(cannon_res["hooked"]["lock_deg"]), -25.0, 0.01)
	t.check("cannon cap pops on release", float(cannon_res["released"]["cap_m"]) > 0.05, str(cannon_res["released"]))

	# 6. Tally: jaws clamp closed on bite and open wider on release.
	var tally_res := _drive_pilot("tally")
	t.check("tally jaws clamp tighter on bite than release",
		float(tally_res["hooked"]["jaw_deg"]) < float(tally_res["released"]["jaw_deg"]),
		"hooked=%s released=%s" % [tally_res["hooked"], tally_res["released"]])


func _drive_pilot(class_id: String) -> Dictionary:
	var def := _class_by_id(class_id)
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(def)
	var ev := GameEvents.new()
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, ev)

	# Dry-fire beat
	ev.line_state_changed.emit("dry_fire", null, stub.pos, "")
	rig.step(_dt)
	var dry_state := rig.actuator_state()

	# Hooked + payout beat
	var anchor := Vector3(0.0, 3.0, -12.0)
	Augments.attach(stub.kit, stub.pos, anchor, Vector3.BACK, null)
	ev.grapple_fired.emit(anchor)
	rig.step(_dt)
	rig.step(_dt)
	var hooked_state := rig.actuator_state()

	# Line skill fired beat
	ev.line_skill_fired.emit(String(def.line_id), null, anchor, "world")
	rig.step(0.1)
	var skill_state := rig.actuator_state()

	# Release beat
	stub.kit.drop_line("let_go")
	ev.grapple_released.emit()
	ev.line_state_changed.emit("let_go", null, anchor, "")
	rig.step(_dt)
	var released_state := rig.actuator_state()

	rig.free()
	ev.free()
	stub.free()
	return {"dry": dry_state, "hooked": hooked_state, "skill": skill_state, "released": released_state}


func _check_actuator_world_space_directions() -> void:
	# 1. Rivet guide slides horizontally along Godot -Z (Blender +Y), never vertically along Godot Y.
	var rivet_stub := StubPlayer.new()
	root.add_child(rivet_stub)
	rivet_stub.setup_class(_class_by_id("runner_gunner"))
	var rivet_ev := GameEvents.new()
	var rivet_rig := GrappleRig.new()
	root.add_child(rivet_rig)
	rivet_rig.setup_standalone(rivet_stub, rivet_ev)
	var g_idx := rivet_rig.mount_skeleton.find_bone("guide")
	var g_rest := rivet_rig.mount_skeleton.get_bone_global_pose(g_idx).origin
	var anchor := Vector3(0.0, 3.0, -12.0)
	Augments.attach(rivet_stub.kit, rivet_stub.pos, anchor, Vector3.BACK, null)
	rivet_ev.grapple_fired.emit(anchor)
	rivet_rig.step(_dt)
	rivet_rig.step(_dt)
	var g_delta := rivet_rig.mount_skeleton.get_bone_global_pose(g_idx).origin - g_rest
	t.check("rivet guide slides horizontally along Godot Z (zero vertical Y drift)",
		absf(g_delta.z) > 0.005 and absf(g_delta.y) < 0.0005 and absf(g_delta.x) < 0.0005,
		"delta=%s" % str(g_delta))
	rivet_rig.free()
	rivet_ev.free()
	rivet_stub.free()

	# 2. Kest trolley slides forward along Godot -Z (zero vertical drift) & flukes fold radially inward.
	var kest_stub := StubPlayer.new()
	root.add_child(kest_stub)
	kest_stub.setup_class(_class_by_id("demolitions_caster"))
	var kest_ev := GameEvents.new()
	var kest_rig := GrappleRig.new()
	root.add_child(kest_rig)
	kest_rig.setup_standalone(kest_stub, kest_ev)
	var tr_idx := kest_rig.mount_skeleton.find_bone("trolley")
	var tr_rest := kest_rig.mount_skeleton.get_bone_global_pose(tr_idx).origin
	var f_rest_dirs: Array[Vector3] = []
	for k in 3:
		var f_idx := kest_rig.head_skeleton.find_bone("fluke.%d" % k)
		var phi := float(GrappleRig.KEST_FLUKE_PHIS[k])
		# Blender radial (cos(phi), 0, sin(phi)) maps in Godot skeleton space to (cos(phi), sin(phi), 0).
		var tip_local := Vector3(cos(phi), 0.0, sin(phi)) * 0.25
		f_rest_dirs.append(kest_rig.head_skeleton.get_bone_global_pose(f_idx) * tip_local)
	kest_ev.line_state_changed.emit("dry_fire", null, kest_stub.pos, "")
	kest_rig.step(_dt)
	var f_axes: Array[Quaternion] = []
	var flukes_converged := true
	for k in 3:
		var f_idx := kest_rig.head_skeleton.find_bone("fluke.%d" % k)
		var phi := float(GrappleRig.KEST_FLUKE_PHIS[k])
		var tip_local := Vector3(cos(phi), 0.0, sin(phi)) * 0.25
		var p_after: Vector3 = kest_rig.head_skeleton.get_bone_global_pose(f_idx) * tip_local
		var p_before: Vector3 = f_rest_dirs[k]
		# Folding -50 deg about tg tilts the radial tip inward/backward along shaft (distinct per fluke).
		f_axes.append(kest_rig.head_skeleton.get_bone_pose_rotation(f_idx))
		if Vector2(p_after.x, p_after.y).length() >= Vector2(p_before.x, p_before.y).length():
			flukes_converged = false
	var flukes_distinct := not f_axes[0].is_equal_approx(f_axes[1]) and not f_axes[1].is_equal_approx(f_axes[2]) and not f_axes[0].is_equal_approx(f_axes[2])
	t.check("kest flukes fold radially inward about 3 distinct tangent axes", flukes_converged and flukes_distinct,
		"converged=%s distinct=%s" % [flukes_converged, flukes_distinct])
	Augments.attach(kest_stub.kit, kest_stub.pos, anchor, Vector3.BACK, null)
	kest_ev.grapple_fired.emit(anchor)
	kest_ev.line_skill_fired.emit("cable_charge", null, anchor, "world")
	kest_rig.step(0.15)
	var tr_delta := kest_rig.mount_skeleton.get_bone_global_pose(tr_idx).origin - tr_rest
	t.check("kest trolley slides forward along Godot -Z (zero vertical drift)",
		tr_delta.z < -0.02 and absf(tr_delta.y) < 0.0005 and absf(tr_delta.x) < 0.0005,
		"delta=%s" % str(tr_delta))
	kest_rig.free()
	kest_ev.free()
	kest_stub.free()

	# 3. Tarn talons clamp radially inward (toward -rad) about 3 distinct tangent axes.
	var tarn_stub := StubPlayer.new()
	root.add_child(tarn_stub)
	tarn_stub.setup_class(_class_by_id("tarn"))
	var tarn_ev := GameEvents.new()
	var tarn_rig := GrappleRig.new()
	root.add_child(tarn_rig)
	tarn_rig.setup_standalone(tarn_stub, tarn_ev)
	var t_before: Array[Vector3] = []
	for k in 3:
		var t_idx := tarn_rig.head_skeleton.find_bone("talon.%d" % k)
		var tip_local := Vector3(0.0, 0.25, 0.0)
		t_before.append(tarn_rig.head_skeleton.get_bone_global_pose(t_idx) * tip_local)
	Augments.attach(tarn_stub.kit, tarn_stub.pos, anchor, Vector3.BACK, null)
	tarn_ev.grapple_fired.emit(anchor)
	tarn_rig.step(_dt)
	var t_axes: Array[Quaternion] = []
	var talons_inward := true
	for k in 3:
		var t_idx := tarn_rig.head_skeleton.find_bone("talon.%d" % k)
		var phi := float(GrappleRig.TARN_TALON_PHIS[k])
		# Blender radial (cos(phi), 0, sin(phi)) maps in Godot skeleton space to (cos(phi), sin(phi), 0).
		var rad_godot := Vector3(cos(phi), sin(phi), 0.0)
		var tip_local := Vector3(0.0, 0.25, 0.0)
		var p_after: Vector3 = tarn_rig.head_skeleton.get_bone_global_pose(t_idx) * tip_local
		var p_before: Vector3 = t_before[k]
		t_axes.append(tarn_rig.head_skeleton.get_bone_pose_rotation(t_idx))
		# Clamping +35 deg about tg rotates the +Y talon tip strictly inward toward -rad_godot.
		if (p_after - p_before).dot(rad_godot) >= -0.05:
			talons_inward = false
	var talons_distinct := not t_axes[0].is_equal_approx(t_axes[1]) and not t_axes[1].is_equal_approx(t_axes[2]) and not t_axes[0].is_equal_approx(t_axes[2])
	t.check("tarn talons clamp radially inward about 3 distinct tangent axes", talons_inward and talons_distinct,
		"inward=%s distinct=%s" % [talons_inward, talons_distinct])
	tarn_rig.free()
	tarn_ev.free()
	tarn_stub.free()

	# 4. Sable lever rotates about Godot Z axis (Blender Y).
	var sab_stub := StubPlayer.new()
	root.add_child(sab_stub)
	sab_stub.setup_class(_class_by_id("pylon_engineer"))
	var sab_ev := GameEvents.new()
	var sab_rig := GrappleRig.new()
	root.add_child(sab_rig)
	sab_rig.setup_standalone(sab_stub, sab_ev)
	var lev_idx := sab_rig.mount_skeleton.find_bone("lever")
	var lev_rest_basis := sab_rig.mount_skeleton.get_bone_global_pose(lev_idx).basis
	Augments.attach(sab_stub.kit, sab_stub.pos, anchor, Vector3.BACK, null)
	sab_ev.grapple_fired.emit(anchor)
	sab_rig.step(_dt)
	var lev_rel := lev_rest_basis.inverse() * sab_rig.mount_skeleton.get_bone_global_pose(lev_idx).basis
	t.check("sable lever rotates about Godot Z axis (Blender Y)",
		absf(lev_rel.y.y) > 0.999 and absf(lev_rel.x.z) > 0.25,
		"lev_rel_y=%s lev_rel_x=%s" % [str(lev_rel.y), str(lev_rel.x)])
	sab_rig.free()
	sab_ev.free()
	sab_stub.free()

	# 4. Cannon cap pops backward off tail along Godot +Z (Blender -Y) and lock rotates about Godot Z axis.
	var can_stub := StubPlayer.new()
	root.add_child(can_stub)
	can_stub.setup_class(_class_by_id("remembered_cannon"))
	var can_ev := GameEvents.new()
	var can_rig := GrappleRig.new()
	root.add_child(can_rig)
	can_rig.setup_standalone(can_stub, can_ev)
	var cap_idx := can_rig.head_skeleton.find_bone("cap")
	var lock_idx := can_rig.mount_skeleton.find_bone("lock")
	var cap_rest := can_rig.head_skeleton.get_bone_global_pose(cap_idx).origin
	var lock_rest_basis := can_rig.mount_skeleton.get_bone_global_pose(lock_idx).basis
	Augments.attach(can_stub.kit, can_stub.pos, anchor, Vector3.BACK, null)
	can_ev.grapple_fired.emit(anchor)
	can_rig.step(_dt)
	var lock_rel := lock_rest_basis.inverse() * can_rig.mount_skeleton.get_bone_global_pose(lock_idx).basis
	# Bone-local Y maps to Godot -Z, so global Z column stays invariant (|dot(z, z)| ~ 1) while X/Y roll.
	t.check("cannon lock rotates about Godot Z axis (Blender Y)",
		absf(lock_rel.y.y) > 0.999 and absf(lock_rel.x.z) > 0.35,
		"lock_rel_y=%s lock_rel_x=%s" % [str(lock_rel.y), str(lock_rel.x)])
	can_stub.kit.drop_line("let_go")
	can_ev.grapple_released.emit()
	can_ev.line_state_changed.emit("let_go", null, anchor, "")
	can_rig.step(_dt)
	var cap_delta := can_rig.head_skeleton.get_bone_global_pose(cap_idx).origin - cap_rest
	t.check("cannon cap pops backward off tail along Godot +Z (zero vertical drift)",
		cap_delta.z > 0.15 and absf(cap_delta.y) < 0.0005 and absf(cap_delta.x) < 0.0005,
		"delta=%s" % str(cap_delta))
	can_rig.free()
	can_ev.free()
	can_stub.free()


func _check_tally_copper_palette_law() -> void:
	var tally := _class_by_id("tally")
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(tally)
	var ev := GameEvents.new()
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, ev)
	var forbidden := [Palette.HAZARD, Palette.KINDNESS, Palette.ANCIENT]
	var bad_found := false
	var copper_or_amber := 0
	for part in [rig.mount_node, rig.drive_node, rig.line_node, rig.head_node]:
		for node in (part as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var mat := mi.material_override as StandardMaterial3D
			if mat == null:
				continue
			if mat.albedo_color.is_equal_approx(Palette.COPPER) or mat.albedo_color.is_equal_approx(Palette.AMBER):
				copper_or_amber += 1
			for f: Color in forbidden:
				if mat.albedo_color.is_equal_approx(f):
					bad_found = true
	t.check("tally hardware uses warm copper/amber and zero HAZARD/KINDNESS/ANCIENT",
		copper_or_amber >= 4 and not bad_found, "copper_amber=%d bad=%s" % [copper_or_amber, bad_found])
	rig.free()
	ev.free()
	stub.free()


func _check_tadr008_committed_geometry_before_hit() -> void:
	var sable := _class_by_id("pylon_engineer")
	var stub := StubPlayer.new()
	root.add_child(stub)
	stub.setup_class(sable)
	var ev := GameEvents.new()
	var rig := GrappleRig.new()
	root.add_child(rig)
	rig.setup_standalone(stub, ev)

	# No aim -> hidden.
	stub.kit.aim = Augments.no_aim()
	rig.step(_dt)
	t.eq("no aim hides committed geometry", String(rig.committed_geometry()["phase"]), "none")

	# Aim locked BEFORE hit -> visible committed aim geometry matching kit.aim.point verbatim.
	var aim_pt := Vector3(3.0, 5.0, -11.0)
	stub.kit.aim = {"state": Augments.AIM_REACH, "point": aim_pt, "normal": Vector3.BACK}
	rig.step(_dt)
	var pre := rig.committed_geometry()
	t.check("TADR-008 draws committed aim geometry BEFORE hit",
		bool(pre["visible"]) and String(pre["phase"]) == "aim" and (pre["point"] as Vector3).is_equal_approx(aim_pt),
		str(pre))

	# Hooked -> latched committed geometry matching kit.anchor verbatim.
	var anchor := Vector3(3.0, 5.0, -11.0)
	Augments.attach(stub.kit, stub.pos, anchor, Vector3.BACK, null)
	rig.step(_dt)
	var latched := rig.committed_geometry()
	t.check("TADR-008 draws committed latched geometry at anchor",
		bool(latched["visible"]) and String(latched["phase"]) == "latched" and (latched["point"] as Vector3).is_equal_approx(anchor),
		str(latched))

	rig.free()
	ev.free()
	stub.free()


func _check_real_player_ball_snapshot() -> void:
	var ev := GameEvents.new()
	var pb := PlayerBall.new()
	root.add_child(pb)
	pb.setup(Tuning.new(), ev, Vector3.ZERO)
	pb.fit_class(_class_by_id("runner_gunner"))
	var snap := pb.grapple_rig_state()
	t.eq("PlayerBall.active_line_id matches Rivet line_drive", pb.active_line_id(), "line_drive")
	t.eq("PlayerBall.grapple_rig_state class_id", String(snap["class_id"]), "runner_gunner")
	t.eq("PlayerBall.grapple_rig_state line_id", String(snap["line_id"]), "line_drive")
	t.check("PlayerBall.grapple_rig_state exposes single chain snapshot", snap["chain"] is Dictionary and snap["chain"].has("combo"), str(snap["chain"]))
	pb.free()
	ev.free()


static func _class_by_id(id: String) -> Resource:
	for def in ClassDef.all():
		if String(def.id) == id:
			return def
	return ClassDef.all()[0]
