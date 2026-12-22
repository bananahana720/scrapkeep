extends Node3D

# A magnet that carries scrap to and fro across a channel on a beam from bank to bank.
# One rake_rows entry of a park file places one. The load is a piece of ctx.destructibles: shot or rammed, it falls on
# whatever stands below. The magnet fetches another until the machine that runs it is wrecked, then it stops for good.

const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const MAGNET := preload("res://assets/models/world_one/ph_magnet_frame.glb")

enum { CARRYING, FALLING, EMPTY, STOPPED }

const SCALE := 1.7
const LOAD_M := Vector3(6.4, 4.6, 5.0)
const CABLE_M := 5.0
const LOAD_BELOW_M := 1.6
const SWAY := 0.055
const LOAD_HP := 24.0
const REFILL_S := 9.0
const PAID_LOADS := 2
const GRAVITY := 22.0
const HIT_M := 6.0
const HIT_DAMAGE := 70.0
const HIT_TOSS := 16.0
const STOP_EASE := 0.9
const BAY_M := 6.0
const TRUSS_M := 2.4

var phase := CARRYING

var _ctx
var _id := ""
var _crew := ""
var _travel := 0.0
var _period := 1.0
var _scrap := 0
var _pieces
var _yaw := Basis.IDENTITY
var _top := Vector3.ZERO
var _turn := 0.0
var _pace := 1.0
var _loads := 0
var _wait := 0.0
var _drop_y := 0.0
var _fall_mps := 0.0
var _fall_from := Vector3.ZERO
var _hanger: Node3D
var _load: Node3D


static func rows_in(park: Dictionary) -> Array:
	return park.get("rake_rows", [])


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Rake_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_id = String(row.id)
	_crew = String(row.crew)
	_travel = float(row.travel)
	_period = float(row.period_s)
	_scrap = int(row.scrap)
	_pieces = _ctx.destructibles
	_yaw = Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	_top = Vector3(row.at[0], _ctx.terrain.height(row.at[0], row.at[1]) + float(row.rise), row.at[1])
	if draw:
		_build(float(row.span))
	_hang_load()


# Where the trolley is along the beam, and how far the cable leans, `turn` radians into its swing. The load trails.
static func swing(turn: float, travel: float, period_s: float) -> Vector2:
	var rate := TAU / period_s
	return Vector2(sin(turn) * travel, sin(turn) * travel * rate * rate * SWAY)


func load_id() -> String:
	return "%s_load_%d" % [_id, _loads]


func load_point() -> Vector3:
	var at := swing(_turn, _travel, _period)
	return _top + _yaw * (Vector3(at.x, 0.0, 0.0) + Vector3.DOWN.rotated(Vector3.BACK, at.y) * (CABLE_M + LOAD_BELOW_M))


func _hang_load() -> void:
	_loads += 1
	phase = CARRYING
	_pieces.add_piece({"id": load_id(), "tier": 1, "at": load_point(), "size": LOAD_M, "yaw_deg": rad_to_deg(_yaw.get_euler().y), "hp": LOAD_HP,
		"family": "scrap", "scrap_reward": 0, "visual": Node3D.new() if _hanger != null else null, "on_break": _on_load_hit})
	if _load != null:
		_load.visible = true


func _on_load_hit(_id_hit: String, at: Vector3) -> void:
	if phase == CARRYING:
		_let_fall(at)


func _let_fall(at: Vector3) -> void:
	phase = FALLING
	_fall_from = at
	_drop_y = at.y
	_fall_mps = 0.0
	_wait = REFILL_S
	_ctx.events.world_fact.emit("rake_let_go", at)


func _physics_process(delta: float) -> void:
	var running: bool = not (_pieces.has_piece(_crew) and _pieces.state_of(_crew) != "intact")
	_pace = move_toward(_pace, 1.0 if running else 0.0, delta * STOP_EASE)
	_turn = fposmod(_turn + TAU / _period * _pace * delta, TAU)
	match phase:
		CARRYING:
			if running:
				_pieces.move_piece(load_id(), load_point())
			else:
				_pieces.hit_piece(load_id(), "damage", INF, load_point(), Vector3.DOWN, 0.0)
		FALLING:
			_fall_mps += GRAVITY * delta
			_drop_y -= _fall_mps * delta
			var floor_y: float = _ctx.terrain.height(_fall_from.x, _fall_from.z)
			if _drop_y <= floor_y + LOAD_M.y * 0.3:
				_land(Vector3(_fall_from.x, floor_y, _fall_from.z))
		EMPTY:
			_wait -= delta
			if not running:
				phase = STOPPED
			elif _wait <= 0.0:
				_hang_load()


