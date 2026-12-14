extends Node3D

const Gear := preload("res://src/build/crafted_ball_gear.gd")
const Panels := preload("res://src/build/panels.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const TINTS := {"arc": Color("28f6db"), "frost": Color("57afff"), "heat": Color("ff5434"), "kinetic": Color("ffae38")}
const CASTS := {
	"scrap_rocket": ["heat", "heat", "heat"],
	"silo_battery": ["kinetic", "heat"],
	"cutting_torch": ["heat"],
	"lift_pulse": ["arc", "arc", "arc"],
	"quake_knock": ["kinetic", "kinetic", "kinetic"],
	"glass_lance": ["frost"],
	"slag_mortar": ["heat", "kinetic"],
	"magnet_sling": ["arc", "frost"],
}
const SOCKETS := [0.45, 0.04, -0.37]
const CAST_TIME := 0.46
const PULSE_TIME := 0.32
const VANE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
instance uniform vec4 enamel : source_color = vec4(1.0);
instance uniform vec4 drive = vec4(0.0);
varying float stream;

void vertex() {
    stream = 1.0 - COLOR.a;
    if (stream > 0.5) {
        float travel = UV.x * (1.0 - 0.32 * COLOR.g);
        float curl = sin(11.0 * travel - drive.x * 13.0 + COLOR.g * 3.0);
        VERTEX.z += travel * (0.68 + 2.40 * drive.y);
        VERTEX.y -= travel * (0.26 + 0.31 * drive.y);
        VERTEX.x += travel * (0.24 + drive.y * (0.61 + 0.12 * curl));
    }
}

void fragment() {
    float front = 1.0 - smoothstep(0.0, 0.29, abs(UV.x - 1.45 * (1.0 - drive.z)));
    float light = drive.w * (0.55 * front + 0.35 * drive.z);
    if (stream > 0.5) {
        float edge = abs(UV.y);
        float core = 1.0 - smoothstep(0.04, 0.30, edge);
        ALBEDO = mix(enamel.rgb, vec3(1.5), core * 0.84) * (1.15 + light);
        ALPHA = (1.0 - UV.x * UV.x) * (1.0 - edge * edge) * drive.y * drive.w;
    } else {
        vec3 blade = COLOR.rgb * enamel.rgb * (1.18 + light * 2.3);
        vec3 line = mix(enamel.rgb, vec3(1.55), 0.71 + light * 0.25);
        ALBEDO = UV.y < 0.5 ? COLOR.rgb : (UV.y < 1.5 ? blade : line);
        ALPHA = 1.0;
    }
}
"""

var ctx
var _vanes: Array[MeshInstance3D] = []
var _bank := []
var _cast := []
var _charge := {}
var _cast_left := 0.0
var _kick := 0.0
var _surge := 0.0
var _clock := 0.0
var _refresh := 0.0


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "InductionVanes"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = VANE_SHADER
	for index in SOCKETS.size() * 2:
		var vane := MeshInstance3D.new()
		vane.name = "Vane%d" % index
		vane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vane.material_override = material
		vane.extra_cull_margin = 2.5
		vane.visible = false
		add_child(vane)
		_vanes.append(vane)
	ctx.events.run_started.connect(_reset)
	ctx.events.stage_content_cleared.connect(_reset)
	ctx.events.part_gained.connect(func(_id, _source): _refresh = 0.0)
	ctx.events.panel_gained.connect(func(_id, _count, _at, _jackpot): _refresh = 0.0)
	ctx.events.cause_armed.connect(func(_id): _refresh = 0.0)
	ctx.events.cause_fired.connect(_on_cause)
	ctx.events.element_resolved.connect(func(element, _material, _behaviour, _at): _ignite(element))
	ctx.events.evolution_fired.connect(func(_id): _surge = 1.0)
	ctx.events.maker_set_completed.connect(func(_maker, _bonus): _surge = 1.0)
	ctx.events.shot_fired.connect(func(_id, _from, _to): _kick = 1.0)
	ctx.events.boosted.connect(func(_direction): _surge = 1.0)
	ctx.events.slammed.connect(func(_at, _strength, _flatness): _surge = 1.0)
	ctx.events.ultimate_started.connect(func(_id, _path, _from, _to, _seconds): _surge = 1.0)
	ctx.events.ultimate_landed.connect(func(_id, _at, _hits, _damage): _surge = 1.0)
	ctx.events.active_fired.connect(_on_active)
	_reset("")


func _reset(_reason: String) -> void:
	_bank = []
	_cast = []
	_charge.clear()
	_kick = 0.0
	_surge = 0.0
	_cast_left = 0.0
	_clock = 0.0
	_refresh = 0.0
	visible = false


static func form_for(tags: Array) -> String:
	if "arc" in tags or "chain" in tags:
		return "arc"
	if "frost" in tags:
		return "frost"
	if "heat" in tags:
		return "heat"
	return "kinetic"


static func _synergy_form(id: String) -> String:
	var row := Synergies.row(id)
	if row.is_empty():
		row = Synergies.cross_system_row_read(id)
	return form_for(row.get("tags", []))


static func loadout(synergies: Array, panels: Array, parts: Array, relics: Dictionary) -> Array:
	var live := {}
	for id in synergies:
		live[_synergy_form(id)] = true
	for id in panels:
		live[Panels.MICRO_MUTATIONS.get(id, {}).get("element", "kinetic")] = true
	if not relics.is_empty():
		live["kinetic"] = true
	if live.is_empty() and not parts.is_empty():
		live[form_for(Parts.tags_of(parts.back()))] = true
	var bank := []
	for form in TINTS:
		if live.has(form) and bank.size() < SOCKETS.size():
			bank.append(form)
	return bank


func _sync() -> void:
	var run = ctx.run
	_bank = loadout(ctx.build.active_synergies(), run.panels, run.parts, run.relics)
	_refresh = 0.20


func _on_active(id: String, _at: Vector3, _count: int) -> void:
	_cast = CASTS.get(id, [])
	_cast_left = CAST_TIME
	_surge = 1.0


func _on_cause(id: String, _target: Node3D, _at: Vector3) -> void:
	_ignite(_synergy_form(id))


func _ignite(form: String) -> void:
	if TINTS.has(form):
		_charge[form] = _clock + PULSE_TIME
		if form not in _bank:
			_surge = maxf(_surge, 0.48)


func _process(delta: float) -> void:
	if not ctx.flow.in_play() or not ctx.run.alive() or not ctx.player.is_visible_in_tree():
		visible = false
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_sync()
	step(delta, ctx.player.shown_position(), ctx.camera.yaw_basis(), ctx.player.planar_velocity().length())


func step(delta: float, center: Vector3, yaw: Basis, speed: float) -> void:
	_clock += delta
	_cast_left = maxf(0.0, _cast_left - delta)
	_kick = maxf(0.0, _kick - delta / 0.14)
	_surge = maxf(0.0, _surge - delta / 0.56)
	var bank := _cast if _cast_left > 0.0 else _bank
	visible = not bank.is_empty()
	if not visible:
		return
	global_transform = Transform3D(yaw, center)
	var motion := 0.0 if MotionPrefs.reduced_motion else 1.0
	var wake := clampf(speed / 27.0 + 0.85 * _surge, 0.0, 1.0)
	for slot in SOCKETS.size():
		if slot >= bank.size():
			_vanes[2 * slot].visible = false
			_vanes[2 * slot + 1].visible = false
			continue
		var form: String = bank[slot]
		var pulse := clampf((float(_charge.get(form, 0.0)) - _clock) / PULSE_TIME, 0.0, 1.0)
		var power := maxf(pulse, maxf(_surge, _kick * 0.42))
		var spread := (0.14 * _surge + 0.08 * pulse + 0.045 * _kick) * motion
		var angle := float(SOCKETS[slot]) + (1 - slot) * spread
		var length := (1.04 - 0.105 * slot) + motion * (power * 0.36 + 0.38 * _cast_left / CAST_TIME)
		var hinge := Vector3(1.13 + spread, 0.0, -0.04 + 0.13 * motion * _kick)
		var pivot := Basis(Vector3.BACK, angle)
		var drive := Vector4(_clock * motion, maxf(wake, pulse) * motion, power, FlashGuard.info(1.0))
		var mesh := Gear.vane_mesh(form)
		for index in 2:
			var vane := _vanes[slot * 2 + index]
			if vane.mesh != mesh:
				vane.mesh = mesh
				vane.set_instance_shader_parameter(&"enamel", TINTS[form])
			vane.visible = true
			var mirror := Vector3(1.0 if index == 0 else -1.0, 1.0, 1.0)
			vane.transform = Transform3D(pivot * Basis.from_scale(Vector3(length, 1.0, 1.0)), pivot * hinge).scaled(mirror)
			vane.set_instance_shader_parameter(&"drive", drive)
