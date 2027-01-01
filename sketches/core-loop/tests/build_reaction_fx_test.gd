extends SceneTree

const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const Vanes := preload("res://src/presentation/active_fx.gd")
const Relay := preload("res://src/presentation/active_fx_relay.gd")
const Gear := preload("res://src/build/crafted_ball_gear.gd")
const Dynamo := preload("res://src/build/fusion_dynamo.gd")
const Field := preload("res://src/build/element_field.gd")
const Elements := preload("res://src/build/elements.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")
const CENTER := Vector3(30.0, 5.0, -9.0)

class TimedField extends Field:
	func advance(seconds: float) -> void:
		_process(seconds)


class Loadout:
	var field := Field.new()

	func active_synergies() -> Array:
		return ["storm_lattice", "glacier_hull", "thermal_shock"]


var checks := T.new("build_reaction_fx_test")
var plant := T.plant_active("--plant-reaction-fx")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var motion_before := MotionPrefs.reduced_motion
	var flash_before := FlashGuard.on
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	_check_loadout()
	_check_shared_shaders()
	_check_casts()
	_check_landing()
	for hz in [60, 90, 120]:
		_check_relay(hz)
		_check_bare(hz)
		_check_salvo(hz)
		_check_contacts(hz)
		_check_dynamo(hz)
	_check_field()
	MotionPrefs.reduced_motion = motion_before
	FlashGuard.on = flash_before
	quit(checks.verdict())


func _check_loadout() -> void:
	checks.eq("empty shell has no fins", Vanes.loadout([], [], [], {}), [])
	checks.eq("relic arms a striker pair", Vanes.loadout([], [], [], {"crater_heart": 1}), ["kinetic"])
	var stacks := ["glacier_hull", "pinwheel", "thermal_shock", "storm_lattice"]
	var sockets := Vanes.loadout(stacks, ["vent_louvre", "splash_skirt"], [], {"crater_heart": 1})
	checks.eq("overlapping builds use three stable pairs", sockets, ["arc", "frost", "heat"])
	stacks.reverse()
	checks.eq("swap order cannot reorder the sockets", Vanes.loadout(stacks, ["vent_louvre"], [], {}), sockets)
	var shapes := {}
	for form in Vanes.TINTS:
		var mesh := Gear.vane_mesh("arc" if plant else form)
		shapes[hash(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])] = true
		checks.check("cached vane " + form, mesh == Gear.vane_mesh(form))
	checks.eq("shapes remain distinct without tint", shapes.size(), 4)


