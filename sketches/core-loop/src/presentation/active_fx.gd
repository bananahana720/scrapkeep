extends Node3D

const Gear := preload("res://src/build/crafted_ball_gear.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Field := preload("res://src/build/element_field.gd")
const Relay := preload("res://src/presentation/active_fx_relay.gd")
const DullHit := preload("res://src/presentation/dull_hit.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")
const Panels := preload("res://src/build/panels.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

## The vanes' leap reached a machine.
signal landed(target: Node3D)

# Fire is teal as well, "mine": red is danger only, and the shape of the tip tells fire from electric.
const TINTS := {"arc": Color("28f6db"), "frost": Color("57afff"), "heat": Color("28f6db"), "kinetic": Color("ffae38")}
const HINGES := {"arc": 0.38, "frost": -0.16, "heat": -0.32, "kinetic": 0.20}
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
# Quiet between hits: one bolt flight at most in this long; other strikes keep their contact.
const RELAY_REST := 0.7
const WINDUP := 0.10
const RECOVERY := 0.38
const HIT_FORMS := {
	"arc": "arc", "turret": "arc", "runner": "heat", "sticky": "heat",
	"ledger": "kinetic", "cannon": "kinetic", "claw": "kinetic",
	"rocket": "heat", "silo": "kinetic", "torch": "heat", "lift_pulse": "arc",
	"quake": "kinetic", "lance": "frost", "slag_mortar": "heat", "magnet_sling": "arc",
}
const VANE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec3 focus_ball;
instance uniform vec4 enamel : source_color = vec4(1.0);
instance uniform vec4 drive = vec4(0.0);
instance uniform vec2 motif;
varying flat vec3 ball_view;
varying float stream;

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball, 1.0)).xyz;
    stream = 1.0 - COLOR.a;
    if (stream > 0.5 && drive.y <= 0.08) {
        VERTEX = vec3(0.0);
    } else if (stream > 0.5) {
        float travel = UV.x * (1.0 - 0.32 * COLOR.g);
        float curl = sin(11.0 * travel - drive.x * 13.0 + COLOR.g * 3.0);
        float sweep = drive.y * sin(UV.x * PI);
        float kink = motif.y == 1.0 ? 0.21 * cos(UV.x * 10.0 * PI) : 0.0;
        if (motif.y == 3.0) {
            kink = 0.31 * curl;
        }
        VERTEX.z += travel * (0.35 + 2.90 * drive.y);
        VERTEX.y += travel * (2.2 * motif.x * drive.y - 0.20);
        VERTEX.x += travel * (0.18 + drive.y * 0.59) + sweep * (kink + UV.y * 0.10);
    }
}

