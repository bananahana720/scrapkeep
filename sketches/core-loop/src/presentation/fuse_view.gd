extends Node3D
# What the short fuse (world/short_fuse.gd) looks and sounds like: the frame with its charge and its deal on a board, then
# round the ball a rope of beads that burns down, a stick for each machine broken, the count, and the ring a slam reaches.

const Context := preload("res://src/core/context.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Fuse := preload("res://src/world/short_fuse.gd")
const Palette := preload("res://src/core/palette.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const GATE_UP_M := 5.2
# The dust stays lower than the reach, so what the blast left is seen at once.
const DUST_M := 4.5
const BACKFIRE_M := 8.0
const BEADS := 28
const BEAD_RING_M := 1.75
const STICK_RING_M := 2.05
const STICK_TURN := 0.2
const STICK_Y := -0.35
const BOARD_M := 11.0
const DASHES := 40
# How fast the ring closes to where the next stick puts it.
const RING_MPS := 14.0
const POST_TIP_S := 0.35
const POST_NEAR_M := 2.4
const TICKS_FROM := 5
const CREAM := Palette.LEDGER_CREAM

var _fuse: Fuse
var _ctx: Context
var _audio: Audio
var _gate: Node3D
var _posts: Array[Node3D] = []
var _hung: Node3D
var _tips := [0.0, 0.0]
var _tip_way := [Vector3.ZERO, Vector3.ZERO]
var _load: Node3D
var _beads: MultiMeshInstance3D
var _bead_paint: StandardMaterial3D
var _spark: MeshInstance3D
var _stick_view: MultiMeshInstance3D
var _count: Label3D
var _ring: MultiMeshInstance3D
var _reach := 0.0


func show_fuse(ctx_ref: Context, fuse: Fuse, audio: Audio) -> void:
	_ctx = ctx_ref
	_fuse = fuse
	_audio = audio
	_build_load()
	fuse.laid.connect(_build_gate)
	fuse.cleared.connect(_put_away)
	fuse.taken.connect(_lit)
	fuse.grew.connect(func(sticks: int): _sound("cable_kest_set", 0.0, 1.0 + 0.06 * sticks))
	fuse.ticked.connect(func(left: int):
		if left <= TICKS_FROM:
			_sound("raid_kest_tick", 0.0, 1.0 + 0.12 * (TICKS_FROM - left)))
	fuse.went_off.connect(func(at: Vector3, reach: float, _beaten: int, _cogs: int): _blast(at, reach))
	fuse.backfired.connect(func(at: Vector3, _torn: int): _blast(at, BACKFIRE_M))
	if fuse.state == "offered":
		_build_gate()


func _process(delta: float) -> void:
	var ball: Vector3 = _ctx.player.shown_position()
	_tip_posts(delta, ball)
	if _fuse.state == "lit":
		_reach = move_toward(_reach, _fuse.radius(), RING_MPS * delta)
		_draw_load(ball)


func _put_away() -> void:
	if is_instance_valid(_gate):
		_gate.queue_free()
	_gate = null
	_posts.clear()
	_hide_load()


func _hide_load() -> void:
	_load.visible = false
	_ring.visible = false


func _lit() -> void:
	_hung.visible = false
	_load.visible = true
	_ring.visible = true
	_reach = _fuse.radius()
	_draw_load(_ctx.player.shown_position())
	_sound("anchor_clunk", 0.0)
	_sound("cable_kest_fizz", 2.0)


func _blast(at: Vector3, reach: float) -> void:
	_hide_load()
	var floor_at := Vector3(at.x, _ctx.terrain.height(at.x, at.z), at.z)
	_ctx.spawner.effects.blast(floor_at, minf(reach, DUST_M), "sand")
	_ctx.spawner.effects.ring(floor_at, reach, Palette.ARC)
	_sound("raid_kest_boom", 3.0)
	_sound("bomb_blast_2", 0.0)


func _sound(id: String, db: float, pitch := 1.0) -> void:
	if _audio != null:
		_audio.play_at(id, _ctx.player.shown_position(), db, pitch, "SFX", id)


# The ball never meets the posts: one it would touch falls out of its way.
func _tip_posts(delta: float, ball: Vector3) -> void:
	for i in _posts.size():
		var post := _posts[i]
		if _tips[i] == 0.0:
			var to := post.global_position - ball
			if Vector2(to.x, to.z).length() > POST_NEAR_M or absf(to.y) > GATE_UP_M:
				continue
			_tip_way[i] = Vector3(to.x, 0.0, to.z).normalized()
			_sound("bench_clank", -4.0)
		if _tips[i] < POST_TIP_S:
			_tips[i] = minf(POST_TIP_S, _tips[i] + delta)
			var axis: Vector3 = _gate.global_basis.inverse() * Vector3.UP.cross(_tip_way[i])
			post.basis = Basis(axis.normalized(), PI * 0.48 * pow(_tips[i] / POST_TIP_S, 1.6))


func _build_gate() -> void:
	_put_away()
	_gate = Node3D.new()
	_gate.name = "Frame"
	add_child(_gate)
	_gate.global_transform = _fuse.frame
	_tips = [0.0, 0.0]
	var iron := PropMeshes.weathered_material(Palette.CHARCOAL, 0.6, 0.5)
	var wood := PropMeshes.weathered_material(Palette.SANDSTONE, 0.85, 0.0, 0.0, "", false)
	for side: float in [-1.0, 1.0]:
		var post := Node3D.new()
		var x := side * (Fuse.GATE_HALF_M + 1.0)
		post.position = Vector3(x, _dip(x), 0.0)
		_gate.add_child(post)
		_posts.append(post)
		_part(post, _box(Vector3(0.42, GATE_UP_M + 1.4, 0.42)), wood, Vector3(0.0, (GATE_UP_M - 1.4) * 0.5, 0.0))
		_part(post, _box(Vector3(0.56, 0.3, 0.56)), iron, Vector3(0.0, 1.0, 0.0))
		# Cream arrows on the posts: this way through.
		var arrow := _part(post, SignMeshes.plate("chevron", 1.5), Palette.solid(CREAM, 0.7), Vector3(-side * 0.1, 3.4, 0.3))
		arrow.rotation.z = side * PI * 0.5
	_hung = Node3D.new()
	_gate.add_child(_hung)
	_part(_hung, _box(Vector3(Fuse.GATE_HALF_M * 2.0 + 2.8, 0.34, 0.34)), wood, Vector3(0.0, GATE_UP_M, 0.0))
	# The charge itself hangs at the height of the ball's top, on two short chains.
	for x: float in [-0.5, 0.5]:
		_part(_hung, _box(Vector3(0.07, 1.9, 0.07)), iron, Vector3(x, GATE_UP_M - 1.0, 0.0))
	for i in 5:
		var stick := _part(_hung, _stick_mesh(), Palette.solid(CREAM, 0.35), Vector3((i - 2) * 0.42, GATE_UP_M - 2.3, 0.0))
		stick.scale = Vector3.ONE * 1.5
	_part(_hung, _box(Vector3(2.2, 0.16, 0.5)), iron, Vector3(0.0, GATE_UP_M - 2.3, 0.0))
	# The deal, on a board over the beam. First what lighting it brings: machines come. Then what a slam brings, and on the
	# right what being late costs: a burst, and half the scrap.
	var board := GATE_UP_M + 1.5
	_part(_hung, _box(Vector3(BOARD_M, 2.4, 0.16)), Palette.solid(CREAM, 0.25), Vector3(0.0, board, 0.0)).name = "Price"
	for x: float in [-3.1, 1.2]:
		_part(_hung, _box(Vector3(0.12, 2.0, 0.1)), iron, Vector3(x, board, 0.1))
	_part(_hung, SignMeshes.plate("cross", 1.4), Palette.solid(Palette.HAZARD, 0.8), Vector3(-4.3, board, 0.14))
	_part(_hung, SignMeshes.plate("slam", 1.7), iron, Vector3(-1.95, board, 0.14))
	_part(_hung, SignMeshes.plate("cog", 1.9), iron, Vector3(-0.05, board, 0.14))
	_part(_hung, SignMeshes.plate("burst", 1.6), Palette.solid(Palette.HAZARD, 0.8), Vector3(2.35, board, 0.14))
	_words(_hung, "−½", Vector3(4.25, board - 0.05, 0.12), 0.0125, Palette.CHARCOAL)

func _dip(x: float) -> float:
	var at := _gate.to_global(Vector3(x, 0.0, 0.0))
	return _ctx.terrain.height(at.x, at.z) - _gate.global_position.y


static func _box(size: Vector3) -> Mesh:
	return PropMeshes.bevel_prop_box(size)


static func _stick_mesh() -> Mesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.13
	mesh.bottom_radius = 0.13
	mesh.height = 0.95
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh


static func _many(mesh: Mesh, paint: Material, count: int) -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.multimesh = MultiMesh.new()
	view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	view.multimesh.mesh = mesh
	view.multimesh.instance_count = count
	view.multimesh.visible_instance_count = 0
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func _build_load() -> void:
	_load = Node3D.new()
	_load.name = "Load"
	_load.top_level = true
	_load.visible = false
	add_child(_load)
	var bead := CapsuleMesh.new()
	bead.radius = 0.09
	bead.height = 0.4
	bead.radial_segments = 8
	bead.rings = 2
	_bead_paint = Palette.solid(CREAM, 0.8, false)
	_beads = _many(bead, _bead_paint, BEADS)
	_load.add_child(_beads)
	_stick_view = _many(_stick_mesh(), Palette.solid(Palette.ARC, 0.5, false), Fuse.MOST_STICKS)
	_load.add_child(_stick_view)
	for i in Fuse.MOST_STICKS:
		# Side by side along the rope's near half, from the middle outwards.
		var turn := float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0) * STICK_TURN
		_stick_view.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.8),
			Vector3(sin(turn) * STICK_RING_M, STICK_Y, cos(turn) * STICK_RING_M)))
	var glow := SphereMesh.new()
	glow.radius = 0.15
	glow.height = 0.3
	_spark = _part(_load, glow, Palette.unshaded(Palette.CUT_HOT), Vector3.ZERO)
	_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_count = _words(_load, "×2", Vector3(0.0, 0.3, 2.05), 0.0042, Palette.ARC)
	_count.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_count.outline_size = 28
	_count.no_depth_test = true
	_count.outline_modulate = Palette.STEEL_PLATE
	var dash := BoxMesh.new()
	dash.size = Vector3(1.3, 0.12, 0.3)
	_ring = _many(dash, Palette.unshaded(Palette.ARC), DASHES)
	_ring.name = "Reach"
	_ring.top_level = true
	_ring.visible = false
	_ring.multimesh.visible_instance_count = DASHES
	_ring.custom_aabb = AABB(Vector3(-40.0, -20.0, -40.0), Vector3(80.0, 40.0, 80.0))
	add_child(_ring)