@warning_ignore_start("return_value_discarded", "unsafe_property_access", "unsafe_method_access", "unsafe_cast", "untyped_declaration", "missing_await")
# PLANT --plant-shader-copy -> [warm and live vanes share one shader], [warm and live fusion dynamos share one shader]
func _check_shared_shaders() -> void:
	var copy_plant := T.plant_active("--plant-shader-copy")
	var events := GameEvents.new()
	var warm_vane := Vanes.warm_view()
	var warm_vane_mat := warm_vane.material_override as ShaderMaterial
	var rig_a := Vanes.new()
	var rig_b := Vanes.new()
	root.add_child(rig_a)
	root.add_child(rig_b)
	rig_a.setup({"events": events})
	rig_b.setup({"events": events})
	rig_a.set_process(false)
	rig_b.set_process(false)
	var vane_mat_a := (rig_a.get_node("Vane0") as MeshInstance3D).material_override as ShaderMaterial
	var vane_mat_b := (rig_b.get_node("Vane0") as MeshInstance3D).material_override as ShaderMaterial
	if copy_plant:
		var copied := Shader.new()
		copied.code = Vanes.VANE_SHADER.code
		vane_mat_a.shader = copied
	var vanes_same_shader := (
		warm_vane_mat != null
		and vane_mat_a != null
		and vane_mat_b != null
		and warm_vane_mat.shader == Vanes.VANE_SHADER
		and vane_mat_a.shader == Vanes.VANE_SHADER
		and vane_mat_b.shader == Vanes.VANE_SHADER
		and warm_vane_mat.shader.get_rid().is_valid()
		and warm_vane_mat.shader.get_rid() == vane_mat_a.shader.get_rid()
		and vane_mat_a.shader.get_rid() == vane_mat_b.shader.get_rid()
	)
	var vanes_distinct_mats := warm_vane_mat != vane_mat_a and vane_mat_a != vane_mat_b and warm_vane_mat != vane_mat_b
	checks.check("warm and live vanes share one shader", vanes_same_shader and vanes_distinct_mats)
	warm_vane.free()
	rig_a.free()
	rig_b.free()
	events.free()

	var warm_views := Field.extra_warm_views_part(3)
	var warm_dynamo_mat := (warm_views[0] as MeshInstance3D).material_override as ShaderMaterial if not warm_views.is_empty() else null
	var dynamo_a := Dynamo.new()
	var dynamo_b := Dynamo.new()
	var node_a := MeshInstance3D.new()
	var node_b := MeshInstance3D.new()
	dynamo_a.light(node_a, Vector2(1.0, 3.0), Field.HEAT, Field.FROST)
	dynamo_b.light(node_b, Vector2(0.0, 2.0), Field.HEAT, Field.FROST)
	var dynamo_mat_a := node_a.material_override as ShaderMaterial
	var dynamo_mat_b := node_b.material_override as ShaderMaterial
	if copy_plant:
		var copied_dynamo := Shader.new()
		copied_dynamo.code = Dynamo.SHADER.code
		dynamo_mat_a.shader = copied_dynamo
	var dynamos_same_shader := (
		warm_dynamo_mat != null
		and dynamo_mat_a != null
		and dynamo_mat_b != null
		and warm_dynamo_mat.shader == Dynamo.SHADER
		and dynamo_mat_a.shader == Dynamo.SHADER
		and dynamo_mat_b.shader == Dynamo.SHADER
		and warm_dynamo_mat.shader.get_rid().is_valid()
		and warm_dynamo_mat.shader.get_rid() == dynamo_mat_a.shader.get_rid()
		and dynamo_mat_a.shader.get_rid() == dynamo_mat_b.shader.get_rid()
	)
	var dynamos_distinct_mats := warm_dynamo_mat != dynamo_mat_a and dynamo_mat_a != dynamo_mat_b and warm_dynamo_mat != dynamo_mat_b
	checks.check("warm and live fusion dynamos share one shader", dynamos_same_shader and dynamos_distinct_mats)
	for view in warm_views:
		view.free()
	node_a.free()
	node_b.free()
@warning_ignore_restore("return_value_discarded", "unsafe_property_access", "unsafe_method_access", "unsafe_cast", "untyped_declaration", "missing_await")


func _check_casts() -> void:
	var events := GameEvents.new()
	var rig := Vanes.new()
	root.add_child(rig)
	rig.setup({"events": events})
	rig.set_process(false)
	var patterns := {}
	for id in ActiveDefs.ROWS:
		events.active_fired.emit(id, CENTER, 1)
		rig.step(0.01, CENTER, Basis.IDENTITY, 15.0)
		var pattern := PackedStringArray()
		var mirrored := true
		for slot in Vanes.SOCKETS.size():
			var right := rig.get_child(slot * 2) as MeshInstance3D
			var left := rig.get_child(slot * 2 + 1) as MeshInstance3D
			if not right.visible:
				mirrored = mirrored and not left.visible
				continue
			pattern.append(right.mesh.resource_name)
			mirrored = mirrored and left.visible and right.mesh == left.mesh and Vector2(right.position.x, right.position.y).length() > 0.95 and is_equal_approx(left.position.x, -right.position.x)
		checks.check("paired cast outside the cockpit: " + id, mirrored and rig.visible and rig.global_position == CENTER and not pattern.is_empty())
		patterns["/".join(pattern)] = true
	checks.eq("each active has its own silhouette", patterns.size(), ActiveDefs.ROWS.size())
	checks.eq("all shots reuse six nodes", rig.get_child_count(), 6)
	for hz in [60, 90, 120]:
		events.active_fired.emit("glass_lance", CENTER, 1)
		var ticks := floori(Vanes.CAST_TIME * hz)
		for tick in ticks:
			rig.step(1.0 / hz, CENTER, Basis.IDENTITY, 0.0)
		checks.check("cast still live at %d Hz" % hz, rig.visible)
		rig.step(1.0 / hz, CENTER, Basis.IDENTITY, 0.0)
		if plant:
			rig.visible = true
		checks.check("cast expires at %d Hz" % hz, not rig.visible)
	MotionPrefs.reduced_motion = true
	FlashGuard.on = true
	events.active_fired.emit("lift_pulse", CENTER, 1)
	rig.step(0.01, CENTER, Basis.IDENTITY, 40.0)
	var vane := rig.get_child(0) as MeshInstance3D
	var pose := vane.transform
	rig.step(0.20, CENTER, Basis.IDENTITY, 0.0)
	var drive: Vector4 = vane.get_instance_shader_parameter(&"drive")
	checks.check("reduced cast holds still and caps light", pose == vane.transform and drive.x == 0.0 and is_equal_approx(drive.z, FlashGuard.INFO_SHARE))
	events.stage_content_cleared.emit("reset")
	rig.step(0.0, CENTER, Basis.IDENTITY, 0.0)
	checks.check("clear cancels mid-cast", not rig.visible)
	rig.free()
	events.free()
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false


