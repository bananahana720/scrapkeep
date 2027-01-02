extends Node3D

# How the things in smash_groups.gd look when they break: threads that snap and whip back, a frame that topples the
# way you roll, cloths the wind takes, dye that runs over the deck in your colour, a lid that swings down, a veil
# that falls. Pictures only, no collision.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Bodies := preload("res://src/world/enemy_camp_bodies.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const LidNet := preload("res://src/world/lid_net.gd")
const FiredClay := preload("res://src/world/fired_clay.gd")
const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const WarpCurtain := preload("res://src/world/warp_curtain.gd")
const DYE := preload("res://assets/materials/highdraft/dye_run.gdshader")
const SAILCLOTH := preload("res://assets/materials/highdraft/sailcloth.gdshader")
const WEAVE := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png")
const PLANKS := preload("res://assets/textures/pbr/w3_ash_planks_albedo.png")

const WORLD := 3
const DIR := "res://assets/models/world_three/"
# "lies": the part of a whole model that topples and stays. "blows": the part the wind takes. "part": one named part
# of a model per piece. "broken": a second model of what is left.
const LOOKS := {
	"warp_frame": {"model": "hd_warp_frame", "scale": FRAME_SCALE, "lies": "Base", "drops": "Threads"},
	"dye_vat": {"model": "isle_dye_vat", "broken": "isle_dye_vat_broken", "dyed": "Dye"},
	"wind_screen": {"model": "isle_wind_screen", "blows": "Foot"},
	"rope_spool": {"model": "isle_rope_spool"},
	# Where the cloths hang on their rope. The middle stays open, so a ball that lets go of the tram sees the next deck.
	"cloth_line": {"cloths": [-2, -1, 1, 2]},
	"stone_basket": {"model": "isle_stone_basket", "broken": "isle_stone_basket_empty"},
	"curtain_post": {"curtain": true},
	"deck_kite": {"model": "isle_deck_kite", "broken": "isle_deck_kite_broken"},
	"cage_rope": {"model": "isle_cage_rope", "part": "Taut", "left": "Cut"},
	"wheel_cover": {"model": WHEEL, "part": "Part_%d", "blows": "Part_%d"},
	"capstan": {"model": "hd_mooring_capstan", "blows": "Capstan"},
	"bitts": {"model": "hd_mooring_bitts", "blows": "Bitts"},
	"windlass": {"model": "hd_mooring_windlass", "blows": "WindlassPost"},
	"saggar_stack": {"boxes": 8},
	"walk_rail": {"model": "hd_walk_rail", "blows": "WalkRail"},
	"drying_line": {"model": "isle_cloth_line", "blows": "Cloth_*"},
	"mooring_line": {"model": "isle_mooring_rope", "part": "Taut", "left": "Frayed"},
}
const FRAME_SCALE := 1.4
# Clay boxes, one on the other.
const BOX_M := Vector3(2.4, 0.94, 2.4)
const CLAY := Color(0.95, 0.68, 0.52)
const BOXES_FALL_S := 1.5
const BOX_FALL := 15.0
# Each box waits so much longer than the one under it.
const BOX_LATE_S := 0.045
const SHARD_SCALE := 0.6
const WHEEL := "hd_bullwheel"
const WHEEL_TURN := 0.7
# Where the middle of each of the wheel's four covers is, seen from the foot of the wheel.
const COVER_AT := [Vector3(3.6, 5.4, -3.6), Vector3(-3.6, 5.4, -3.6), Vector3(-3.6, 5.4, 3.6), Vector3(3.6, 5.4, 3.6)]
const SEEN_M := 340.0
const THREADS := 19
const THREAD_SPAN_M := 4.3
const THREAD_LOW_M := 0.6
const THREAD_HIGH_M := 8.5
const THREAD_M := 0.065
const SNAP_S := 0.85
const TOPPLE_S := 0.6
const TOPPLE_RAD := 1.52
const TOPPLE_SINK_M := 0.35
const TOPPLE_SLIDE_M := 4.0
const YARN_M := 0.10
const YARN_FROM_M := 8.9 * FRAME_SCALE
const YARN_TO_M := 6.6
const YARN_BACK_S := 0.35
const DYE_LIFT_M := 0.09
const DYE_CELL_M := 2.0
const DYE_RUN_S := 1.5
const LID_FALL_S := 0.9
const LID_HANG_RAD := 1.48
const THREAD_COLOUR := Color("f7e9c8")
const YARN_COLOURS := [Color("e8dcc2"), Color("c8b08a"), Color("a8987e"), Color("d4ba88")]
const CLOTH_COLOURS := [Color("e6dac0"), Color("c4ab80"), Color("9c8b70"), Color("b8a88c")]
const CLOTH_GAP_M := 10.6
const LINE_HALF_M := 30.8
const LINE_UP_M := 6.4
const LINE_SAG_M := 2.05
const LINE_FALL_S := 1.1
# Per-line half-full flags (lines 1 and 3 carry only two storm strips each).
const LINE_SLOTS := [[0, 1, 2, 3], [0, 3], [0, 1, 2, 3], [1, 2], [0, 1, 2, 3]]
const LINE_SAG_SCALE := [0.85, 1.22, 1.02, 1.28, 0.94]
const CLOTH_FRAY_MAX_M := 0.95
const CLOTH_FLOOR_Y := -7.95
const BLOW_S := 2.4
# The cloths of one drying line leave one after the other.
const CLOTH_GAP_S := 0.12
const BLOW_M := 46.0
# Per-screen [width, height, lean_l, lean_r, belly, torn] for the 6 lookout wind screens.
# Center pair (indices 2, 3) stays narrower and lower so the road gap stays open.
const SCREEN_SPECS := [
	[4.75, 4.45, -0.22, 0.14, 0.72, false],
	[4.45, 3.65, 0.16, -0.18, 0.58, false],
	[3.90, 3.05, -0.15, -0.10, 0.64, false],
	[4.00, 3.20, 0.12, 0.24, 0.78, true],
	[4.65, 4.15, -0.14, 0.20, 0.68, false],
	[4.40, 3.75, 0.18, -0.12, 0.60, false],
]
const SCREEN_COLOURS := [Color("dfd1b6"), Color("c8b494"), Color("d7c5a5"), Color("b7a588"), Color("e2d4ba"), Color("bfa988")]
const VEIL_FALL_S := 1.7
const LAMP_BACK_M := 10.0
const BOARD_M := 1.1
const LAMP_CORD_M := 9.0
const LAMP_COLOUR := Color("ffbe6a")
const ROPE_COLOUR := Color("4a3b2e")

var _colour := Color.WHITE
var _height := Callable()
var _models := {}
var _running: Array[Callable] = []
var _yarn := {}
var _lids := {}
var _veils := {}
var _curtains := {}
var _spinning: Array[Node3D] = []
var _wheel_paints := {}
var _thread_box: BoxMesh
var _warp_box: BoxMesh
static var _wind_maker: Callable