# The fuse is a rope of beads round the ball: it burns down to where it began, right behind the ball.
func _draw_load(ball: Vector3) -> void:
	_load.global_transform = Transform3D(_ctx.camera.yaw_basis(), ball)
	var share := clampf(_fuse.fuse_left / Fuse.FUSE_S, 0.0, 1.0)
	var shown := ceili(share * BEADS)
	var hurry := _fuse.seconds_left() < Fuse.LAST_S
	_bead_paint.albedo_color = Palette.HAZARD if hurry else CREAM
	_bead_paint.emission = _bead_paint.albedo_color
	_beads.multimesh.visible_instance_count = shown
	var size := Vector3.ONE * (1.7 if hurry else 1.0)
	var lying := Basis(Vector3.BACK, PI * 0.5)
	for i in shown:
		_beads.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, TAU * i / BEADS) * lying * Basis.from_scale(size), _on_rope(float(i) / BEADS)))
	_spark.position = _on_rope(share)
	_spark.scale = Vector3.ONE * (1.0 if MotionPrefs.reduced_motion else 1.0 + 0.35 * sin(_fuse.fuse_left * TAU * FlashGuard.rate(2.5)))
	_stick_view.multimesh.visible_instance_count = _fuse.sticks
	_count.text = "×%d" % _fuse.sticks
	_draw_reach(ball)


static func _on_rope(share: float) -> Vector3:
	var turn := share * TAU
	return Vector3(sin(turn) * BEAD_RING_M, -0.45, cos(turn) * BEAD_RING_M)


func _draw_reach(ball: Vector3) -> void:
	var reach := _reach
	var spots := PackedVector2Array()
	for i in DASHES:
		var turn := TAU * i / DASHES
		spots.append(Vector2(ball.x + cos(turn) * reach, ball.z + sin(turn) * reach))
	var up: PackedFloat64Array = _ctx.terrain.heights(spots)
	_ring.global_position = ball
	for i in DASHES:
		var y := clampf(up[i] - ball.y, -12.0, 12.0) if is_finite(up[i]) else 0.0
		_ring.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -TAU * i / DASHES + PI * 0.5),
			Vector3(spots[i].x - ball.x, y + 0.15, spots[i].y - ball.z)))


static func _part(parent: Node3D, mesh: Mesh, paint: Material, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = paint
	view.position = at
	parent.add_child(view)
	return view


static func _words(parent: Node3D, text: String, at: Vector3, pixel: float, ink: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 128
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = ink
	label.position = at
	parent.add_child(label)
	return label