# The leap is one strand, its forks and the light at its ends, and it tells each machine it reaches exactly once.
func _check_landing() -> void:
	var events := GameEvents.new()
	var rig := Vanes.new()
	root.add_child(rig)
	rig.setup({"events": events})
	rig.set_process(false)
	var first := Node3D.new()
	var second := Node3D.new()
	root.add_child(first)
	root.add_child(second)
	first.global_position = CENTER + Vector3(-4.0, 0.0, -6.0)
	second.global_position = CENTER + Vector3(3.0, 1.0, -8.0)
	var reached: Array = []
	rig.landed.connect(func(target: Node3D): reached.append(target))
	events.active_fired.emit("magnet_sling", CENTER, 2)
	events.enemy_struck.emit(first, "arc", 1.0)
	events.enemy_struck.emit(second, "arc", 1.0)
	var parts := 0.0
	for tick in 60:
		rig.step(1.0 / 60.0, CENTER, Basis.IDENTITY, 0.0)
		var relay := rig.get_node_or_null("Leap/VaneRelay") as MeshInstance3D
		if relay != null and relay.mesh != null and parts == 0.0:
			for vertex: Vector3 in relay.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				parts = maxf(parts, vertex.z)
	checks.check("the leap lands once on each machine, with no disc, claws or ring of its own",
		reached == [first, second] and is_equal_approx(parts, Relay.BRANCHES), "%d landings, last part %.0f" % [reached.size(), parts])
	for node in [rig, first, second, events]:
		node.free()


# How far an arm points behind the ball: 1 straight back, -1 straight ahead.
func _behind(arm: MeshInstance3D) -> float:
	return arm.transform.basis.x.z


