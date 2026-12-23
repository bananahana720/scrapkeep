extends SceneTree

const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# PF-52: a hostile landing's flash, crack ring and dust (TINTED_LAYERS) drew with no depth test in
# every look, so a landing behind a ridge painted the screen flat orange. In the clear and edges
# looks each tinted layer is now depth tested and moved DEPTH_PULL metres toward the eye; haze and
# classic keep the old draw. The pull lives in Painter, so the live fill of an INSTANT telegraph
# hung in the air, a plain Painter, gets it too. On the floor the fill is the ground light
# (ground_light.gd), which lights only what the depth buffer shows, so no ridge can be painted
# over: a floor mark and its landing hold a light and no painted fill.

var _t := T.new("threat_landing_depth_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


# The landing Flash a hostile INSTANT ring leaves in `world`.
func _landing(world: Node3D) -> Node3D:
	var ring := Telegraph.ring(world, Flat.new(), Threat.Type.INSTANT, Vector3(0.0, 0.0, -30.0), 4.0)
	ring.land()
	ring.free()
	for node in world.get_children():
		if node.get("_tone") != null and node.get("_fill") != null:
			return node
	return null


func _run() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 3.0, 0.0)
	cam.make_current()
	for look in ["clear", "edges", "haze", "classic"]:
		Threat.set_look(look)
		var world := Node3D.new()
		root.add_child(world)
		await process_frame
		var flash := _landing(world)
		_t.check("%s: a hostile INSTANT ring leaves a landing" % look, flash != null)
		if flash == null:
			world.free()
			continue
		await process_frame
		var layers: Dictionary = flash.drawn_layers()
		var lit := flash.get_children().any(func(node: Node) -> bool: return node is MeshInstance3D and node.get("strength") != null)
		_t.check("%s: the landing's fill is a light, not paint" % look, lit and not layers.has("fill"), str(layers.keys()))
		for layer in Threat.TINTED_LAYERS:
			if layer == "fill":
				continue
			_t.check("%s: the landing has a %s layer" % [look, layer], layers.has(layer))
			if not layers.has(layer):
				continue
			var info: Dictionary = layers[layer]
			var tested := bool(info["depth_tested"])
			var want: bool = look in ["clear", "edges"]
			_t.check("%s: the %s layer %s" % [look, layer, "is depth tested" if want else "keeps no depth test"], tested == want)
			var pull := float(info["depth_pull"])
			_t.check("%s: the %s layer %s" % [look, layer, "sits DEPTH_PULL metres toward the eye" if want else "stays where it was drawn"],
				absf(pull - Threat.DEPTH_PULL) < 0.001 if want else pull < 0.001, "pull %.3f m" % pull)
			if want:
				if bool(info["batched"]):
					var mat := info["material"] as ShaderMaterial
					var shader_ok := mat != null and mat.shader != null and mat.shader.code.contains("DEPTH_AWARE") \
						and absf(float(mat.get_shader_parameter("depth_pull")) - Threat.DEPTH_PULL) < 0.001
					_t.check("%s: the %s layer pulls %.1f m nearer the lens in the batch shader" % [look, layer, Threat.DEPTH_PULL], shader_ok)
				else:
					var verts: PackedVector3Array = info["vertices"]
					var lo := verts[0]
					var hi := verts[0]
					for v in verts:
						lo = lo.min(v)
						hi = hi.max(v)
					var gpos: Vector3 = info["global_position"]
					var before := (lo + hi) * 0.5
					var middle := before + gpos
					var line := (cam.global_position - middle)
					_t.check("%s: the %s layer's middle is %.1f m nearer the lens" % [look, layer, Threat.DEPTH_PULL],
						absf((cam.global_position - before).length() - line.length() - Threat.DEPTH_PULL) < 0.01)
		world.free()
	for look in ["clear", "edges", "haze", "classic"]:
		Threat.set_look(look)
		var world := Node3D.new()
		root.add_child(world)
		var ring := Telegraph.aerial_ring(world, Flat.new(), Threat.Type.INSTANT, Vector3(0.0, 0.0, -30.0), 4.0, 3.5)
		ring.set_progress(1.0)
		var hazard := Hazard.new()
		hazard.commit_annulus("pf52_test", Threat.Type.INSTANT, Vector3(0.0, 0.0, -30.0), Vector2(3.0, 6.0), 3.5, 1.0, 1.0)
		world.add_child(hazard)
		await process_frame
		await process_frame
		_owner_fill(look, "live INSTANT telegraph", ring.painter(), cam)
		var light: MeshInstance3D = hazard.light()
		_t.check("%s: the boss hazard's fill is a light, not paint" % look,
			light != null and light.visible and not hazard.painter().drawn_layers().has("fill"))
		world.free()
	Threat.set_look("haze")
	quit(_t.verdict())


# The fill layer of a Painter an owner (a telegraph, a boss hazard) made: depth tested and pulled
# DEPTH_PULL toward the eye in the soft looks, left alone in haze and classic.
func _owner_fill(look: String, who: String, painter, _cam: Camera3D) -> void:
	var layers: Dictionary = painter.drawn_layers() if painter != null else {}
	var has := layers.has("fill")
	_t.check("%s: the %s has a fill layer" % [look, who], has)
	if not has:
		return
	var info: Dictionary = layers["fill"]
	var want: bool = look in ["clear", "edges"]
	var tested := bool(info["depth_tested"])
	_t.check("%s: the %s fill %s" % [look, who, "is depth tested" if want else "keeps no depth test"], tested == want)
	var pull := float(info["depth_pull"])
	_t.check("%s: the %s fill %s" % [look, who, "sits DEPTH_PULL metres toward the eye" if want else "stays where it was drawn"],
		absf(pull - Threat.DEPTH_PULL) < 0.001 if want else pull < 0.001, "pull %.3f m" % pull)
	# Batched fills apply depth_pull on the GPU so the painter never needs per-frame CPU _process;
	# unbatched fills still process only in soft looks.
	var want_process := false if bool(info["batched"]) else want
	_t.check("%s: the %s painter %s" % [look, who, "processes for the pull" if want_process else "does not process"],
		painter.is_processing() == want_process)
