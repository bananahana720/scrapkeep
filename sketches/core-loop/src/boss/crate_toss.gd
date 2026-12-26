extends Node3D

# In the furnace phase he clears his own hold at the ball. Every crate comes down on the spot
# the ball reaches if it keeps its line, so rolling on is no answer and any turn is.
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const CRATE := preload("res://assets/models/world_one/yard_crate.glb")
const WRECK := preload("res://assets/models/world_one/yard_crate_broken.glb")
const ATTACK := "crate"
const SOURCE := "brindle_crate"
const RADIUS := 4.0
const REACH := 3.4
const WARN := 1.5
const LIVE := 0.1
const SIZE := 2.4
const PEAK := 9.0
const LIFT := 3.6
const WRECK_S := 2.2
# He bends down for the next one in between.
const PAUSE := 4.5
# How far out he can throw.
const FAR := 57.0

var thrown := 0
var _burst: Callable
var _next := INF
var _way := 0.0
var _straight := true
var _air: Array[Dictionary] = []


func build(burst: Callable) -> void:
	name = "CrateToss"
	_burst = burst
	for scene: PackedScene in [CRATE, WRECK]:
		var piece := scene.instantiate() as Node3D
		piece.scale = Vector3.ONE * _fit(piece)
		LoosePaint.prepare(piece, self)
		piece.free()


func open(first: float) -> void:
	_next = first


func close() -> void:
	_next = INF
	for row in _air:
		row.crate.queue_free()
	_air.clear()


func due(clock: float) -> bool:
	return clock >= _next


# Books the throw and the pause after it.
func throw(mark, deck: Node3D, from: Vector3, clock: float) -> void:
	thrown += 1
	_next = clock + PAUSE
	var crate := CRATE.instantiate() as Node3D
	add_child(crate)
	crate.scale = Vector3.ONE * _fit(crate)
	LoosePaint.wear(crate)
	crate.global_position = deck.to_global(from)
	_air.append({"mark": mark, "crate": crate, "deck": deck, "from": from})


# No place is free of iron, so this one stays on the deck.
func skip(clock: float) -> void:
	_next = clock + PAUSE


# Is the whole ring on ground where no iron lies? `iron` holds the bands, `cold` knows the quarters that are shut off.
static func dry(arena, at: Vector3, iron: Array[Vector2], cold: Callable) -> bool:
	var out: float = arena.radius_of(at)
	var turn: float = arena.angle_of(at)
	for band in iron:
		if out + RADIUS <= band.x or out - RADIUS >= band.y:
			continue
		for i in 17:
			var spot := at
			if i > 0:
				spot += arena.dir(turn + i * TAU / 8.0) * RADIUS * (1.0 if i <= 8 else 0.5)
			var r: float = arena.radius_of(spot)
			if r > band.x and r < band.y and not cold.call(spot):
				return false
	return true


# The dry place nearest to `want` on its spoke, or INF. Once he has moved a throw in or out he stays with that
# side, so the edge does not jump across the iron while it slides.
func place(arena, want: Vector3, near: Callable, iron: Array[Vector2], cold: Callable) -> Vector3:
	if near.call(want) and dry(arena, want, iron, cold):
		return want
	var turn: float = arena.angle_of(want)
	var out: float = arena.radius_of(want)
	var best := Vector3.INF
	var least := INF
	for way: float in [1.0, -1.0]:
		for i in range(1, ceili(FAR * 2.0)):
			var r := out + way * i * 0.5
			var cost := i * 0.5 + (0.0 if _way == 0.0 or _way == way else FAR)
			if r < 0.0 or r > FAR or cost >= least:
				break
			var at: Vector3 = arena.point_at(turn, r)
			if near.call(at) and dry(arena, at, iron, cold):
				best = at
				least = cost
				break
	if best != Vector3.INF:
		_way = signf(arena.radius_of(best) - out)
	return best


# The edge slides out from under the ball. Where iron lies in between it comes round on the dry ring instead.
func begin(arena, ball: Vector3, spot: Vector3, iron: Array[Vector2], cold: Callable) -> void:
	_straight = true
	for i in 9:
		_straight = _straight and dry(arena, ball.lerp(spot, i / 8.0), iron, cold)


func slide(arena, ball: Vector3, spot: Vector3, share: float) -> Vector3:
	var way := smoothstep(0.0, 1.0, share)
	if _straight:
		return ball.lerp(spot, way)
	return arena.point_at(lerp_angle(arena.angle_of(ball), arena.angle_of(spot), way), arena.radius_of(spot))


func forget() -> void:
	_way = 0.0


static func _fit(crate: Node3D) -> float:
	var widest := 0.1
	for mesh: MeshInstance3D in crate.find_children("*", "MeshInstance3D", true, false):
		widest = maxf(widest, mesh.get_aabb().get_longest_axis_size())
	return SIZE / widest


# He lifts it over his head while the edge slides. From the stop it flies, and it lands with the last bar.
func step(delta: float) -> Array[Vector3]:
	var landed: Array[Vector3] = []
	var still: Array[Dictionary] = []
	for row in _air:
		var mark = row.mark
		var crate: Node3D = row.crate
		if not is_instance_valid(mark) or (mark.is_done() and not mark.is_live() and mark.age < mark.warn_seconds):
			crate.queue_free()
			continue
		var held: Vector3 = row.deck.to_global(row.from + Vector3.UP * LIFT * smoothstep(0.0, maxf(mark.aim_seconds, 0.1), mark.age))
		var f: float = mark.fill_fraction()
		var down: Vector3 = mark.centre + Vector3.UP * SIZE * 0.4
		crate.global_position = held.lerp(down, f) + Vector3.UP * PEAK * 4.0 * f * (1.0 - f)
		if f > 0.0:
			crate.rotate_x(4.6 * delta)
			crate.rotate_y(2.1 * delta)
		if f < 1.0:
			still.append(row)
			continue
		landed.append(mark.centre)
		_break(crate, mark.centre)
	_air = still
	return landed


func _break(crate: Node3D, at: Vector3) -> void:
	crate.queue_free()
	var planks := WRECK.instantiate() as Node3D
	add_child(planks)
	planks.scale = Vector3.ONE * _fit(planks)
	LoosePaint.wear(planks)
	planks.global_position = at
	planks.rotation.y = at.x
	var tween := planks.create_tween()
	tween.tween_interval(WRECK_S)
	tween.tween_property(planks, "scale", Vector3.ONE * 0.01, 0.3)
	tween.tween_callback(planks.queue_free)
	_burst.call(self, "slam_dust", at, 14)
	_burst.call(self, "brass_spark", at + Vector3.UP * 0.5, 16)
