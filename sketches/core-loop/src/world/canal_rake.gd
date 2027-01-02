extends Node3D

# A magnet that carries scrap to and fro across a channel on a beam from bank to bank.
# One rake_rows entry of a park file places one. The load is a piece of ctx.destructibles: shot or rammed, it falls on
# whatever stands below. The magnet fetches another until the machine that runs it is wrecked, then it stops for good.
# A row with `hangs` starts with a machine of that kind stuck to the magnet, `up_m` above the road. It swings across the road
# until the ball kills it or tears it off by its line, and the scrap follows. For a ball that only passes, the machine alone drops.
# A row with `feed` shows the cable from that engine, as [x, z] points to a place near a leg of the beam. The power lasts until the dark in
# the cable has reached the magnet, which then sinks a little and hangs still. Its load lets go only where it cannot land on the ball.
# A falling load has no body and never harms the ball: where it meets the ball it breaks. Only machines under it are hit.

const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const FeedLine := preload("res://src/world/feed_line.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const HungMachine := preload("res://src/world/hung_machine.gd")
const Props := preload("res://src/core/craft_prop_meshes.gd")
const MAGNET := preload("res://assets/models/world_one/ph_magnet_frame.glb")

enum { CARRYING, FALLING, EMPTY, STOPPED, HOLDING, LOOSENED }

const SCALE := 1.7
const LOAD_M := Vector3(6.4, 4.6, 5.0)
const CABLE_M := 5.0
const LOAD_BELOW_M := 1.6
const SWAY := 0.055
const LOAD_HP := 24.0
const REFILL_S := 9.0
const PAID_LOADS := 2
# How many loads have paid, in the list of what the park has given.
const GIVEN := "load/"
const GRAVITY := 22.0
const HIT_M := 6.0
const HIT_DAMAGE := 70.0
const HIT_TOSS := 16.0
const STOP_EASE := 0.9
const BAY_M := 6.0
const TRUSS_M := 2.4
# The machine's own swing on the cable, and the ball's distance at which the trolley waits for it over the middle.
const PENDULUM_S := 3.0
const PENDULUM_M := 3.6
const CALM_MPS := 2.5
const PARK_M := 190.0
const PARK_EASE := 3.0
const LOOSEN_S := 0.25
# The tarpaulin that hangs from the scrap behind the machine: against the pale channel the machine alone is lost at 50 m.
# It is ochre and hangs in slanted strips, because a whole dark or red sheet behind the hook's round mark looks like a flag.
const RAG_M := Vector2(6.4, 6.0)
const RAG_BEHIND_M := 1.5
const RAG_CELLS := Vector2i(8, 6)
const RAG_COLOUR := Color("8f6f35")
const RAG_WHOLE_ROWS := 2
const RAG_SLITS: Array[int] = [2, 5]
# How far the magnet sinks without power, how long that takes, and how far from the ball its load may land.
const SAG_M := 0.8
const SAG_S := 1.2
const CLEAR_M := 12.0
# How hard a ball can press on, in m/s²: the drive it has by itself, without a dash.
const DRIVE := 34.0
const LEG_OUT_M := 0.42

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
var _chain: Node3D
var _rag: Node3D
var _machine: HungMachine
var _machine_below := 0.0
var _beat := 0.0
var _reach_m := PENDULUM_M
var _power := true
var _ran := false
var _sunk := 0.0
var _feed: FeedLine
var _slung: Node3D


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
	if _ctx.get("given") != null:
		_loads = int(_ctx.given.left_of(GIVEN + _id, 0))
	_yaw = Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg)))
	_top = Vector3(row.at[0], _ctx.terrain.height(row.at[0], row.at[1]) + float(row.rise), row.at[1])
	if row.has("feed"):
		_feed = FeedLine.new()
		add_child(_feed)
		_feed.setup(row.feed, _climb(row), _ctx.terrain.height, draw)
	if draw:
		_build(float(row.span))
	if row.has("hangs"):
		_machine = HungMachine.new(_ctx, _id, String(row.hangs.kind))
		_machine.ended.connect(_on_machine_ended)
		_machine_below = float(row.rise) - float(row.hangs.up_m)
		phase = HOLDING
		if draw:
			_build_chain()
		if _machine.gone():
			_on_machine_ended("let_go", machine_point())
	else:
		_hang_load()