func _check_relay(hz: int) -> void:
	var events := GameEvents.new()
	var rig := Vanes.new()
	root.add_child(rig)
	rig.setup({"events": events})
	rig.set_process(false)
	var first := Node3D.new()
	var second := Node3D.new()
	root.add_child(first)
	root.add_child(second)
	first.global_position = CENTER + Vector3(-4.0, 0.0, -6.0)
	second.global_position = CENTER + Vector3(3.0, 1.0, -8.0)
	var anchor := first.global_position + Vector3.UP * 0.65
	var destination := second.global_position + Vector3.UP * 0.65
	events.active_fired.emit("magnet_sling", CENTER, 2)
	events.shot_fired.emit("arc_caster", CENTER, CENTER + Vector3.FORWARD * 70.0)
	events.enemy_struck.emit(second if plant else first, "arc", 1.0)
	events.enemy_struck.emit(first, "arc", 1.0)
	events.enemy_struck.emit(first, "arc", 1.0)
	events.enemy_struck.emit(second, "arc", 1.0)
	events.cause_fired.emit("linked_spiral", first, first.global_position)
	var relay := rig.get_node("Leap/VaneRelay") as MeshInstance3D
	var left := rig.get_node("Vane1") as MeshInstance3D
	var right := rig.get_node("Vane0") as MeshInstance3D
	var launch := Vector3.ZERO
	var suffix := " at %d Hz" % hz
	for tick in range(1, hz):
		var center := CENTER + Vector3.BACK * (float(tick) / hz) * 12.0
		rig.step(1.0 / hz, center, Basis.IDENTITY, 35.0)
		if tick == roundi(hz * 0.06):
			checks.check("windup cocks one arm back before launch" + suffix, not relay.visible and _behind(left) > _behind(right) + 0.08)
		elif tick == roundi(hz * 0.16):
			launch = relay.global_position
			var fired: Vector4 = left.get_instance_shader_parameter(&"drive")
			var idle: Vector4 = (left if plant else right).get_instance_shader_parameter(&"drive")
			checks.check("only the firing arm swings round and throws its rod" + suffix, _behind(left) < _behind(right) - 1.0 and fired.x > 0.3 and fired.y > 0.5 and idle.x == 0.0 and idle.y < 0.3)
			checks.check("bolt departs from firing side" + suffix, relay.visible and launch.x < CENTER.x - 1.1 and (launch + relay.get_instance_shader_parameter(&"span")).is_equal_approx(anchor))
			first.free()
			second.free()
		elif tick == roundi(hz * 0.27):
			var beat: Vector3 = relay.get_instance_shader_parameter(&"beat")
			if plant:
				relay.global_position = center
			checks.check("impact holds in world space before jumping" + suffix, relay.visible and relay.global_position.is_equal_approx(launch) and beat.x == 1.0 and beat.y > 0.0)
		elif tick == roundi(hz * 0.41):
			var beat: Vector3 = relay.get_instance_shader_parameter(&"beat")
			checks.check("second hop skips duplicates and keeps both contacts" + suffix, relay.visible and relay.global_position.is_equal_approx(anchor) and (relay.global_position + relay.get_instance_shader_parameter(&"span")).is_equal_approx(destination) and beat.x < 1.0)
			if plant:
				left.basis = left.basis * Basis(Vector3.UP, 0.4)
			checks.check("vane recovers before second impact" + suffix, is_equal_approx(_behind(left), _behind(right)) and left.get_instance_shader_parameter(&"drive").x == 0.0)
		elif tick == roundi(hz * 0.63):
			if plant:
				relay.visible = true
			checks.check("no extra hop after repeated fragments" + suffix, not relay.visible and not rig.visible)
	events.active_fired.emit("glass_lance", CENTER, 1)
	events.enemy_struck.emit(rig, "rocket" if plant else "lance", 1.0)
	rig.step(0.15, CENTER, Basis.IDENTITY, 0.0)
	var tint: Color = relay.get_instance_shader_parameter(&"enamel")
	checks.check("next cast reuses relay with frost profile" + suffix, rig.get_child_count() == 7 and relay.visible and tint == Vanes.TINTS.frost)
	if not plant:
		events.stage_content_cleared.emit("reset")
	checks.check("stage clear cancels live hop" + suffix, not relay.visible)
	events.stage_content_cleared.emit("reset")
	if not plant:
		events.evolution_fired.emit("cross_split")
	events.active_fired.emit("lift_pulse", CENTER, 1)
	events.enemy_struck.emit(rig, "arc", 1.0)
	for tick in roundi(0.23 * hz):
		rig.step(1.0 / hz, CENTER, Basis.IDENTITY, 0.0)
	checks.check("fused clears before launch" + suffix, not relay.visible)
	rig.step(0.08, CENTER, Basis.IDENTITY, 0.0)
	checks.check("post-fusion bolt in flight" + suffix, relay.visible and relay.get_instance_shader_parameter(&"beat").x < 1.0)
	events.stage_content_cleared.emit("reset")
	MotionPrefs.reduced_motion = not plant
	events.active_fired.emit("glass_lance", CENTER, 1)
	events.enemy_struck.emit(rig, "lance", 1.0)
	rig.step(0.15, CENTER, Basis.IDENTITY, 0.0)
	checks.check("reduced motion omits travelling relay" + suffix, not relay.visible)
	MotionPrefs.reduced_motion = false
	rig.free()
	events.free()


