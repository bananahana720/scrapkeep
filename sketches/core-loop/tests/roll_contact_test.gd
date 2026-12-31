extends SceneTree

# PLANT --plant-frozen-panel -> [60 Hz each turn carries the panel over the sloping crown]
# PLANT --plant-broken-spray -> [60 Hz low spray follows the measured bank arc through a small skip]
# PLANT --plant-orange-shadow -> [the shadow on dry ground is neutral]
# PLANT --plant-flat-dust -> [dust takes the light of the ground]
# PLANT --plant-spotted-dust -> [dust has no hard cells in it]
# PLANT --plant-dust-over-ball -> [no dust between the eye and the ball]
# PLANT --plant-cold-dust -> [the first dust of a run is drawn before play]
# PLANT --plant-old-reach -> [60 Hz a ball 15 m up has its shadow on the floor]
# PLANT --plant-hard-step -> [60 Hz the shadow fades from a deck to the floor below it]

const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const DustRows := preload("res://src/core/dust_rows.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const RollContact := preload("res://src/presentation/roll_contact.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const FLOOR_HALF := 40.0
const DECK := Vector3(-30.0, 4.5, 30.0)
const BEAM := Vector3(30.0, 4.85, 30.0)
const NEUTRAL_SHADE := "shade = vec3(dot(shade, vec3(0.2126, 0.7152, 0.0722)));"

var t := T.new("roll_contact_test")


class Floor extends RefCounted:
	var stage := 1
	var flood
	var title := "park_dam"
	var baked := "sandstone"
	var wet := false

	func map():
		return self

	func park_ground(_stage: int):
		return self

	func finish_at(_point: Vector3, _fallback: String) -> String:
		return baked

	func material_at(_point: Vector3) -> Dictionary:
		return {"material": "water", "surface_y": 0.4} if wet else {"material": "sandstone", "surface_y": 0.0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(FLOOR_HALF * 2.0, 2.0, FLOOR_HALF * 2.0)
	var collision := CollisionShape3D.new()
	collision.shape = box
	floor_body.add_child(collision)
	floor_body.position.y = -1.0
	root.add_child(floor_body)
	var bank := StaticBody3D.new()
	var face := CollisionShape3D.new()
	face.shape = box
	bank.add_child(face)
	var up := Vector3(0.8, 0.6, 0.0)
	var centre := Vector3.RIGHT * 100.0
	bank.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), centre - up)
	root.add_child(bank)
	var dust := FxLibrary.build("roll_dust")
	root.add_child(dust)
	var contact := RollContact.new(dust)
	root.add_child(contact)
	t.check("the shadow falls beneath every danger mark", contact.get_active_material(0).render_priority < Threat.LINE_UNDER_PRIORITY - 1)
	t.check("the shadow falls beneath the trail ink and the landing ring",
		contact.get_active_material(0).render_priority < Vfx.TRAIL_PRIORITY - 2)
	_shadow_colour(contact)
	_dust_colour(contact, dust)
	_dust_look(dust)
	# A deck and a thin beam, 5 m over the floor.
	for row in [[Vector3(12.0, 1.0, 12.0), DECK], [Vector3(12.0, 0.3, 0.3), BEAM]]:
		var high := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = row[0]
		high.add_child(shape)
		high.position = row[1]
		root.add_child(high)
	await physics_frame
	await physics_frame
	for hz in [60, 90, 120]:
		_flight(hz, contact, dust)
		_fall(hz, dust)
		_water(hz, contact, dust)
		_skips(hz, contact, dust, centre, up)
		_bank_spray(hz, contact, centre, up)
	floor_body.free()
	bank.free()
	contact.free()
	dust.free()
	_landing_sand()
	quit(t.verdict())


