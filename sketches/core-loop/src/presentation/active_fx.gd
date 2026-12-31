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
## Where an arm lies when it rests, how far it cocks, and where it points when nothing is aimed at, in radians from
## straight out of the ball's side toward the front.
const STOWED := -0.95
const COCKED := -1.30
const AHEAD := 0.75
## An arm cannot turn further than its clevis lets it.
const REACH_ANGLE := Vector2(0.15, 1.35)
## When the blow has run out: the rod is home, the arm swings back.
const HELD := 0.23
const REST := Vector4(STOWED, 0.0, 0.0, 0.0)
const SPRING_S := 0.045
const SPRING_HZ := 11.0
const VANE_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform vec3 focus_ball;
uniform float slide = 0.22;
instance uniform vec4 enamel : source_color = vec4(1.0);
// x: how far the rod is out, y: how hot the live part is, z: how much light the settings allow.
instance uniform vec4 drive = vec4(0.0);
varying float grime;

void vertex() {
    VERTEX.x += UV2.x * slide * drive.x;
    grime = 0.5 + 0.5 * sin(VERTEX.x * 41.0 + VERTEX.y * 67.0) * sin(VERTEX.z * 53.0 - VERTEX.x * 19.0);
}

void fragment() {
    // Never a wall before the lens: close to it the arm thins out in a fixed grain.
    float near = smoothstep(0.75, 2.3, -VERTEX.z);
    vec2 cell = mod(FRAGCOORD.xy, 4.0);
    if (near < (floor(cell.x) * 4.0 + mod(floor(cell.y) * 7.0, 4.0) + 0.5) / 16.0) {
        discard;
    }
    float live = 1.0 - smoothstep(0.0, 0.25, COLOR.a);
    float metal = smoothstep(0.6, 0.9, COLOR.a);
    vec3 matter = pow(COLOR.rgb, vec3(2.2));
    ALBEDO = mix(matter * mix(1.0, 0.62, grime * (1.0 - live)), enamel.rgb * 0.25, live);
    METALLIC = metal * 0.85;
    ROUGHNESS = mix(0.42, 0.36 + 0.28 * grime, metal);
    SPECULAR = 0.5;
    float heat = drive.y * drive.z;
    EMISSION = live * mix(enamel.rgb * (0.06 + 2.4 * heat), vec3(2.6), smoothstep(0.55, 1.0, heat));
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
	material.set_shader_parameter(&"slide", Gear.ARM_SLIDE)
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


## One blow of an arm: its angle, how far the rod is out, how hot its live part is, and how far it has left the ball.
## The arm cocks, whips round and rings on its spring; the rod is thrown out a moment later and comes home last.
static func strike(age: float, aim: float) -> Vector4:
	if age < 0.0 or age >= RECOVERY:
		return REST
	var cock := smoothstep(0.0, WINDUP * 0.72, age)
	var whip := smoothstep(WINDUP * 0.72, WINDUP, age)
	var after := maxf(0.0, age - WINDUP)
	var ring := exp(-after / SPRING_S) * sin(TAU * SPRING_HZ * after) * 0.42
	var home := smoothstep(HELD, RECOVERY, age)
	var turn := lerpf(lerpf(STOWED, COCKED, cock), aim, whip * whip) + (ring if after > 0.0 else 0.0)
	var rod := smoothstep(WINDUP * 0.85, WINDUP + 0.015, age) * (1.0 - 0.7 * smoothstep(0.02, 0.09, after)) * (1.0 - smoothstep(HELD, RECOVERY - 0.03, age))
	var heat := maxf(0.55 * cock * (1.0 - whip), whip * exp(-after / 0.11))
	return Vector4(lerpf(turn, STOWED, home), rod, heat, smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(RECOVERY - 0.08, RECOVERY, age)))


func _aim_angle(center: Vector3, yaw: Basis, side: float) -> float:
	if not _aim.is_finite():
		return AHEAD
	var way := (_aim - center) * yaw
	return clampf(atan2(-way.z, maxf(0.0, way.x * side)), REACH_ANGLE.x, REACH_ANGLE.y)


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
			var weight := 1.0 if firing else (0.0 if paired or relaying else echo)
			var side := 1.0 if index == 0 else -1.0
			if _vane_forms[socket] != enamel:
				_vane_forms[socket] = enamel
				vane.mesh = Gear.vane_mesh(enamel)
				vane.set_instance_shader_parameter(&"enamel", TINTS[enamel])
			var beat := strike(_age if firing else follow, _aim_angle(center, yaw, side) if firing else AHEAD) if weight > 0.0 else REST
			var turn := lerpf(STOWED, beat.x, weight * motion)
			# A hand-built ball keeps its arms inside until they strike.
			var out := beat.w if _tucked else 1.0
			var hinge := Vector3(lerpf(0.42, 1.03, out) + spread, 0.0, 0.0)
			var pose := Transform3D(mount * Basis(Vector3.UP, turn), mount * hinge).scaled(Vector3(side, 1.0, 1.0))
			if vane.transform != pose:
				vane.transform = pose
			vane.visible = out > 0.0
			var drive := Vector4(beat.y * weight * motion, maxf(power, beat.z * weight), intensity, 0.0)
			if _drives[socket] != drive:
				_drives[socket] = drive
				vane.set_instance_shader_parameter(&"drive", drive)
	if relaying and _age >= WINDUP:
		var tip := _vanes[_socket].global_transform * Vector3(Gear.ARM_REACH + Gear.ARM_SLIDE * _drives[_socket].x, 0.0, 0.0)
		_relay.step(_age - WINDUP, tip, _form, TINTS[_form], center)
	if _age >= RECOVERY and not _relaying():
		_form = ""
		_socket = -1