var _cloth_mats: Array[ShaderMaterial] = []
var _screen_mats: Array[ShaderMaterial] = []
var _screen_wood: StandardMaterial3D
var _screen_rope: StandardMaterial3D


func setup(colour: Color, height: Callable) -> void:
	_colour = colour
	_height = height
	_thread_box = BoxMesh.new()
	var thread := StandardMaterial3D.new()
	thread.albedo_color = THREAD_COLOUR
	thread.emission_enabled = true
	thread.emission = THREAD_COLOUR
	thread.emission_energy_multiplier = FlashGuard.whiten(0.3)
	thread.roughness = 0.9
	_thread_box.material = thread
	_warp_box = BoxMesh.new()
	var warp := thread.duplicate() as StandardMaterial3D
	warp.albedo_color = Color.WHITE
	warp.vertex_color_use_as_albedo = true
	warp.emission_energy_multiplier = FlashGuard.whiten(0.22)
	_warp_box.material = warp


func step(delta: float) -> void:
	for wheel in _spinning:
		wheel.rotate_object_local(Vector3.UP, WHEEL_TURN * delta)
	for i in range(_running.size() - 1, -1, -1):
		if not _running[i].call(delta):
			_running.remove_at(i)


# Loose threads part round the ball and swing after it. The first spot is the post on the curtain's left.
func hang_curtain(group_id: String, spots: Array[Vector3]) -> void:
	var curtain := WarpCurtain.new()
	curtain.name = "Curtain_" + group_id
	add_child(curtain)
	var across := spots[1] - spots[0]
	curtain.setup((spots[0] + spots[1]) * 0.5, atan2(-across.z, across.x), false)
	_curtains[group_id] = curtain


func sway(delta: float, ball: Vector3, going: Vector3) -> void:
	if _curtains.is_empty():
		return
	var eye := get_viewport().get_camera_3d()
	for curtain: WarpCurtain in _curtains.values():
		if ball.distance_to(curtain.global_position) < SEEN_M:
			curtain.step(delta, ball, going, eye.global_position if eye != null else ball)


# What gives a hung cloth its voice. The picture owns it, so it falls silent as the cloth is torn off.
static func set_wind_maker(maker: Callable) -> void:
	_wind_maker = maker


static func reset_for_tests() -> void:
	_wind_maker = Callable()


static func _give_wind(cloth: Node3D) -> void:
	if _wind_maker.is_valid():
		var wind: Node3D = _wind_maker.call()
		cloth.add_child(wind)


# The whole and the broken picture of one piece, hung at the middle of its box.
func dress(kind: String, half_height: float, id: String, index: int, world_at: Vector3 = Vector3.INF) -> Dictionary:
	var look: Dictionary = LOOKS[kind]
	if look.has("cloths"):
		var line := _cloth_line(index, world_at)
		var torn := _cloth_line(index, world_at)
		_models[id] = {"kind": kind, "rest": torn}
		_give_wind(line)
		return {"visual": line, "remains": torn}
	if look.has("curtain"):
		_models[id] = {"kind": kind, "rest": Node3D.new()}
		return {"visual": Node3D.new(), "remains": _models[id]["rest"]}
	if look.has("boxes"):
		var fallen := KilnStuff.saggars(BOX_M, look["boxes"], index, half_height, true)
		_models[id] = {"kind": kind, "rest": fallen}
		return {"visual": KilnStuff.saggars(BOX_M, look["boxes"], index, half_height), "remains": fallen}
	if kind == "wind_screen":
		var whole_s := _wind_screen(index, half_height)
		var rest_s := _wind_screen(index, half_height)
		_models[id] = {"kind": kind, "rest": rest_s}
		# One in three speaks for the row.
		if index % 3 == 0:
			_give_wind(whole_s)
		return {"visual": whole_s, "remains": rest_s}
	var whole := _picture(look, half_height, index)
	var rest: Node3D
	if look.has("lies"):
		rest = _picture(look, half_height, index)
		_threads(whole.get_child(0), index)
	elif look.has("blows"):
		rest = _picture(look, half_height, index)
	elif look.has("left"):
		rest = _picture({"model": look["model"], "part": look["left"]}, half_height, index)
	elif look.has("broken"):
		rest = _model(String(look["broken"]), half_height)
	if look.has("dyed"):
		for model: Node3D in [whole, rest]:
			_dye(model.find_child(String(look["dyed"]), true, false) as MeshInstance3D)
	_models[id] = {"kind": kind, "rest": rest}
	return {"visual": whole, "remains": rest} if rest != null else {"visual": whole}


func loose(kind: String, half_height: float) -> Node3D:
	return _model(String(LOOKS[kind]["model"]), half_height)


# "swept": the ball takes the foot of a frame along, so the top comes down behind the ball and the way ahead stays open.
func broke(id: String, group_id: String, index: int, ball: Vector3, going: Vector3, swept := false) -> void:
	var look: Dictionary = LOOKS[_models[id]["kind"]]
	var rest: Node3D = _models[id]["rest"]
	if look.has("cloths"):
		_tear(rest, ball, going)
	elif look.has("curtain"):
		(_curtains[group_id] as WarpCurtain).break_post(-1 if index == 0 else 1, going)
	elif look.has("boxes"):
		_run(_scatter.bind(rest, going, index), BOXES_FALL_S)
	elif look.has("lies"):
		var side := signf(going.dot(rest.global_basis.z))
		side = side if side != 0.0 else 1.0
		var low: Node3D = rest.get_child(0)
		var foot := rest.to_global(low.position)
		_run(_topple.bind(low, side, -side if swept else side), TOPPLE_S)
		_snap(Transform3D(rest.global_basis.scaled_local(Vector3.ONE * FRAME_SCALE), foot), clampf((ball.y - foot.y) / FRAME_SCALE, 1.5, 7.0), side)
	elif look.has("blows"):
		var parts := rest.find_children(_named(look["blows"], index), "Node3D", true, false)
		for i in parts.size():
			_blow_off(parts[i], going, i * CLOTH_GAP_S, index + i)
	if _yarn.has(group_id):
		_run(_wind_in.bind(_yarn[group_id], index), YARN_BACK_S)


static func _boxes(size: Vector3, count: int, half_height: float) -> Node3D:
	var out := Node3D.new()
	var box := BoxMesh.new()
	box.size = size
	for i in count:
		var view := MeshInstance3D.new()
		view.mesh = box
		# They fall and fly between the lens and the ball. What is in the way opens up.
		view.material_override = ClearViewProps.material(FiredClay.surface(CLAY * (0.8 + 0.3 * fposmod(sin(i * 12.9) * 437.5, 1.0)), true))
		view.position = Vector3(0.0, (i + 0.5) * size.y * 1.05 - half_height, 0.0)
		view.visibility_range_end = SEEN_M
		out.add_child(view)
	return out