func _landing_sand() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var player := PlayerBall.new()
	var events := GameEvents.new()
	var vfx := Vfx.new()
	for node in [player, events, vfx]:
		world.add_child(node)
	var tuning := Tuning.new()
	player.setup(tuning, events, Vector3.UP)
	vfx.setup({"root": world, "player": player, "events": events, "run": null, "camera": null, "tuning": tuning})
	var wake := vfx.root.get_node("Fx_roll_dust_0") as GPUParticles3D
	var burst := vfx.root.get_node("Burst_dust_0") as CPUParticles3D
	var mount := player.roll_node().get_parent() as Node3D
	var shell := mount.get_node_or_null("RollGlass") as RollGlass
	if t.check("the speed glass is on the same axle as the shell", shell != null):
		_glass(mount, shell)
	player.state.grounded = true
	player.state.velocity = Vector3.FORWARD * 18.0
	vfx.anticipation_coil(Vector3.ZERO, Vector3.UP, 0.5, Color.WHITE)
	t.check("a landing kicks up the same sand as the wake", burst.visible and wake.material_override != null
		and burst.material_override == wake.material_override)
	events.landed.emit(23.0)
	t.eq("a rolling landing has one pressure ring and no rising spokes", vfx.spawned.get("landed", 0), 1)
	var rings := vfx.root.get_children().filter(func(node): return node is MeshInstance3D and node.visible and node.mesh is TorusMesh)
	if t.eq("one ring in the scene", rings.size(), 1):
		var mark: Vector3 = rings[0].global_position
		t.check("the burst is low and falls behind the contact point", absf(mark.y) < 0.08 and mark.z > 0.25, str(mark))
		t.check("the moving footprint is broad and pressed flat", rings[0].global_basis.x.length() > 0.9
			and rings[0].global_basis.y.length() < 0.16)
	events.landed.emit(4.2)
	t.eq("a shallow ripple stays quiet", vfx.spawned.get("landed", 0), 1)
	events.landed.emit(8.6)
	t.eq("a bank rebound leaves its own expanding footprint", vfx.spawned.get("landed", 0), 2)
	for i in int(Vfx.BURSTS.dust.pool):
		vfx.burst("dust", Vector3.ONE, Color.WHITE, 4)
	t.check("a recycled burst gets its own style back", burst.global_position == Vector3.ONE and burst.material_override == null)
	vfx.clear()
	var bank := Vector3(0.6, 0.8, 0.0)
	var centre := Vector3(5.0, 3.0, -7.0)
	player.state.contact_normal = bank
	player.state.velocity = Vector3.ZERO
	events.slammed.emit(centre, 1.0, bank.y)
	events.landed.emit(22.0)
	var shapes := vfx.root.get_children().filter(func(n): return n is MeshInstance3D and n.visible and n.material_override is ShaderMaterial)
	if t.eq("one low shockfront even when the same drop reports landed", shapes.size(), 1):
		var rim := shapes.front() as MeshInstance3D
		t.check("the shockfront lies tangent to the bank below the rider", rim.mesh is TorusMesh
			and rim.global_basis.y.normalized().is_equal_approx(bank) and rim.global_basis.y.length() < 0.2
			and rim.global_position.distance_to(centre - bank * Tuning.RADIUS) < 0.08)
	t.check("a vertical slam still presses out grit at the foot", wake.visible and wake.global_position.is_equal_approx(centre - bank * Tuning.RADIUS))
	world.free()


