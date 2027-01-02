extends RefCounted
# How the great ball looks, wherever it rolls: worn grey-brown stone with one side gone flat, a mended crack, a chain hole
# at each end of its axle and four riveted bands of bronze. A drawing only. What a ball touches is great_body.gd.

const BALL: PackedScene = preload("res://assets/models/world_four/track_great_ball.glb")
const BANDS: Array[String] = ["Band1", "Band2", "Band3", "Band4"]
const FINISH: ShaderMaterial = preload("res://assets/materials/track/track_finish.tres")


# Its parts are the stone and the bands, each a child of what comes back.
static func make() -> Node3D:
	var out: Node3D = BALL.instantiate()
	dress(out)
	return out


# Everything the track is built of has the one finish, and the model tells it which part is what.
static func dress(root: Node) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		view.material_override = FINISH


# So many bands still hold it, `heat` 0 to 1 is how hot it is and `loose` how much its bands give way.
static func show(ball: Node3D, bands: int, heat: float, loose: float) -> void:
	for i in BANDS.size():
		var band: MeshInstance3D = ball.get_node(BANDS[i])
		band.visible = i < bands
		for part: MeshInstance3D in [band] + band.get_children():
			part.set_meta(&"shown", {&"heat": heat, &"loose": loose})
			part.set_instance_shader_parameter("loose", loose)
			part.set_instance_shader_parameter("heat", heat)
	var stone: MeshInstance3D = ball.get_node("Stone")
	stone.set_instance_shader_parameter("heat", heat)