# A stack goes over the way the ball goes: the foot is knocked out, what stood on it comes down after it, box by box from below,
# and the higher one stood, the further off it lands. Thick clay does not bounce. It breaks there, and one shard of it stays.
func _scatter(t: float, rest: Node3D, going: Vector3, index: int) -> void:
	var way := Vector3(going.x, 0.0, going.z).normalized()
	for i in rest.get_child_count():
		var box: MeshInstance3D = rest.get_child(i)
		if t <= 0.0 or not box.has_meta("from"):
			box.set_meta("from", box.global_transform)
		var from: Transform3D = box.get_meta("from")
		var odd := fposmod(sin(index * 7.1 + i * 12.9) * 437.5, 1.0) - 0.5
		var to := from.origin + way * (2.0 + i * 1.5) + way.cross(Vector3.UP) * odd * 5.0
		to.y = float(_height.call(to.x, to.z)) + BOX_M.y * 0.25
		var late := i * BOX_LATE_S
		var falls := minf(sqrt(2.0 * maxf(0.2, from.origin.y - to.y) / BOX_FALL), BOXES_FALL_S - late)
		var air := clampf((t * BOXES_FALL_S - late) / falls, 0.0, 1.0)
		var at := from.origin.lerp(to, air)
		at.y = lerpf(from.origin.y, to.y, air * air)
		var turned := Basis(Vector3.UP.cross(way).normalized(), air * PI * (1.0 + 0.5 * (i % 2)) + odd * 0.3 * air) * from.basis
		if air >= 1.0 and box.has_meta(KilnStuff.SHARD):
			box.mesh = box.get_meta(KilnStuff.SHARD)
			box.remove_meta(KilnStuff.SHARD)
		box.global_transform = Transform3D(turned.scaled(Vector3.ONE * (SHARD_SCALE if air >= 1.0 else 1.0)), at)


func _run(play: Callable, seconds: float) -> void:
	var clock := [0.0]
	_running.append(func(delta: float) -> bool:
		clock[0] += delta
		play.call(minf(clock[0] / seconds, 1.0))
		return clock[0] < seconds)


func _named(part: String, index: int) -> String:
	return part % (index % 4 + 1) if "%" in part else part


func _picture(look: Dictionary, half_height: float, index: int) -> Node3D:
	var pivot := _model(String(look["model"]), half_height)
	var low: Node3D = pivot.get_child(0)
	low.scale = Vector3.ONE * float(look.get("scale", 1.0))
	if look.has("drops"):
		(low.find_child(String(look["drops"]), true, false) as Node3D).hide()
	if look.has("part"):
		if String(look["model"]) == WHEEL:
			low.position = -COVER_AT[index % 4]
		for part: MeshInstance3D in low.find_children("*", "MeshInstance3D", true, false):
			part.visible = String(part.name) == _named(look["part"], index)
	return pivot


func _threads(low: Node3D, index: int) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _warp_box
	many.instance_count = THREADS
	var long := THREAD_HIGH_M - THREAD_LOW_M
	for i in THREADS:
		var x := (float(i) / (THREADS - 1) - 0.5) * THREAD_SPAN_M
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(THREAD_M, long, THREAD_M)), Vector3(x, THREAD_LOW_M + long * 0.5, 0.0)))
		many.set_instance_color(i, YARN_COLOURS[index % YARN_COLOURS.size()] if i % 6 < 4 else YARN_COLOURS[0])
	var view := MultiMeshInstance3D.new()
	view.name = "Warp"
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = SEEN_M
	low.add_child(view)


# The wind has it: up and away the way the ball went, tumbling, and gone.
func _blow_off(part: Node3D, going: Vector3, wait: float, index: int) -> void:
	if part == null:
		return
	LoosePaint.wear(part)
	var from := part.global_transform
	var way := Vector3(going.x, 0.0, going.z)
	way = way.normalized() if way.length_squared() > 1.0 else Vector3.BACK
	var side := way.cross(Vector3.UP) * (0.35 if index % 2 == 0 else -0.35)
	var turn := (Vector3.UP.cross(way) + side * 0.8).normalized()
	_run(func(t: float) -> void:
		var mine := clampf((t * (BLOW_S + wait) - wait) / BLOW_S, 0.0, 1.0)
		if mine <= 0.0 or not is_instance_valid(part):
			return
		var gone := smoothstep(0.86, 1.0, mine)
		var push := mine * (0.55 + 0.45 * mine)
		part.global_transform = Transform3D(Basis(turn, mine * 8.5) * from.basis.scaled(Vector3.ONE * maxf(1.0 - gone, 0.001)),
			from.origin + (way + side * mine) * BLOW_M * push + Vector3.UP * (15.0 * sin(mine * PI * 0.62) - 5.0 * mine * mine))
		part.visible = mine < 1.0, BLOW_S + wait)


func _model(file: String, half_height: float) -> Node3D:
	var pivot := Node3D.new()
	var low := (load(DIR + file + ".glb") as PackedScene).instantiate() as Node3D
	low.position.y = -half_height
	low.set_meta("half", half_height)
	pivot.add_child(low)
	Bodies.apply_surfaces(low, WORLD, false)
	for part: GeometryInstance3D in low.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = SEEN_M
		part.visibility_range_end_margin = 20.0
	if file == WHEEL:
		# A cable runs close past it, and the chase camera with it.
		ClearViewProps.mark(low, _wheel_paints)
	return pivot


func _dye(pool: MeshInstance3D) -> void:
	if pool == null:
		return
	var wet := StandardMaterial3D.new()
	wet.albedo_color = _colour
	wet.roughness = 0.18
	wet.emission_enabled = true
	wet.emission = _colour
	wet.emission_energy_multiplier = 0.35
	pool.material_override = wet


func _topple(t: float, low: Node3D, side: float, over: float) -> void:
	var fall := t * t * (1.0 + 0.09 * sin(t * PI) * t)
	low.rotation.x = over * TOPPLE_RAD * minf(fall, 1.0)
	low.position.z = side * TOPPLE_SLIDE_M * t
	low.position.y = -float(low.get_meta("half")) - TOPPLE_SINK_M * t


# Every thread parts where the ball went through. Both ends whip back to the beams, swinging the way it went.
func _snap(at: Transform3D, cut: float, side: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _thread_box
	many.instance_count = THREADS * 2
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 12, 16))
	add_child(view)
	view.global_transform = at
	_whip(0.0, view, cut, side)
	_run(func(t: float) -> void:
		_whip(t, view, cut, side)
		if t >= 1.0:
			view.queue_free(), SNAP_S)