func _glass(mount: Node3D, glass: RollGlass) -> void:
	t.check("the rider is clear at rest", not glass.visible)
	glass.show_speed(6.0, false)
	var half: float = glass.get_instance_shader_parameter("strength")
	glass.show_speed(18.0, false)
	var full: float = glass.get_instance_shader_parameter("strength")
	t.check("the canopy comes in as the shell gathers speed", glass.visible and half > 0.0 and full > half)
	var roll := RollResponse.new()
	roll.kind = RollResponse.BASALT
	roll.weight = 0.75
	roll.gear = 3
	roll.vault = 0.8
	glass.show_speed(18.0, false, roll)
	var trim: Vector4 = glass.get_instance_shader_parameter("fittings")
	t.check("the rotating brass registers gear, heft and vault", trim.x == 0.75 and trim.y == 3.0 and trim.z > 0.0 and trim.w == 0.0)
	t.eq("hot stone shows warm enamel", glass.mesh.surface_get_material(0).get_shader_parameter("enamel"), RollResponse.GLASS[RollResponse.BASALT])
	roll.clear()
	roll.kind = RollResponse.CLOUD
	roll.diving = true
	glass.show_speed(22.0, false, roll)
	trim = glass.get_instance_shader_parameter("fittings")
	t.check("a plunge glows without carrying old gear", trim.w > 0.0 and trim.x == 0.0 and trim.y == 0.0 and trim.z == 0.0)
	t.eq("cloud deck shows ice enamel", glass.mesh.surface_get_material(0).get_shader_parameter("enamel"), RollResponse.GLASS[RollResponse.CLOUD])
	var stamps := {}
	roll.wind = 0.8
	roll.wind_phase = 0.35
	roll.compression = 0.55
	roll.drift = 0.7
	roll.normal = Vector3(-0.8, 0.6, 0.0)
	for pilot in ClassDef.all():
		glass.show_speed(18.0, false, roll, pilot)
		var stamp: int = glass.mesh.surface_get_material(0).get_shader_parameter("stamp")
		t.check(pilot.display_name + " carries the pilot mark in their own colour", stamp >= 0 and not stamps.has(stamp)
			and glass.mesh.surface_get_material(0).get_shader_parameter("pilot_ink") == pilot.color)
		stamps[stamp] = true
	var wind: Vector4 = glass.get_instance_shader_parameter("airflow")
	t.check("wind, compression and slip reach the glass together", wind.is_equal_approx(Vector4(0.8, 0.35, 0.55, 0.7)))
	t.eq("the loaded edge follows the sloping ground", glass.get_instance_shader_parameter("pressure_axis"), roll.normal)
	roll.wind = 0.0
	glass.show_speed(0.0, false, roll)
	t.check("a vertical landing keeps the compression readable", glass.visible)
	glass.show_speed(0.0, true, roll)
	t.check("reduced motion still clears a vertical impact", not glass.visible)
	roll.clear()
	glass.show_speed(18.0, false, roll)
	t.check("a cleared cockpit has no former mark or wind", glass.mesh.surface_get_material(0).get_shader_parameter("stamp") == -1
		and glass.get_instance_shader_parameter("airflow") == Vector4.ZERO)
	mount.rotate_x(PI * 0.6)
	t.check("the canopy rides the exact shell rotation", glass.global_basis.is_equal_approx(mount.global_basis))
	for hz in [60, 90, 120]:
		_revolution(hz, mount, glass)
	glass.show_speed(18.0, true)
	t.check("reduced motion leaves the window clear", not glass.visible)
	glass.show_speed(18.0, false)
	glass.show_speed(0.0, false)
	t.check("coming to rest leaves no tint", not glass.visible)
	mount.basis = Basis.IDENTITY


func _revolution(hz: int, mount: Node3D, glass: RollGlass) -> void:
	var normal := Vector3(0.6, 0.8, 0.0)
	var direction := Vector3(-0.48, 0.36, -0.8)
	var axle := normal.cross(direction)
	var stamp := -normal
	var error := 0.0
	if T.plant_active("--plant-frozen-panel"):
		glass.top_level = true
	for i in hz:
		var phase := TAU * 3.0 * i / hz
		mount.basis = Basis(axle, phase)
		glass.show_speed(3.0 * TAU * Tuning.RADIUS, false)
		var point := glass.global_basis * stamp
		# On the chase side the plate climbs against travel to reach the crown.
		var expected := -normal * cos(phase) - direction * sin(phase)
		error = maxf(error, point.distance_to(expected))
	t.check("%d Hz each turn carries the panel over the sloping crown" % hz, error < 0.001, str(error))


# A headless run draws nothing, so this reads what the shadow's shader is told
# to do with the colour the ground bounces into it.
func _shadow_colour(contact: RollContact) -> void:
	var code: String = (contact.get_active_material(0) as ShaderMaterial).shader.code
	if T.plant_active("--plant-orange-shadow"):
		code = code.replace(NEUTRAL_SHADE, "")
	t.check("the shadow on dry ground is neutral", code.contains("if (!water) {\n\t\t" + NEUTRAL_SHADE))


