extends Node3D
# A lit charge the ball takes along by rolling through the frame it hangs in. Every machine beaten meanwhile adds a stick,
# and the first ones a little fuse too; from then on each stick only makes it burn faster. A slam sets it off: each machine in the ring pays its cogs once per stick.
# Held too long it goes off in the ball's own hands: a blow, and half of the scrap the ball carries lies on the ground.
# The ball's way, speed and aim are never touched.

const Palette := preload("res://src/core/palette.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Made := preload("res://src/world/twists/made.gd")

# What the ground must offer, see open_ground.gd.
const NEED := {"gap_m": 18.0, "lead": 2, "count": 2, "least": 1, "side_m": 6.0, "both": true}
const GATE_HALF_M := 4.6
const GATE_UP_M := 5.2
const REACH_UP_M := 5.0
const FUSE_S := 14.0
const FUSE_PER_STICK_S := 2.4
# From this many on a beaten machine adds no fuse: who waits longer pays with the time that is left.
const EASY_STICKS := 5
const BURN_PER_STICK := 0.11
const FIRST_STICKS := 2
const MOST_STICKS := 9
const LAST_S := 3.0
const RADIUS_M := 13.0
const RADIUS_PER_STICK_M := 1.4
const HARM := 60.0
const HARM_PER_STICK := 30.0
const KNOCK := 20.0
# The dust stays lower than the reach, so what the blast left is seen at once.
const DUST_M := 4.5
const PIECES := 6
const BACKFIRE_HP := 12.0
const BARE_HP := 10.0
const BACKFIRE_SHARE := 0.5
# This much of what the backfire tears off lies ahead of the ball to be rolled up again.
const SPILL_SHARE := 0.5
const SPILL_CLUSTERS := 6
const BEADS := 28
const BEAD_RING_M := 1.75
const STICK_RING_M := 2.05
const STICK_TURN := 0.2
const STICK_Y := -0.35
const BOARD_M := 8.6
const DASHES := 40
const POST_TIP_S := 0.35
const CREAM := Palette.LEDGER_CREAM

signal taken
signal went_off(sticks: int, beaten: int, cogs: int)
signal backfired(scrap: int)

var ctx
# Off: a beaten machine never gives time back, so every stick is paid with the time that is left.
var gives_time := true
var state := ""
var sticks := 0
var fuse_left := 0.0
var _plan := {}
var _last_ball := Vector3.INF
var _setting_off := false
var _beaten: Array[Dictionary] = []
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
var _ticked := 0


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "ShortFuse"
	ctx.events.enemy_killed.connect(_on_killed)
	ctx.events.slammed.connect(_on_slammed)
	_build_load()
	set_physics_process(false)


func need() -> Dictionary:
	return NEED


func radius() -> float:
	return RADIUS_M + RADIUS_PER_STICK_M * sticks


# Seconds until it goes off by itself, at the rate it burns now.
func seconds_left() -> float:
	return fuse_left / burn_rate() if state == "lit" else INF


func burn_rate() -> float:
	return 1.0 + BURN_PER_STICK * (sticks - FIRST_STICKS)


# Where it was laid: `at` and `way`.
func plan() -> Dictionary:
	return _plan


func lay(way: Array[Dictionary]) -> void:
	clear()
	_plan = way[NEED.lead]
	state = "offered"
	_build_gate()
	set_physics_process(true)


func clear() -> void:
	state = ""
	sticks = 0
	fuse_left = 0.0
	_last_ball = Vector3.INF
	if is_instance_valid(_gate):
		_gate.queue_free()
	_gate = null
	_posts.clear()
	_load.visible = false
	_ring.visible = false
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	var ball: Vector3 = ctx.player.shown_position()
	if state == "offered" and _through(ball):
		_take()
	elif state == "lit":
		_burn(delta, ball)
	_tip_posts(delta, ball)
	_last_ball = ball


func _process(_delta: float) -> void:
	if state == "lit":
		_draw_load(ctx.player.shown_position())


# Whether the ball crossed the frame's plane between the posts since the last step.
func _through(ball: Vector3) -> bool:
	if _last_ball == Vector3.INF or _last_ball.distance_to(ball) > 20.0:
		return false
	var a := _gate.to_local(_last_ball)
	var b := _gate.to_local(ball)
	if a.z * b.z > 0.0 or a.z == b.z:
		return false
	var at := a.lerp(b, a.z / (a.z - b.z))
	return absf(at.x) < GATE_HALF_M and at.y > -1.0 and at.y < REACH_UP_M


func _take() -> void:
	state = "lit"
	sticks = FIRST_STICKS
	fuse_left = FUSE_S
	_ticked = ceili(FUSE_S)
	_hung.visible = false
	_load.visible = true
	_ring.visible = true
	_draw_load(ctx.player.shown_position())
	_sound("anchor_clunk", 0.0)
	_sound("cable_kest_fizz", 2.0)
	taken.emit()


func _burn(delta: float, ball: Vector3) -> void:
	fuse_left -= delta * burn_rate()
	var whole := ceili(seconds_left())
	if whole < _ticked and whole <= LAST_S + 2.0:
		_sound("raid_kest_tick", 0.0, 1.0 + 0.12 * (LAST_S + 2.0 - whole))
	_ticked = whole
	if fuse_left <= 0.0:
		_backfire(ball)


func _on_killed(kind: String, at: Vector3, value: int) -> void:
	if kind == "warden":
		return
	if _setting_off:
		_beaten.append({"at": at, "value": value})
		return
	if state != "lit":
		return
	if gives_time and sticks < EASY_STICKS:
		fuse_left = minf(FUSE_S, fuse_left + FUSE_PER_STICK_S)
	if sticks < MOST_STICKS:
		sticks += 1
	_sound("cable_kest_set", 0.0, 1.0 + 0.06 * sticks)


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if state == "lit" and strength >= 0.05:
		_set_off(at)


func _set_off(at: Vector3) -> void:
	var reach := radius()
	var held := sticks
	state = "spent"
	_stop_showing()
	_beaten.clear()
	_setting_off = true
	for enemy: Node3D in ctx.spawner.nearest_enemies(at, reach, 64):
		if not enemy.is_dead():
			ctx.spawner.apply_kit_hit(enemy, "sticky", HARM + HARM_PER_STICK * held, enemy.global_position - at, {"knock": KNOCK, "source": "weapon"})
	_setting_off = false
	_show_blast(at, reach)
	var paid := 0
	var each: float = held * float(ctx.flow.stage_def().get("kill_scrap", 1.0))
	if not ctx.build.scrapless():
		for one in _beaten:
			var worth := roundi(one.value * each)
			paid += worth
			ctx.build.scrap.drop_cog_pile(ctx.terrain.loot_point(one.at, ctx.player.ball_position()), worth, PIECES)
	went_off.emit(held, _beaten.size(), paid)


func _backfire(ball: Vector3) -> void:
	state = "spent"
	_stop_showing()
	_show_blast(ball, RADIUS_M * 0.6)
	# The price on the board is the whole price: what the blow itself knocks off counts towards the half, and only what
	# is still missing then is torn off after it. A ball with next to no scrap takes the blow on its hull.
	var run = ctx.run
	var had: float = run.mass
	var half := had * BACKFIRE_SHARE
	var blow: float = half / run.scrap_per_hp
	run.damage(minf(BACKFIRE_HP, blow) if blow >= 1.0 else BARE_HP, "blast")
	if not run.alive():
		return
	var rest: int = run.lose_scrap(roundi(half - (had - run.mass)), ball, "fuse")
	if rest > 0 and not ctx.build.scrapless():
		ctx.build.scrap.drop_recovery(ctx.terrain, ball, ctx.player.planar_velocity(), int(rest * SPILL_SHARE), SPILL_CLUSTERS, ctx.build.scrap_rng)
	var torn := roundi(had - run.mass)
	backfired.emit(torn)


func _stop_showing() -> void:
	_load.visible = false
	_ring.visible = false


func _show_blast(at: Vector3, reach: float) -> void:
	var floor_at := Vector3(at.x, ctx.terrain.height(at.x, at.z), at.z)
	ctx.spawner.effects.blast(floor_at, minf(reach, DUST_M), "sand")
	ctx.spawner.effects.ring(floor_at, reach, Palette.ARC)
	_sound("raid_kest_boom", 3.0)
	_sound("bomb_blast_2", 0.0)


func _sound(id: String, db: float, pitch := 1.0) -> void:
	var shown = ctx.root.get("presentation")
	if shown != null and shown.audio != null:
		shown.audio.play_at(id, ctx.player.shown_position(), db, pitch, "SFX", id)


# The ball never meets the posts: one it would touch falls out of its way.
func _tip_posts(delta: float, ball: Vector3) -> void:
	for i in _posts.size():
		var post := _posts[i]
		if _tips[i] == 0.0:
			var to := post.global_position - ball
			if Vector2(to.x, to.z).length() > 2.4 or absf(to.y) > GATE_UP_M:
				continue
			_tip_way[i] = Vector3(to.x, 0.0, to.z).normalized()
			_sound("bench_clank", -4.0)
		if _tips[i] < POST_TIP_S:
			_tips[i] = minf(POST_TIP_S, _tips[i] + delta)
			var axis: Vector3 = _gate.global_basis.inverse() * Vector3.UP.cross(_tip_way[i])
			post.basis = Basis(axis.normalized(), PI * 0.48 * pow(_tips[i] / POST_TIP_S, 1.6))


# --- what is seen ---

func _build_gate() -> void:
	_gate = Node3D.new()
	_gate.name = "Frame"
	add_child(_gate)
	_gate.global_transform = Transform3D(Basis.looking_at(_plan.way, Vector3.UP), _plan.at)
	_tips = [0.0, 0.0]
	var iron := PropMeshes.weathered_material(Palette.CHARCOAL, 0.6, 0.5)
	var wood := PropMeshes.weathered_material(Palette.SANDSTONE, 0.85, 0.0, 0.0, "", false)
	for side: float in [-1.0, 1.0]:
		var post := Node3D.new()
		var x := side * (GATE_HALF_M + 1.0)
		post.position = Vector3(x, _dip(x), 0.0)
		_gate.add_child(post)
		_posts.append(post)
		Made.part(post, _box(Vector3(0.42, GATE_UP_M + 1.4, 0.42)), wood, Vector3(0.0, (GATE_UP_M - 1.4) * 0.5, 0.0))
		Made.part(post, _box(Vector3(0.56, 0.3, 0.56)), iron, Vector3(0.0, 1.0, 0.0))
		# Cream arrows on the posts: this way through.
		var arrow := Made.part(post, SignMeshes.plate("chevron", 1.5), Palette.solid(CREAM, 0.7), Vector3(-side * 0.1, 3.4, 0.3))
		arrow.rotation.z = side * PI * 0.5
	_hung = Node3D.new()
	_gate.add_child(_hung)
	Made.part(_hung, _box(Vector3(GATE_HALF_M * 2.0 + 2.8, 0.34, 0.34)), wood, Vector3(0.0, GATE_UP_M, 0.0))
	# The charge itself hangs at the height of the ball's top, on two short chains.
	for x: float in [-0.5, 0.5]:
		Made.part(_hung, _box(Vector3(0.07, 1.9, 0.07)), iron, Vector3(x, GATE_UP_M - 1.0, 0.0))
	for i in 5:
		var stick := Made.part(_hung, _stick_mesh(), Palette.solid(CREAM, 0.35), Vector3((i - 2) * 0.42, GATE_UP_M - 2.3, 0.0))
		stick.scale = Vector3.ONE * 1.5
	Made.part(_hung, _box(Vector3(2.2, 0.16, 0.5)), iron, Vector3(0.0, GATE_UP_M - 2.3, 0.0))
	# The deal, on a board over the beam. Left what a slam brings, right what being late costs: a burst, and half the scrap.
	var board := GATE_UP_M + 1.5
	Made.part(_hung, _box(Vector3(BOARD_M, 2.4, 0.16)), Palette.solid(CREAM, 0.25), Vector3(0.0, board, 0.0)).name = "Price"
	Made.part(_hung, _box(Vector3(0.12, 2.0, 0.1)), iron, Vector3(0.0, board, 0.1))
	Made.part(_hung, SignMeshes.plate("slam", 1.7), iron, Vector3(-3.1, board, 0.14))
	Made.part(_hung, SignMeshes.plate("cog", 1.9), iron, Vector3(-1.2, board, 0.14))
	Made.part(_hung, SignMeshes.plate("burst", 1.6), Palette.solid(Palette.HAZARD, 0.8), Vector3(1.1, board, 0.14))
	Made.words(_hung, "−½", Vector3(3.05, board - 0.05, 0.12), 0.0125, Palette.CHARCOAL)


func _dip(x: float) -> float:
	var at := _gate.to_global(Vector3(x, 0.0, 0.0))
	return ctx.terrain.height(at.x, at.z) - _gate.global_position.y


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
	_stick_view = _many(_stick_mesh(), Palette.solid(Palette.ARC, 0.5, false), MOST_STICKS)
	_load.add_child(_stick_view)
	for i in MOST_STICKS:
		# Side by side along the rope's near half, from the middle outwards.
		var turn := float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0) * STICK_TURN
		_stick_view.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.8),
			Vector3(sin(turn) * STICK_RING_M, STICK_Y, cos(turn) * STICK_RING_M)))
	var glow := SphereMesh.new()
	glow.radius = 0.15
	glow.height = 0.3
	_spark = Made.part(_load, glow, Palette.unshaded(Palette.CUT_HOT), Vector3.ZERO)
	_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_count = Made.words(_load, "×2", Vector3(0.0, 0.3, 2.05), 0.0042, Palette.ARC)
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
	_load.global_transform = Transform3D(ctx.camera.yaw_basis(), ball)
	var share := clampf(fuse_left / FUSE_S, 0.0, 1.0)
	var shown := ceili(share * BEADS)
	var hurry := seconds_left() < LAST_S
	_bead_paint.albedo_color = Palette.HAZARD if hurry else CREAM
	_bead_paint.emission = _bead_paint.albedo_color
	_beads.multimesh.visible_instance_count = shown
	var size := Vector3.ONE * (1.7 if hurry else 1.0)
	var lying := Basis(Vector3.BACK, PI * 0.5)
	for i in shown:
		_beads.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, TAU * i / BEADS) * lying * Basis.from_scale(size), _on_rope(float(i) / BEADS)))
	_spark.position = _on_rope(share)
	_spark.scale = Vector3.ONE * (1.0 if MotionPrefs.reduced_motion else 1.0 + 0.35 * sin(fuse_left * TAU * FlashGuard.rate(2.5)))
	_stick_view.multimesh.visible_instance_count = sticks
	_count.text = "×%d" % sticks
	_draw_reach(ball)


static func _on_rope(share: float) -> Vector3:
	var turn := share * TAU
	return Vector3(sin(turn) * BEAD_RING_M, -0.45, cos(turn) * BEAD_RING_M)


func _draw_reach(ball: Vector3) -> void:
	var reach := radius()
	var spots := PackedVector2Array()
	for i in DASHES:
		var turn := TAU * i / DASHES
		spots.append(Vector2(ball.x + cos(turn) * reach, ball.z + sin(turn) * reach))
	var up: PackedFloat64Array = ctx.terrain.heights(spots)
	_ring.global_position = ball
	for i in DASHES:
		var y := clampf(up[i] - ball.y, -12.0, 12.0) if is_finite(up[i]) else 0.0
		_ring.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -TAU * i / DASHES + PI * 0.5),
			Vector3(spots[i].x - ball.x, y + 0.15, spots[i].y - ball.z)))
