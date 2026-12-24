extends Node

# Keeps the park's tick (ctx.work_tick, src/core/work_tick.gd) going. A park has one when its stage row says
# `"tick"`. With `"ends_with": "warden"` in it, the tick falls silent when that park's Warden does.
# The double beat always has the right of way: nothing comes late while it falls or when it may be close.
# A late tick waits until the player would notice it (late_sight.gd). In a park where that never happens none comes.
# One that stands still when a warning begins gives up at once.
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const BeatWatch := preload("res://src/world/beat_watch.gd")
const LateSight := preload("res://src/world/late_sight.gd")

# How far ahead a beat is looked for: the whole late tick, two seconds of peace and the beat's own lead.
const BEAT_AHEAD_S := 4.5
const BEAT_NEAR_M := 40.0
const HEARD_M := 70.0
# The share of a turn in which the cloth takes up the blow.
const CRACK_RISE := 0.08
const SOUND := "dry_tick"
const LOUD_DB := 13.0
const LATE_DB := 4.0

var ctx
# Whose rows are the beats still to come in this park.
var beats: BeatWatch
var sight := LateSight.new()
var _row := {}
var _crack := Vector2.ZERO


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "TickWatch"
	ctx.events.run_started.connect(func(_class_id: String): ctx.work_tick.reset())
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.beacon_unsealed.connect(func(_stage: int):
		if _row.get("ends_with", "") == "warden":
			ctx.work_tick.silence())
	ctx.work_tick.struck.connect(_sound)


func _on_stage_entered(stage: int, _retry: bool) -> void:
	var def: Dictionary = ctx.flow.stage_def()
	_row = def.get("tick", {})
	sight.reset()
	if def.has("tick"):
		ctx.work_tick.start(int(ctx.run.run_seed), stage)
	else:
		ctx.work_tick.leave()


func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.work_tick.going():
		return
	if not sight.step(delta, ctx, get_viewport().get_camera_3d()) or beat_may_come():
		ctx.work_tick.put_off(delta * 2.0)
	ctx.work_tick.step(delta, ctx.deep_beat.falling() or ctx.deep_beat.is_loose()
		or ctx.work_tick.holding() and sight.threatened(ctx))


func _process(_delta: float) -> void:
	if ctx == null:
		return
	var crack := crack_of(ctx.work_tick.drawn_work()) if ctx.work_tick.kept() and not MotionPrefs.reduced_motion else Vector2.ZERO
	if crack != _crack:
		_crack = crack
		RenderingServer.global_shader_parameter_set(&"tick_crack", crack)


# Nothing on the whole turn, so a late tick finds the cloth at rest.
static func crack_of(work: float) -> Vector2:
	var share := fposmod(work, 1.0)
	return Vector2(share, minf(share / CRACK_RISE, 1.0) * pow(1.0 - share, 2.0))


# A beat waits at a place and falls when the ball gets there, so nobody knows it early. Any such place counts
# that the ball is closing in on. A sure one also falls to a ball that creeps or stands near it. One that has
# just fallen and will fall again rests first, and does not count until then.
func beat_may_come() -> bool:
	if ctx.player == null or beats == null:
		return false
	var at: Vector3 = ctx.player.shown_position()
	var velocity: Vector3 = ctx.player.state.velocity
	var ball := Vector2(at.x, at.z)
	var going := Vector2(velocity.x, velocity.z)
	return beats.rows.any(func(row: Dictionary) -> bool:
		return row.has("at") and not _resting(row) and (beat_ahead(row["at"] - ball, going, float(row.get("near_m", 0.0)))
			or (beats.sure(row) and beat_at_hand(row["at"] - ball, going))))


func _resting(row: Dictionary) -> bool:
	return beats.clock_s + BEAT_AHEAD_S < float(beats.owed_s.get(row["id"], -BeatWatch.REST_S)) + BeatWatch.REST_S


static func beat_ahead(to: Vector2, going: Vector2, near_m := 0.0) -> bool:
	return to.dot(going) > 0.0 and to.length() < maxf(BEAT_NEAR_M, going.length() * BEAT_AHEAD_S) + near_m


# A slow ball, whichever way it rolls.
static func beat_at_hand(to: Vector2, going: Vector2) -> bool:
	return going.length() < BeatWatch.MIN_CLOSING_MPS and to.length() < maxf(BEAT_NEAR_M, BeatWatch.SLOW_NEAR_M)


# One dry knock from the nearest machine at work. The whole park ticks, one is enough to hear it.
func _sound(_turn: int, late: bool) -> void:
	if not is_instance_valid(ctx.destructibles) or ctx.player == null or ctx.root.get("presentation") == null:
		return
	var at: Vector3 = ctx.destructibles.nearest_at_work(ctx.player.shown_position(), HEARD_M)
	if at.is_finite():
		ctx.root.presentation.audio.play_at("work_tick", at, LOUD_DB + (LATE_DB if late else 0.0), 1.0, "SFX", SOUND)