# The dust is the ground it comes from, also where a road crosses ground of the same kind.
func _dust_colour(contact: RollContact, dust: GPUParticles3D) -> void:
	for map_id: String in DustRows.ROWS:
		var slots := FileAccess.get_file_as_bytes("res://assets/park/%s/surface.bin" % map_id)
		for slot in ParkStamps.SURFACE_SLOTS.size():
			var surface: String = ParkStamps.SURFACE_SLOTS[slot]
			if slots.count(slot) == 0:
				continue
			t.check("%s: %s has its measured colour" % [map_id, surface], DustRows.ROWS[map_id].has(surface))
			var tone := DustRows.of(map_id, surface, Vector2.INF)
			t.check("%s: dust off %s is not yellow" % [map_id, surface], tone.s < 0.45 and (tone.s < 0.2 or tone.h < 0.1), "hue %.2f, strength %.2f" % [tone.h, tone.s])
	var ground := Floor.new()
	var roll := RollResponse.new()
	roll.setup({"terrain": ground})
	var state := BallState.new()
	state.grounded = true
	state.velocity = Vector3.FORWARD * 14.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var seen := {}
	for place: Array in [["rock", Vector3(300, 1, 0)], ["road", Vector3(0, 1, 658)]]:
		roll.step(dt, place[1], state)
		contact.step(dt, place[1], state, roll)
		seen[place[0]] = (dust.material_override as ShaderMaterial).get_shader_parameter("sand")
	t.eq("rock gives the dust of rock", seen["rock"], DustRows.of("park_dam", "sandstone", Vector2.INF))
	t.eq("the road over it gives the dust of concrete", seen["road"], DustRows.of("park_dam", "concrete", Vector2.INF))
	@warning_ignore("return_value_discarded")
	t.eq("a place the ball does not touch gives the dust of its own ground", DustRows.under(ground, Vector3(300, 1, 0), Color.TRANSPARENT), seen["rock"])
	ground.title = "park_crown"
	@warning_ignore("return_value_discarded")
	t.check("the sailcloth of the Crown is paler than its granite",
		DustRows.under(ground, Vector3(0, 1, -195), Color.TRANSPARENT).v > DustRows.under(ground, Vector3(0, 1, -595), Color.TRANSPARENT).v)
	ground.title = "an old map"
	@warning_ignore("return_value_discarded")
	t.eq("a map nobody measured keeps the caller's colour", DustRows.under(ground, Vector3.ZERO, Color.RED), Color.RED)
	contact.clear()


# A headless run draws nothing, so this reads what the shader does. The pictures were judged by eye.
func _dust_look(dust: GPUParticles3D) -> void:
	var shader := (dust.material_override as ShaderMaterial).shader
	var code := shader.code
	if T.plant_active("--plant-flat-dust"):
		code = code.replace("vertex_lighting", "unshaded")
	if T.plant_active("--plant-spotted-dust"):
		code = code.replace("+ drift, 3.0).r", "+ drift).r")
	if T.plant_active("--plant-dust-over-ball"):
		code = code.replace("VERTEX.z > ball.z", "false")
	t.check("dust takes the light of the ground", code.contains("vertex_lighting") and not code.contains("unshaded"))
	t.check("dust has no hard cells in it", code.contains("texture(erosion, UV * vec2(0.5, 0.34) + drift, 3.0).r"))
	t.check("no dust between the eye and the ball", code.contains("if (VERTEX.z > ball.z && horde_sight_ball.w > 0.0)"))
	var warm := Vfx.warm_views()
	var ready := warm.filter(func(view: Node3D) -> bool:
		return (view is GPUParticles3D or view is CPUParticles3D) and view.emitting and view.visible \
			and view.material_override is ShaderMaterial and view.material_override.shader == shader)
	if T.plant_active("--plant-cold-dust"):
		ready.clear()
	t.eq("the first dust of a run is drawn before play", ready.map(func(view: Node3D) -> String: return view.get_class()), ["GPUParticles3D", "CPUParticles3D"])
	for view in warm:
		view.free()


