extends SceneTree

const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Projectile := preload("res://src/combat/projectile.gd")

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
			var own := true
			for look in looks:
				own = own and looks[look] != first_layers.get(look)
			_t.check("a later shell's mark layers draw with materials of their own", own and looks.has("plain"), str(looks.keys()))
			_t.check("a later shell's rim draws with a material of its own", rim != first_rim)
		var ring: Node = shell.ring
		shell.free()
		ring.free()
	var held: Material = Threat.Painter._held_looks.get("plain")
	_t.check("the plain mark look is held after its marks are freed", held != null and held == first_layers.get("plain"))
	_t.check("the shell rim look is held after its shells are freed", Projectile._held_rim != null and Projectile._held_rim == first_rim)
	quit(_t.verdict())


func _looks(painter) -> Dictionary:
	var out := {}
	for layer in painter._layers:
		var mat = painter._layers[layer].material_override
		if mat is StandardMaterial3D:
			var look := "striped" if mat.albedo_texture != null else "plain"
			if not out.has(look):
				out[look] = mat
	return out