# Where the trolley is along the beam, and how far the cable leans, `turn` radians into its swing. The load trails.
static func swing(turn: float, travel: float, period_s: float) -> Vector2:
	var rate := TAU / period_s
	return Vector2(sin(turn) * travel, sin(turn) * travel * rate * rate * SWAY)


# False from the moment the magnet stands without power: with a cable, only once the dark has come all the way.
func has_power() -> bool:
	return _power


func feed() -> FeedLine:
	return _feed


func load_id() -> String:
	return "%s_load_%d" % [_id, _loads]


func load_point() -> Vector3:
	return _cable_point(CABLE_M + LOAD_BELOW_M + sag_m())


# Where the scrap is: on the magnet, or on its way down.
func scrap_point() -> Vector3:
	return Vector3(_fall_from.x, _drop_y, _fall_from.z) if phase == FALLING else load_point()


func machine_point() -> Vector3:
	return _cable_point(_machine_below + sag_m())


func machine() -> HungMachine:
	return _machine


func _lean() -> float:
	var own := asin(_reach_m / _machine_below) * sin(_beat) * (1.0 - smoothstep(0.0, 1.0, _sunk)) if _machine != null else 0.0
	return _pace * (swing(_turn, _travel, _period).y + own)


# How far the magnet has sunk for want of power.
func sag_m() -> float:
	return SAG_M * smoothstep(0.0, 1.0, _sunk)


func _cable_point(below: float) -> Vector3:
	return _top + _yaw * (Vector3(swing(_turn, _travel, _period).x, 0.0, 0.0) + Vector3.DOWN.rotated(Vector3.BACK, _lean()) * below)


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
	var running := _run_power(delta)
	_pace = move_toward(_pace, 1.0 if running or phase == HOLDING else 0.0, delta * STOP_EASE)
	_beat = fposmod(_beat + TAU / PENDULUM_S * delta, TAU)
	if _machine != null and (phase != HOLDING or _machine.hooked()):
		_reach_m = move_toward(_reach_m, 0.0, CALM_MPS * delta)
	var step := TAU / _period * _pace
	if phase == HOLDING:
		step = minf(step, _parking(delta))
	_turn = fposmod(_turn + step * delta, TAU)
	match phase:
		HOLDING:
			_machine.hold(machine_point(), _yaw * Basis(Vector3.BACK, _lean()), delta)
		LOOSENED:
			_wait -= delta
			if _wait <= 0.0:
				_let_fall(load_point())
		CARRYING:
			# It falls from where the piece was last placed, so that is done before the ball's distance is measured.
			if running or _feed != null:
				_pieces.move_piece(load_id(), load_point())
			if not running and _clear_of_ball():
				_pieces.hit_piece(load_id(), "damage", INF, load_point(), Vector3.DOWN, 0.0)
		FALLING:
			_fall_mps += GRAVITY * delta
			_drop_y -= _fall_mps * delta
			var floor_y: float = _ctx.terrain.height(_fall_from.x, _fall_from.z)
			if _drop_y <= floor_y + LOAD_M.y * 0.3 or _on_ball():
				_land(Vector3(_fall_from.x, floor_y, _fall_from.z))
		EMPTY:
			_wait -= delta
			if not running:
				phase = STOPPED
			elif _wait <= 0.0:
				_hang_load()
		STOPPED:
			pass


func _run_power(delta: float) -> bool:
	var whole := true
	if _pieces.has_piece(_crew):
		whole = _pieces.state_of(_crew) == "intact"
		_ran = _ran or whole
	_power = whole
	if _feed == null or whole:
		return _power
	if _ran:
		_power = _feed.drain(delta)
		_sunk = _sunk if _power else minf(_sunk + delta / SAG_S, 1.0)
	else:
		_feed.stand_dark()
		_sunk = 1.0
	return _power


