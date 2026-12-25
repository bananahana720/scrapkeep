extends SceneTree

# PLANT --plant-old-footprint -> [60 Hz every eruption is centred on its committed hazard]
# PLANT --plant-late-strike -> [60 Hz warning and strike share the damage clock]
# PLANT --plant-spent-strike -> [60 Hz spent and cancelled threats leave no eruption]
# PLANT --plant-slow-release -> [60 Hz discharge lasts exactly one beat]
# PLANT --plant-open-socket -> [60 Hz a closed socket stops inviting hits]
# PLANT --plant-full-flash -> [60 Hz comfort settings reach the eruption and socket]
# PLANT --plant-frozen-jaws -> [60 Hz the gauge tracks the ball as the jaws open and close]
# PLANT --plant-steered-lane -> [60 Hz a dodge cannot steer the gauge off a committed lane]
# PLANT --plant-one-family -> [each Warden family and the miniboss gather a distinct pattern]
# PLANT --plant-early-cast -> [preparing the first strike never shows a live attack at entry]
# PLANT --plant-lingering-sample -> [the warmup draw is released before combat]
# PLANT --plant-blind-clock -> [60 Hz the dial holds the plate bearing through a dodge]
# PLANT --plant-blocked-lens -> [60 Hz the dial lifts clear of the open lens and settles back]
# PLANT --plant-armour-fill -> [unmasked armour stays at rest while open and streams are cream]

