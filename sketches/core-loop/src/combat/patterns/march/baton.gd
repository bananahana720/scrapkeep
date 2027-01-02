extends Node3D

# The staff the leader of a marching figure beats time with: a mast over his back with a heavy drum head on it, seen over
# the whole figure. It rises through the beat and strikes on it. It marks who to ram, so it is cream.

const MusicBeat := preload("res://src/core/music_beat.gd")
const Palette := preload("res://src/core/palette.gd")

const MAST_M := 5.2
const STROKE_M := 1.5
const FALL_S := 0.8

var _mast := MeshInstance3D.new()
var _head := MeshInstance3D.new()
var _of: Node3D
var _gone := 0.0
## () -> float: how much of the beat is over.
var share := Callable()


func _init() -> void:
	name = "Baton"
	top_level = true
	visible = false
	var rod := CylinderMesh.new()
	rod.top_radius = 0.09
	rod.bottom_radius = 0.16
	rod.height = MAST_M
	rod.radial_segments = 8
	_mast.mesh = rod
	_mast.position.y = MAST_M * 0.5
	_mast.material_override = Palette.solid(Palette.STEEL_PLATE)
	var drum := CylinderMesh.new()
	drum.top_radius = 0.95
	drum.bottom_radius = 0.95
	drum.height = 0.7
	drum.radial_segments = 12
	_head.mesh = drum
	_head.material_override = Palette.solid(Palette.LEDGER_CREAM)
	add_child(_mast)
	add_child(_head)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func lead(who: Node3D) -> void:
	_of = who
	visible = who != null
	_gone = 0.0
	rotation = Vector3.ZERO


func leads() -> bool:
	return _of != null


## The leader is gone: the staff tips over and is taken away.
func fall() -> void:
	if _of != null:
		_of = null
		_gone = FALL_S


## Every frame.
func draw(delta: float) -> void:
	if not visible:
		return
	if _of == null:
		_gone -= delta
		rotation.x = (1.0 - maxf(_gone, 0.0) / FALL_S) * PI * 0.5
		visible = _gone > 0.0
		return
	if is_instance_valid(_of):
		global_position = _of.get_global_transform_interpolated().origin
	var over: float = share.call() if share.is_valid() else 0.0
	# Up slowly, down hard, and the blow falls on the beat.
	var high := smoothstep(0.0, 0.7, over) * (1.0 - smoothstep(0.86, 1.0, over))
	_head.position.y = MAST_M - STROKE_M * (1.0 - high)