func _diameter(contact: RollContact) -> float:
	return contact.global_basis.x.length() * contact.mesh.get_aabb().size.x


func _opacity(contact: RollContact) -> float:
	return contact.get_instance_shader_parameter("opacity")


func _flight(hz: int, contact: RollContact, dust: GPUParticles3D) -> void:
	var dt := 1.0 / hz
	var label := "%d Hz " % hz
	var state := BallState.new()
	var at := Vector3.UP * Tuning.RADIUS
	state.grounded = true
	state.velocity = Vector3.UP * 20.0
	contact.clear()
	contact.step(dt, at, state)
	var width := _diameter(contact)
	var strength := _opacity(contact)
	t.check(label + "stationary footprint without sand", contact.visible and contact.global_position.is_zero_approx()
		and width > 2.0 * Tuning.RADIUS and not dust.visible)
	state.velocity = Vector3.FORWARD * 24.0
	var starts := 0
	for i in hz:
		at += state.velocity * dt
		if contact.step(dt, at, state):
			starts += 1
	t.eq(label + "one continuous wake", starts, 1)
	t.check(label + "a settled shadow stays under a moving shell", contact.visible and contact.global_position.is_equal_approx(at - Vector3.UP * Tuning.RADIUS)
		and is_equal_approx(_diameter(contact), width) and is_equal_approx(_opacity(contact), strength))
	t.check(label + "the wake leaves the point of contact", dust.visible and dust.global_position.is_equal_approx(at - Vector3.UP * Tuning.RADIUS))
	state.grounded = false
	var above := at + Vector3.UP * 2.0
	for i in roundi(hz * 0.2):
		contact.step(dt, above, state)
	t.check(label + "shadow stays on the floor, wider and fainter in flight", contact.visible
		and contact.global_position.is_equal_approx(at - Vector3.UP * Tuning.RADIUS)
		and _diameter(contact) > width and _opacity(contact) < strength)
	t.check(label + "dust drifts after takeoff", dust.visible)
	for i in roundi(hz * 0.2) - 1:
		contact.step(dt, above, state)
	t.check(label + "last grains finish their flight", dust.visible)
	contact.step(dt, above, state)
	t.check(label + "airborne wake ends after 0.4 s", not dust.visible)
	contact.step(dt, above + Vector3.LEFT * (FLOOR_HALF + Tuning.RADIUS), state)
	t.check(label + "no floating shadow over a void", not contact.visible)
	state.grounded = true
	contact.step(dt, at, state)
	var pressed := _diameter(contact)
	t.check(label + "landing tightens and darkens the shadow", contact.visible and pressed < width and _opacity(contact) > strength)
	state.velocity = Vector3.ZERO
	for i in roundi(hz * 0.1):
		contact.step(dt, at, state)
	t.near(label + "half-settled after 0.1 s", _diameter(contact), (width + pressed) * 0.5)
	for i in roundi(hz * 0.1):
		contact.step(dt, at, state)
	t.near(label + "settled after 0.2 s", _diameter(contact), width)
	state.grounded = false
	contact.step(dt, at + Vector3.LEFT * (FLOOR_HALF + Tuning.RADIUS), state)
	state.grounded = true
	contact.step(dt, at, state)
	t.check(label + "a one-frame gap cannot leave the shadow hidden", contact.visible)
	t.near(label + "one missed contact cannot pulse", _diameter(contact), width)
	state.contact_normal = Vector3(0.6, 0.8, 0.0)
	state.velocity = Vector3.FORWARD * 22.0
	contact.step(dt, at, state)
	t.check(label + "banked shell and wake agree on the contact plane",
		contact.global_basis.y.is_equal_approx(state.contact_normal)
		and contact.global_position.is_equal_approx(at - state.contact_normal * Tuning.RADIUS)
		and contact.global_position.is_equal_approx(dust.global_position))
	t.check(label + "a warp starts a new wake at the destination", contact.step(dt, at + Vector3.RIGHT * 24.0, state)
		and dust.global_position.is_equal_approx(at + Vector3.RIGHT * 24.0 - state.contact_normal * Tuning.RADIUS))
	t.eq(label + "the presentation leaves velocity alone", state.velocity, Vector3.FORWARD * 22.0)
	contact.clear()
	t.check(label + "stage reset clears both reads", not contact.visible and not dust.visible)
	t.check(label + "a paused frame cannot restart the wake", not contact.step(0.0, at, state) and not dust.visible)


