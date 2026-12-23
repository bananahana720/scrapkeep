extends Node3D
## The sound of the old works: bent steel that hums higher the faster a ball runs along it, water thrown up under it,
## and what breaks. tools/ace/works_sfx.py makes the files.

const FoleyAudio := preload("res://src/presentation/foley_audio.gd")

const DIR := "res://assets/audio/world/"
const ONE_SHOT_DB := {"works_door_burst": 2.0, "works_grate_burst": 1.0, "works_glass_burst": 0.0}
const HUM_DB := -7.0
const RUSH_DB := -11.0
## The hum starts at the first speed and is all there at the second.
const FROM_MPS := 7.0
const FULL_MPS := 58.0
const RISE_S := 0.12
const FALL_S := 0.35
const SILENT := 0.004

var _works: Node3D
var _wet := {}
var _hum: AudioStreamPlayer3D
var _rush: AudioStreamPlayer3D
var _ride := 0.0
var _wash := 0.0


static func one_shot(id: String, parent: Node, at: Vector3) -> void:
	var stream := FoleyAudio.looped_wav(DIR + id + ".wav")
	if stream == null:
		return
	FoleyAudio.play_one_shot_at(parent, at, func(anchor: Node3D) -> AudioStreamPlayer3D:
		return FoleyAudio.spatial_player(id, stream, FoleyAudio.sfx_bus(), ONE_SHOT_DB[id], 24.0, 260.0, anchor))


## Listens to the ball in the channels of `works`, the park's PipeWorks.
func follow(works: Node3D, rows: Array) -> void:
	_works = works
	for row: Dictionary in rows:
		if float(row.get("flow_mps", 0.0)) > 0.0:
			_wet[String(row["id"])] = true
	_hum = _loop("works_channel_hum")
	_rush = _loop("works_channel_rush")


func _loop(id: String) -> AudioStreamPlayer3D:
	return FoleyAudio.spatial_player(id, FoleyAudio.looped_wav(DIR + id + ".wav", true), FoleyAudio.sfx_bus(), -80.0, 30.0, 120.0, self)


func _process(delta: float) -> void:
	var rider: Node3D = _works.rider()
	if rider == null or not is_instance_valid(rider):
		return
	var ball: Vector3 = rider.shown_position()
	var channel: String = _works.channel_under(ball)
	var speed: float = rider.state.velocity.length()
	var share := clampf(inverse_lerp(FROM_MPS, FULL_MPS, speed), 0.0, 1.0)
	_ride = _settle(_ride, share if channel != "" else 0.0, delta)
	_wash = _settle(_wash, share if _wet.has(channel) else 0.0, delta)
	position = ball
	_voice(_hum, _ride, HUM_DB, lerpf(0.62, 1.55, share), delta)
	_voice(_rush, _wash, RUSH_DB, lerpf(0.8, 1.35, share), delta)


static func _settle(now: float, goal: float, delta: float) -> float:
	return lerpf(goal, now, exp(-delta / (RISE_S if goal > now else FALL_S)))


static func _voice(player: AudioStreamPlayer3D, loud: float, db: float, pitch: float, delta: float) -> void:
	if loud < SILENT:
		player.stop()
		return
	player.volume_db = db + linear_to_db(sqrt(loud))
	player.pitch_scale = lerpf(player.pitch_scale, pitch, 1.0 - exp(-delta / 0.15))
	if not player.playing:
		player.play()
