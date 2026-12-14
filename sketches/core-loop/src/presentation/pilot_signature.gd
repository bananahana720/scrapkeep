extends Node3D

const Crests := preload("res://src/presentation/pilot_crests.gd")
const Gauntlets := preload("res://src/presentation/tarn_gauntlets.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _crests: Array[Node3D] = []
var _flex := 0.0
var _kick := 0.0
var _deployed := false
var _gauntlets: Gauntlets
var _record: Dictionary


static func fit(record: Dictionary, context) -> void:
	var id: String = record["class"]
	if not Crests.FITTINGS.has(id):
		return
	var pod := record.pod as Node3D
	if pod.has_node("PilotSignature"):
		return
	var rig := new()
	rig.name = "PilotSignature"
	pod.add_child(rig)
	rig._record = record
	rig._crests = Crests.mount(record.pilot, id)
	rig._flex = Crests.FITTINGS[id].flex
	var events := context.get("events") as GameEvents
	if events == null:
		return
	events.shot_fired.connect(rig._pulse.bind(0.65).unbind(3))
	events.slot_cast.connect(rig._pulse.bind(1.0).unbind(3))
	events.slammed.connect(rig._pulse.bind(1.0).unbind(3))
	events.jumped.connect(rig._pulse.bind(0.8).unbind(1))
	events.ultimate_started.connect(rig._deploy.bind(true).unbind(5))
	events.ultimate_landed.connect(rig._deploy.bind(false).unbind(4))
	events.ultimate_cancelled.connect(rig._reset.unbind(3))
	events.stage_content_cleared.connect(rig._reset.unbind(1))
	events.player_died.connect(rig._reset)
	if Crests.FITTINGS[id].get("gauntlets", false):
		rig._gauntlets = Gauntlets.fit(pod, events, context.get("spawner"))
	rig.step(0.0)


func _pulse(force: float) -> void:
	_kick = maxf(force, _kick)


func _deploy(active: bool) -> void:
	_deployed = active
	_pulse(1.0)


func _reset() -> void:
	_deployed = false
	_kick = 0.0
	for crest in _crests:
		crest.rotation.z = 0.0
	if _gauntlets != null:
		_gauntlets.reset()
		step(0.0)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	var reduced := MotionPrefs.reduced_motion or bool(_record.get("reduced_pref", false))
	if _kick > 0.0 or _deployed:
		_kick = move_toward(_kick, 0.0, delta * 3.8)
		var fold := _flex * (_kick * _kick - (0.7 if _deployed else 0.0))
		for crest in _crests:
			crest.rotation.z = -signf(crest.position.x) * fold * (0.18 if reduced else 1.0)
	if _gauntlets != null:
		var speed: float = _record.player.planar_velocity().length()
		_gauntlets.step(delta, speed, reduced)
