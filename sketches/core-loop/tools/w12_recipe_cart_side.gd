extends "res://tools/w12_side_rig.gd"

const Beacon := preload("res://src/core/beacon.gd")

const CART_SCALE := 2.2
const TODAY_SOCKETS := [Vector3(-0.74, 0.3, -0.95), Vector3(0.74, 0.3, -0.95), Vector3(-0.74, 0.3, 0.95), Vector3(0.74, 0.3, 0.95)]
const VIEWS := {
	"cart": {"gap": 9.0, "arena": [Vector3(0, 9, 30), Vector3(0, 1.5, 0)], "hero": [Vector3(7.5, 5.5, -5.0), Vector3(0, 1.9, -1.2)]},
	"beacon": {"gap": 16.0, "arena": [Vector3(0, 16, 62), Vector3(0, 9, 0)], "hero": [Vector3(14, 12, 24), Vector3(0, 10, 0)],
		"clamp": [Vector3(9, 8, 15), Vector3(0, 6.5, 0)]},
}
const LAYER_RANGE := {"cart": [[40.0, 4.0], [15.0, 3.0]], "beacon": [[60.0, 8.0], [35.0, 5.0]]}
const RANGE_DISTANCES := {"cart": [8.0, 20.0, 45.0], "beacon": [10.0, 30.0, 70.0]}
const TOGGLE_DISTANCE := {"cart": 20.0, "beacon": 45.0}
const FADE_DISTANCES := {"cart": [], "beacon": [56.0, 60.0, 62.0, 64.0, 66.0, 67.0, 68.0, 69.0]}


func _default_subject() -> String:
	return "cart"


func _layer_scale(subject: String) -> float:
	return CART_SCALE if subject == "cart" else 1.0


func _after_slots(subject: String, fresh: Node3D) -> void:
	if subject == "beacon":
		_state(fresh, "beacon_open")


func _extra_side_shots(subject: String, cam: Camera3D, _today: Node3D, fresh: Node3D, _ref: Image, heroes: Array, _balls: Array[MeshInstance3D], view: Dictionary, out: String, tag: String) -> void:
	if subject != "beacon":
		return
	var hero: Array = view["hero"]
	_state(fresh, "beacon_sealed")
	var sealed: Image = await _shot(cam, fresh.position + hero[0], fresh.position + hero[1], out.path_join("%s_hero_sealed.png" % tag))
	heroes.insert(2, sealed)
	var clamp: Array = view["clamp"]
	await _shot(cam, fresh.position + clamp[0], fresh.position + clamp[1], out.path_join("%s_clamp.png" % tag))


func _build_subject(subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	if subject == "cart":
		var body: Node3D = (load("res://assets/models/dig_mechanical/cart_body.glb") as PackedScene).instantiate()
		body.scale = Vector3.ONE * CART_SCALE
		today.add_child(body)
		for socket in TODAY_SOCKETS:
			var wheel: Node3D = (load("res://assets/models/dig_mechanical/cart_wheel.glb") as PackedScene).instantiate()
			wheel.position = socket * CART_SCALE
			wheel.scale = Vector3.ONE * CART_SCALE
			today.add_child(wheel)
		var ore_body := _glb(args["body"])
		if ore_body == null:
			return -1
		ore_body.scale = Vector3.ONE * CART_SCALE
		fresh.add_child(ore_body)
		var sockets := 0
		for socket: Node3D in ore_body.find_children("socket_wheel_*", "Node3D", true, false):
			var wheel := _glb(args["wheel"])
			if wheel == null:
				return -1
			wheel.position = _local(socket, ore_body) * CART_SCALE
			wheel.scale = Vector3.ONE * CART_SCALE
			fresh.add_child(wheel)
			sockets += 1
		return sockets
	var old := Beacon.new()
	old.sealed = false
	today.add_child(old)
	old.setup()
	var frame := _glb(args["body"])
	if frame == null:
		return -1
	fresh.add_child(frame)
	var lens_sockets := 0
	for socket: Node3D in frame.find_children("socket_lens", "Node3D", true, false):
		var lens := _glb(args["lens"])
		if lens == null:
			return -1
		lens.position = _local(socket, frame)
		fresh.add_child(lens)
		lens_sockets += 1
	return lens_sockets