# From up to 25 m the shadow lies straight below the ball. Up to a small hop's height it is what it always was.
func _fall(hz: int, dust: GPUParticles3D) -> void:
	var dt := 1.0 / hz
	var label := "%d Hz " % hz
	var script: GDScript = RollContact
	for plant in [["--plant-old-reach", "const REACH := 25.0", "const REACH := 6.0"], ["--plant-hard-step", "const FADE_S := 0.12", "const FADE_S := 0.0001"]]:
		if T.plant_active(plant[0]):
			script = GDScript.new()
			script.source_code = (RollContact as GDScript).source_code.replace(plant[1], plant[2])
			t.check("the plant is in the script", script.source_code != (RollContact as GDScript).source_code and script.reload() == OK)
	var contact: MeshInstance3D = script.new(dust)
	root.add_child(contact)
	var state := BallState.new()
	state.grounded = false
	state.velocity = Vector3.DOWN * 12.0
	var seen := {}
	for high: float in [26.0, 15.0, 8.0, 4.0, 2.0, 1.0, 0.4]:
		contact.clear()
		for i in ceili(hz * 0.3):
			contact.step(dt, Vector3.UP * (high + Tuning.RADIUS), state)
		seen[high] = Vector2(contact.global_basis.x.length(), contact.get_instance_shader_parameter("opacity") if contact.visible else 0.0)
		if contact.visible:
			t.check(label + "the shadow lies straight below from %.1f m" % high, contact.global_position.is_zero_approx())
	t.check(label + "a ball 15 m up has its shadow on the floor", seen[15.0].y > 0.25, str(seen[15.0]))
	t.check(label + "from over 25 m there is none", seen[26.0].y == 0.0)
	t.check(label + "the shadow tightens and darkens on the way down", seen[15.0].x > seen[8.0].x and seen[8.0].x > seen[4.0].x and seen[4.0].x > seen[2.0].x
		and seen[15.0].y < seen[8.0].y and seen[8.0].y < seen[4.0].y and seen[4.0].y < seen[2.0].y and seen[2.0].y < seen[1.0].y, str(seen))
	# The look of a small hop before the shadow reached further, by its own numbers.
	for low: float in [0.4, 1.0, 2.0]:
		t.near(label + "a hop of %.1f m keeps its width" % low, seen[low].x, 1.44 + 0.56 * smoothstep(0.05, 1.60, low))
		t.near(label + "a hop of %.1f m keeps its strength" % low, seen[low].y, 0.96 * (1.0 - 0.48 * smoothstep(0.05, 1.35, low)) * (1.0 - smoothstep(1.0, 6.0, low)))
	var rest: MeshInstance3D = contact.get_child(0)
	var over := func(patch: MeshInstance3D, y: float) -> float:
		return patch.get_instance_shader_parameter("opacity") if patch.visible and absf(patch.global_position.y - y) < 0.1 else 0.0
	contact.clear()
	var at := Vector3(DECK.x, 13.0 + Tuning.RADIUS, DECK.z)
	for i in ceili(hz * 0.3):
		contact.step(dt, at, state)
	var before := Vector2(over.call(contact, 5.0), 0.0)
	t.check(label + "the shadow lies on the deck", before.x > 0.25)
	var leap := 0.0
	for i in ceili(hz * 0.8):
		at += Vector3.RIGHT * 14.0 * dt
		contact.step(dt, at, state)
		var now := Vector2(over.call(contact, 5.0) + over.call(rest, 5.0), over.call(contact, 0.0) + over.call(rest, 0.0))
		leap = maxf(leap, maxf(absf(now.x - before.x), absf(now.y - before.y)))
		before = now
	t.check(label + "the shadow fades from a deck to the floor below it", before.y > 0.25 and before.x == 0.0 and leap <= 0.5 * dt / 0.12, "%s leap %.3f" % [before, leap])
	at = Vector3(BEAM.x, 13.0 + Tuning.RADIUS, BEAM.z - 6.0)
	contact.clear()
	var least := 1.0
	for i in ceili(hz * 0.8):
		at += Vector3.BACK * 14.0 * dt
		contact.step(dt, at, state)
		if i > hz * 0.2:
			least = minf(least, over.call(contact, 0.0) + over.call(rest, 0.0))
	t.check(label + "a thin beam does not blink the shadow away", least > 0.15, "%.3f" % least)
	at = Vector3(0.0, 8.0 + Tuning.RADIUS, 0.0)
	var pool := Floor.new()
	pool.wet = true
	var roll := RollResponse.new()
	roll.setup({"terrain": pool, "root": null})
	contact.clear()
	for i in ceili(hz * 0.3):
		roll.sample_floor(at, state)
		contact.step(dt, at, state, roll)
	t.check(label + "no dark spot stands on water", contact.get_instance_shader_parameter("opacity") == 0.0)
	root.remove_child(contact)
	contact.free()


