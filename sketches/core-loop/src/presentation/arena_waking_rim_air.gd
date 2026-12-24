extends Node3D

# A few pale streaks round a ball that the rim of the Waking pushes back in. They run inwards, only while it pushes. They
# shine on nothing and glow by themselves in no way: air with dust in it.

const Palette := preload("res://src/core/palette.gd")

const COUNT := 7
const LONG := 1.7
const WIDE := 0.05
# How far a streak runs, how long that takes, and how far beside the ball it does.
const RUNS := 2.8
const EVERY := 0.4
const BESIDE := 1.35
const PALE := Color("d8cfbc")
const DENSEST := 0.42

var _view := MultiMeshInstance3D.new()
var _shown := 0.0
var _age := 0.0


func _init() -> void:
	name = "RimAir"
	var paint := Palette.unshaded(Color(Color.WHITE, 0.99))
	paint.vertex_color_use_as_albedo = true
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(paint)
	# Two blades across each other, so that a streak is a line from every side. They end in points.
	for across: Vector3 in [Vector3.UP, Vector3.BACK]:
		for at: Vector3 in [Vector3(-0.5, 0, 0), across * 0.5, Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), across * -0.5]:
			surface.set_color(Color.WHITE)
			surface.add_vertex(at)
	_view.multimesh = MultiMesh.new()
	_view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_view.multimesh.use_colors = true
	_view.multimesh.mesh = surface.commit()
	_view.multimesh.instance_count = COUNT
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.custom_aabb = AABB(Vector3.ONE * -6.0, Vector3.ONE * 12.0)
	add_child(_view)
	visible = false


# Called on every tick with the place of the ball and the level way inwards.
func blow(ball: Vector3, inward: Vector3, pushing: bool, delta: float) -> void:
	_shown = move_toward(_shown, float(pushing), delta * (12.0 if pushing else 6.0))
	visible = _shown > 0.0
	if not visible:
		return
	_age += delta
	global_transform = Transform3D(Basis(inward, Vector3.UP, inward.cross(Vector3.UP)), ball)
	for i in COUNT:
		var way := fposmod(_age / EVERY + i * 0.381966, 1.0)
		# From one side over the top to the other. None runs through the deck.
		var turn := lerpf(-0.25, PI + 0.25, i / (COUNT - 1.0))
		var far := BESIDE + 0.3 * float(i % 2)
		_view.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(LONG, WIDE, WIDE)),
			Vector3((way - 0.5) * RUNS, sin(turn) * far, cos(turn) * far)))
		_view.multimesh.set_instance_color(i, Color(PALE, DENSEST * _shown * sin(PI * way)))


func blows() -> bool:
	return _shown > 0.0
