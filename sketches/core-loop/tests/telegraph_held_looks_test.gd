extends SceneTree

const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Projectile := preload("res://src/combat/projectile.gd")

# A lobber volley rebuilt two shader looks on the 4080 every time it came after the last shell had
# gone (about 5 ms each in the physics tick, #512 probe on a542e400): each mark layer's
# StandardMaterial3D and each shell's rim material is its own, and Godot frees a look's shader with
# the last material that uses it. The first material of each look is held for the session, so once
# every ring and shell is freed a material of each look still stands, and later marks still get
# materials of their own (tint() and the rim pulse write them). A shell's stripes are driven
# (shared ShaderMaterials), so its line layers draw the plain look.

var _t := T.new("telegraph_held_looks_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Ball:
	func ball_position() -> Vector3:
		return Vector3(500.0, 1.0, 500.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Line layers now draw through ThreatBatchPool's pooled ShaderMaterials (cached for the
	# session so freeing a lobber volley never drops and recompiles their shaders), while per-painter
	# tint() stays isolated via MultiMesh instance colour. Each shell's rim still keeps its own
	# StandardMaterial3D with the first held on Projectile._held_rim.
	Threat.set_look("haze")
	var world := Node3D.new()
	root.add_child(world)
	var first_layers := {}
	var first_rim: Material
	for volley in 2:
		var shell := Projectile.new()
		world.add_child(shell)
		shell.setup(Ball.new(), Flat.new(), world, func() -> bool: return true, Vector3(10.0, 8.0, 4.0), Vector3(-6.0, 0.0, 9.0), 1.6)
		var looks := _looks(shell.ring.painter())
		var rim: Material = shell.get_node("BatRim").material_override
		if volley == 0:
			first_layers = looks
			first_rim = rim
		else:
			var reused := not looks.is_empty() and looks.keys() == first_layers.keys()
			for layer in looks:
				reused = reused and looks[layer] != null and looks[layer] == first_layers.get(layer)
			_t.check("a later shell's batched line layers reuse the pooled shader materials", reused and looks.has("base"), str(looks.keys()))
			_t.check("a later shell's rim draws with a material of its own", rim != first_rim)
		var ring: Node = shell.ring
		shell.free()
		ring.free()
	var held_all := not first_layers.is_empty()
	for layer in first_layers:
		var mat: Material = first_layers[layer]
		# Reference count >= 2 proves the pool still holds the material outside this local dictionary.
		held_all = held_all and is_instance_valid(mat) and mat.get_reference_count() >= 2
	_t.check("the batched line mark materials stay held after their marks are freed", held_all, str(first_layers.keys()))
	_t.check("the shell rim look is held after its shells are freed", Projectile._held_rim != null and Projectile._held_rim == first_rim)
	# Per-instance tint independence: two live rings sharing the pooled fill material keep distinct tints.
	var ring_a: Node3D = Telegraph.ring(world, Flat.new(), Threat.Type.INSTANT, Vector3(0.0, 0.0, 0.0), 4.0)
	var ring_b: Node3D = Telegraph.ring(world, Flat.new(), Threat.Type.INSTANT, Vector3(12.0, 0.0, 0.0), 4.0)
	var col_a := Color(0.95, 0.25, 0.15, 0.8)
	var col_b := Color(0.2, 0.8, 0.35, 0.45)
	ring_a.painter().tint("fill", col_a)
	ring_b.painter().tint("fill", col_b)
	var a_fill: Dictionary = ring_a.painter().drawn_layers().get("fill", {})
	var b_fill: Dictionary = ring_b.painter().drawn_layers().get("fill", {})
	_t.check("concurrent pooled fills keep independent tints while sharing one material",
		a_fill.get("material") != null and a_fill.get("material") == b_fill.get("material")
		and (a_fill.get("tint", Color.BLACK) as Color).is_equal_approx(col_a)
		and (b_fill.get("tint", Color.BLACK) as Color).is_equal_approx(col_b),
		"a=%s b=%s" % [a_fill.get("tint"), b_fill.get("tint")])
	ring_a.free()
	ring_b.free()
	world.free()
	quit(_t.verdict())


# Non-driven batched mark layers' pooled materials, read through the Painter public API.
func _looks(painter) -> Dictionary:
	var out := {}
	var layers: Dictionary = painter.drawn_layers()
	for layer in layers:
		var info: Dictionary = layers[layer]
		if bool(info["batched"]) and info["material"] != null:
			out[layer] = info["material"]
	return out
