extends RefCounted

const BallState := preload("res://src/movement/ball_state.gd")
const SpillwayWake := preload("res://src/presentation/spillway_wake.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const MineWater := preload("res://src/presentation/mine_water.gd")
const CavePool := preload("res://src/combat/caisson_pool.gd")
const DustRows := preload("res://src/core/dust_rows.gd")
const LakeRows := preload("res://src/core/lake_rows.gd")

enum { SAND, SLICK, TAILINGS, BASALT, CINDER, CLOUD, WATER, METAL }
const BOOST_S := 0.30
const VAULT_S := 0.42
const SLAM_S := 0.21
const HEAVY := 3.2
# The baker calls both pale sky mesas and desert slickrock sandstone.
const GROUND := {
	1: {"sandstone": SLICK, "concrete": METAL, "stone": SLICK, "sand": SAND},
	2: {"sandstone": BASALT, "concrete": METAL, "stone": BASALT, "sand": TAILINGS},
	3: {"sandstone": CLOUD, "concrete": METAL, "stone": CLOUD, "sand": CLOUD, "wind": Vector3(1.0, 0.0, 0.36)},
}
const FIRM := ["sandstone", "stone"]
const FINISH := {"net": CLOUD, "tailings": TAILINGS, "basalt": BASALT, "slag": CINDER, "water": WATER}
const GLASS := [Color("38fad4"), Color("3df5d1"), Color("ffb344"), Color("ff9552"),
	Color("ff6640"), Color("72cdff"), Color("50eafa"), Color("9fdbdc")]
const SPRAY := [Color("dca561"), Color("e5b675"), Color("bc7247"), Color("8f7f6e"),
	Color("ff7432"), Color("e1f9ff"), Color("7ee7fa"), Color("ffc266")]
# Drops of black water under warm lamps, not of the blue sea.
const LAKE_SPRAY := Color("6e5a42")
const SEA_GLINT := Color(0.74, 0.97, 1.0)
const LAKE_GLINT := Color(0.66, 0.50, 0.32)
# Pit water under an open sky, and how long the ball drips once it is out of it.
const POOL_SPRAY := Color("56646a")
const POOL_GLINT := Color(0.70, 0.82, 0.90)
const DRIP_S := 0.6

var kind: int = SAND
var point := Vector3.ZERO
var normal := Vector3.UP
var contact := false
var imprint := false
# Rock or grass that the sky parks count as cloud.
var firm := false
# Poured concrete, which is drawn as metal is.
var paved := false
var on_lake := false
var in_pool := false
var weight := 0.0
var gear := 0
var boost := 0.0
var vault := 0.0
var slam := 0.0
var diving := false
var drift := 0.0
var gust := Vector3.ZERO
var wind := 0.0
var wind_phase := 0.0
var compression := 0.0
var _coat := Color.TRANSPARENT
var _dust := DustRows.PLAIN
var _elapsed := 0.0
var _drips_until := 0.0
# The hook of the water the ball is in (world_fx_specs.gd HOOKS), or nothing.
var _water := ""
var _dry_at := 0.0
var _came_in := Vector3.ZERO
var _terrain
var _world
var _player
var _run
var _bank := Vector3.ZERO


func setup(ctx) -> void:
	_terrain = ctx.get("terrain")
	_world = ctx.root.get("world") if ctx.get("root") != null else null
	_player = ctx.get("player")
	_run = ctx.get("run")
	var events = ctx.get("events")
	if events == null:
		return
	for event in ["boosted", "dashed", "sprint_started"]:
		SignalWire.listen(events, event, _drive)
	for event in ["vault_kicked", "shield_vaulted", "rocket_jumped"]:
		SignalWire.listen(events, event, _vault)
	SignalWire.listen(events, "slammed", _slam)
	SignalWire.listen(events, "landed", _land)


func clear() -> void:
	_elapsed = 0.0
	_drips_until = 0.0
	_dry_at = 0.0
	_came_in = Vector3.ZERO
	kind = SAND
	_dust = DustRows.PLAIN
	point = Vector3.ZERO
	normal = Vector3.UP
	contact = false
	imprint = false
	firm = false
	weight = 0.0
	gear = 0
	drift = 0.0
	gust = Vector3.ZERO
	wind = 0.0
	wind_phase = 0.0
	compression = 0.0
	_coat = Color.TRANSPARENT
	_bank = Vector3.ZERO
	boost = 0.0
	vault = 0.0
	slam = 0.0
	diving = false


func _drive(_direction: Vector3) -> void:
	boost = 1.0


func _vault(_at: Vector3, _speed: float) -> void:
	vault = 1.0
	slam = 0.0


func _land(impact: float) -> void:
	compression = maxf(compression, smoothstep(5.0, 18.0, impact))


func _slam(_at: Vector3, strength: float, _flatness: float) -> void:
	slam = clampf(strength, 0.0, 1.0)
	compression = maxf(compression, slam)
	vault = 0.0


func step(delta: float, at: Vector3, state: BallState) -> void:
	if delta <= 0.0:
		return
	_elapsed += delta
	_actions(delta, state)
	sample_floor(at, state)
	_splash(state)
	_finish(delta, state)


# Going into a pool or the lake throws a crown. A hop, or an edge of the painted water, does not make it a new one.
func _splash(state: BallState) -> void:
	if _water != "":
		if _elapsed >= _dry_at:
			# Landing has already taken the fall out of the ball's speed.
			WorldFx.enter_pool(_water, point,
					Vector3(state.velocity.x, minf(state.velocity.y, _came_in.y), state.velocity.z), spray_tone())
		_dry_at = _elapsed + DRIP_S
	_came_in = state.velocity


func glint() -> Color:
	if in_pool:
		return POOL_GLINT
	return LAKE_GLINT if on_lake else SEA_GLINT


# Water and live slag throw their own colour. Dry dust is the ground it comes from.
func spray_tone() -> Color:
	if in_pool:
		return POOL_SPRAY
	if on_lake:
		return LAKE_SPRAY
	return SPRAY[kind] if kind in [WATER, CINDER] else _dust


func ground_dust(at: Vector3, other: Color) -> Color:
	return DustRows.under(_terrain, at, other)


func enamel() -> Color:
	return GLASS[kind] if _coat == Color.TRANSPARENT else _coat


# The tread changes on the boundary. A little reflected colour stays on the
# glass and the ribbons as they leave a wash, a hot seam or a cloud bank.
func _finish(delta: float, state: BallState) -> void:
	var tone: Color = GLASS[BASALT if on_lake else kind]
	if _coat != tone:
		if _coat == Color.TRANSPARENT or _coat.is_equal_approx(tone):
			_coat = tone
		else:
			_coat = _coat.lerp(tone, 1.0 - exp(-13.0 * delta))
	compression = move_toward(compression, 0.0, delta / (0.16 + 0.08 * weight))
	var airspeed := (state.velocity - gust).length()
	var airflow := 0.0 if contact else smoothstep(6.0, 18.0, airspeed)
	wind = move_toward(wind, airflow, delta * (9.0 if contact else 4.5))
	if wind > 0.0:
		wind_phase = fposmod(wind_phase + delta * minf(1.85, airspeed * 0.068), 1.0)


func _actions(delta: float, state: BallState) -> void:
	boost = move_toward(boost, 0.0, delta / BOOST_S)
	vault = move_toward(vault, 0.0, delta / VAULT_S)
	slam = move_toward(slam, 0.0, delta / SLAM_S)
	if _player != null and _player.has_method("heft"):
		weight = clampf(inverse_lerp(1.0, HEAVY, _player.heft()), 0.0, 1.0)
		diving = not state.grounded and _player.get("kit") != null and _player.kit.slamming
	if _run != null and _run.get("parts") is Array and _run.get("panels") is Array:
		gear = mini(6, _run.parts.size() + _run.panels.size())
	var heading := Vector3(state.velocity.x, 0.0, state.velocity.z).normalized()
	var rate := _bank.cross(heading).y / delta
	_bank = heading
	var skid := smoothstep(0.8, 2.7, absf(rate)) * smoothstep(6.0, 13.0, state.planar_speed())
	if state.carving:
		skid = 1.0
	drift = move_toward(drift, skid if state.grounded else 0.0, delta * 7.5)


# An impact can arrive before the next presentation frame. Sample its own floor
# without advancing the drive, vault or slam clocks a second time.
func sample_floor(at: Vector3, state: BallState) -> void:
	normal = state.contact_normal if state.grounded else Vector3.UP
	point = at - normal * Tuning.RADIUS
	contact = state.grounded
	imprint = false
	_water = ""
	firm = false
	paved = false
	gust = Vector3.ZERO
	if _terrain == null or not _terrain.has_method("material_at"):
		return
	var world := int(_terrain.world()) if _terrain.has_method("world") else 1
	var palette: Dictionary = GROUND.get(world, GROUND[1])
	if palette.has("wind"):
		# The loose vapour moves with Highdraft's cloud banks, including between gusts.
		gust = palette.wind * (1.9 + 1.3 * sin(2.2 * _elapsed + at.x * 0.06))
	if _world != null and _world.get("events") != null and _world.events.get("squall") != null:
		var squall = _world.events.squall
		gust += Vector3(squall.wind.x, 0.0, squall.wind.y) * (4.0 * squall.gust_factor())
	if not state.grounded and (_terrain.get("flood") == null or not _terrain.flood.in_basin(at)):
		return
	on_lake = false
	in_pool = false
	firm = false
	var ground: Dictionary = _terrain.material_at(point)
	if ground.is_empty():
		kind = METAL if contact else kind
		_dust = DustRows.PLAIN
		return
	var height: float = ground.surface_y
	var surface: String = ground.material
	if surface == "water" and point.y <= height + 0.04:
		kind = WATER
		normal = Vector3.UP
		point = Vector3(at.x, height, at.z)
		contact = at.y >= height - Tuning.RADIUS
		imprint = contact
		return
	if not state.grounded:
		return
	# The still lake draws its own wake, so the ball only throws drops and leaves no tread.
	var map = _terrain.map() if _terrain.has_method("map") else null
	if map != null and LakeRows.wet(str(map.get("title")), Vector2(at.x, at.z), height):
		kind = WATER
		on_lake = true
		_water = "cave_splash"
		point.y = height + SpillwayWake.FILM_M
		return
	# The thin wash covers dry ground without changing its gameplay material.
	# Its moving surface already paints the foam, including the entry ring.
	if WorldFx.on_water() and absf(point.y - height) <= 0.32:
		kind = WATER
		point.y = height + SpillwayWake.FILM_M
		return
	# The shown shell can still be closing the last handspan on the first
	# contact frame. Seat the shadow, pressure ring and tread on the same rock.
	if absf(point.y - height) <= 0.32:
		point.y = height
	if _world != null and _world.get("cinder_heat") != null and not _world.cinder_heat.material_at(at).is_empty():
		surface = "slag"
	elif absf(point.y - height) > 0.32:
		kind = METAL
		_dust = DustRows.PLAIN
		return
	elif _terrain.has_method("park_ground"):
		var land = _terrain.park_ground(_terrain.stage)
		if land != null and land.has_method("finish_at"):
			surface = land.finish_at(point, surface)
	# A pool of pit or cave water is only a film on the ground. The ball throws dark drops and leaves rings, no tread.
	if state.on_floor():
		if MineWater.touch(at, state.planar_speed()):
			_water = "pool_splash"
		elif CavePool.touch(at, state.planar_speed()):
			_water = "cave_splash"
	if _water != "":
		_drips_until = _elapsed + DRIP_S
	if _elapsed < _drips_until:
		in_pool = true
		kind = WATER
		on_lake = true
		return
	kind = int(FINISH.get(surface, palette.get(surface, SAND)))
	_dust = DustRows.of("" if map == null else str(map.get("title")), surface, Vector2(at.x, at.z))
	# The sky parks count their rock and grass as cloud. Only the real cloud parts and closes behind the ball.
	paved = surface == "concrete"
	firm = kind == CLOUD and surface in FIRM
	imprint = state.on_floor() and normal.y >= 0.65 and (kind != METAL or drift > 0.35) and not firm


# Whether water stands or runs over this spot of the ground.
func over_water(at: Vector3) -> bool:
	if _terrain == null or not _terrain.has_method("material_at"):
		return false
	var ground: Dictionary = _terrain.material_at(at)
	if ground.is_empty() or at.y > ground.surface_y + 0.5:
		return false
	var map = _terrain.map() if _terrain.has_method("map") else null
	return ground.material == "water" or (map != null and LakeRows.wet(str(map.get("title")), Vector2(at.x, at.z), ground.surface_y))


func speed(state: BallState) -> float:
	return state.speed() if diving or vault > 0.0 else state.planar_speed()
