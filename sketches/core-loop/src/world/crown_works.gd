extends Node3D

# These pieces live under the stage's destructible host. Its teardown
# removes the ropes, both collision decks and all release state together.
const Parts := preload("res://src/world/crown_parts.gd")
const Cargo := preload("res://src/world/crown_cargo.gd")
const Crews := preload("res://src/world/crown_crews.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const RunOut := preload("res://src/world/run_out.gd")
const HEM_STEP_M := 0.25
# So many pieces the canvas and its apron are cut into from side to side.
const ACROSS := 8
const RELEASE_DELAY := 0.12
const RELEASE_TIME := 0.80
const DECK_THICK := 0.36
# How far a ball may dip into the sheet and still count as resting on it.
const TOUCH := 0.2
const CANVAS_TEX_ALB := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png")
const CANVAS_TEX_NRM := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png")
const CANVAS_TEX_RGH := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png")
const ROPE_TEX_ALB := preload("res://assets/textures/pbr/w3_tarred_rope_albedo.png")
const ROPE_TEX_NRM := preload("res://assets/textures/pbr/w3_tarred_rope_normal.png")
const ROPE_TEX_RGH := preload("res://assets/textures/pbr/w3_tarred_rope_roughness.png")
const IRON_TEX_ALB := preload("res://assets/textures/pbr/nb3_w2_quarry_iron_albedo.png")
const IRON_TEX_NRM := preload("res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png")
const IRON_TEX_RGH := preload("res://assets/textures/pbr/nb3_w2_quarry_iron_roughness.png")
const WOOD_TEX_ALB := preload("res://assets/textures/pbr/w2_timber_post_albedo.png")
const WOOD_TEX_NRM := preload("res://assets/textures/pbr/w2_timber_post_normal.png")
const WOOD_TEX_RGH := preload("res://assets/textures/pbr/w2_timber_post_roughness.png")

const CANVAS := Color("c2ab86")
const SEAM := Color("dfd3b8")
const BRASS := Color("8b7d64")
const IRON := Color("2b3036")
const ROPE_R := 0.14

const LAUNCH_SHEET_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D weave_alb : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_nrm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_rgh : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float sheet_span = 27.0;
uniform float sheet_width = 28.0;
uniform bool draw_chevrons = true;

varying vec3 local_pos;
varying vec3 local_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float soft_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float seam_line(float d, float hw, float px) {
	return (1.0 - smoothstep(hw, hw + px, abs(d))) * clamp(hw * 2.0 / px, 0.0, 1.0);
}

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
}