const Waking := preload("res://src/boss/waking_attacks.gd")
const Mind := preload("res://src/boss/mind_attacks.gd")
const Dial := preload("res://src/boss/mind_dial.gd")
const Rupture := preload("res://src/boss/attack_rupture.gd")
const Discharge := preload("res://src/combat/core_discharge.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("boss_attack_cues_test")


class RestingWarden:
	func staggered() -> bool:
		return false

	func charge_fraction() -> float:
		return 0.0

	func seconds_since_pulse() -> float:
		return 1.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var calm := MotionPrefs.reduced_motion
	var dim := FlashGuard.on
	_families()
	_open_armour_and_streams()
	await _entry()
	await physics_frame
	for hz in [60, 90, 120]:
		FlashGuard.on = false
		MotionPrefs.reduced_motion = false
		_dial(hz)
		var soft := _beats(hz)
		await _eruptions(hz, soft)
	FlashGuard.on = dim
	MotionPrefs.reduced_motion = calm
	quit(_t.verdict())


func _entry() -> void:
	var host := Node3D.new()
	root.add_child(host)
	Rupture.prepare(host)
	var sample := host.get_child(0) as MultiMeshInstance3D
	if T.plant_active("--plant-early-cast"):
		sample.position = Vector3.ZERO
	_t.check("preparing the first strike never shows a live attack at entry",
		sample.position.y < -1000.0 and not sample.can_process() and sample.multimesh.instance_count > 0)
	for frame in 4:
		await process_frame
	if T.plant_active("--plant-lingering-sample"):
		host.add_child(MeshInstance3D.new())
	_t.eq("the warmup draw is released before combat", host.get_child_count(), 0)
	host.free()


func _open_armour_and_streams() -> void:
	var plain := StandardMaterial3D.new()
	var view := Discharge.new("reactor")
	root.add_child(view)
	view.bind_armour(plain)
	var rest_color := plain.emission
	var rest_energy := plain.emission_energy_multiplier
	view.burst(Discharge.Beat.OPEN)
	view.step(0.05, 0.0, true, 0.9)
	var mat := view.material_override as ShaderMaterial
	var early_left: float = mat.get_shader_parameter("open_left")
	var stream_col: Color = mat.get_shader_parameter("light_color")
	view.step(0.05, 0.0, true, 0.2)
	var late_left: float = mat.get_shader_parameter("open_left")
	if T.plant_active("--plant-armour-fill"):
		plain.emission = Discharge.FILL.lerp(Discharge.OPEN_COLOR, 0.68 * 0.2)
		plain.emission_energy_multiplier = lerpf(0.08, 0.84, 0.2)
	var plain_ok := plain.emission.is_equal_approx(rest_color) \
		and is_equal_approx(plain.emission_energy_multiplier, rest_energy) \
		and stream_col.is_equal_approx(Discharge.OPEN_COLOR) \
		and early_left > late_left and is_equal_approx(late_left, 0.2)
	view.free()
	var masked := StandardMaterial3D.new()
	masked.emission_texture = ImageTexture.create_from_image(Image.create_empty(2, 2, false, Image.FORMAT_RGBA8))
	var iron_view := Discharge.new("swarm")
	root.add_child(iron_view)
	iron_view.bind_armour(masked)
	iron_view.burst(Discharge.Beat.OPEN)
	iron_view.step(0.05, 0.0, true, 0.8)
	var masked_ok := masked.emission.is_equal_approx(Discharge.OPEN_COLOR) and masked.emission_energy_multiplier > 0.0
	iron_view.free()
	_t.check("unmasked armour stays at rest while open and streams are cream", plain_ok and masked_ok)


func _families() -> void:
	var patterns := {}
	for family in ["reactor", "swarm", "mind", "miniboss"]:
		var view := Discharge.new("reactor" if T.plant_active("--plant-one-family") else family)
		var light := view.material_override as ShaderMaterial
		patterns[light.get_shader_parameter("streams")] = true
		view.free()
	_t.eq("each Warden family and the miniboss gather a distinct pattern", patterns.size(), 4)


func _dial(hz: int) -> void:
	var center := Vector3(9, 2, -16)
	var stamp = Mind.plate(7, center + Vector3.RIGHT * 16, center, 4).front()
	var sector = Mind.build(stamp)
	root.add_child(sector)
	sector.step(sector.warn_seconds * 0.5)
	var dial := Dial.new()
	root.add_child(dial)
	var motion := Rupture.Motion.new()
	motion.sample(RestingWarden.new(), [{"family": "plate", "hazards": [sector]}])
	var heading := Vector3.RIGHT.rotated(Vector3.UP, -0.5 * (sector.a_from + sector.a_to))
	var lens := center + Vector3.UP * 7.0
	var dodge := center - heading * 12.0
	if hz == 60 and T.plant_active("--plant-blind-clock"):
		motion.target = dodge
	for tick in hz:
		dial.pose(1.0 / hz, lens, dodge, motion, false)
	_t.check("%d Hz the dial holds the plate bearing through a dodge" % hz,
		is_equal_approx(motion.wind, 0.5) and dial.global_basis.z.dot(heading) > 0.99)
	for tick in roundi(0.3 * hz):
		dial.pose(1.0 / hz, lens, dodge, motion, not (hz == 60 and T.plant_active("--plant-blocked-lens")))
	var raised := dial.global_position.y - lens.y
	for tick in roundi(0.3 * hz):
		dial.pose(1.0 / hz, lens, dodge, motion, false)
	_t.check("%d Hz the dial lifts clear of the open lens and settles back" % hz,
		raised > 3.5 and dial.global_position.is_equal_approx(lens))
	dial.free()
	sector.free()


func _beats(hz: int) -> bool:
	var view := Discharge.new("reactor")
	root.add_child(view)
	var light := view.material_override as ShaderMaterial
	var dt := 1.0 / hz
	view.step(dt, 0.65, false)
	var bright: float = light.get_shader_parameter("intensity")
	var wind: bool = view.visible and light.get_shader_parameter("beat") == Discharge.Beat.WIND
	wind = wind and is_equal_approx(light.get_shader_parameter("progress"), 0.65)
	view.step(dt, 0.0, false)
	var timed: bool = wind and not view.visible
	for beat in [Discharge.Beat.PULSE, Discharge.Beat.BREAK]:
		view.burst(beat)
		var expiry := ceili((0.46 if beat == Discharge.Beat.PULSE else 0.78) * hz)
		for i in range(1, expiry + 1):
			view.step(dt * 0.5 if hz == 60 and T.plant_active("--plant-slow-release") else dt, 0.0, false)
			timed = timed and view.visible == (i < expiry)
			if view.visible:
				timed = timed and light.get_shader_parameter("beat") == beat
	_t.check("%d Hz discharge lasts exactly one beat" % hz, timed)
	view.burst(Discharge.Beat.OPEN)
	FlashGuard.on = true
	MotionPrefs.reduced_motion = true
	view.step(dt, 0.0, true)
	var dimmed: bool = float(light.get_shader_parameter("intensity")) < bright and light.get_shader_parameter("calm")
	var opening: bool = view.visible and light.get_shader_parameter("beat") == Discharge.Beat.OPEN
	view.step(dt, 0.0, hz == 60 and T.plant_active("--plant-open-socket"))
	_t.check("%d Hz a closed socket stops inviting hits" % hz, opening and not view.visible)
	view.free()
	return dimmed


func _eruptions(hz: int, soft: bool) -> void:
	var center := Vector3(18, 3, -7)
	var ball := center + Vector3.BACK * 20
	var descs := []
	for family in Waking.FAMILIES:
		descs.append_array(Waking.commit(family, 7, ball, Vector3.ZERO, center, 4, 36.0))
	for family in Mind.FAMILIES:
		descs.append_array(Mind.commit(family, 7, ball, center, 4, 36.0))
	var seated := true
	var synced := true
	var cleared := true
	var kinds := {}
	var dt := 1.0 / hz
	for d in descs:
		var h = Waking.build(d)
		root.add_child(h)
		Rupture.attach(h, d["family"])
		var view := h.get_node("AttackRupture") as MultiMeshInstance3D
		var material := view.material_override as ShaderMaterial
		kinds[material.get_shader_parameter("kind")] = true
		if hz == 60 and T.plant_active("--plant-old-footprint"):
			view.global_position = Vector3.ZERO
		seated = seated and view.global_position.is_equal_approx(h.centre) and view.multimesh.instance_count > 0
		FlashGuard.on = false
		MotionPrefs.reduced_motion = false
		h.step(h.warn_seconds - dt)
		await physics_frame
		var timing: Vector4 = material.get_shader_parameter("timing")
		var peak: float = material.get_shader_parameter("energy")
		synced = synced and view.visible and not h.is_live() and is_equal_approx(timing.x, h.warn_fraction()) and timing.z == 0.0
		FlashGuard.on = not (hz == 60 and T.plant_active("--plant-full-flash"))
		MotionPrefs.reduced_motion = true
		h.step(2.0 * dt)
		await physics_frame
		if hz == 60 and T.plant_active("--plant-late-strike"):
			material.set_shader_parameter("timing", Vector4(timing.x, 0.0, 0.0, 1.0))
		timing = material.get_shader_parameter("timing")
		synced = synced and view.visible and h.is_live() and is_equal_approx(timing.y, h.live_fraction()) and timing.z == 1.0
		soft = soft and timing.w == 1.0 and float(material.get_shader_parameter("energy")) < peak
		if d["shape"] == "lane":
			h.finish()
		else:
			h.step(h.live_seconds)
		await physics_frame
		if hz == 60 and T.plant_active("--plant-spent-strike"):
			view.show()
		cleared = cleared and h.is_done() and not view.visible
		h.free()
	_t.check("%d Hz every eruption is centred on its committed hazard" % hz, seated and kinds.size() == 5)
	_t.check("%d Hz warning and strike share the damage clock" % hz, synced)
	_t.check("%d Hz spent and cancelled threats leave no eruption" % hz, cleared)
	_t.check("%d Hz comfort settings reach the eruption and socket" % hz, soft)