func _skips(hz: int, contact: RollContact, dust: GPUParticles3D, centre: Vector3, normal: Vector3) -> void:
	var dt := 1.0 / hz
	var label := "%d Hz " % hz
	var state := BallState.new()
	state.velocity = Vector3.FORWARD * 11.0
	state.grounded = true
	state.contact_normal = normal
	contact.step(dt, centre + normal, state)
	state.grounded = false
	state.contact_normal = Vector3.UP
	var foot := centre
	for frame in roundi(hz * 0.2):
		foot += state.velocity * dt
		contact.step(dt, foot + normal * 1.28, state)
	t.check(label + "a close skip keeps a fine spray on the bank", dust.visible
		and dust.global_position.distance_to(foot) < 0.01 and dust.get_instance_shader_parameter("scrape") > 0.40)
	t.check(label + "the spray cannot ground or redirect the rider", not state.grounded and state.velocity == Vector3.FORWARD * 11.0)
	var last := dust.global_position
	contact.step(dt, foot + normal * 1.62 + state.velocity * dt, state)
	t.eq(label + "a clear gap releases the bank", dust.global_position, last)
	contact.clear()
	contact.step(dt, foot + normal * 1.28, state)
	t.check(label + "a flyby cannot start a scrape without contact", not dust.visible)
	contact.clear()