# Whether the load can fall now and land well away from the ball, rolling on as it does, and beside it wherever it presses to.
func _clear_of_ball() -> bool:
	if _feed == null:
		return true
	var at := load_point()
	var fall_s := sqrt(2.0 * maxf(at.y - _floor_at(at), 0.0) / GRAVITY)
	var ball := _ball()
	var way: Vector3 = _ctx.player.state.velocity * fall_s
	var here := Vector2(ball.x, ball.z)
	var land := Vector2(at.x, at.z)
	var there := here + Vector2(way.x, way.z)
	if there.distance_to(land) < HIT_M + 0.5 * DRIVE * fall_s * fall_s:
		return false
	return Geometry2D.get_closest_point_to_segment(land, here, there).distance_to(land) >= CLEAR_M


func _on_ball() -> bool:
	var ball: Vector3 = _yaw.inverse() * (_ball() - scrap_point())
	return ball.distance_to(ball.clamp(LOAD_M * -0.5, LOAD_M * 0.5)) < Tuning.RADIUS


func _ball() -> Vector3:
	return _ctx.player.ball_position()


func _floor_at(at: Vector3) -> float:
	var ground: Callable = _ctx.terrain.height
	return ground.call(at.x, at.z)


# How fast the trolley may still turn: at full speed far from the ball, and to a halt over the middle once it comes near.
func _parking(delta: float) -> float:
	var ball := _ball()
	if Vector2(ball.x - _top.x, ball.z - _top.z).length() > PARK_M:
		return INF
	var left := fposmod(-_turn, PI)
	return minf(left * PARK_EASE, left / delta)


func _on_machine_ended(how: String, _at: Vector3) -> void:
	if _chain != null:
		_chain.visible = false
	if how == "let_go":
		if not has_power():
			_pace = 0.0
		_hang_load()
		return
	_loads += 1
	_wait = LOOSEN_S
	phase = LOOSENED


func _land(at: Vector3) -> void:
	phase = EMPTY
	if _load != null:
		_load.visible = false
	if _rag != null:
		_rag.queue_free()
		_rag = null
	_ctx.events.world_fact.emit("rake_load_landed", at)
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool: return Vector2(feet.x - at.x, feet.z - at.z).length() < HIT_M and absf(feet.y - at.y) < LOAD_M.y,
		_id, HIT_DAMAGE, HIT_TOSS, {}, func(feet: Vector3) -> Vector3: return Vector3(feet.x - at.x, 2.0, feet.z - at.z))
	if _loads <= PAID_LOADS and _ctx.build != null and _ctx.build.scrap != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(load_id())
		if _ctx.get("given") != null:
			_ctx.given.take(GIVEN + _id, _loads)
		_ctx.build.scrap.drop(at, _scrap, rng)


func _process(_delta: float) -> void:
	if _hanger == null:
		return
	_hanger.transform = Transform3D(_yaw * Basis(Vector3.BACK, _lean()), _top + _yaw * Vector3(swing(_turn, _travel, _period).x, 0.0, 0.0))
	_slung.position.y = -sag_m()
	if phase == FALLING:
		_load.global_position = scrap_point()
	else:
		_load.position = _load.get_meta("rest")


