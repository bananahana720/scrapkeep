extends Node3D

# Riding a track in the ground (core/trail.gd). Whoever comes onto its first metres at speed and stays by it draws a
# teal line beside the old one, as far as they get. It ends where the ball was too slow or stayed away too long, so the
# place shows what went wrong, and it still lies there in the next run. How the ball keeps up, on the ground, over it or
# on the rope, is the player's. Nothing here touches the ball or the lens.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const Trail := preload("res://src/core/trail.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Context := preload("res://src/core/context.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const Flow := preload("res://src/core/flow.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkGround := preload("res://src/world/park/park_terrain.gd")

const BESIDE_M := 12.0
const JOIN_M := 20.0
const END_M := 5.0
# As long as this a ball may get no farther along: a hop over a bank, a hook out and back.
const AWAY_S := 1.5
# Beside the old track, not on it.
const ASIDE_M := 2.6
# A line from an earlier run is paler than one of this run.
const OLD_SHARE := 0.35
const GLOW := 1.4

signal ended(park: String, far: float, rank: int)

var _ctx: Context
var _park := ""
var _lines: Array[Line] = []


class Line:
	var id := ""
	var points := []
	var way: Curve2D
	var long := 0.0
	var rides := false
	# How far along this ride got, for how long it has got no farther, and its slowest moment.
	var reach := 0.0
	var away_s := 0.0
	var slowest := 0.0
	var home: Node3D
	var tiles: Array[Decal] = []

	func _init(row: Dictionary) -> void:
		id = str(row["id"])
		points = row["points"]
		way = GroundTraces.way(points)
		long = way.get_baked_length()

	# The ball comes onto the first metres, fast enough and the way the track goes.
	func joined(along: float, velocity: Vector2) -> bool:
		var ahead := way.sample_baked(minf(along + 1.0, long)) - way.sample_baked(minf(along, long - 1.0))
		return along <= JOIN_M and velocity.length() >= Trail.RANKS_MPS[0] and velocity.dot(ahead) > 0.0

	func light(to_m: float, share: float) -> void:
		var tile_m := long / maxi(1, tiles.size())
		for k: int in tiles.size():
			var tile := tiles[k]
			if tile != null and (k + 0.5) * tile_m <= to_m:
				tile.visible = true
				tile.modulate.a = share
				tile.emission_energy = GLOW * share


func setup(ctx: Context) -> void:
	name = "TrailRide"
	_ctx = ctx
	var _wired := ctx.events.stage_entered.connect(_on_stage_entered)


func _on_stage_entered(stage: int, _retry: bool) -> void:
	var terrain: Terrain = _ctx.terrain
	var park: Dictionary = {}
	var laid: Variant = terrain.map_for(stage).get("park")
	if laid is Dictionary:
		park = laid
	var rows: Array = park.get("trace_rows", [])
	watch(str(park.get("map", "")), rows)
	for line in _lines:
		_draw(line, stage, park)


func watch(park: String, rows: Array) -> void:
	_park = park
	for line in _lines:
		if line.home != null:
			line.home.queue_free()
	_lines.clear()
	if not Trail.parts().has(park):
		return
	for row: Dictionary in rows:
		if row["kind"] == "track":
			_lines.append(Line.new(row))


# The places along each track that can be ridden here, for a tool or a test.
func places() -> Array:
	return _lines.map(func(line: Line) -> PackedVector2Array: return line.way.get_baked_points())


func rides(index: int) -> bool:
	return _lines[index].rides


# How many tiles of the player's own track lie there.
func lit(index: int) -> int:
	return _lines[index].tiles.filter(func(tile: Decal) -> bool: return tile != null and tile.visible).size()


func _physics_process(delta: float) -> void:
	if _lines.is_empty():
		return
	var flow: Flow = _ctx.flow
	if flow.in_play():
		var at := _ctx.player.shown_position()
		var velocity := _ctx.player.planar_velocity()
		step(Vector2(at.x, at.z), Vector2(velocity.x, velocity.z), delta)


func step(at: Vector2, velocity: Vector2, delta: float) -> void:
	for line in _lines:
		var along := line.way.get_closest_offset(at)
		var beside := at.distance_to(line.way.sample_baked(along)) <= BESIDE_M
		var speed := velocity.length()
		if not line.rides:
			if not beside or not line.joined(along, velocity):
				continue
			line.rides = true
			line.reach = along
			line.away_s = 0.0
			line.slowest = speed
		# Set down farther along, it has not ridden what lies between.
		if beside and along - line.reach > BESIDE_M + speed * (line.away_s + delta) * 2.0:
			line.rides = false
			continue
		line.slowest = minf(line.slowest, speed)
		if beside and along > line.reach:
			line.reach = along
			line.away_s = 0.0
		else:
			line.away_s += delta
		line.light(line.reach, 1.0)
		if line.slowest < Trail.RANKS_MPS[0] or line.away_s > AWAY_S:
			_end(line, line.reach / line.long, 0)
		elif line.reach >= line.long - END_M:
			_end(line, 1.0, Trail.rank_of(line.slowest))


func _end(line: Line, far: float, rank: int) -> void:
	line.rides = false
	var profile: Profile = _ctx.profile
	Trail.keep(profile, _park, line.id, far, rank)
	if rank > 0 and _ctx.progress is Progress:
		var progress: Progress = _ctx.progress
		progress.keep_profile()
	ended.emit(_park, far, rank)
	if rank > 0:
		_ctx.events.moment_seen.emit("trail_ridden", {"by": "track", "id": line.id})


# It lies as far as it was ever ridden, and glows as far as this run has.
func _draw(line: Line, stage: int, park: Dictionary) -> void:
	var terrain: Terrain = _ctx.terrain
	var drawn: ParkGround = terrain.park_ground(stage)
	var bed := GroundTraces.bed_of(line.points, park, terrain.ground_callable(stage), drawn.finish_at.bind("sand"))
	var ground: Callable = bed["floor"]
	var surface: Callable = bed["surface"]
	line.home = Node3D.new()
	add_child(line.home)
	line.tiles = GroundTraces.own_track(line.home, line.points, ASIDE_M, EventKinds.role_color("live"), ground, surface, ParkDefs.world_of(stage))
	for tile in line.tiles:
		if tile != null:
			tile.visible = false
	var profile: Profile = _ctx.profile
	var best: Dictionary = Trail.kept(profile).get(_park, {})
	if best.get("track") == line.id:
		var far: float = best["far"]
		line.light(far * line.long, OLD_SHARE)