func _whip(t: float, view: MultiMeshInstance3D, cut: float, side: float) -> void:
	for i in THREADS:
		var x := (float(i) / (THREADS - 1) - 0.5) * THREAD_SPAN_M
		# The threads nearest the ball go first, and the outer ones a beat later.
		var late := absf(x) / THREAD_SPAN_M * 0.24
		var mine := clampf((t - late) / (1.0 - late), 0.0, 1.0)
		var left := lerpf(1.0, 0.16, 1.0 - pow(1.0 - mine, 3.0)) * (1.0 - smoothstep(0.75, 1.0, mine))
		var swing := side * (1.5 * sin(minf(mine * 2.6, PI)) + 0.35 * sin(mine * 17.0 + i) * (1.0 - mine))
		for up in 2:
			var root := Vector3(x, THREAD_HIGH_M if up == 1 else THREAD_LOW_M, 0.0)
			var length := maxf(absf(root.y - cut) * left, 0.001)
			var down := Vector3(0.12 * sin(i * 2.1) * mine, -cos(swing) if up == 1 else cos(swing), sin(swing)).normalized()
			var flat := down.cross(Vector3.FORWARD if absf(down.z) < 0.9 else Vector3.RIGHT).normalized()
			view.multimesh.set_instance_transform(i * 2 + up,
				Transform3D(Basis(flat * THREAD_M, down * length, down.cross(flat) * THREAD_M), root + down * length * 0.5))


# ---- cloths on a line between two walls ----

func _cloth_mat(index: int) -> ShaderMaterial:
	if _cloth_mats.is_empty():
		for colour: Color in CLOTH_COLOURS:
			_cloth_mats.append(_sail(colour, 4.3))
	return _cloth_mats[index % _cloth_mats.size()]


