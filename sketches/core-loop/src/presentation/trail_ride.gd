extends Node3D

# Riding a track in the ground (core/trail.gd). Whoever comes onto its first metres at speed and stays by it draws a
# teal line beside the old one, as far as they get. It ends where the ball was too slow or stayed away too long, so the
# place shows what went wrong, and it still lies there in the next run. How the ball keeps up, on the ground, over it or
# on the rope, is the player's. Nothing here touches the ball or the lens.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const Trail := preload("res://src/core/trail.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")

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

var _ctx: RefCounted
var _park := ""
var _lines: Array[Dictionary] = []


func setup(ctx: RefCounted) -> void:
	name = "TrailRide"
	use(ctx)
	ctx.events.stage_entered.connect(_on_stage_entered)


func use(ctx: RefCounted) -> void:
	_ctx = ctx


func _on_stage_entered(stage: int, _retry: bool) -> void:
	var map: RefCounted = _ctx.terrain.map_for(stage)
	var park: Dictionary = map.park if "park" in map else {}
	watch(String(park.get("map", "")), park.get("trace_rows", []))
	for line in _lines:
		_draw(line, stage, park)
	if stage == 1:
		_hang_gift()


func watch(park: String, rows: Array) -> void:
	_park = park
	for line in _lines:
		if line.has("home"):
			line.home.queue_free()
	_lines.clear()
	if not Trail.parts().has(park):
		return
	for row: Dictionary in rows:
		if row["kind"] == "track":
			var way := GroundTraces.way(row["points"])
			_lines.append({"id": row["id"], "points": row["points"], "way": way, "long": way.get_baked_length(), "rides": false, "reach": 0.0, "away_s": 0.0, "slowest": 0.0})


# One of the first three hooks. A park's own standing gift hangs on the last one.
func _hang_gift() -> void:
	var run: RefCounted = _ctx.run
	if not run.start_pick_pending():
		return
	var part := Trail.gift(_ctx.profile, run.run_seed, run.start_pick_options())
	if part != "":
		run.hold_in_start_pick(part, 0)
		Trail.gift_taken_up(_ctx.profile)


func _physics_process(delta: float) -> void:
	if _lines.is_empty() or not _ctx.flow.in_play():
		return
	var at: Vector3 = _ctx.player.shown_position()
	var velocity: Vector3 = _ctx.player.planar_velocity()
	step(Vector2(at.x, at.z), Vector2(velocity.x, velocity.z), delta)


func step(at: Vector2, velocity: Vector2, delta: float) -> void:
	for line in _lines:
		var way: Curve2D = line.way
		var along := way.get_closest_offset(at)
		var beside := at.distance_to(way.sample_baked(along)) <= BESIDE_M
		var speed := velocity.length()
		if not line.rides:
			var ahead := way.sample_baked(minf(along + 1.0, line.long)) - way.sample_baked(minf(along, line.long - 1.0))
			if not beside or along > JOIN_M or speed < Trail.RANKS_MPS[0] or velocity.dot(ahead) <= 0.0:
				continue
			line.rides = true
			line.reach = along
			line.away_s = 0.0
			line.slowest = speed
		line.slowest = minf(line.slowest, speed)
		if beside and along > line.reach:
			line.reach = along
			line.away_s = 0.0
		else:
			line.away_s += delta
		_light(line, line.reach, 1.0)
		if line.slowest < Trail.RANKS_MPS[0] or line.away_s > AWAY_S:
			_end(line, line.reach / line.long, 0)
		elif line.reach >= line.long - END_M:
			_end(line, 1.0, Trail.rank_of(line.slowest))


func _end(line: Dictionary, far: float, rank: int) -> void:
	line.rides = false
	Trail.keep(_ctx.profile, _park, line.id, far, rank)
	ended.emit(_park, far, rank)
	if rank > 0:
		_ctx.events.moment_seen.emit("trail_ridden", {"by": "track", "id": line.id})


func _draw(line: Dictionary, stage: int, park: Dictionary) -> void:
	var terrain: RefCounted = _ctx.terrain
	var bed := GroundTraces.bed_of(line.points, park, terrain.ground_callable(stage), terrain.park_ground(stage).finish_at.bind("sand"))
	line.home = Node3D.new()
	add_child(line.home)
	line.tiles = GroundTraces.own_track(line.home, line.points, ASIDE_M, EventKinds.role_color("live"), bed.floor, bed.surface, ParkDefs.world_of(stage))
	for tile: Decal in line.home.get_children():
		tile.visible = false
	var best: Dictionary = Trail.kept(_ctx.profile).get(_park, {})
	if best.get("track") == line.id:
		_light(line, best["far"] * line.long, OLD_SHARE)


# The line lies as far as it was ever ridden, and glows as far as this run has.
func _light(line: Dictionary, to_m: float, share: float) -> void:
	if not line.has("tiles"):
		return
	var tile_m: float = line.long / line.tiles.size()
	for k in line.tiles.size():
		var tile: Decal = line.tiles[k]
		if tile != null and (k + 0.5) * tile_m <= to_m:
			tile.visible = true
			tile.modulate.a = share
			tile.emission_energy = GLOW * share