# From where the cable's line ends up to the beam, and along the beam as far as its middle, on the side the cable comes from.
func _climb(row: Dictionary) -> Array:
	var foot := Vector3(row.feed[-1][0], 0.0, row.feed[-1][1])
	foot.y = _floor_at(foot)
	var from: Vector3 = _yaw.inverse() * (Vector3(row.feed[0][0], 0.0, row.feed[0][1]) - Vector3(_top.x, 0.0, _top.z))
	var along: float = (_yaw.inverse() * (foot - _top)).x
	var half := float(row.span) * 0.5
	var side := signf(from.z)
	var out := _yaw * Vector3(0.0, 0.0, side)
	var on_beam := _top + _yaw * Vector3(clampf(along, -half, half), 0.0, side * (1.0 + LEG_OUT_M))
	return [[foot, on_beam, out], [on_beam, _top + _yaw * Vector3(0.0, 0.0, side * (1.0 + LEG_OUT_M)), out]]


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
	trolley.mount(_hanger, "Trolley", "sluice")
	_slung = Node3D.new()
	_slung.name = "Slung"
	_hanger.add_child(_slung)
	# The cables start inside the trolley, so that they are still long enough once the magnet has sunk.
	var cables := IndustrialKit.new()
	for side: float in [-0.8, 0.8]:
		IndustrialKit.beam(cables.steel, Vector3(side * 0.5, SAG_M - 0.4, 0.0), Vector3(side, -CABLE_M, 0.0), 0.16)
	var _mounted := cables.mount(_slung, "Cables", "sluice")
	var model := MAGNET.instantiate()
	PieceSurfaces.dress(model)
	for part: String in ["Magnet", "Scrap"]:
		var node := model.find_child(part, true, false) as Node3D
		node.get_parent().remove_child(node)
		node.owner = null
		_slung.add_child(node)
		node.transform = Transform3D(Basis.from_scale(Vector3.ONE * SCALE), Vector3.DOWN * CABLE_M)
		if part == "Scrap":
			_load = node
			_load.set_meta("rest", node.position)
	model.free()


# Down to the machine's middle, so that it ends inside a body of any size.
func _build_chain() -> void:
	var kit := IndustrialKit.new()
	for side: float in [-0.5, 0.5]:
		IndustrialKit.beam(kit.steel, Vector3(side * 1.6, -CABLE_M, 0.0), Vector3(side * 0.5, -_machine_below, 0.0), 0.14)
	_chain = kit.mount(_slung, "Chain", "sluice")
	_build_rag()


func _build_rag() -> void:
	var top := Vector3(0.0, -_machine_below + RAG_M.y * 0.55, RAG_BEHIND_M)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_id)
	var points := []
	for x in RAG_CELLS.x + 1:
		var column := []
		var torn := rng.randf_range(0.7, 1.0) * lerpf(0.5, 1.0, float(x) / RAG_CELLS.x)
		for y in RAG_CELLS.y + 1:
			var down := float(y) / RAG_CELLS.y
			var across := float(x) / RAG_CELLS.x - 0.5
			var droop := 0.5 * (1.0 - pow(absf(across) * 2.0, 2.0)) * (1.0 - down)
			column.append(top + Vector3(across * RAG_M.x * (1.0 - 0.12 * down), -down * torn * RAG_M.y - droop, 0.35 * sin(across * 11.0) * down))
		points.append(column)
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in RAG_CELLS.x:
		for y in RAG_CELLS.y:
			if y >= RAG_WHOLE_ROWS and x in RAG_SLITS:
				continue
			var corners := [points[x][y], points[x + 1][y], points[x + 1][y + 1], points[x][y + 1]]
			for i: int in [0, 1, 2, 0, 2, 3, 2, 1, 0, 3, 2, 0]:
				cloth.add_vertex(corners[i])
	cloth.generate_normals()
	cloth.set_material(Props.weathered_material(RAG_COLOUR, 0.95, 0.0, 0.0, "rake_rag", false))
	var ropes := IndustrialKit.new()
	for side: int in [0, RAG_CELLS.x]:
		IndustrialKit.beam(ropes.steel, Vector3(signf(side - 0.5) * 1.4, -CABLE_M - LOAD_BELOW_M, 0.6), points[side][0], 0.12)
	_rag = ropes.mount(_load, "Rag", "sluice")
	_rag.transform = _load.transform.affine_inverse()
	var view := MeshInstance3D.new()
	view.mesh = cloth.commit()
	_rag.add_child(view)
