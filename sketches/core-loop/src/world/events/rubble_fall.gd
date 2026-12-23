extends Node3D


const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const Palette := preload("res://src/core/palette.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FloorRule := preload("res://src/combat/floor_rule.gd")
const WarningGap := preload("res://src/world/events/warning_gap.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const _WIND_RIBBON := preload("res://assets/textures/fx/nb3_fx_wind_ribbon.png")
const _EROSION_ATLAS := preload("res://assets/textures/fx/nb3_fx_erosion_atlas.png")

const LIVE_S := 0.25
const REACH_M := 3.5

signal landed(crushed: Array, hit_ball: bool)

var id := ""
var centre := Vector3.ZERO
var radius := 4.0
var warn_s := Hazard.MIN_WARN
var enemy_damage := 0.0
var terrain
var player
var on_ball := Callable()
var voice := ""
var tag := ""
var on_crush := Callable()
var spare_id := 0
var warn_sound := ""
var land_sound := ""
var land_lead := 0.0
# The ring of dust that rubble throws on landing. Off for whoever draws its own.
var burst := true
var _land_played := false
var hazard: Hazard
var crushed: Array = []
var hit_ball := false
var waited := 0

var _slab: Node3D
var _slab_from := 0.0
var _impact_ring: MeshInstance3D
var _impact_mat: ShaderMaterial
var _impact_shader: Shader
var _land_age := 0.0
var _done := false
var _landed := false
var _is_leaving := false


func configure(fall_id: String, at: Vector3, disc_radius: float, warn: float, terrain_ref, player_ref, ball_hit: Callable,
		damage_to_enemies := 0.0, slab: Node3D = null) -> void:
	id = fall_id
	centre = at
	radius = disc_radius
	warn_s = maxf(Hazard.MIN_WARN, warn)
	terrain = terrain_ref
	player = player_ref
	on_ball = ball_hit
	enemy_damage = damage_to_enemies
	name = "RubbleFall_%s" % fall_id
	if slab != null:
		_slab = slab
		add_child(slab)
		_slab_from = slab.global_position.y if slab.is_inside_tree() else slab.position.y


# Falling debris must expire even during a barrage. If another attack owns
# the warning slot, the wreck can still crush machines but cannot hit the ball.
func mark_leaving(hit: Callable) -> void:
	_is_leaving = true
	on_ball = hit
	if hazard != null and not hit.is_valid():
		# A roof can already be mid-drop when the killing hit lands.
		hazard.color = Palette.ARC
		if hazard.is_in_group(Threat.GROUP):
			hazard.remove_from_group(Threat.GROUP)
			hazard.visible = false


func committed() -> bool:
	return hazard != null


func _physics_process(delta: float) -> void:
	if _done:
		return
	if hazard == null:
		if not _is_leaving and not WarningGap.open(get_tree()):
			waited += 1
			return
		_commit()
		return
	hazard.step(delta)
	if land_sound != "" and not _land_played and hazard.age >= hazard.warn_seconds - land_lead:
		_land_played = true
		FoleyAudio.one_shot(land_sound, get_parent(), centre)
	if _slab != null:
		var t := clampf(hazard.age / hazard.warn_seconds, 0.0, 1.0)
		var floor_y := ground_at(centre)
		_slab.global_position.y = lerpf(_slab_from, floor_y + 0.3, t * t)
	if hazard.is_live():
		_land()
	if _landed and _impact_mat != null:
		_land_age += delta
		var frac := clampf(_land_age / LIVE_S, 0.0, 1.0)
		_impact_mat.set_shader_parameter("cutoff", lerpf(0.10, 0.86, frac))
		if _impact_ring != null:
			_impact_ring.scale = Vector3.ONE * lerpf(0.55, 1.25, frac)
	if hazard.is_done():
		_finish()


func _commit() -> void:
	hazard = Hazard.new()
	hazard.ground = ground_at
	hazard.commit_annulus(id, Threat.Type.INSTANT, centre, Vector2(0.0, radius), REACH_M, warn_s, LIVE_S)
	hazard.tall = true  # The slab comes down from above.
	hazard.owner_voice = voice
	hazard.mechanic_tag = tag
	if _is_leaving and (not on_ball.is_valid() or not WarningGap.open(get_tree())):
		on_ball = Callable()
		hazard.color = Palette.ARC
	add_child(hazard)
	if hazard.is_hostile():
		WarningGap.stamp(get_tree(), self)
	if warn_sound != "":
		FoleyAudio.one_shot(warn_sound, get_parent(), centre, hazard.is_hostile())
	if _slab != null:
		_slab_from = _slab.global_position.y


func ground_at(point: Vector3) -> float:
	return float(terrain.height(point.x, point.z)) if terrain != null and is_instance_valid(terrain) else centre.y


func _land() -> void:
	if _landed:
		return
	_landed = true
	if player != null and is_instance_valid(player):
		var ball: Vector3 = player.ball_position()
		if hazard.contains(ball) and FloorRule.on_floor(player.state):
			hit_ball = true
			if on_ball.is_valid():
				on_ball.call()
	if enemy_damage > 0.0:
		for enemy in get_tree().get_nodes_in_group("enemy"):
			if not is_instance_valid(enemy) or not enemy.has_method("take_damage"):
				continue
			if enemy.has_method("is_dead") and enemy.is_dead():
				continue
			if hazard.contains(enemy.global_position):
				crushed.append(enemy.get_instance_id())
				enemy.take_damage(enemy_damage)
	if on_crush.is_valid() and crushed.any(func(enemy_id: int) -> bool: return enemy_id != spare_id):
		on_crush.call(player.ball_position() if player != null and is_instance_valid(player) else centre)
	if burst and is_inside_tree() and not MotionPrefs.reduced_motion:
		_spawn_impact_ring(Vector3(centre.x, ground_at(centre) + 0.14, centre.z))
	landed.emit(crushed, hit_ball)


func _spawn_impact_ring(at: Vector3) -> void:
	if _impact_shader == null:
		_impact_shader = Shader.new()
		_impact_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D shock_map : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D dust_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float cutoff = 0.10;
void fragment() {
	float ring = texture(shock_map, UV).b;
	float grit = texture(dust_map, UV * 1.4).r;
	float field = ring * (0.72 + 0.34 * grit);
	float aa = max(fwidth(field), 0.015);
	if (field < cutoff) {
		discard;
	}
	float band = field - cutoff;
	float core_t = smoothstep(0.14 - aa, 0.28 + aa, band);
	float rim_ink = 1.0 - smoothstep(0.0, max(0.10, aa * 1.4), band);
	vec3 col = mix(vec3(0.52, 0.36, 0.24), vec3(0.90, 0.72, 0.44), core_t);
	col = mix(col, vec3(0.11, 0.08, 0.06), rim_ink * 0.94);
	ALBEDO = col;
	ALPHA = clamp(smoothstep(0.0, 0.05 + aa, band) * 0.92, 0.0, 0.94);
}
"""
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := maxf(radius * 1.15, 2.0)
	for vtx in [
		[Vector3(-r, 0.0, -r), Vector2(0.0, 0.0)],
		[Vector3(r, 0.0, -r), Vector2(1.0, 0.0)],
		[Vector3(r, 0.0, r), Vector2(1.0, 1.0)],
		[Vector3(-r, 0.0, -r), Vector2(0.0, 0.0)],
		[Vector3(r, 0.0, r), Vector2(1.0, 1.0)],
		[Vector3(-r, 0.0, r), Vector2(0.0, 1.0)],
	]:
		st.set_normal(Vector3.UP)
		st.set_uv(vtx[1])
		st.add_vertex(vtx[0])
	_impact_mat = ShaderMaterial.new()
	_impact_mat.shader = _impact_shader
	_impact_mat.set_shader_parameter("shock_map", _WIND_RIBBON)
	_impact_mat.set_shader_parameter("dust_map", _EROSION_ATLAS)
	_impact_mat.set_shader_parameter("cutoff", 0.10)
	_impact_ring = MeshInstance3D.new()
	_impact_ring.name = "RubbleImpactBurst"
	_impact_ring.mesh = st.commit()
	_impact_ring.material_override = _impact_mat
	_impact_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_impact_ring)
	_impact_ring.global_position = at


func _finish() -> void:
	_done = true
	if hazard != null:
		hazard.finish()
	queue_free()