func _land(at: Vector3) -> void:
	phase = EMPTY
	if _load != null:
		_load.visible = false
	_ctx.events.world_fact.emit("rake_load_landed", at)
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool: return Vector2(feet.x - at.x, feet.z - at.z).length() < HIT_M and absf(feet.y - at.y) < LOAD_M.y,
		_id, HIT_DAMAGE, HIT_TOSS, {}, func(feet: Vector3) -> Vector3: return Vector3(feet.x - at.x, 2.0, feet.z - at.z))
	if _loads <= PAID_LOADS and _ctx.build != null and _ctx.build.scrap != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(load_id())
		_ctx.build.scrap.drop(at, _scrap, rng)


func _process(_delta: float) -> void:
	if _hanger == null:
		return
	var at := swing(_turn, _travel, _period)
	_hanger.transform = Transform3D(_yaw * Basis(Vector3.BACK, at.y * _pace), _top + _yaw * Vector3(at.x, 0.0, 0.0))
	if phase == FALLING:
		_load.global_position = Vector3(_fall_from.x, _drop_y, _fall_from.z)
	else:
		_load.position = _load.get_meta("rest")


func _build(span: float) -> void:
	var kit := IndustrialKit.new()
	var half := span * 0.5
	for side: float in [-1.0, 1.0]:
		for y: float in [0.0, TRUSS_M]:
			IndustrialKit.beam(kit.steel, Vector3(-half, y, side), Vector3(half, y, side), 0.45)
		var bays := roundi(span / BAY_M)
		for i in bays + 1:
			var x := lerpf(-half, half, float(i) / bays)
			IndustrialKit.beam(kit.steel, Vector3(x, 0.0, side), Vector3(x, TRUSS_M, side), 0.3)
			if i < bays:
				var next := lerpf(-half, half, float(i + 1) / bays)
				IndustrialKit.beam(kit.steel, Vector3(x, 0.0 if i % 2 == 0 else TRUSS_M, side), Vector3(next, TRUSS_M if i % 2 == 0 else 0.0, side), 0.24)
	for end: float in [-half, half]:
		var foot := _top + _yaw * Vector3(end, 0.0, 0.0)
		var down: float = minf(_ctx.terrain.height(foot.x, foot.z) - _top.y, 0.0) - 1.0
		for side: float in [-1.0, 1.0]:
			IndustrialKit.beam(kit.paint, Vector3(end, TRUSS_M, side), Vector3(end, down, side * 2.4), 0.8)
	kit.mount(self, "Beam", "sluice").transform = Transform3D(_yaw, _top)
	_hanger = Node3D.new()
	_hanger.name = "Hanger"
	add_child(_hanger)
	var trolley := IndustrialKit.new()
	IndustrialKit.beam(trolley.paint, Vector3(-1.6, -0.3, 0.0), Vector3(1.6, -0.3, 0.0), 1.5)
	for side: float in [-0.8, 0.8]:
		IndustrialKit.beam(trolley.steel, Vector3(side * 0.5, -0.4, 0.0), Vector3(side, -CABLE_M, 0.0), 0.16)
	trolley.mount(_hanger, "Trolley", "sluice")
	var model := MAGNET.instantiate()
	PieceSurfaces.dress(model)
	for part: String in ["Magnet", "Scrap"]:
		var node := model.find_child(part, true, false) as Node3D
		node.get_parent().remove_child(node)
		node.owner = null
		_hanger.add_child(node)
		node.transform = Transform3D(Basis.from_scale(Vector3.ONE * SCALE), Vector3.DOWN * CABLE_M)
		if part == "Scrap":
			_load = node
			_load.set_meta("rest", node.position)
	model.free()