func _sail(colour: Color, strip: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SAILCLOTH
	mat.set_shader_parameter("weave", WEAVE)
	mat.set_shader_parameter("canvas", colour)
	mat.set_shader_parameter("strip_m", strip)
	mat.set_shader_parameter("lens_fade", LoosePaint.WHOLE)
	mat.set_shader_parameter("dent", Vector4(0.0, 900.0, 1.0, 1.0))
	mat.set_shader_parameter("across", Vector3.RIGHT)
	mat.set_shader_parameter("along", Vector3.UP)
	return mat


# A cloth that hangs from its upper edge, middle of that edge at the origin. Looser the further down.
func _hung(size: Vector2, cells: Vector2i, loosest: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in cells.y + 1:
		for i in cells.x + 1:
			var u := (float(i) / cells.x - 0.5) * size.x
			var down := float(j) / cells.y
			tool.set_uv(Vector2(u, -down * size.y))
			tool.set_color(Color(down * loosest, 0.0, 0.0))
			tool.add_vertex(Vector3(u, -down * size.y, 0.5 * sin(u * 1.1) * down))
	for j in cells.y:
		for i in cells.x:
			var a := j * (cells.x + 1) + i
			for index in [a, a + 1, a + cells.x + 1, a + 1, a + cells.x + 2, a + cells.x + 1]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


# A long storm-torn washing strip hanging from its upper edge at the origin.
# Tapered/split ragged tail, gentle wind twist, stronger COLOR.r sway lower down.
func _hung_strip(size: Vector2, cells: Vector2i, loosest: float, twist: float, drift_z: float, seed_v: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var split_col := int(clampf(float(cells.x) * (0.35 + 0.35 * absf(sin(seed_v * 1.9))), 1.0, float(cells.x - 1)))
	var has_split := sin(seed_v * 2.7) > -0.15
	for j in cells.y + 1:
		var down := float(j) / float(cells.y)
		var width_scale := 1.0 - 0.38 * down * down * (0.55 + 0.45 * absf(cos(seed_v)))
		var ang := twist * down * (0.4 + 0.6 * down)
		var ca := cos(ang)
		var sa := sin(ang)
		for i in cells.x + 1:
			var t := float(i) / float(cells.x) - 0.5
			var u := t * size.x * width_scale
			var fray := 0.0
			if j == cells.y:
				fray = -0.15 - (CLOTH_FRAY_MAX_M - 0.15) * absf(sin(float(i) * 2.4 + seed_v * 1.7))
			var billow := 0.95 * sin(t * PI * 1.5 + seed_v) * down + drift_z * down * down
			var x_p := u * ca + billow * sa * 0.45
			var z_p := -u * sa + billow * ca
			var y_p := -down * size.y + fray
			tool.set_uv(Vector2(u + seed_v * 2.0, -down * size.y))
			tool.set_color(Color(clampf(down * loosest, 0.0, 1.0), 0.0, 0.0))
			tool.add_vertex(Vector3(x_p, y_p, z_p))
	for j in cells.y:
		for i in cells.x:
			if has_split and j >= cells.y - 2 and i == split_col:
				continue
			var a := j * (cells.x + 1) + i
			for index in [a, a + 1, a + cells.x + 1, a + 1, a + cells.x + 2, a + cells.x + 1]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


func _sag(x: float, sag_scale := 1.0) -> float:
	return LINE_UP_M - LINE_SAG_M * sag_scale * (1.0 - pow(x / LINE_HALF_M, 2.0))


func _rope_material() -> StandardMaterial3D:
	var rope := StandardMaterial3D.new()
	rope.albedo_color = ROPE_COLOUR
	rope.roughness = 0.95
	return rope


# One half of the line, from the wall it is tied to (the origin) to the middle of the gap.
func _rope_half(sag_scale := 1.0) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 10
	for i in steps + 1:
		var x := LINE_HALF_M * float(i) / steps
		for corner: Vector2 in [Vector2(0.0, 0.14), Vector2(0.12, -0.08), Vector2(-0.12, -0.08)]:
			tool.add_vertex(Vector3(x, _sag(LINE_HALF_M - x, sag_scale) - LINE_UP_M + corner.x, corner.y))
	for i in steps:
		for k in 3:
			var a := i * 3 + k
			var b := i * 3 + (k + 1) % 3
			for index in [a, a + 3, b, b, a + 3, b + 3]:
				tool.add_index(index)
	tool.generate_normals()
	tool.set_material(_rope_material())
	return tool.commit()


func _line_pole(side: float, index: int, world_at: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.name = "PoleW" if side < 0.0 else "PoleE"
	var tie := Vector3(side * LINE_HALF_M, LINE_UP_M, 0.0)
	var wall_local_y := LINE_UP_M - 4.2
	if world_at.is_finite() and _height.is_valid():
		var wall_y := float(_height.call(world_at.x + side * (LINE_HALF_M + 0.4), world_at.z))
		if wall_y > 1.0:
			wall_local_y = wall_y - world_at.y
	# Plant deeply into the rim so the crooked ash spar never floats, and clear the rope tie by ~0.8 m.
	var bot_y := minf(wall_local_y - 1.0, LINE_UP_M - 3.0)
	var top_y := maxf(LINE_UP_M + 0.85, wall_local_y + 2.4)
	var lean_x := side * (0.34 + 0.18 * absf(sin(float(index) * 1.7 + side)))
	var lean_z := 0.22 * cos(float(index) * 2.3 + side * 0.9)
	var base_pos := Vector3(tie.x + lean_x * 0.7, bot_y, -lean_z * 0.4)
	var top_pos := Vector3(tie.x + lean_x, top_y, lean_z)
	var t_tie := clampf((LINE_UP_M - bot_y) / maxf(top_y - bot_y, 0.01), 0.0, 1.0)
	var tie_on_pole := base_pos.lerp(top_pos, t_tie)

	var poles := SurfaceTool.new()
	poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_taper_rod(poles, base_pos, top_pos, 0.28, 0.17, 6)
	# Short outward brace spar leaning into the pole for rigging stability.
	var brace_foot := Vector3(tie.x + side * 1.9, maxf(bot_y, wall_local_y - 0.8), 0.45 * signf(lean_z if absf(lean_z) > 0.01 else 1.0))
	var brace_top := tie_on_pole.lerp(base_pos, 0.34)
	_add_taper_rod(poles, brace_foot, brace_top, 0.16, 0.13, 6)
	poles.generate_normals()
	var pole_view := MeshInstance3D.new()
	pole_view.name = "AshPole"
	pole_view.mesh = poles.commit()
	pole_view.material_override = _screen_wood_mat()
	pole_view.visibility_range_end = SEEN_M
	holder.add_child(pole_view)

	# Tarred rope lashing wrapping the pole at the rope tie and linking cleanly to the rope end.
	var lash := SurfaceTool.new()
	lash.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_taper_rod(lash, tie_on_pole + Vector3(0.0, -0.26, 0.0), tie_on_pole + Vector3(0.0, 0.26, 0.0), 0.27, 0.27, 6)
	_add_taper_rod(lash, brace_top + Vector3(0.0, -0.16, 0.0), brace_top + Vector3(0.0, 0.16, 0.0), 0.23, 0.23, 6)
	_add_taper_rod(lash, tie_on_pole, tie, 0.075, 0.075, 5)
	lash.generate_normals()
	var lash_view := MeshInstance3D.new()
	lash_view.name = "Lashing"
	lash_view.mesh = lash.commit()
	lash_view.material_override = _screen_rope_mat()
	lash_view.visibility_range_end = SEEN_M
	holder.add_child(lash_view)
	return holder


func _cloth_line(index: int, world_at: Vector3 = Vector3.INF) -> Node3D:
	var sag_scale: float = LINE_SAG_SCALE[index % LINE_SAG_SCALE.size()]
	var line_rope := _rope_half(sag_scale)
	var root := Node3D.new()
	for side: float in [-1.0, 1.0]:
		root.add_child(_line_pole(side, index, world_at))
		var rope := MeshInstance3D.new()
		rope.name = "RopeW" if side < 0.0 else "RopeE"
		rope.mesh = line_rope
		rope.position = Vector3(side * LINE_HALF_M, LINE_UP_M, 0.0)
		rope.rotation.y = 0.0 if side < 0.0 else PI
		root.add_child(rope)
	var places: Array = LOOKS["cloth_line"]["cloths"]
	var active_slots: Array = LINE_SLOTS[index % LINE_SLOTS.size()]
	for i in places.size():
		var seed_v := float(index * 7 + i * 3) + 1.3
		var x := float(places[i]) * CLOTH_GAP_M + 1.8 * sin(seed_v * 1.4)
		var rope_y := _sag(x, sag_scale)
		var width := 2.6 + 3.0 * absf(sin(seed_v * 0.91))
		var max_len := clampf(rope_y - CLOTH_FLOOR_Y - CLOTH_FRAY_MAX_M, 7.0, 12.0)
		var length := clampf(7.0 + 5.0 * absf(cos(seed_v * 1.17)), 7.0, max_len)
		var twist := (0.35 + 0.55 * absf(sin(seed_v * 0.7))) * (1.0 if (i + index) % 2 == 0 else -1.0)
		var drift_z := 0.8 + 1.4 * absf(sin(seed_v * 1.5))
		var cloth := MeshInstance3D.new()
		cloth.name = "Cloth%d" % i
		cloth.mesh = _hung_strip(Vector2(width, length), Vector2i(5, 8), 1.0, twist, drift_z, seed_v)
		cloth.material_override = _cloth_mat(i + index * 3)
		cloth.position = Vector3(x, rope_y, 0.0)
		cloth.visible = i in active_slots
		cloth.extra_cull_margin = 4.0
		root.add_child(cloth)
	return root


# The cloth nearest the ball goes first and the rope parts, then the others come off it one by one.
func _tear(torn: Node3D, ball: Vector3, going: Vector3) -> void:
	var here := torn.to_local(ball).x
	for i in (LOOKS["cloth_line"]["cloths"] as Array).size():
		var cloth: Node3D = torn.get_node("Cloth%d" % i)
		_blow_off(cloth, going, absf(cloth.position.x - here) * 0.022, i)
	for side: float in [-1.0, 1.0]:
		var rope: Node3D = torn.get_node("RopeW" if side < 0.0 else "RopeE")
		var yaw := rope.rotation.y
		_run(func(t: float) -> void:
			var swing := t * t * 1.42 if t < 0.7 else 0.696 + 0.75 * sin((t - 0.7) / 0.3 * PI * 0.5)
			rope.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -swing), LINE_FALL_S)


# ---- a veil with a lamp behind it ----

func hang_veil(group_id: String, at: Transform3D, size: Vector2) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_transform = at
	var sheet := MeshInstance3D.new()
	sheet.mesh = _hung(size, Vector2i(18, 10), 0.55)
	var mat := _sail(CLOTH_COLOURS[0], 5.0)
	mat.set_shader_parameter("lamp", Vector4(0.0, -size.y * 0.62, 9.0, 0.9))
	sheet.material_override = mat
	sheet.position.y = size.y * 0.5
	sheet.extra_cull_margin = 3.0
	holder.add_child(sheet)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = LAMP_COLOUR
	glass.emission_enabled = true
	glass.emission = LAMP_COLOUR
	glass.emission_energy_multiplier = FlashGuard.whiten(0.7)
	var ball := SphereMesh.new()
	ball.radius = 0.9
	ball.height = 2.2
	ball.radial_segments = 10
	ball.rings = 5
	ball.material = glass
	var bar_y := -size.y * 0.12 + 15.0 * 0.12 + LAMP_CORD_M
	# Bent ash pole planted on the wall top behind the veil, leaning out over the edge with tarred lashings.
	var pole_local_z := -LAMP_BACK_M - 3.6
	var pole_foot_y := -16.0
	if _height.is_valid():
		var wp := holder.to_global(Vector3(0.0, 0.0, pole_local_z))
		var wy := float(_height.call(wp.x, wp.z))
		if wy > 1.0:
			pole_foot_y = wy - holder.global_position.y - 1.2
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lash := SurfaceTool.new()
	lash.begin(Mesh.PRIMITIVE_TRIANGLES)
	var elbow := Vector3(0.0, bar_y - 2.6, pole_local_z + 0.8)
	var tip := Vector3(0.0, bar_y, -LAMP_BACK_M)
	_add_taper_rod(wood, Vector3(0.0, pole_foot_y, pole_local_z - 0.6), elbow, 0.42, 0.28, 6)
	_add_taper_rod(wood, elbow, tip + Vector3(0.0, 0.6, 0.4), 0.28, 0.20, 6)
	# Horizontal cross-bar carrying all four lamp cords cleanly.
	_add_taper_rod(wood, Vector3(-16.4, bar_y, -LAMP_BACK_M), Vector3(16.4, bar_y, -LAMP_BACK_M), 0.16, 0.16, 6)
	# Diagonal brace from lower bent mast out to the cross-bar midpoint + flanking knee braces.
	_add_taper_rod(wood, Vector3(0.0, pole_foot_y + 3.0, pole_local_z - 0.2), tip, 0.18, 0.14, 6)
	for sx: float in [-1.0, 1.0]:
		_add_taper_rod(wood, elbow, Vector3(sx * 10.0, bar_y, -LAMP_BACK_M), 0.14, 0.11, 6)
		_add_taper_rod(lash, Vector3(sx * 10.0, bar_y - 0.22, -LAMP_BACK_M), Vector3(sx * 10.0, bar_y + 0.22, -LAMP_BACK_M), 0.22, 0.22, 6)
	_add_taper_rod(lash, elbow + Vector3(0.0, -0.32, 0.0), elbow + Vector3(0.0, 0.32, 0.0), 0.36, 0.36, 6)
	_add_taper_rod(lash, tip + Vector3(0.0, -0.28, 0.0), tip + Vector3(0.0, 0.28, 0.0), 0.29, 0.29, 6)
	wood.generate_normals()
	var pole_mesh := MeshInstance3D.new()
	pole_mesh.name = "VeilLampPole"
	pole_mesh.mesh = wood.commit()
	pole_mesh.material_override = _screen_wood_mat()
	pole_mesh.visibility_range_end = SEEN_M
	holder.add_child(pole_mesh)
	lash.generate_normals()
	var lash_mesh := MeshInstance3D.new()
	lash_mesh.name = "VeilLampLashing"
	lash_mesh.mesh = lash.commit()
	lash_mesh.material_override = _screen_rope_mat()
	lash_mesh.visibility_range_end = SEEN_M
	holder.add_child(lash_mesh)

	for x: float in [-15.0, -5.0, 5.0, 15.0]:
		var lamp := MeshInstance3D.new()
		lamp.mesh = ball
		lamp.position = Vector3(x, -size.y * 0.12 + absf(x) * 0.12, -LAMP_BACK_M)
		holder.add_child(lamp)
		var cord_len := bar_y - lamp.position.y
		var cord := MeshInstance3D.new()
		cord.mesh = BoxMesh.new()
		(cord.mesh as BoxMesh).size = Vector3(0.12, cord_len, 0.12)
		cord.material_override = _rope_material()
		cord.position = Vector3(x, lamp.position.y + cord_len * 0.5, -LAMP_BACK_M)
		holder.add_child(cord)
		var tie_knot := MeshInstance3D.new()
		var knot_box := BoxMesh.new()
		knot_box.size = Vector3(0.32, 0.34, 0.32)
		tie_knot.mesh = knot_box
		tie_knot.material_override = _screen_rope_mat()
		tie_knot.position = Vector3(x, bar_y, -LAMP_BACK_M)
		holder.add_child(tie_knot)
	# The light of the lamps on a cloth at the back of the slot. No real light, so nothing goes with the stage.
	var back := MeshInstance3D.new()
	back.mesh = _hung(size * Vector2(0.94, 0.62), Vector2i(8, 6), 0.35)
	var lit := _sail(CLOTH_COLOURS[2], 5.0)
	lit.set_shader_parameter("lamp", Vector4(0.0, -size.y * 0.3, 11.0, 0.8))
	back.material_override = lit
	back.position = Vector3(0.0, size.y * 0.14, -LAMP_BACK_M * 1.5)
	holder.add_child(back)
	_veils[group_id] = sheet


func drop_veil(group_id: String, going: Vector3) -> void:
	var sheet: Node3D = _veils[group_id]
	var from := sheet.transform
	var way := (sheet.global_basis.inverse() * going).normalized()
	_run(func(t: float) -> void:
		sheet.transform = Transform3D(Basis(Vector3.RIGHT, 0.7 * t) * from.basis.scaled(Vector3(1.0, 1.0 - 0.5 * t, 1.0)),
			from.origin + Vector3.DOWN * 62.0 * t * t + Vector3(way.x * 16.0 * t, 0.0, 7.0 * t))
		sheet.visible = t < 1.0, VEIL_FALL_S)


# ---- the deck that tips ----

func plank(deck: Node3D) -> void:
	if deck.stands:
		var tall := _boxes(Vector3(deck.width, 1.9, deck.THICK_M), int(deck.length / 2.0), 0.0)
		# Its boxes lie along the deck, and their upper side is the deck.
		tall.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, deck.THICK_M * -0.5, 0.0))
		deck.add_child(tall)
		# Broken boxes fill the space under it once it lies.
		var under := Node3D.new()
		under.name = "Heap"
		under.visible = false
		var row := int(deck.length / 3.0)
		for i in row:
			var z: float = (i + 0.5) * deck.length / row
			var deep: float = z * tan(deck.rise)
			if deep > deck.THICK_M:
				var pile := _boxes(Vector3(deck.width - 0.8 * (i % 2), deep - deck.THICK_M + 1.0, 2.9), 1, 0.0)
				pile.position = Vector3(0.0, -deep - 1.0, z)
				under.add_child(pile)
		deck.add_child(under)
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	var board := BoxMesh.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = PLANKS
	wood.vertex_color_use_as_albedo = true
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3.ONE * 0.35
	wood.roughness = 0.9
	board.material = wood
	many.mesh = board
	var count := int(deck.length / BOARD_M)
	many.instance_count = count
	for i in count:
		var tint := 0.86 + 0.24 * fposmod(sin(i * 12.9) * 437.5, 1.0)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(deck.width + 0.5 * sin(i * 5.1), 0.24, BOARD_M - 0.07)),
			Vector3(0.0, -0.04, (i + 0.5) * BOARD_M)))
		# Two bright boards at the end mark where you leave it.
		many.set_instance_color(i, CLOTH_COLOURS[1] * 1.3 if i in [count - 1, count - 3] else Color(tint, tint, tint))
	var view := MultiMeshInstance3D.new()
	view.name = "Boards"
	view.multimesh = many
	deck.add_child(view)
	var skirt := SurfaceTool.new()
	skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p: PackedVector3Array = deck.corners()
	for quad: Array in [[p[2], p[0], p[4], p[6]], [p[1], p[3], p[7], p[5]], [p[3], p[2], p[6], p[7]]]:
		var long: float = (quad[0] as Vector3).distance_to(quad[1])
		var uv := [Vector2(0, 0), Vector2(long, 0), Vector2(long, -5), Vector2(0, -5)]
		for k in [0, 1, 2, 0, 2, 3]:
			skirt.set_uv(uv[k])
			skirt.set_color(Color.BLACK)
			skirt.add_vertex(quad[k])
	skirt.generate_normals()
	var cloth := MeshInstance3D.new()
	cloth.name = "Skirt"
	cloth.mesh = skirt.commit()
	cloth.material_override = _cloth_mat(0)
	deck.add_child(cloth)