# A ball with nothing aboard: no cast, no loadout, only its weapon's blow.
func _check_bare(hz: int) -> void:
	var events := GameEvents.new()
	var rig := Vanes.new()
	root.add_child(rig)
	rig.setup({"events": events})
	rig.set_process(false)
	var wrong := PackedStringArray()
	for kind: String in ["arc", "lance", "runner", "cannon"]:
		events.enemy_struck.emit(rig, kind, 1.0)
		if plant:
			events.stage_content_cleared.emit("reset")
		var relay := rig.get_node("Leap/VaneRelay") as MeshInstance3D
		var drawn := false
		# Arms that blink on a bare ball would also swing a pilot's own claws to the camera's side and back.
		var arms := false
		for tick: int in hz:
			rig.step(1.0 / hz, CENTER, Basis.IDENTITY, 0.0)
			drawn = drawn or relay.is_visible_in_tree()
			arms = arms or rig.visible
		if not drawn or arms or relay.visible:
			wrong += PackedStringArray([kind])
	var _ok := checks.check("bare ball's strike leaps and ends at %d Hz" % hz, wrong.is_empty(), "wrong: " + ", ".join(wrong))
	rig.free()
	events.free()


func _check_salvo(hz: int) -> void:
	var events := GameEvents.new()
	var rig := Vanes.new()
	root.add_child(rig)
	rig.setup({"events": events})
	rig.set_process(false)
	events.active_fired.emit("lift_pulse" if plant else "scrap_rocket", CENTER, 1)
	var first := rig.get_node("Vane0") as MeshInstance3D
	var last := rig.get_node("Vane4") as MeshInstance3D
	var suffix := " at %d Hz" % hz
	for tick in range(1, roundi(0.44 * hz) + 1):
		rig.step(1.0 / hz, CENTER, Basis.IDENTITY, 0.0)
		if tick == roundi(0.135 * hz):
			var trailing := first if plant else last
			checks.check("salvo winds rear pair while front kicks" + suffix, first.get_instance_shader_parameter(&"drive").x > 0.5 and trailing.get_instance_shader_parameter(&"drive").x < 0.1)
		elif tick == roundi(0.22 * hz):
			checks.check("rear pair strikes with its burner" + suffix, last.get_instance_shader_parameter(&"drive").x > 0.5 and last.mesh == Gear.vane_mesh("heat"))
	if plant:
		events.active_fired.emit("scrap_rocket", CENTER, 1)
		rig.step(0.14, CENTER, Basis.IDENTITY, 0.0)
	checks.check("tails settle before stowing" + suffix, first.get_instance_shader_parameter(&"drive").x == 0.0 and last.get_instance_shader_parameter(&"drive").x < 0.05)
	rig.free()
	events.free()


func _check_contacts(hz: int) -> void:
	var suffix := " at %d Hz" % hz
	var field := TimedField.new()
	root.add_child(field)
	field.setup(null)
	field.set_process(false)
	field.zap_line(CENTER, CENTER + Vector3.RIGHT)
	var first := field.get_child(-1)
	field.zap_line(CENTER + Vector3.RIGHT, CENTER + Vector3.BACK)
	var second := field.get_child(-1)
	if T.plant_active("--plant-early-arc"):
		second.visible = true
	checks.check("secondary waits for first bolt" + suffix, first.visible and not second.visible)
	for tick in ceili(Field.ZAP_SPACING * hz):
		field.advance(1.0 / hz)
	checks.check("second arc starts as first fades" + suffix, second.visible and first.get_instance_shader_parameter(&"life") < 0.5)
	field.free()