void fragment() {
    vec3 offset = ball_view - VIEW * dot(ball_view, VIEW);
    float clear = smoothstep(0.96, 1.34, dot(offset, offset)) * smoothstep(0.75, 2.3, -VERTEX.z);
    float front = 1.0 - smoothstep(0.0, 0.29, abs(UV.x - 1.45 * (1.0 - drive.z)));
    float light = drive.w * (0.55 * front + 0.35 * drive.z);
    if (stream > 0.5) {
        float edge = abs(UV.y);
        float cut = 1.0;
        if (motif.y == 0.0 || motif.y == 2.0) {
            float cell = fract(UV.x * 3.0 - 0.26 * edge);
            cut = motif.y == 0.0 ? step(0.22, cell) : 1.0 - smoothstep(0.72, 1.0, edge + abs(cell * 2.0 - 1.0));
        }
        float core = 1.0 - smoothstep(0.04, 0.30, edge);
        ALBEDO = mix(enamel.rgb, vec3(1.5), core * 0.84) * (1.15 + light);
        ALPHA = clear * cut * (1.0 - UV.x * UV.x) * (1.0 - edge * edge) * drive.y * drive.w;
    } else {
        vec3 blade = mix(COLOR.rgb * enamel.rgb * (0.28 + light * 4.2), vec3(1.95), smoothstep(0.60, 0.90, drive.z) * drive.w);
        vec3 line = mix(enamel.rgb * 0.62, vec3(1.85), 0.06 + light * 0.94);
        ALBEDO = UV.y < 0.5 ? COLOR.rgb : (UV.y < 1.5 ? blade : line);
        ALPHA = clear;
    }
}
"""

var ctx
var _material := _vane_material()
var _vanes: Array[MeshInstance3D] = []
var _vane_forms: Array[String] = []
var _drives: Array[Vector4] = []
var _focus := Vector3.INF
var _bank := []
var _cast := []
var _charge := {}
var _resonance := {}
var _cast_left := 0.0
var _relay: Relay
var _form := ""
var _aim := Vector3.INF
var _socket := -1
var _age := 0.0
var _surge := 0.0
var _clock := 0.0
var _fused_until := 0.0
var _relay_ready := 0.0
var _refresh := 0.0
var _idle_bank: Array
var _idle_intensity := -1.0
var _settle_at := 0.0
# A hand-built ball shows a vane only while it kicks, so the outline stays a ball.
var _tucked := false


static func _vane_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = VANE_SHADER
	return material


static func warm_view() -> MeshInstance3D:
	var vane := MeshInstance3D.new()
	vane.mesh = Gear.vane_mesh("arc")
	vane.material_override = _vane_material()
	vane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return vane


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "InductionVanes"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for index in SOCKETS.size() * 2:
		var vane := MeshInstance3D.new()
		vane.name = "Vane%d" % index
		vane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vane.material_override = _material
		vane.extra_cull_margin = 2.5
		vane.visible = false
		add_child(vane)
		_vanes.append(vane)
		_drives.append(Vector4.INF)
		_vane_forms.append("")
	ctx.events.run_started.connect(_reset)
	ctx.events.stage_content_cleared.connect(_reset)
	ctx.events.part_gained.connect(func(_id, _source): _refresh = 0.0)
	ctx.events.panel_gained.connect(func(_id, _count, _at, _jackpot): _refresh = 0.0)
	ctx.events.cause_armed.connect(func(_id): _refresh = 0.0)
	ctx.events.cause_fired.connect(_on_cause)
	ctx.events.element_resolved.connect(func(element, _material, _behaviour, _at): _ignite(element))
	ctx.events.evolution_fired.connect(_on_evolution)
	ctx.events.maker_set_completed.connect(func(_maker, _bonus): _surge = 1.0)
	ctx.events.shot_fired.connect(_on_shot)
	ctx.events.enemy_struck.connect(_on_struck)
	ctx.events.boosted.connect(func(_direction): _surge = 1.0)
	ctx.events.slammed.connect(func(_at, _strength, _flatness): _surge = 1.0)
	ctx.events.ultimate_started.connect(func(_id, _path, _from, _to, _seconds): _surge = 1.0)
	ctx.events.ultimate_landed.connect(func(_id, _at, _hits, _damage): _surge = 1.0)
	ctx.events.active_fired.connect(_on_active)
	if ctx.get("build") != null and ctx.build.get("field") is Field:
		ctx.build.field.field_struck.connect(_on_field_struck)
	_reset("")


func _reset(_reason: String) -> void:
	_bank = []
	_idle_bank = []
	_settle_at = 0.0
	_relay_ready = 0.0
	_cast = []
	_charge.clear()
	_resonance.clear()
	_form = ""
	_socket = -1
	_age = 0.0
	_aim = Vector3.INF
	if _relay != null:
		_relay.clear()
	_surge = 0.0
	_cast_left = 0.0
	_clock = 0.0
	_fused_until = 0.0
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
		live[Panels.element_of(id)] = true
	if not relics.is_empty():
		live["kinetic"] = true
	if live.is_empty() and not parts.is_empty():
		live[form_for(Parts.tags_of(parts.back()))] = true
	var bank := []
	for form in TINTS:
		if live.has(form) and bank.size() < SOCKETS.size():
			bank.append(form)
	return bank


func sync_loadout() -> void:
	var run = ctx.run
	_bank = loadout(ctx.build.active_synergies(), run.panels, run.parts, run.relics)
	_refresh = 0.20
	_tucked = CraftBall.worn_in(ctx)


func _on_active(id: String, _at: Vector3, _count: int) -> void:
	# A cast the player pressed for shows its own bolt, however soon after the last one.
	_relay_ready = 0.0
	_cast = CASTS.get(id, [])
	_cast_left = CAST_TIME
	if not _cast.is_empty() and not _relaying():
		_arm(_cast[0], Vector3.INF)


func _on_shot(id: String, _from: Vector3, to: Vector3) -> void:
	if not _relaying() and (_form == "" or _age >= 0.20):
		_arm(HIT_FORMS[Weapons.strike_kind(id)], to)


func _on_evolution(_id: String) -> void:
	_surge = 1.0
	_fused_until = _clock + 0.18


func _arm(form: String, aim: Vector3) -> void:
	_form = form
	_aim = aim
	_age = minf(0.0, _clock - _fused_until)
	_socket = -1


func _relaying() -> bool:
	return _relay != null and _relay.busy()


func _on_struck(target: Node3D, kind: String, _force: float) -> void:
	if HIT_FORMS.has(kind) and is_instance_valid(target) and target.is_inside_tree():
		_contact(kind, HIT_FORMS[kind], target, target.global_position)


func _contact(kind: String, form: String, target: Node3D, at: Vector3) -> void:
	if MotionPrefs.reduced_motion or DullHit.futile(ctx, target):
		return
	if not _relaying():
		if _clock < _relay_ready or OwnFx.hushed() or OwnFx.moment_rank() > 1:
			return
		_relay_ready = _clock + RELAY_REST
		if _relay == null:
			_relay = Relay.new()
			_relay.landed.connect(func(reached: Node3D): landed.emit(reached))
			add_child(_relay)
		if form != _form or _age >= WINDUP:
			_arm(form, at)
		else:
			_aim = at
			_socket = -1
	_relay.contact(kind, target, at)


func _on_cause(id: String, target: Node3D, at: Vector3) -> void:
	var form := _synergy_form(id)
	if is_instance_valid(target):
		_contact(id, form, target, at)
	elif not _relaying():
		_ignite(form)


func _on_field_struck(key: String) -> void:
	for form in key.split("+"):
		_resonance[form] = _clock
	_settle_at = _clock + PULSE_TIME


func _ignite(form: String) -> void:
	if TINTS.has(form):
		_charge[form] = _clock + PULSE_TIME
		_settle_at = _clock + PULSE_TIME
		if form not in _bank:
			_surge = maxf(_surge, 0.48)


func _process(delta: float) -> void:
	if not ctx.flow.in_play() or not ctx.run.alive() or not ctx.player.is_visible_in_tree():
		visible = false
		return
	_refresh -= delta
	if _refresh <= 0.0:
		sync_loadout()
	step(delta, ctx.player.shown_position(), ctx.camera.yaw_basis(), 0.0)


func step(delta: float, center: Vector3, yaw: Basis, _speed: float) -> void:
	_clock += delta
	_cast_left = maxf(0.0, _cast_left - delta)
	_age += delta
	_surge = maxf(0.0, _surge - delta / 0.56)
	var bank := _cast if _cast_left > 0.0 else _bank
	visible = not bank.is_empty() or (_relay != null and _relay.visible)
	if not visible:
		if _relaying():
			_relay.clear()
		_form = ""
		_socket = -1
		return
	global_transform = Transform3D(yaw, center)
	if center != _focus:
		_focus = center
		_material.set_shader_parameter(&"focus_ball", center)
	var relaying := _relaying()
	var intensity := FlashGuard.info(1.0)
	var idle := _form == "" and _cast_left == 0.0 and _surge == 0.0 and _clock >= _settle_at
	if idle and _idle_bank == bank and _idle_intensity == intensity:
		return
	if idle:
		_idle_bank = bank
	elif not _idle_bank.is_empty():
		_idle_bank = []
	_idle_intensity = intensity
	var motion := 0.0 if MotionPrefs.reduced_motion else 1.0
	if _form != "" and _socket < 0:
		var side := 1 if _aim.is_finite() and (_aim - center).dot(yaw.x) < 0.0 else 0
		_socket = 2 * maxi(0, bank.find(_form)) + side
	var cast_age := CAST_TIME - _cast_left
	for slot in SOCKETS.size():
		if slot >= bank.size():
			_vanes[2 * slot].visible = false
			_vanes[2 * slot + 1].visible = false
			continue
		var form: String = bank[slot]
		var follow := cast_age - slot * 0.04
		var echo := 0.78 if _cast_left > 0.0 else 0.0
		var pulse := clampf((float(_charge.get(form, 0.0)) - _clock) / PULSE_TIME, 0.0, 1.0)
		var since := _clock - float(_resonance.get(form, -1.0))
		var answer := 0.18 * smoothstep(0.0, 0.06, since) * (1.0 - smoothstep(0.09, 0.29, since))
		var power := maxf(0.16 * pulse, answer if not relaying and _cast_left <= 0.0 else 0.0)
		var spread := (0.025 * _surge + 0.02 * pulse) * motion
		var mount := Basis(Vector3.BACK, float(SOCKETS[slot]) + (1 - slot) * spread)
		var paired := slot == (_socket >> 1) and _age < RECOVERY
		for index in 2:
			var socket := slot * 2 + index
			var vane := _vanes[socket]
			var firing := socket == _socket and _age < RECOVERY
			var enamel := _form if firing else form
			var hinge_angle: float = HINGES[enamel]
			var age := _age if firing else follow
			var weight := 1.0 if firing else (0.0 if paired or relaying else echo)
			var snap := smoothstep(WINDUP - 0.033, WINDUP + 0.012, age)
			var wind := weight * smoothstep(0.0, WINDUP - 0.025, age) * (1.0 - snap)
			var kick := weight * snap * (1.0 - smoothstep(WINDUP + 0.065, RECOVERY, age))
			if _vane_forms[socket] != enamel:
				_vane_forms[socket] = enamel
				vane.mesh = Gear.vane_mesh(enamel)
				vane.set_instance_shader_parameter(&"enamel", TINTS[enamel])
				vane.set_instance_shader_parameter(&"motif", Vector2(hinge_angle, Field.WAVE_FORMS[enamel]))
			var pull := wind * motion
			var fire := kick * motion
			var length := 0.56 - 0.06 * slot - 0.22 * pull + 1.54 * fire
			var hinge := Vector3(1.07 + spread + 0.38 * fire, 0.0, -0.04 + 0.38 * pull - 0.55 * fire)
			var pivot := mount.rotated(Vector3.BACK, hinge_angle * (pull - 0.86 * fire))
			var mirror := Vector3(1.0 if index == 0 else -1.0, 1.0, 1.0)
			var scale_vane := Vector3(length, 0.80 + 0.84 * pull + 0.69 * fire, 1.0)
			var pose := Transform3D(pivot * Basis.from_scale(scale_vane), mount * hinge).scaled(mirror)
			if vane.transform != pose:
				vane.transform = pose
			vane.visible = not _tucked or wind + kick > 0.0
			var light := maxf(power, maxf(wind, kick))
			var drive := Vector4(_clock if fire > 0.0 else 0.0, fire, light, intensity)
			if _drives[socket] != drive:
				_drives[socket] = drive
				vane.set_instance_shader_parameter(&"drive", drive)
	if relaying and _age >= WINDUP:
		var point: Vector2 = Gear.VANE_TIPS[_form][2]
		var tip := _vanes[_socket].global_transform * Vector3(point.x, point.y, point.x * 0.31)
		_relay.step(_age - WINDUP, tip, _form, TINTS[_form], center)
	if _age >= RECOVERY and not _relaying():
		_form = ""
		_socket = -1