# ---- the wheel at the end of a cable line ----

func stand_wheel(seat: Transform3D) -> void:
	var wheel := _model(WHEEL, 0.0)
	add_child(wheel)
	wheel.global_transform = seat
	for part: MeshInstance3D in wheel.find_children("Part_*", "MeshInstance3D", true, false):
		part.hide()
	_spinning.append(wheel.find_child("Spin", true, false) as Node3D)


# ---- yarn over the way, from every frame to the machine it feeds ----

func string_yarn(group_id: String, spots: Array[Vector3], to: Vector3) -> void:
	to.y = float(_height.call(to.x, to.z)) + YARN_TO_M
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	var cord := BoxMesh.new()
	var wool := StandardMaterial3D.new()
	wool.vertex_color_use_as_albedo = true
	wool.roughness = 0.95
	cord.material = wool
	many.mesh = cord
	many.instance_count = spots.size()
	var view := MultiMeshInstance3D.new()
	view.name = "Yarn_" + group_id
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_yarn[group_id] = {"many": many, "to": to, "from": spots.map(func(s: Vector3) -> Vector3: return s + Vector3.UP * YARN_FROM_M)}
	for i in spots.size():
		many.set_instance_color(i, YARN_COLOURS[i % YARN_COLOURS.size()])
		_wind_in(0.0, _yarn[group_id], i)