func _check_dynamo(hz: int) -> void:
	var build := Loadout.new()
	var field := build.field
	root.add_child(field)
	field.setup(null)
	field.set_process(false)
	var events := GameEvents.new()
	var rig := Vanes.new()
	root.add_child(rig)
	var run := {"panels": ["vent_louvre", "splash_skirt"], "parts": [], "relics": {}}
	rig.setup({"events": events, "build": build, "run": run})
	rig.set_process(false)
	rig.sync_loadout()
	var vane := rig.get_child(0) as MeshInstance3D
	rig.step(0.01, CENTER, Basis.IDENTITY, 0.0)
	var idle: Vector4 = vane.get_instance_shader_parameter(&"drive")
	events.boosted.emit(Vector3.FORWARD)
	for tick in hz:
		rig.step(1.0 / hz, CENTER, Basis.IDENTITY, 40.0)
		if tick == roundi(0.15 * hz):
			if T.plant_active("--plant-idle-bolt"):
				vane.scale *= 2.0
			checks.check("boost keeps compact quiet fins at %d Hz" % hz, vane.scale.x < 1.01 and _behind(vane) > 0.7 and idle == vane.get_instance_shader_parameter(&"drive"))
	var target := Node3D.new()
	root.add_child(target)
	target.add_to_group("enemy")
	target.global_position = CENTER
	var other := Node3D.new()
	root.add_child(other)
	other.global_position = CENTER + Vector3.LEFT
	field.touch(target, "arc")
	var fusion := field.touch(target, "heat")
	var zone: MeshInstance3D = fusion.preview
	var ring := zone.mesh
	var origin := zone.global_position
	var strike := CENTER + Vector3.UP * 0.55 - origin
	var suffix := " at %d Hz" % hz
	for tick in range(1, roundi(3.30 * hz) + 1):
		field.step(1.0 / hz)
		rig.step(1.0 / hz, CENTER + Vector3.BACK * (18.0 * tick / hz), Basis.IDENTITY, 0.0)
		if tick == roundi(0.30 * hz):
			if plant:
				zone.set_instance_shader_parameter(&"forms", Vector2.ONE)
			checks.check("lead ring becomes two live crests" + suffix, zone.mesh != ring and zone.get_instance_shader_parameter(&"forms") == Vector2(1, 3) and zone.get_instance_shader_parameter(&"cycle").y > 0.95)
			target.global_position += Vector3.RIGHT * 2.0
			if not plant:
				other.add_to_group("enemy")
		elif tick == roundi(0.66 * hz):
			if plant:
				zone.set_instance_shader_parameter(&"strike", strike + Vector3.RIGHT * 2.0)
			var cycle: Vector4 = zone.get_instance_shader_parameter(&"cycle")
			checks.check("recharge holds the sampled impact" + suffix, cycle.y == 0.0 and cycle.z > 0.3 and strike.is_equal_approx(zone.get_instance_shader_parameter(&"strike")))
		elif tick == roundi(0.83 * hz):
			if plant:
				zone.global_position = rig.global_position
				events.boosted.emit(Vector3.BACK)
				rig.step(0.16, CENTER, Basis.IDENTITY, 0.0)
			var end := zone.global_position + Vector3(zone.get_instance_shader_parameter(&"strike"))
			checks.check("field hands next beat to distinct victim" + suffix, zone.global_position == origin and end.is_equal_approx(other.global_position + Vector3.UP * 0.55) and zone.get_instance_shader_parameter(&"cycle").y > 0.9)
			var wakes := []
			for index in [0, 2, 4]:
				wakes.append(rig.get_child(index).get_instance_shader_parameter(&"drive"))
			checks.check("only matching fins answer without another shot" + suffix, wakes[0].y > 0.15 and wakes[1].y == 0.0 and wakes[2].y > 0.15 and wakes[0].x == 0.0 and wakes[2].x == 0.0 and rig.get_child_count() == 6)
			target.global_position += Vector3.RIGHT * 20.0
			other.free()
		elif tick == roundi(1.38 * hz):
			if plant:
				zone.set_instance_shader_parameter(&"strike", strike)
			checks.check("empty field keeps its rim without ghost hits" + suffix, zone.visible and zone.get_instance_shader_parameter(&"strike") == Vector3.ZERO and rig.get_child(0).get_instance_shader_parameter(&"drive").x == 0.0)
			MotionPrefs.reduced_motion = not plant
			FlashGuard.on = not plant
		elif tick == roundi(1.85 * hz):
			var cycle: Vector4 = zone.get_instance_shader_parameter(&"cycle")
			checks.check("reduced field is steady and capped" + suffix, cycle.x == 0.0 and cycle.y == 0.0 and is_equal_approx(cycle.w, FlashGuard.INFO_SHARE))
			MotionPrefs.reduced_motion = false
		elif tick == roundi(3.12 * hz):
			var expiry: float = zone.get_instance_shader_parameter(&"expiry")
			checks.check("rim breaks up before recycle" + suffix, expiry > 0.35 and expiry < 0.8 and zone.visible and zone.global_position == origin)
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	if plant:
		zone.visible = true
	checks.check("spent field returns to pool" + suffix, not zone.visible and field.active_count() == 0)
	field.touch(target, "arc")
	var next := field.touch(target, "frost")
	if plant:
		field.step(0.3)
	checks.check("reused preview sheds previous field" + suffix, next.preview == zone and zone.visible and zone.mesh == ring and zone.material_override is StandardMaterial3D)
	rig.free()
	events.free()
	field.free()
	target.free()


