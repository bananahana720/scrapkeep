extends Node3D

# Stone that a ball runs into and does not break keeps the mark: chips in its own colour fly off, and a crack stays
# where it was hit. A second hit on the same spot makes that crack longer. Stone that would give way to a heavier ball
# shows a deeper crack that runs right across it. Nothing here touches the ball.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const Augments := preload("res://src/movement/augments.gd")

const KIND := "stone_marked"
# What stands as stone in a park, by its recipe, and the colour it breaks in: its own as it is drawn, a little lighter
# at most. A wall that can break has its own.
const STONES := {
	"anchor_hoodoo": Color(0.58, 0.55, 0.53),
	"anchor_basalt": Color(0.32, 0.28, 0.22),
	"anchor_cairn": Color(0.88, 0.87, 0.84),
}
const TILES := ["crack_a", "crack_b"]
const SPLIT := "split"
const MARKS := 10
const SPLITS := 4
const FULL_SPEED := 30.0
const FROM_SPEED := 9.0
# How large a crack is after a slow hit and after a full one, and how much a further hit adds, up to the last of these.
const SIZE := [0.75, 1.15]
const GROWS := 1.25
const GROWN_MAX := 1.6
const SAME_SPOT_M := 1.0
# The drawn stone does not lie quite where the solid one does: a post's face up to 0.8 m behind it, a wall's block a
# little in front. A crack reaches in no further than it must, or it would show on what stands behind. It reaches out
# only while the ball is away, or it would be drawn on the ball.
const DEEP_M := 1.8
const OUT_NEAR_M := 0.1
const OUT_FAR_M := 0.8
const BALL_AWAY_M := 2.6
const STEEP := 0.6
const REACH_M := 0.5
# A piece that broke takes the cracks on it along.
const PIECE_M := 4.5
const POWER := [0.4, 0.9]
const CRUMBS := 7
const DB := [-9.0, -1.0]
const PITCH := [1.15, 0.92]
const SPLIT_SOUND := "destructible_rock"

var ctx
var _vfx
var _audio
var _pools := {}


func setup(context, vfx, audio) -> void:
	ctx = context
	_vfx = vfx
	_audio = audio
	name = "StoneMarks"
	_pools = {false: _pool(TILES, MARKS), true: _pool([SPLIT], SPLITS)}
	ctx.events.bumped.connect(_on_bumped)
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: clear())
	ctx.events.world_fact.connect(func(kind: String, at: Vector3) -> void:
		if kind == "piece_shattered":
			_drop_near(at))


func clear() -> void:
	for pool: Array in _pools.values():
		for mark: Decal in pool:
			mark.hide()


# The cracks there are now, the oldest first.
func marks() -> Array:
	return (_pools[false] + _pools[true]).filter(func(mark: Decal) -> bool: return mark.visible)


# All of them are made at the start, so that the first hit loads nothing.
func _pool(tiles: Array, count: int) -> Array:
	var pool := []
	for k in count:
		var mark := GroundTraces.wall_mark(self, tiles[k % tiles.size()])
		mark.set_meta("wide", mark.size.x)
		mark.normal_fade = 0.3
		mark.hide()
		pool.append(mark)
	return pool


func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	if absf(normal.y) > STEEP:
		return
	var splits: bool = is_instance_valid(ctx.destructibles) and ctx.destructibles.stuff_near(at, REACH_M) == "rock"
	var colour: Color
	if splits:
		colour = ctx.destructibles.colour_near(at, REACH_M)
	else:
		var recipe := _recipe_at(at, normal)
		if not STONES.has(recipe):
			return
		colour = STONES[recipe]
	var share := clampf((speed - FROM_SPEED) / (FULL_SPEED - FROM_SPEED), 0.0, 1.0)
	if _audio != null:
		_audio.play_at(KIND, at, lerpf(DB[0], DB[1], share), lerpf(PITCH[0], PITCH[1], share), "SFX", SPLIT_SOUND if splits else "")
	_crack(splits, at, normal, colour, share)
	if _vfx != null:
		_vfx.impact_spray(at, normal, lerpf(POWER[0], POWER[1], share), {"form": CRUMBS, "color": colour, "idle_only": true})


# The body the ball ran into there.
static func struck(world: World3D, at: Vector3, normal: Vector3) -> Node:
	var ray := PhysicsRayQueryParameters3D.create(at + normal * REACH_M, at - normal * REACH_M, Augments.WORLD_MASK)
	var hit := world.direct_space_state.intersect_ray(ray)
	return hit["collider"] if not hit.is_empty() else null


func _recipe_at(at: Vector3, normal: Vector3) -> String:
	var body := struck(get_world_3d(), at, normal)
	var home: Node = body.get_parent() if body != null else null
	return String(home.get_meta("park_recipe", "")) if home != null else ""


func _crack(splits: bool, at: Vector3, normal: Vector3, colour: Color, share: float) -> void:
	var pool: Array = _pools[splits]
	var size := lerpf(SIZE[0], SIZE[1], share)
	for mark: Decal in pool:
		if mark.visible and (mark.get_meta("at") as Vector3).distance_to(at) < SAME_SPOT_M:
			_lay(mark, minf(maxf(float(mark.get_meta("size")) * GROWS, size), GROWN_MAX), OUT_NEAR_M)
			return
	# The oldest one goes to the new place.
	var mark: Decal = pool.pop_front()
	pool.push_back(mark)
	var up := Vector3.UP.slide(normal).normalized().rotated(normal, fposmod(at.x * 12.9 + at.y * 37.7 + at.z * 78.2, TAU))
	mark.global_basis = Basis(normal.cross(up), normal, up)
	mark.modulate = colour
	mark.set_meta("at", at)
	mark.set_meta("deep", DEEP_M)
	_lay(mark, size, OUT_NEAR_M)
	mark.show()


func _process(_delta: float) -> void:
	for pool: Array in _pools.values():
		for mark: Decal in pool:
			if mark.visible:
				var away := (mark.get_meta("at") as Vector3).distance_to(ctx.player.shown_position()) > BALL_AWAY_M
				var out := OUT_FAR_M if away else OUT_NEAR_M
				if out != float(mark.get_meta("out")):
					_lay(mark, mark.get_meta("size"), out)


func _lay(mark: Decal, size: float, out: float) -> void:
	mark.set_meta("size", size)
	mark.set_meta("out", out)
	var wide: float = float(mark.get_meta("wide")) * size
	var deep: float = mark.get_meta("deep")
	mark.size = Vector3(wide, deep + out, wide)
	mark.global_position = (mark.get_meta("at") as Vector3) + mark.global_basis.y * (out - deep) * 0.5


func _drop_near(at: Vector3) -> void:
	for mark: Decal in _pools[true]:
		if mark.visible and (mark.get_meta("at") as Vector3).distance_to(at) < PIECE_M:
			mark.hide()