func _wind_in(t: float, yarn: Dictionary, index: int) -> void:
	var to: Vector3 = yarn["to"]
	var from: Vector3 = (yarn["from"][index] as Vector3).lerp(to, t * t)
	var way := to - from
	var length := way.length()
	if t >= 1.0 or length < 0.1:
		yarn["many"].set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), to))
		return
	var side := way.cross(Vector3.UP).normalized()
	yarn["many"].set_instance_transform(index, Transform3D(Basis(side * YARN_M, way.cross(side).normalized() * YARN_M, way), (from + to) * 0.5))


# ---- dye that runs over the deck ----

func stain(at: Vector3, yaw: float, length: float, width: float) -> void:
	var along := Vector3(sin(yaw), 0.0, cos(yaw))
	var across := Vector3(along.z, 0.0, -along.x)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide := int(ceilf(width / DYE_CELL_M))
	var long := int(ceilf(length / DYE_CELL_M))
	for j in long + 1:
		for i in wide + 1:
			var u := (float(i) / wide - 0.5) * width
			var v := float(j) / long * length
			var p := at + across * u + along * v
			p.y = float(_height.call(p.x, p.z)) + DYE_LIFT_M
			tool.set_uv(Vector2(u, v))
			tool.add_vertex(p)
	for j in long:
		for i in wide:
			var a := j * (wide + 1) + i
			for index in [a, a + 1, a + wide + 1, a + 1, a + wide + 2, a + wide + 1]:
				tool.add_index(index)
	tool.generate_normals()
	var wet := ShaderMaterial.new()
	wet.shader = DYE
	wet.set_shader_parameter("dye", _colour)
	wet.set_shader_parameter("size", Vector2(width, length))
	wet.set_shader_parameter("seed", fposmod(at.x * 0.37 + at.z * 0.71, 50.0))
	wet.set_shader_parameter("run", 0.0)
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = wet
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_run(func(t: float) -> void: wet.set_shader_parameter("run", 1.0 - pow(1.0 - t, 2.4)), DYE_RUN_S)


# ---- crooked sailcloth wind screens at the Islands start ----

func _screen_wood_mat() -> StandardMaterial3D:
	if _screen_wood == null:
		_screen_wood = _rope_material()
		_screen_wood.albedo_color = Color("bfa583")
		_screen_wood.albedo_texture = PLANKS
		_screen_wood.roughness = 0.88
		_screen_wood.uv1_triplanar = true
		_screen_wood.uv1_scale = Vector3.ONE * 0.65
	return _screen_wood


func _screen_rope_mat() -> StandardMaterial3D:
	if _screen_rope == null:
		_screen_rope = _rope_material()
	return _screen_rope


func _screen_cloth_mat(index: int) -> ShaderMaterial:
	if _screen_mats.is_empty():
		for i in SCREEN_COLOURS.size():
			var m := _sail(SCREEN_COLOURS[i], 2.2 + 0.35 * float(i % 3))
			_screen_mats.append(m)
	return _screen_mats[index % _screen_mats.size()]


func _add_taper_rod(tool: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int = 6) -> void:
	var dir := (b - a).normalized()
	var up := Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var u := dir.cross(up).normalized()
	var v := dir.cross(u).normalized()
	var base := []
	var tip := []
	for k in sides:
		var ang := TAU * float(k) / float(sides)
		var off := u * cos(ang) + v * sin(ang)
		base.append(a + off * r0)
		tip.append(b + off * r1)
	for k in sides:
		var kn := (k + 1) % sides
		for p: Vector3 in [base[k], tip[k], tip[kn], base[k], tip[kn], base[kn]]:
			tool.add_vertex(p)


