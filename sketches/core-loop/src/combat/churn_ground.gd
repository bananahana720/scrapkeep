extends RefCounted

const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Projectile := preload("res://src/combat/projectile.gd")

const CELL := 3.0
const WINDOW := 14.0
const AWAY := 1.5
const DRAG := 0.35
const MAX_LEVEL := 3
const MAX_DISCS := 48
const SILT := Color("3a2f24")

var drag_s := 0.0
var churned_cells := 0

var _ctx
var _clock := 0.0
var _settle_clock := 0.0
var _cells := {}
var _last := Vector2i(1 << 30, 1 << 30)
var _discs := {}
var _churn_mesh: ArrayMesh


func setup(ctx) -> void:
	_ctx = ctx


func strength() -> float:
	if _ctx == null or _ctx.run == null:
		return 0.0
	return ChallengeDials.by_stage_or("ground.churn_by_stage", int(_ctx.run.stage), 0.0)


func level_at(at: Vector3) -> int:
	var rec: Dictionary = _cells.get(_cell(at), {})
	if rec.is_empty() or _clock - float(rec.last) > WINDOW:
		return 0
	return mini(int(rec.passes) - 1, MAX_LEVEL)


func reset(counts := false) -> void:
	_clear()
	if counts:
		drag_s = 0.0
		churned_cells = 0


func step(delta: float) -> void:
	var k := strength()
	if k <= 0.0 or not _ctx.flow.in_stage():
		return
	_clock += delta
	var player = _ctx.player
	var ball: Vector3 = player.ball_position()
	var cell := _cell(ball)
	var grounded: bool = player.state.on_floor()
	if grounded and cell != _last:
		var rec: Dictionary = _cells.get(cell, {})
		if rec.is_empty() or _clock - float(rec.last) > WINDOW:
			rec = {"passes": 1, "last": _clock, "left": _clock}
		elif _clock - float(rec.left) >= AWAY:
			rec.passes = int(rec.passes) + 1
		_cells[cell] = rec
		if _cells.has(_last):
			_cells[_last].left = _clock
		_last = cell
		_paint(cell, ball)
	if grounded and _cells.has(cell):
		_cells[cell].last = _clock
		_cells[cell].left = _clock
	var level := level_at(ball)
	var v: Vector3 = player.planar_velocity()
	var fast: float = _ctx.tuning.f("cruise") * SpeedTier.MULTIPLES[SpeedTier.FAST]
	if grounded and level > 0 and v.length() < fast:
		player.add_external_accel(-v * DRAG * level * k)
		drag_s += delta
	_settle_clock += delta
	if _settle_clock >= 1.0:
		_settle_clock = 0.0
		_settle()
	_pulse_patches()


func _pulse_patches() -> void:
	if _discs.is_empty():
		return
	var calm := MotionPrefs.reduced_motion or Enemy.FlashGuard.on
	var hz := Enemy.FlashGuard.rate(2.2)
	for cell in _discs:
		var patch: MeshInstance3D = _discs[cell]
		if not is_instance_valid(patch):
			continue
		var rec: Dictionary = _cells.get(cell, {})
		var level := mini(int(rec.get("passes", 1)) - 1, MAX_LEVEL)
		if level < 2:
			continue
		var base_y := 0.72 + 0.32 * float(level)
		if calm:
			patch.scale.y = base_y
		else:
			var phase := float(cell.x * 13 + cell.y * 29) * 0.4
			patch.scale.y = base_y * (1.0 + 0.14 * sin(_clock * TAU * hz + phase))


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


func _settle() -> void:
	for cell in _cells.keys():
		if _clock - float(_cells[cell].last) > WINDOW:
			_cells.erase(cell)
			_drop_disc(cell)


func _clear() -> void:
	for cell in _discs.keys():
		_drop_disc(cell)
	_cells.clear()
	_last = Vector2i(1 << 30, 1 << 30)


func _paint(cell: Vector2i, ball: Vector3) -> void:
	var level := mini(int(_cells[cell].passes) - 1, MAX_LEVEL)
	if level <= 0:
		return
	if not _discs.has(cell):
		churned_cells += 1
		if _discs.size() >= MAX_DISCS:
			_drop_disc(_discs.keys()[0])
		if _churn_mesh == null:
			_churn_mesh = _build_churn_mesh()
		var disc := MeshInstance3D.new()
		disc.name = "ChurnPatch"
		disc.mesh = _churn_mesh
		var mat := StandardMaterial3D.new()
		mat.roughness = 0.92
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		Palette.surface_grain(mat)
		disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ctx.root.add_child(disc)
		var centre := Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL)
		var floor_y: float = _ctx.terrain.height(centre.x, centre.z) if _ctx.terrain != null else ball.y - 0.9
		disc.global_position = Vector3(centre.x, floor_y + 0.03, centre.z)
		disc.rotation.y = fmod(absf(float(cell.x * 73 + cell.y * 139)), TAU)
		_discs[cell] = disc
	var patch: MeshInstance3D = _discs[cell]
	var mat: StandardMaterial3D = patch.material_override
	var ratio := clampf(float(level) / float(MAX_LEVEL), 0.0, 1.0)
	var tone := SILT.lerp(Palette.RUST.darkened(0.35), ratio * 0.55)
	mat.albedo_color = Color(tone, 0.45 + 0.17 * level)
	if level >= 2:
		mat.emission_enabled = true
		mat.emission = Palette.RUST.lerp(Palette.AMBER, ratio * 0.45)
		mat.emission_energy_multiplier = Enemy.FlashGuard.spike(0.06, 0.10 + 0.12 * ratio)
	else:
		mat.emission_enabled = false
	patch.scale = Vector3(1.0, 0.72 + 0.32 * float(level), 1.0)


func _drop_disc(cell: Vector2i) -> void:
	if _discs.has(cell):
		var disc: Node = _discs[cell]
		if is_instance_valid(disc):
			disc.queue_free()
		_discs.erase(cell)


static func _build_churn_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := CELL * 0.62
	# Recessed silt bed, layered venting pressure rings, and churning earth fins locked to CELL * 0.62.
	Projectile.add_bevel_cyl(st, Vector3(0.0, 0.012, 0.0), r * 0.94, r * 0.90, 0.025, 14, 0.008)
	Projectile.add_bevel_ring(st, Vector3(0.0, 0.04, 0.0), r * 0.72, r, 0.08, 14, 0.018)
	Projectile.add_bevel_ring(st, Vector3(0.0, 0.032, 0.0), r * 0.34, r * 0.50, 0.06, 12, 0.014)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var xf := Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.22), Vector3(cos(a) * r * 0.64, 0.055, sin(a) * r * 0.64))
		Projectile.add_bevel_box(st, Vector3.ZERO, Vector3(0.24, 0.10, r * 0.44), 0.018, xf)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "churn_ground_patch")
	return mesh
