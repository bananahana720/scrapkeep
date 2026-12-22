extends Node

# Lets the double beat fall. It comes to the ball and never makes it wait: a place it frees is due
# when the ball is about to arrive, so that the second blow lands FREE_AHEAD_S before it does.
const BeatRows := preload("res://src/world/beat_rows.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")

const FREE_AHEAD_S := 0.45
const FREE_AHEAD_SPREAD_S := 0.25
const MIN_CLOSING_MPS := 6.0
const PASS_M := 14.0
const REST_S := 60.0

var ctx
var fallen: Array[Dictionary] = []
var _rows: Array = []
var _clock := 0.0
var _last_s := -REST_S
var _fight := false


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "BeatWatch"
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.warden_engaged.connect(func(_stage: int): _fight = true)
	ctx.events.beacon_unsealed.connect(func(_stage: int): _fight = false)


func _on_stage_entered(stage: int, _retry: bool) -> void:
	_clock = 0.0
	_last_s = -REST_S
	_fight = false
	fallen.clear()
	ctx.deep_beat.drop()
	var map = ctx.terrain.map()
	_rows = roll(String(map.park.get("map", "")) if "park" in map else "", int(ctx.run.run_seed), stage)


# The run's number decides which places the beat comes to, so the same run hears the same beats.
static func roll(map_id: String, run_seed: int, stage: int) -> Array:
	return BeatRows.of(map_id).filter(func(row: Dictionary) -> bool:
		if row.get("always", false):
			return true
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("deep_beat:%d:%d:%s" % [run_seed, stage, row["id"]])
		return rng.randf() < BeatRows.CHANCE)


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	ctx.deep_beat.step(delta, Engine.time_scale)
	if not ctx.flow.in_stage() or ctx.player == null or ctx.player.frozen():
		return
	_clock += delta
	if _rows.is_empty() or _fight or ctx.deep_beat.falling():
		return
	var ball: Vector3 = ctx.player.shown_position()
	var velocity: Vector3 = ctx.player.state.velocity
	for row: Dictionary in _rows:
		if not _due(row, Vector2(ball.x, ball.z), Vector2(velocity.x, velocity.z)):
			continue
		_rows.erase(row)
		_last_s = _clock
		ctx.deep_beat.fall(String(row["id"]), ball)
		fallen.append({"id": row["id"], "s": _clock, "ball": ball, "speed": velocity.length()})
		return


func _due(row: Dictionary, ball: Vector2, velocity: Vector2) -> bool:
	if row.has("after_s"):
		return _clock >= float(row["after_s"])
	if _clock - _last_s < REST_S:
		return false
	var to: Vector2 = row["at"] - ball
	if row.has("near_m"):
		return to.length() <= float(row["near_m"])
	return due_on_arrival(to, velocity, float(ctx.deep_beat.upcoming()["in_s"]))


# True when a beat asked for now frees the place just before a ball `to` away gets there.
static func due_on_arrival(to: Vector2, velocity: Vector2, first_in_s: float) -> bool:
	var speed := velocity.length()
	if speed < MIN_CLOSING_MPS or absf(to.cross(velocity / speed)) > PASS_M:
		return false
	var ahead := to.dot(velocity / speed) / speed - first_in_s - DeepBeat.GAP_S
	return absf(ahead - FREE_AHEAD_S) <= FREE_AHEAD_SPREAD_S