func _check_field() -> void:
	var field := TimedField.new()
	root.add_child(field)
	field.setup(null)
	field.set_process(false)
	var pairs := {}
	for key: String in Elements.all_fusions():
		var tint: Color = Field.ELEMENT_COLOURS[key.get_slice("+", 0)]
		field.flash_ring(CENTER, 5.0, tint, key if not plant else "arc")
		var wave := field.get_child(-1) as MeshInstance3D
		var forms: Vector2 = wave.get_instance_shader_parameter(&"forms")
		checks.check("two silhouettes: " + key, forms.x != forms.y)
		pairs[forms] = true
	checks.eq("six fusion recipes", pairs.size(), 6)
	field.advance(0.5)
	for hz in [60, 90, 120]:
		field.flash_ring(CENTER, 5.0, Field.HEAT, "heat+arc" if plant else "heat")
		var wave := field.get_child(0) as MeshInstance3D
		checks.check("routine pulse stays small at %d Hz" % hz, wave.scale.x < 2.0 and wave.get_instance_shader_parameter(&"wave").a < 0.7)
		field.advance(0.5)
		field.flash_ring(CENTER, 5.0, Field.HEAT, "heat+arc")
		if plant:
			wave.scale = Vector3.ONE
		checks.check("wave opens away from the core at %d Hz" % hz, wave.scale.x >= 2.5)
		for tick in roundi(Field.PUFF_SECONDS * hz) - 1:
			field.advance(1.0 / hz)
		checks.check("wave eases out at %d Hz" % hz, wave.visible and wave.scale.x > 4.9 and wave.get_instance_shader_parameter(&"life") < 0.05)
		field.advance(2.0 / hz)
		checks.check("wave recycled at %d Hz" % hz, not wave.visible)
		field.puff(CENTER)
		if plant:
			wave.rotate_y(0.5)
		checks.check("puff inherits no spin or radius at %d Hz" % hz, wave.visible and wave.basis == Basis.IDENTITY)
		field.advance(0.5)
	MotionPrefs.reduced_motion = true
	FlashGuard.on = true
	field.flash_ring(CENTER, 5.0, Field.HEAT)
	var still := field.get_child(0) as MeshInstance3D
	var tint: Color = still.get_instance_shader_parameter(&"wave")
	checks.check("reduced wave starts full size at capped brightness", still.scale.x == 5.0 and is_equal_approx(tint.a, FlashGuard.INFO_SHARE))
	var before := field.get_child_count()
	field.zap_line(CENTER, CENTER if not plant else CENTER + Vector3.RIGHT)
	checks.eq("zero length zap uses no pool slot", field.get_child_count(), before)
	for index in Field.MAX_ZAPS + 4:
		field.zap_line(CENTER, CENTER + Vector3.UP * 3.0)
	var first := field.get_child(before) as MeshInstance3D
	var last := field.get_child(-1) as MeshInstance3D
	checks.eq("arc cap", field.get_child_count() - before, Field.MAX_ZAPS)
	checks.check("forks share a mesh and reach vertical targets", first.mesh == last.mesh and first.material_override == last.material_override and (first.global_transform * Vector3.FORWARD).is_equal_approx(CENTER + Vector3.UP * 3.0))
	field.advance(Field.ZAP_SECONDS + 0.01)
	checks.check("arcs expire", not first.visible and not last.visible)
	field.free()
