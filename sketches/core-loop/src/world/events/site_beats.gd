extends Node3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const COUNT := 24
const SETTLE_S := 1.5
const WATER := ["flood_rising", "sluice_siren", "drain_gurgle"]
const STORM := ["lightning_charge", "lightning_mark"]
const ROCK := ["ground_slump", "cave_in_crumble", "crust_crack", "trestle_groan", "impact_incoming"]

var _director
var _active := {}


func setup(director) -> void:
	_director = director
	director.site_changed.connect(_change)
	set_process(false)


func release() -> void:
	if _director != null:
		_director.site_changed.disconnect(_change)
		_director = null
	for id in _active.keys():
		_remove(id)


func _remove(id: String) -> void:
	if _active.has(id):
		_active[id].spray.free()
		_active.erase(id)
	set_process(not _active.is_empty())


func _change(action: String, state: Dictionary, at: Vector3) -> void:
	var id: String = state.row.id
	if action == "end":
		_remove(id)
	elif action == "land":
		_active[id].landed = true
	else:
		var form: String = state.row.telegraph.form
		var tint := Color("ffac51")
		if form in WATER:
			tint = Color("8beade")
		elif form in STORM:
			tint = Color("c3caff")
		elif form in ROCK:
			tint = Color("d69b66")
		var spray := _make_spray(tint)
		spray.position = at
		spray.rotation.y = TAU * float(posmod(hash([_director.rng.seed, id]), 360)) / 360.0
		add_child(spray)
		_active[id] = {"spray": spray, "state": state, "form": form, "landed": false,
			"start": _director.stage_time}
		set_process(true)
	refresh()


static func _make_spray(tint: Color) -> MultiMeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = mat
	var spray := MultiMeshInstance3D.new()
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.multimesh = MultiMesh.new()
	spray.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	spray.multimesh.mesh = mesh
	spray.multimesh.instance_count = COUNT
	return spray


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	for id in _active.keys():
		var cue: Dictionary = _active[id]
		var state: Dictionary = cue.state
		var age := float(state.live_elapsed_s)
		if cue.landed and age >= SETTLE_S:
			_remove(id)
			continue
		var spray: MultiMeshInstance3D = cue.spray
		spray.visible = not state.holding
		if not spray.visible:
			continue
		var span := maxf(0.001, float(state.due_s) - float(cue.start))
		var progress := clampf((_director.stage_time - cue.start) / span, 0.0, 1.0)
		# Three swells tighten towards the actual musical downbeat.
		var beat := 0.5 - 0.5 * cos(TAU * (2.0 * progress + progress * progress))
		var power := 0.3 + progress * 0.25 + beat * 0.45
		if MotionPrefs.reduced_motion:
			power = 0.55
		if cue.landed:
			power = (0.8 if MotionPrefs.reduced_motion else 1.5) * (1.0 - age / SETTLE_S)
		var mat: StandardMaterial3D = spray.multimesh.mesh.material
		var scale := 0.55 if cue.form in ROCK else 2.0
		mat.emission_energy_multiplier = FlashGuard.spike(0.3 * scale, power * scale)
		var clock := 0.0 if MotionPrefs.reduced_motion else float(_director.stage_time) - float(cue.start)
		_scatter(spray.multimesh, cue.form, clock, power)


static func _scatter(batch: MultiMesh, form: String, clock: float, power: float) -> void:
	for i in COUNT:
		var a := TAU * i / COUNT
		var out := Vector3(cos(a), 0.0, sin(a))
		var t := fposmod(clock * 0.85 + i * 0.618, 1.0)
		var arc := 4.0 * t * (1.0 - t)
		var pos := out * (2.0 + t * 7.0)
		var size := Vector3(0.22, 1.35, 0.22)
		var tilt := 0.0
		if form in WATER:
			pos.y = arc * 8.0 * power
			tilt = atan2(7.0, 32.0 * (1.0 - 2.0 * t) * power)
		elif form in ROCK:
			pos.y = arc * (3.0 + i % 5) * power
			size = Vector3(0.85, 0.65, 0.7)
			tilt = t * TAU
		elif form in STORM:
			pos = out * (1.0 - t) * 7.0 + Vector3.UP * t * 18.0 * power
			tilt = -0.4
		else:
			pos = out * (4.0 + i % 3) + Vector3.UP * (1.0 - t) * 12.0 * power
		var basis := Basis(out.cross(Vector3.UP), -tilt).scaled_local(size * maxf(0.001, arc * power))
		batch.set_instance_transform(i, Transform3D(basis, pos + Vector3.UP * 0.6))
