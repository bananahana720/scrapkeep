extends SceneTree

# Rule: at the Dam the first wash and the river's rush are both heard from the fall at the dam's foot, each once for
# every time the gates let the river go, at any frame rate. A rig without falls plays neither and carries on.
const T := preload("res://tests/support/t.gd")
const DamRig := preload("res://src/world/park/dam_rig.gd")
const Props := preload("res://src/world/park/park_recipes.gd").RecipeProps

const WASH := "sluice_gush_roar"
const RUSH := "dam_surge_rush"
const FOOT := Vector3(12.0, 3.0, -40.0)


class Ride:
	var profile := "dam"


class Ear:
	extends Node
	var heard := []

	func play_at(_kind: String, at: Vector3, _db := 0.0, _pitch := 1.0, _bus := "SFX", sound := "", _priority := -1, _shot := false) -> bool:
		heard.append([sound, at])
		return true


# A headless rig builds no water and no falls, so this one makes them as the drawn one does.
class WetRig:
	extends DamRig
	var falls := 3

	func _ready() -> void:
		set_physics_process(false)
		props = Props
		landmark = Node3D.new()
		_lake = MeshInstance3D.new()
		_spans = Node3D.new()
		for node: Node in [landmark, _lake, _spans]:
			add_child(node)
		for i in falls:
			var fall := Node3D.new()
			add_child(fall)
			fall.global_position = FOOT + Vector3(0.0, 20.0, 30.0) * i
			_races.append(fall)

	func release_gates(ride, heading: Vector3) -> void:
		super(ride, heading)
		_surface = ShaderMaterial.new()
		_water = MeshInstance3D.new()
		add_child(_water)

	func step(delta: float) -> void:
		_physics_process(delta)


var _t := T.new("dam_rush_test")
var _ear := Ear.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var was = Props.Anchor.WorldSound.audio
	root.add_child(_ear)
	Props.Anchor.WorldSound.audio = _ear
	for hz: int in [60, 90, 120]:
		var rig := _rig(3)
		_open(rig, hz)
		_t.eq("%d Hz: one wash, then one rush" % hz, _order(), [WASH, RUSH])
		_t.check("%d Hz: both come from the fall at the dam's foot" % hz, _places() == [FOOT, FOOT], str(_places()))
		rig.reset_gates()
		_open(rig, hz, DamRig.BREAKTHROUGH + 0.5)
		_t.eq("fixture: %d Hz: only the wash so far" % hz, _order(), [WASH])
		rig.reset_gates()
		_step(rig, hz, 9.0)
		_t.eq("%d Hz: a reset before the rush keeps it silent" % hz, _order(), [WASH])
		_open(rig, hz)
		_t.eq("%d Hz: the second attempt has both again" % hz, _order(), [WASH, RUSH])
		_t.check("%d Hz: from the same place" % hz, _places() == [FOOT, FOOT], str(_places()))
		rig.free()
	var bare := _rig(0)
	_open(bare, 60)
	_t.eq("without falls neither is heard", _order(), [])
	_t.eq("and the gates still open all the way", bare.openness, 1.0)
	bare.free()
	Props.Anchor.WorldSound.audio = was
	_ear.free()
	quit(_t.verdict())


func _rig(falls: int) -> WetRig:
	var rig := WetRig.new()
	rig.falls = falls
	root.add_child(rig)
	return rig


func _open(rig: WetRig, hz: int, seconds := 9.0) -> void:
	_ear.heard.clear()
	rig.release_gates(Ride.new(), Vector3.FORWARD)
	_step(rig, hz, seconds)


func _step(rig: WetRig, hz: int, seconds: float) -> void:
	for i in roundi(hz * seconds):
		rig.step(1.0 / hz)


func _order() -> Array:
	return _ear.heard.map(func(h): return h[0]).filter(func(s): return s in [WASH, RUSH])


func _places() -> Array:
	return _ear.heard.filter(func(h): return h[0] in [WASH, RUSH]).map(func(h): return h[1])
