extends Node

# What the double beat sounds like and what it moves on screen. The blows sit on the music's own
# grid; what stands about answers from where it stands, in the stuff of its world.
const EventKinds := preload("res://src/core/event_kinds.gd")

const WORLDS := 4
const BLOW_ID := "deep_beat"
const SHAKE_ID := "beat_shake_w%d_%d"
const DIP := 0.55
const DIP_S := 1.5
const HOP_M := [0.32, 0.62]
const HOP_REACH_M := 60.0
const HOP_CAP := 12
const LOOK_AHEAD_S := 0.9
const TREMBLE := [0.05, 0.11]
const DUST := [4, 9]

var ctx
var audio
var vfx
var props := Callable()
var _world := 1
var _booked := false


# `props_ref` answers with the small things of the stage, or null while there are none.
func setup(ctx_ref, audio_ref, vfx_ref, props_ref: Callable) -> void:
	ctx = ctx_ref
	audio = audio_ref
	vfx = vfx_ref
	props = props_ref
	name = "BeatShake"
	ctx.deep_beat.falls.connect(_on_falls)
	ctx.deep_beat.struck.connect(_on_struck)
	ctx.deep_beat.dropped.connect(_on_dropped)
	ctx.events.stage_entered.connect(_on_stage_entered)


static func sounds(world: int) -> Array[String]:
	return [BLOW_ID, SHAKE_ID % [world, 1], SHAKE_ID % [world, 2]]


func _on_stage_entered(stage: int, _retry: bool) -> void:
	_world = clampi(int(ctx.stages.world_of(stage)), 1, WORLDS)
	audio.warm(sounds(_world))


func _on_falls(beat: Dictionary) -> void:
	_booked = true
	audio.book("deep_beat", BLOW_ID, int(beat["at"]), linear_to_db(beat["strength"]))


# One recording holds both blows. Once the second has struck, its tail may ring out.
func _on_dropped(_beat: Dictionary) -> void:
	if _booked:
		audio.unbook(BLOW_ID)
	_booked = false


func _on_struck(blow: int, beat: Dictionary) -> void:
	if blow == 1:
		audio.dip(DIP, DIP_S)
	else:
		_booked = false
	var strength: float = beat["strength"]
	if ctx.camera != null:
		ctx.camera.shake(TREMBLE[blow - 1] * strength, 0.3)
	var ball: Vector3 = ctx.player.shown_position()
	var ahead: Vector3 = ball + ctx.player.state.velocity * LOOK_AHEAD_S
	var small = props.call()
	var hopped: Array = small.hop(ahead, HOP_REACH_M, HOP_CAP, HOP_M[blow - 1] * strength) if small != null else []
	for at: Vector3 in hopped:
		vfx.burst("dust", at, EventKinds.color("landed"), DUST[blow - 1])
	audio.play_at("beat_shake", hopped[0] if not hopped.is_empty() else ahead, linear_to_db(strength), 1.0, "SFX", SHAKE_ID % [_world, blow])