void fragment() {
	// local_pos is centred on the slab: along=0 at entry hinge (+X), along=sheet_span at launch lip (-X).
	float along = sheet_span * 0.5 - local_pos.x;
	float across = local_pos.z;
	float half_w = sheet_width * 0.5;
	vec2 muv = vec2(across, along);
	vec2 px = max(fwidth(muv), vec2(0.002));

	// Raw weathered linen canvas sampled from scanned sailcloth weave (matched to deck tone so cream chevrons pop at 40 m).
	vec3 raw_tex = texture(weave_alb, muv * 0.22).rgb;
	float grime = soft_noise(muv * 0.14) * 0.65 + soft_noise(muv * 0.45) * 0.35;
	float strip_id = floor((across + half_w) / 4.66);
	vec3 linen = mix(vec3(0.45, 0.38, 0.28), vec3(0.60, 0.52, 0.39), raw_tex.r);
	linen *= mix(0.90, 1.07, hash21(vec2(strip_id, 4.0)));
	linen *= mix(0.84, 1.08, grime);

	// Double stitched seams along both outer edges, hinge, outer lip, and panel joints.
	float edge_side = half_w - abs(across);
	float edge_end = min(along, sheet_span - along);
	float edge_hem = (1.0 - smoothstep(0.0, 0.55, edge_side)) + (1.0 - smoothstep(0.0, 0.55, edge_end));
	edge_hem = clamp(edge_hem, 0.0, 1.0);
	linen = mix(linen, linen * 0.62, edge_hem * 0.65);

	float thread_px = max(px.x, px.y);
	float seam = seam_line(edge_side - 0.16, 0.045, thread_px);
	seam = max(seam, seam_line(edge_side - 0.42, 0.04, thread_px));
	seam = max(seam, seam_line(edge_end - 0.16, 0.045, thread_px));
	seam = max(seam, seam_line(edge_end - 0.42, 0.04, thread_px));
	for (float ps = -4.67; ps <= 4.68; ps += 4.67) {
		seam = max(seam, seam_line(across - ps, 0.045, px.x));
		seam = max(seam, seam_line(across - ps - 0.18, 0.03, px.x));
	}
	// Dashed running stitch break along seams.
	float dash = step(0.32, fract((along + across) * 2.1));
	vec3 thread_col = vec3(0.26, 0.21, 0.16);
	linen = mix(linen, thread_col, seam * mix(0.35, 0.85, dash));

	// Center rolling wear path where balls travel along the sheet.
	float track = exp(-pow(across / 4.2, 2.0)) * smoothstep(0.4, 3.0, along);
	float scuff = soft_noise(vec2(across * 1.4, along * 0.12));
	linen *= 1.0 - track * (0.20 + 0.16 * scuff);

	// Broad hand-painted cream chevrons stretched along the throw direction (-X), worn down the middle.
	if (draw_chevrons && local_nrm.y > 0.5) {
		float w_half = 6.6;
		float mask = 0.0;
		float halo = 0.0;
		float wobble = (soft_noise(muv * 0.55) - 0.5) * 0.42 + (soft_noise(muv * 1.9) - 0.5) * 0.16;
		for (int ci = 0; ci < 3; ci++) {
			float tip = 8.4 + float(ci) * 7.8;
			float sweep = along - (tip - abs(across) * 1.18);
			float band = smoothstep(-3.15 + wobble, -2.72 + wobble, sweep)
				* (1.0 - smoothstep(-0.18 + wobble, 0.18 + wobble, sweep));
			float edge = smoothstep(-3.55 + wobble, -3.10 + wobble, sweep)
				* (1.0 - smoothstep(0.15 + wobble, 0.55 + wobble, sweep));
			float side_cut = 1.0 - smoothstep(w_half - 0.35, w_half + 0.15, abs(across));
			mask = max(mask, band * side_cut);
			halo = max(halo, edge * side_cut);
		}
		// Subtle hand-brushed dark charcoal outline under the cream paint for sunlit 40 m contrast.
		linen = mix(linen, linen * 0.58, halo * (1.0 - mask) * 0.72);
		// Hand-worn scuffs rubbing away part of the cream paint right down the ball track.
		float rub = track * smoothstep(0.28, 0.82, soft_noise(vec2(across * 1.85, along * 0.18)));
		mask *= (1.0 - rub * 0.48);
		vec3 cream_paint = vec3(0.99, 0.95, 0.83) * mix(0.94, 1.04, soft_noise(muv * 0.9));
		linen = mix(linen, cream_paint, mask * 0.96);
	}

	ALBEDO = linen;
	NORMAL_MAP = texture(weave_nrm, muv * 0.22).rgb;
	NORMAL_MAP_DEPTH = 0.75;
	ROUGHNESS = mix(0.88, 0.74, track) * mix(0.85, 1.08, texture(weave_rgh, muv * 0.22).r);
	SPECULAR = 0.18;
}
"""
const HEMP := Color("a9824f")
const ROPE_M := 0.11
const ROPE_SURFACE := "res://assets/textures/pbr/w3_tarred_rope_"

var destructibles
var _sheet: StaticBody3D
var _ledge: StaticBody3D
var _ties := {}
var _winch := ""
var _fall := 0.0
var _beats := 0
var _lowered := false
var _angle := 0.0
var _sheet_span := 0.0
var _sheet_width := 0.0
var _draw := false
var _cargo := Cargo.new()
var _crews := Crews.new()
var _world
var _snaps := []
var _tails := []
var _time := 0.0


static func owns(row: Dictionary) -> bool:
	return row.get("family") == "lacing_peg" or Cargo.owns(row)


static func install(rows: Array, pieces, world, draw: bool):
	var works
	for row in rows:
		if row.has("sheet"):
			works = new()
			pieces.add_child(works)
			works.build(rows, pieces, world, draw, row.sheet)
			break
	return works


func build(rows: Array, pieces, world, draw: bool, sheet: Dictionary) -> void:
	destructibles = pieces
	_draw = draw
	_world = world
	_crews.build(world, draw, self)
	add_child(_cargo)
	_cargo.build(rows, pieces, world, draw)
	_winch = sheet["home"]
	var at := Vector3(sheet["hinge"][0], 0, sheet["hinge"][1])
	var span := float(sheet["length_m"])
	var width := float(sheet["width_m"])
	var drop := float(sheet["drop_m"])
	# The canvas falls along Z. Sink the near seam under its lowest edge
	# so a ball on that edge can never strike the face of the hinge.
	at.y = minf(world.terrain.height(at.x, at.z - width / 2.0), world.terrain.height(at.x, at.z + width / 2.0)) - 0.15
	_sheet_span = span
	_sheet_width = width
	_angle = asin(drop / span)
	_sheet = _deck("TensionedCorner", at, span, width, CANVAS)
	_sheet.rotation.z = -_angle
	_hem_sheet()
	_ledge = _deck("WestLedge", at + Vector3(-cos(_angle) * span, -drop - 0.18, 0), 13.0, width, IRON)
	_ledge.visible = false
	_ledge.collision_layer = 0
	if draw:
		_dress_sheet_edges(span, width)
		for i in 6:
			_box_mat(_ledge, Vector3(-1.0 - i * 2.1, -0.02, 0), Vector3(1.91, 0.12, width), _iron_mat() if i in [0, 5] else _canvas_mat(1.91, width, false))
		for i in 10:
			var hem := _box_mat(_ledge, Vector3(-13.0, -0.65, (i - 4.5) * width / 10.0), Vector3(0.16, 1.9 if i % 2 else 2.7, width * 0.098), _rope_mat() if i % 3 == 0 else _canvas_mat(0.16, width * 0.098, false))
			hem.rotation.z = -0.34
		for side in [-1, 1]:
			var tail := Node3D.new()
			_ledge.add_child(tail)
			tail.position = Vector3(-2, 3.2, side * (width / 2.0 - 1.0))
			_box_mat(_ledge, tail.position - Vector3.UP * 1.6, Vector3(0.22, 3.3, 0.22), _wood_mat())
			_box_mat(tail, Vector3.DOWN * 1.38, Vector3(0.14, 2.76, 0.14), _rope_mat())
			_box_mat(tail, Vector3.DOWN * 2.76, Vector3(0.32, 0.46, 0.32), _iron_mat())
			_tails.append(tail)
	var post: Dictionary
	for home in world.terrain.map().park.home_rows:
		if home.id == _winch:
			post = home.post
	var drum := Vector3(post.at[0], world.terrain.height(post.at[0], post.at[1]) + 2.5, post.at[1])
	for source in rows:
		if source.family != "lacing_peg":
			continue
		var row: Dictionary = source.duplicate()
		var peg := Vector3(row.at[0], world.terrain.height(row.at[0], row.at[2]) + row.size[1] * 0.5, row.at[2])
		row.at = peg
		row.on_break = _peg_broken
		var lines := Node3D.new()
		add_child(lines)
		_ties[row.id] = lines
		if draw:
			Parts.dress(row)
			row.visual.find_child("RopeLoose", true, false).hide()
			var knot := peg + Vector3.UP * 0.06
			lines.position = knot
			_rope(lines, drum - knot)
			_rope(lines, Vector3(at.x - span * cos(_angle), at.y + drop, knot.z) - knot)
		pieces.add_piece(row)


func camp_broken(home: String) -> void:
	_crews.stop(home)
	if home != _winch:
		return
	for id in _ties:
		destructibles.settle_broken(id)
		_snaps.push_front(_ties[id])
	_ties.clear()
	_release()


func _peg_broken(id: String, _at: Vector3) -> void:
	_ties[id].visible = false
	_ties.erase(id)
	if _ties.is_empty():
		_release()


func _release() -> void:
	if _lowered:
		return
	_lowered = true
	_fall = -RELEASE_DELAY


func ledge_open() -> bool:
	return _lowered and _sheet.collision_layer == 1 and _ledge.collision_layer == 1


func warden_chunk_loose() -> bool:
	return _cargo.meter_silenced()


func quiet() -> bool:
	return _crews.quiet()


func step(delta: float) -> void:
	_crews.step(delta)
	_cargo.step(delta)
	_time += delta
	if _lowered and _fall < RELEASE_TIME:
		_fall = minf(RELEASE_TIME, _fall + delta)
		if _fall >= 0.0:
			_drop_corner()
	if _lowered and _fall >= RELEASE_TIME and _sheet.collision_layer == 0 and not _ball_in_sheet():
		_sheet.collision_layer = 1
	if _lowered and _draw:
		for i in _tails.size():
			_tails[i].rotation.x = sin(_time * 2.3 + i * PI) * 0.85


# Each remaining tie carries one share of the load. The corner catches
# briefly on the next line before its cut. A last peg alone drops it whole.
func _drop_corner() -> void:
	var count := maxi(1, _snaps.size())
	var progress := _fall * count / RELEASE_TIME
	var beat := mini(count - 1, floori(progress))
	if _beats == 0:
		_sheet.collision_layer = 0
		_ledge.visible = true
		_ledge.collision_layer = 1
		_sound("warn_flap", _sheet.position, 0.56)
	while _beats <= beat:
		if not _snaps.is_empty():
			_sound("line_bite", _snaps[_beats].position, 0.86 + _beats * 0.12)
		_beats += 1
	var share := (beat + smoothstep(0.08, 0.82, progress - beat)) / count
	_sheet.rotation.z = lerpf(-_angle, _angle, share)
	if _draw:
		for i in _snaps.size():
			var tie: Node3D = _snaps[i]
			var cut := clampf(progress - i, 0.0, 1.0)
			tie.visible = cut < 1.0
			if not tie.visible:
				continue
			var hem := _sheet.to_global(Vector3(-_sheet_span, 0, tie.position.z - _sheet.position.z))
			_tension(tie.get_child(1), hem - tie.position)
			if cut > 0.0:
				for line in tie.get_children():
					var whip: Vector3 = line.get_meta("stretched") * (1.0 - cut)
					whip += Vector3(-3.0, 10.0, 5.0) * sin(PI * cut)
					_tension(line, whip)
	if _fall >= RELEASE_TIME:
		_snaps.clear()
		destructibles.raise_dust(_ledge.position, Vector3(2, 1, 8), "wood", Vector3.LEFT)
		_sound("drop_thud", _ledge.position, 0.76)


# A sheet that turns solid round a ball stops it dead, so it waits until the ball is through.
func _ball_in_sheet() -> bool:
	var at: Vector3 = _sheet.to_local(_world.ctx.player.shown_position())
	var reach := Tuning.RADIUS - TOUCH
	return at.x > -_sheet_span - reach and at.x < reach \
		and at.y > -DECK_THICK - reach and at.y < reach \
		and absf(at.z) < _sheet_width / 2.0 + reach


func _sound(key: String, at: Vector3, pitch: float) -> void:
	var audio = _world.ctx.root.audio() if _draw else null
	if is_instance_valid(audio):
		audio.play_at("canvas_drop", at, 3.0, pitch, "SFX", key)


var _cached_canvas_shader: Shader
var _cached_rope_mat: StandardMaterial3D
var _cached_iron_mat: StandardMaterial3D
var _cached_wood_mat: StandardMaterial3D
var _cached_rope_mesh: ArrayMesh


func _deck(label: String, at: Vector3, span: float, width: float, _color: Color) -> StaticBody3D:
	var deck := StaticBody3D.new()
	deck.name = label
	deck.position = at
	add_child(deck)
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(span, DECK_THICK, width)
	shape.shape = block
	shape.position = Vector3(-0.5 * span, -DECK_THICK / 2.0, 0)
	deck.add_child(shape)
	if _draw:
		if label == "TensionedCorner":
			_box_mat(deck, shape.position, block.size, _canvas_mat(span, width, true))
		else:
			_box_mat(deck, shape.position, block.size, _iron_mat())
	return deck


# The canvas rises out of the ground as steep as it hangs, so beside its foot stood a low edge. Round the line where it is
# RunOut.FROM_M high an apron of canvas runs out into the ground, in front of it and past both sides.
# Canvas and apron are one mesh: at a seam between two shapes a ball is kicked.
func _hem_sheet() -> void:
	var into := _sheet.transform.affine_inverse()
	var half := _sheet_width / 2.0
	var from := 0.0
	while from < _sheet_span * 0.5 and _over_ground(from + HEM_STEP_M, half) <= RunOut.FROM_M:
		from += HEM_STEP_M
	if from == 0.0:
		return
	var ridge := PackedVector3Array()
	for i in ACROSS + 1:
		ridge.append(_sheet.transform * Vector3(-from, 0.0, lerpf(-half, half, float(i) / ACROSS)))
	var front := _sheet.transform.basis.x
	front = Vector3(front.x, 0.0, front.z).normalized()
	var ground: Callable = _world.terrain.height
	var apron := RunOut.beside(ridge, front, ground)
	for side: int in [0, ACROSS]:
		var out := (ridge[side] - ridge[ACROSS - side]).normalized()
		out = Vector3(out.x, 0.0, out.z).normalized()
		apron.append_array(RunOut.round_corner(ridge[side], front, out, ground))
		apron.append_array(RunOut.round_corner(ridge[side], out, -front, ground))
	var flaps := into * apron
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(_slab(from, half) + flaps)
	(_sheet.get_child(0) as CollisionShape3D).shape = solid
	(_sheet.get_child(0) as CollisionShape3D).position = Vector3.ZERO
	if not _draw:
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in flaps:
		tool.add_vertex(p)
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = _canvas_mat(_sheet_span, _sheet_width, false)
	_sheet.add_child(view)


# How far the canvas stands over the ground at its higher side, `along` metres from its foot.
func _over_ground(along: float, half: float) -> float:
	var over := -INF
	for side: float in [-1.0, 1.0]:
		var p := _sheet.transform * Vector3(-along, 0.0, side * half)
		over = maxf(over, p.y - _world.terrain.height(p.x, p.z))
	return over


# The canvas as faces from `from` metres on, its near edge cut like the apron's ridge, so that their corners meet.
func _slab(from: float, half: float) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void: faces.append_array([a, b, c, a, c, d])
	var down := Vector3.DOWN * DECK_THICK
	for i in ACROSS:
		var a := Vector3(-from, 0.0, lerpf(-half, half, float(i) / ACROSS))
		var b := Vector3(-from, 0.0, lerpf(-half, half, float(i + 1) / ACROSS))
		var c := Vector3(-_sheet_span, 0.0, b.z)
		var d := Vector3(-_sheet_span, 0.0, a.z)
		quad.call(a, b, c, d)
		quad.call(d + down, c + down, b + down, a + down)
		quad.call(a, a + down, b + down, b)
		quad.call(c, c + down, d + down, d)
		if i == 0:
			quad.call(d, d + down, a + down, a)
		if i == ACROSS - 1:
			quad.call(b, b + down, c + down, c)
	return faces


func _dress_sheet_edges(span: float, width: float) -> void:
	var rmat := _rope_mat()
	var imat := _iron_mat()
	var hw := width * 0.5
	# Dark tarred hemp hem ropes running through forged iron eyelets along both side edges and outer lip.
	for sz in [-1.0, 1.0]:
		var ez: float = sz * (hw - 0.16)
		var side_rope := MeshInstance3D.new()
		side_rope.mesh = _rope_mesh()
		side_rope.material_override = rmat
		side_rope.position = Vector3(-span * 0.5, 0.04, ez)
		side_rope.basis = Basis(Vector3.UP, PI * 0.5).scaled_local(Vector3(0.68, 0.68, span))
		_sheet.add_child(side_rope)
		for k in 6:
			_eyelet(Vector3(-2.0 - k * 4.6, 0.02, ez), imat)
	var lip_rope := MeshInstance3D.new()
	lip_rope.mesh = _rope_mesh()
	lip_rope.material_override = rmat
	lip_rope.position = Vector3(-span + 0.16, 0.04, 0.0)
	lip_rope.basis = Basis.IDENTITY.scaled_local(Vector3(0.72, 0.72, width))
	_sheet.add_child(lip_rope)
	for k in 7:
		_eyelet(Vector3(-span + 0.16, 0.02, -hw + 1.8 + k * ((width - 3.6) / 6.0)), imat)


func _eyelet(at: Vector3, mat: Material) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.13
	torus.outer_radius = 0.25
	torus.rings = 10
	torus.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.add_child(mi)


func _canvas_mat(span: float, width: float, draw_chevrons: bool) -> ShaderMaterial:
	if _cached_canvas_shader == null:
		_cached_canvas_shader = Shader.new()
		_cached_canvas_shader.code = LAUNCH_SHEET_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _cached_canvas_shader
	sm.set_shader_parameter("weave_alb", CANVAS_TEX_ALB)
	sm.set_shader_parameter("weave_nrm", CANVAS_TEX_NRM)
	sm.set_shader_parameter("weave_rgh", CANVAS_TEX_RGH)
	sm.set_shader_parameter("sheet_span", span)
	sm.set_shader_parameter("sheet_width", width)
	sm.set_shader_parameter("draw_chevrons", draw_chevrons)
	return sm


func _pbr_mat(tint: Color, alb: Texture2D, nrm: Texture2D, rgh: Texture2D, rough_val: float, metallic_val: float, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = alb
	mat.normal_enabled = true
	mat.normal_texture = nrm
	mat.roughness = rough_val
	mat.roughness_texture = rgh
	mat.metallic = metallic_val
	mat.uv1_scale = uv_scale
	return mat


func _rope_mat() -> StandardMaterial3D:
	if _cached_rope_mat == null:
		_cached_rope_mat = _pbr_mat(Color(0.72, 0.66, 0.58), ROPE_TEX_ALB, ROPE_TEX_NRM, ROPE_TEX_RGH, 0.94, 0.0, Vector3(1.0, 4.0, 1.0))
	return _cached_rope_mat


func _iron_mat() -> StandardMaterial3D:
	if _cached_iron_mat == null:
		_cached_iron_mat = _pbr_mat(IRON, IRON_TEX_ALB, IRON_TEX_NRM, IRON_TEX_RGH, 0.72, 0.55)
	return _cached_iron_mat


func _wood_mat() -> StandardMaterial3D:
	if _cached_wood_mat == null:
		_cached_wood_mat = _pbr_mat(Color(0.78, 0.72, 0.62), WOOD_TEX_ALB, WOOD_TEX_NRM, WOOD_TEX_RGH, 0.90, 0.0)
	return _cached_wood_mat


func _rope_mesh() -> ArrayMesh:
	if _cached_rope_mesh != null:
		return _cached_rope_mesh
	# Unit 8-sided round cylinder along Z (-0.5..+0.5) so Basis.looking_at() scales cleanly.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		var a1 := TAU * float(k + 1) / float(segs)
		var n0 := Vector3(cos(a0), sin(a0), 0.0)
		var n1 := Vector3(cos(a1), sin(a1), 0.0)
		var p0 := n0 * ROPE_R
		var p1 := n1 * ROPE_R
		var u0 := float(k) / float(segs)
		var u1 := float(k + 1) / float(segs)
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0 + Vector3(0.0, 0.0, -0.5))
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1 + Vector3(0.0, 0.0, -0.5))
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1 + Vector3(0.0, 0.0, 0.5))
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0 + Vector3(0.0, 0.0, -0.5))
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p1 + Vector3(0.0, 0.0, 0.5))
		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p0 + Vector3(0.0, 0.0, 0.5))
	_cached_rope_mesh = st.commit()
	return _cached_rope_mesh


# Round hemp, thin enough to see the ball past it. What comes near the camera fades.
func _rope(parent: Node3D, end: Vector3) -> void:
	var line := MeshInstance3D.new()
	line.mesh = CylinderMesh.new()
	line.mesh.top_radius = ROPE_M
	line.mesh.bottom_radius = ROPE_M
	line.mesh.height = 1.0
	line.mesh.radial_segments = 8
	line.mesh.rings = 0
	var hemp := StandardMaterial3D.new()
	hemp.albedo_color = HEMP
	hemp.normal_enabled = true
	hemp.normal_texture = load(ROPE_SURFACE + "normal.png")
	hemp.roughness_texture = load(ROPE_SURFACE + "roughness.png")
	# One lay of the rope every 0.7 m, however long it is.
	hemp.uv1_scale = Vector3(1.0, end.length() / 0.7, 1.0)
	line.mesh.material = ClearViewProps.material(hemp)
	line.set_meta("stretched", end)
	parent.add_child(line)
	_tension(line, end)


func _tension(line: MeshInstance3D, end: Vector3) -> void:
	line.position = end * 0.5
	line.basis = Basis.looking_at(end) * Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(1.0, end.length(), 1.0))


func _box_mat(parent: Node3D, centre: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = centre
	parent.add_child(view)
	return view