func _bank_spray(hz: int, contact: RollContact, centre: Vector3, normal: Vector3) -> void:
	var label := "%d Hz " % hz
	var dt := 1.0 / hz
	var state := BallState.new()
	var roll := RollResponse.new()
	roll.kind = RollResponse.SLICK
	state.velocity = Vector3.FORWARD * 11.0
	state.grounded = true
	state.contact_normal = normal
	var foot := centre
	roll.step(dt, foot + normal, state)
	contact.step(dt, foot + normal, state, roll)
	var miss := T.plant_active("--plant-broken-spray")
	var continuity := true
	for i in range(1, roundi(0.20 * hz) + 1):
		state.grounded = i <= roundi(0.1 * hz)
		foot += state.velocity * dt
		var gap := 0.0 if state.grounded else (0.68 if miss else 0.47)
		var at := foot + normal * (1.0 + gap)
		roll.step(dt, at, state)
		contact.step(dt, at, state, roll)
		var spray: Vector4 = contact.get_instance_shader_parameter("spray")
		var swath: Vector2 = contact.get_instance_shader_parameter("swath")
		continuity = continuity and spray.w > 0.0 and Vector3(spray.x, spray.y, spray.z).is_equal_approx(Vector3.BACK)
		continuity = continuity and absf(swath.x - i * dt * 11.0) < 0.01 and contact.global_position.distance_to(foot) < 0.01
	t.check(label + "low spray follows the measured bank arc through a small skip", continuity)
	state.grounded = true
	foot += Vector3.FORWARD * 12.0
	roll.step(dt, foot + normal, state)
	contact.step(dt, foot + normal, state, roll)
	t.eq(label + "a warp cannot bridge the bank with sand", contact.get_instance_shader_parameter("spray"), Vector4.ZERO)
	foot += state.velocity * dt
	roll.kind = RollResponse.METAL
	roll.step(dt, foot + normal, state)
	contact.step(dt, foot + normal, state, roll)
	t.eq(label + "a metal deck takes no sand veil", contact.get_instance_shader_parameter("spray"), Vector4.ZERO)
	for rock: bool in [false, true]:
		foot += state.velocity * dt
		roll.kind = RollResponse.CLOUD
		roll.firm = rock
		roll.step(dt, foot + normal, state)
		@warning_ignore("return_value_discarded")
		contact.step(dt, foot + normal, state, roll)
		var spray: Vector4 = contact.get_instance_shader_parameter("spray")
		@warning_ignore("return_value_discarded")
		t.eq(label + ("the granite of a sky park throws a dust veil" if rock else "cloud throws no dust veil"),
			spray != Vector4.ZERO, rock)
	contact.clear()


func _water(hz: int, contact: RollContact, dust: GPUParticles3D) -> void:
	var dt := 1.0 / hz
	var label := "%d Hz " % hz
	var state := BallState.new()
	var roll := RollResponse.new()
	var at := Vector3.UP * Tuning.RADIUS
	roll.contact = true
	contact.step(dt, at, state, roll)
	var size := _diameter(contact)
	var opacity := _opacity(contact)
	roll.weight = 1.0
	contact.step(dt, at, state, roll)
	t.check(label + "a heavier shell has a broader, darker footprint", _diameter(contact) > size and _opacity(contact) > opacity)
	roll.kind = RollResponse.WATER
	roll.point = Vector3.UP * 0.5
	state.velocity = Vector3.DOWN * 15.0
	contact.step(dt, at, state, roll)
	t.check(label + "a vertical entry throws spray at the surface", dust.visible and dust.global_position == roll.point
		and contact.get_instance_shader_parameter("water") and contact.global_position == roll.point)
	t.eq(label + "the wake matches the wet surface", dust.material_override.get_shader_parameter("finish"), RollResponse.WATER)
	roll.contact = false
	for i in roundi(0.4 * hz):
		contact.step(dt, at + Vector3.UP, state, roll)
	t.check(label + "leaving water restores ground projection and the spray dies", not contact.get_instance_shader_parameter("water")
		and contact.global_position.is_zero_approx() and not dust.visible)
	contact.clear()
	roll.clear()
	roll.contact = true
	roll.kind = RollResponse.WATER
	state.velocity = Vector3.FORWARD * 18.0
	var fx := WorldFx.install(root, 1)
	fx.steer_wake(at, 0.12, state.velocity, true)
	contact.step(dt, at, state, roll)
	t.check(label + "a sheet supplies the spray while the shadow follows", contact.visible
		and fx.wake.any(func(p): return p.emitting) and not dust.visible)
	fx.free()
	roll.kind = RollResponse.CINDER
	contact.press(roll, 1.0)
	t.check(label + "even a planted slam scatters the local surface", dust.visible
		and dust.material_override.get_shader_parameter("finish") == RollResponse.CINDER)
	state.velocity = Vector3.ZERO
	for i in roundi(0.40 * hz) - 1:
		contact.step(dt, at, state, roll)
	t.check(label + "grit finishes its arc while the ball is planted", dust.visible)
	contact.step(dt, at, state, roll)
	t.check(label + "no extra frame of grit after the arc", not dust.visible)
	contact.clear()