func _wind_screen(index: int, half_height: float) -> Node3D:
	var s: Array = SCREEN_SPECS[index % SCREEN_SPECS.size()]
	var w: float = s[0]
	var h: float = s[1]
	var lean_l: float = s[2]
	var lean_r: float = s[3]
	var belly: float = s[4]
	var torn: bool = s[5]
	# Part the middle pair slightly outward so the road sightline between them stays clear.
	var shift_x := -0.35 if index == 2 else (0.35 if index == 3 else 0.0)
	var hw := w * 0.5
	var bot_l := Vector3(-hw + shift_x, 0.14, 0.0)
	var bot_r := Vector3(hw + shift_x, 0.14, 0.0)
	var top_l := Vector3(-hw + shift_x + lean_l, h, 0.12 * sin(float(index) * 1.7))
	var top_r := Vector3(hw + shift_x + lean_r, h + 0.18 * cos(float(index) * 2.1), -0.10 * cos(float(index) * 1.3))
	var spar_l := top_l.lerp(bot_l, 0.09)
	var spar_r := top_r.lerp(bot_r, 0.10)

	var pivot := Node3D.new()
	var low := Node3D.new()
	low.name = "isle_wind_screen"
	low.position.y = -half_height
	low.set_meta("half", half_height)
	pivot.add_child(low)

	# Fixed socket feet left behind when the screen blows away (`Base`).
	var base := MeshInstance3D.new()
	base.name = "Base"
	var bt := SurfaceTool.new()
	bt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bp: Vector3 in [bot_l, bot_r]:
		_add_taper_rod(bt, Vector3(bp.x, 0.0, 0.0), Vector3(bp.x, 0.28, 0.0), 0.28, 0.21, 6)
	bt.generate_normals()
	base.mesh = bt.commit()
	base.material_override = _screen_rope_mat()
	base.visibility_range_end = SEEN_M
	low.add_child(base)

	# Whole hinged/detachable screen (`Foot`) — matches smash_show _blow_off contract.
	var foot := Node3D.new()
	foot.name = "Foot"
	low.add_child(foot)

	# Crooked poles + top cross-spar (single mesh).
	var poles := SurfaceTool.new()
	poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_taper_rod(poles, bot_l, top_l + Vector3(0.0, 0.28, 0.0), 0.135, 0.095, 6)
	_add_taper_rod(poles, bot_r, top_r + Vector3(0.0, 0.24, 0.0), 0.13, 0.09, 6)
	_add_taper_rod(poles, spar_l + (spar_l - spar_r).normalized() * 0.28, spar_r + (spar_r - spar_l).normalized() * 0.28, 0.085, 0.075, 6)
	poles.generate_normals()
	var poles_view := MeshInstance3D.new()
	poles_view.name = "Poles"
	poles_view.mesh = poles.commit()
	poles_view.material_override = _screen_wood_mat()
	poles_view.visibility_range_end = SEEN_M
	foot.add_child(poles_view)

	# Rope lacings along top spar and crooked sides + corner lashings (single mesh).
	var lace := SurfaceTool.new()
	lace.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector3 in [spar_l, spar_r]:
		_add_taper_rod(lace, corner + Vector3(0.0, -0.14, 0.0), corner + Vector3(0.0, 0.14, 0.0), 0.17, 0.17, 6)
	var cw_l := spar_l.lerp(spar_r, 0.07)
	var cw_r := spar_l.lerp(spar_r, 0.93)
	for k in 5:
		var t0 := float(k) / 5.0
		var t1 := t0 + 0.14
		_add_taper_rod(lace, spar_l.lerp(spar_r, t0 + 0.05), cw_l.lerp(cw_r, t1) + Vector3(0.0, -0.18, 0.05), 0.028, 0.028, 4)
		for side_data: Array in [[spar_l, bot_l, 0.07], [spar_r, bot_r, -0.07]]:
			var pa: Vector3 = (side_data[0] as Vector3).lerp(side_data[1], 0.08 + t0 * 0.72)
			var pb: Vector3 = (side_data[0] as Vector3).lerp(side_data[1], 0.16 + t0 * 0.72) + Vector3(float(side_data[2]) * w * 0.48, 0.0, 0.08)
			_add_taper_rod(lace, pa, pb, 0.026, 0.026, 4)
	lace.generate_normals()
	var lace_view := MeshInstance3D.new()
	lace_view.name = "Lacing"
	lace_view.mesh = lace.commit()
	lace_view.material_override = _screen_rope_mat()
	lace_view.visibility_range_end = SEEN_M
	foot.add_child(lace_view)

	# Bellied, frayed, patched, backlit sailcloth (`sailcloth.gdshader`, wind motion in vertex shader).
	var ct := SurfaceTool.new()
	ct.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 8
	var ny := 6
	var bot_drop_l := 0.56 + 0.16 * sin(float(index) * 1.9)
	var bot_drop_r := 0.62 + 0.18 * cos(float(index) * 2.3)
	var tear_col := 4 # right-of-center vertical rip on index == 3
	for j in ny + 1:
		var v := float(j) / float(ny)
		var l_edge := cw_l.lerp(Vector3(bot_l.x + 0.22, bot_drop_l, 0.0), v)
		var r_edge := cw_r.lerp(Vector3(bot_r.x - 0.22, bot_drop_r, 0.0), v)
		for i in nx + 1:
			var u := float(i) / float(nx)
			var p := l_edge.lerp(r_edge, u)
			var arch_x := sin(u * PI)
			var arch_y := sin(v * PI)
			# Wind bellies the sailcloth outward (+Z) and whips the frayed lower hem.
			var z_push := belly * arch_x * (0.35 + 0.65 * arch_y) + 0.14 * sin(u * 11.0 + float(index)) * v
			var fray := 0.0
			if j == ny:
				fray = -0.22 - 0.26 * absf(sin(float(i) * 2.7 + float(index) * 1.3))
			p.y += fray
			p.z += z_push
			var looseness := clampf(v * 0.85 * (0.45 + 0.55 * arch_x), 0.0, 1.0)
			if torn and j >= 2 and absf(float(i - tear_col)) <= 1.0:
				looseness = maxf(looseness, 0.92)
			ct.set_uv(Vector2(u * w + float(index) * 3.1, -v * h))
			ct.set_color(Color(looseness, 0.0, 0.0))
			ct.add_vertex(p)
	for j in ny:
		for i in nx:
			# Jagged V-shaped wind rip narrowing upward on screen index == 3 (light shines right through).
			if torn and j >= 4 and (i == tear_col or i == tear_col - 1):
				continue
			if torn and j == 3 and i == tear_col:
				continue
			if torn and j == 2 and i == tear_col:
				# Taper vertices inward to a sharp rip tip instead of a flat box cut.
				var a_tip := j * (nx + 1) + i
				for idx in [a_tip, a_tip + 1, a_tip + nx + 2]:
					ct.add_index(idx)
				continue
			var a := j * (nx + 1) + i
			for idx in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				ct.add_index(idx)
	ct.generate_normals()
	var cloth_view := MeshInstance3D.new()
	cloth_view.name = "Sail"
	cloth_view.mesh = ct.commit()
	cloth_view.material_override = _screen_cloth_mat(index)
	cloth_view.visibility_range_end = SEEN_M
	foot.add_child(cloth_view)
	return pivot


# ---- a lid that swings down ----

func lay_lid(floor_id: String, frame: Dictionary, height: Callable, hinge: Vector3) -> void:
	var net := LidNet.new()
	net.name = "Lid_" + floor_id
	add_child(net)
	net.setup(frame, height, hinge)
	_lids[floor_id] = net


# While the lid still carries a ball its picture turns with it.
func tip_lid(floor_id: String, turned: Basis) -> void:
	(_lids[floor_id] as LidNet).turn(turned)


# Then it swings down the rest of the way, from where it had tipped to.
func drop_lid(floor_id: String, axis: Vector3, from: float) -> void:
	var net: LidNet = _lids[floor_id]
	_run(func(t: float) -> void:
		var swing := t * t if t < 0.6 else 1.0 - 0.64 * pow(1.0 - (t - 0.6) / 0.4, 2.0) + 0.05 * sin((t - 0.6) * 15.0) * (1.0 - t)
		net.turn(Basis(axis, -lerpf(from, LID_HANG_RAD, swing))), LID_FALL_S)
