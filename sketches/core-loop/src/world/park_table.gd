extends Node3D

# A park played as a pinball table: it watches the ball go through the shots of table_rows.gd, counts by table_rules.gd,
# lights the ground at each shot and pays. It puts no force on the ball and brings no machine: a mode asks the park's one horde (horde.gd) to come.
# A lit shot is a ring of cream arrow heads that point in, set flush like the inserts of a playfield. A made one is a
# closed teal band. While the peak runs every light swells and shrinks.

const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const Palette := preload("res://src/core/palette.gd")
const TableRows := preload("res://src/world/table_rows.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const DIAL := "park.table"
const PIECE := "park_table_piece_%d"
# A mouth 12 m wide: a ball at speed can aim for it, and so can a throw.
const REACH_M := 6.0
const HIGH_M := 8.0
# Faster than any ball: it was put there and has rolled through nothing.
const PLACED_MPS := 200.0
const HEADS := 10
const HEAD_M := Vector2(1.4, 2.0)
const BAND_M := 0.55
const BAND_PARTS := 60
const PROUD_M := 0.06
const FLASH_S := 0.35
const BEAT_S := 0.5

var rules: TableRules
var _ctx: Variant
var _shots: Array[Dictionary] = []
var _last_ball := Vector3.INF
var _clock := 0.0


static func rows_in(park: Dictionary) -> Array:
	if ChallengeDials.f(DIAL) <= 0.0:
		return []
	var shots := TableRows.shots_of(park)
	return [] if shots.is_empty() else [{"shots": shots}]


func setup(ctx_ref: Variant, row: Dictionary, draw: bool) -> void:
	name = "ParkTable"
	top_level = true
	_ctx = ctx_ref
	rules = TableRules.new(row.shots.map(func(shot: Dictionary) -> String: return shot.id))
	for given: Dictionary in row.shots:
		var at := Vector3(given.at.x, float(given.get("y", _ctx.terrain.height(given.at.x, given.at.y))), given.at.y)
		var shot := {"id": given.id, "at": at, "inside": false, "flash": 0.0}
		if draw:
			shot["lit"] = _light(at, _heads(at), Palette.LEDGER_CREAM)
			shot["dark"] = _light(at, _band(at), Palette.ARC)
		_shots.append(shot)
	_show(0.0)
	_ctx.events.enemy_killed.connect(_on_killed)


func shots() -> Array[Dictionary]:
	return _shots


func _physics_process(delta: float) -> void:
	if not _ctx.flow.in_stage():
		_last_ball = Vector3.INF
		return
	var ball: Vector3 = _ctx.player.shown_position()
	var before := _last_ball
	_last_ball = ball
	var rolled := before.is_finite() and before.distance_to(ball) <= PLACED_MPS * delta
	var fast: bool = Vector2(ball.x - before.x, ball.z - before.z).length() >= TableRules.FAST_MPS * delta if rolled else false
	for shot in _shots:
		var inside := within(shot.at, ball)
		if inside and fast and not shot.inside:
			_shoot(shot)
		# A slow ball that speeds up inside has still not made the shot: it has to come in fast.
		shot.inside = inside
	var phase := rules.phase
	var reached := rules.mult
	var pay := rules.tick(delta)
	if reached > 0 and rules.mult == 0:
		if pay > 0.0:
			_ctx.build.give_cogs(ball, pay)
		_ctx.events.table_chain_ended.emit(reached, pay)
	_tell_phase(phase)
	_show(delta)


static func within(at: Vector3, ball: Vector3) -> bool:
	return Vector2(ball.x - at.x, ball.z - at.z).length() <= REACH_M and absf(ball.y - at.y) <= HIGH_M


# For whoever throws a machine: it flew from one place to the next in a tick. It makes a shot as the ball does.
func thrown(before: Vector3, now: Vector3) -> void:
	for shot in _shots:
		if not within(shot.at, before) and within(shot.at, Geometry3D.get_closest_point_to_segment(shot.at, before, now)):
			_shoot(shot)


func _shoot(shot: Dictionary) -> void:
	var phase := rules.phase
	if not rules.shoot(shot.id):
		return
	shot.flash = 1.0
	_ctx.events.table_shot.emit(shot.id, shot.at, rules.mult)
	_tell_phase(phase)
	if rules.all_made():
		_ctx.build.table_cleared()


func _on_killed(_kind: String, _at: Vector3, worth: int) -> void:
	var phase := rules.phase
	rules.wreck(float(worth))
	_tell_phase(phase)


func _tell_phase(before: String) -> void:
	if rules.phase != before:
		_ctx.events.table_phase.emit(rules.phase)
		# The horde keeps its own siren, rest and limits. While it rests the mode runs with the machines that are there.
		if rules.phase == TableRules.MODE:
			_ctx.root.world.horde.call_horde(_ctx.player.shown_position())
		if rules.phase == TableRules.PEAK and not _ctx.given.taken(PIECE % rules.peaks) and rules.peaks <= TableRules.PIECES:
			_ctx.given.take(PIECE % rules.peaks)
			_ctx.build.job_paid(_ctx.player.shown_position())


func _show(delta: float) -> void:
	_clock += delta
	var beat := 0.06 * sin(TAU * _clock / BEAT_S) if rules.phase == TableRules.PEAK else 0.0
	for shot in _shots:
		if not shot.has("lit"):
			return
		shot.flash = maxf(0.0, shot.flash - delta / FLASH_S)
		var lit := rules.lit(shot.id)
		shot.lit.visible = lit
		shot.dark.visible = not lit
		var view: MeshInstance3D = shot.lit if lit else shot.dark
		# The band closes from outside as the ball goes through.
		var wide: float = 1.0 + 0.2 * shot.flash + beat
		view.scale = Vector3(wide, 1.0, wide)


func _light(at: Vector3, mesh: ArrayMesh, color: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.position = at
	view.mesh = mesh
	view.material_override = Palette.unshaded(color)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


# Every corner lies on the ground of its own spot, so a light follows a slope.
func _corner(st: SurfaceTool, at: Vector3, turn: float, far: float, side := 0.0) -> void:
	var out := Vector2(cos(turn), sin(turn))
	var flat := out * far + Vector2(-out.y, out.x) * side
	var high: float = _ctx.terrain.height(at.x + flat.x, at.z + flat.y) + PROUD_M
	st.add_vertex(Vector3(flat.x, high - at.y, flat.y))


func _heads(at: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in HEADS:
		var turn := TAU * i / HEADS
		_corner(st, at, turn, REACH_M - HEAD_M.y)
		_corner(st, at, turn, REACH_M, HEAD_M.x * 0.5)
		_corner(st, at, turn, REACH_M, -HEAD_M.x * 0.5)
	return st.commit()


func _band(at: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BAND_PARTS:
		var from := TAU * i / BAND_PARTS
		var to := TAU * (i + 1) / BAND_PARTS
		for corner: Array in [[from, 0.0], [to, 0.0], [to, BAND_M], [from, 0.0], [to, BAND_M], [from, BAND_M]]:
			_corner(st, at, corner[0], REACH_M - float(corner[1]))
	return st.commit()
