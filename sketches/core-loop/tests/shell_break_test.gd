extends SceneTree

const MachineBody := preload("res://src/presentation/machine_body.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const ImpactSpray := preload("res://src/presentation/impact_spray.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const ShellBurst := preload("res://src/presentation/shell_burst.gd")
const ShellBreak := preload("res://src/presentation/shell_break.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("shell_break_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var active := EnemyMotion.headless_idle
	var motion := EnemyMotion.motion_scale
	EnemyMotion.headless_idle = true
	EnemyMotion.motion_scale = 1.0
	# The pack rat and the owl still stand behind the "machines off" switch. This is their test.
	MachineBody.enabled = false
	var target := Chaser.new()
	target.setup(null, null, null, Callable(), 1.0)
	MachineBody.enabled = true
	root.add_child(target)
	target.set_physics_process(false)
	target.position = Vector3(2, 1.5, 0)
	_t.eq("a level ram meets the capsule at ball height", ImpactSpray.contact_point(target, Vector3.UP), Vector3(1, 1, 0))
	_t.eq("overlap keeps the seam between the bodies", ImpactSpray.contact_point(target, Vector3(1, 1, 0)), Vector3(1.5, 1, 0))
	_t.eq("the star stays on the upper cap for a stomp", ImpactSpray.contact_point(target, Vector3(2, 4, 0)), Vector3(2, 3, 0))
	var body: MeshInstance3D = target.visual_root().get_node("ChaserBody/ChaserBody")
	var colors: PackedColorArray = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var hull_peak := -1.0
	var visor := false
	for color in colors:
		if color.b > color.r * 2.0 and color.b > 0.15:
			hull_peak = maxf(hull_peak, color.a)
		if color.r > 0.5 and color.g > 0.25 and color.b < 0.15:
			visor = visor or color.a > 0.9
	_t.check("the visor is bright and the blue paint catches at most an eighth of the hit",
		visor and hull_peak >= 0.0 and hull_peak <= 0.125, str(hull_peak))
	for hz in [60, 90, 120]:
		target.flash()
		_t.check("the flash starts on the hit tick at %d Hz" % hz, target.flash_amount() == 1.0
			and body.get_instance_shader_parameter("inst_emit_energy") > 0.0)
		var ticks := 0
		while ticks <= hz and target.flash_amount() > 0.0:
			target._physics_process(1.0 / hz)
			ticks += 1
		_t.check("armour is back in shade within four film frames at %d Hz" % hz,
			ticks >= 0.08 * hz and ticks <= ceili(0.13 * hz) and is_zero_approx(body.get_instance_shader_parameter("inst_emit_energy")), str(ticks))
		_scaled_roll(hz)
		for kind in ["chaser", "plated_brute"]:
			_landing(kind, hz)
	_own_part_clears_ball()
	EnemyMotion.motion_scale = 0.0
	_t.check("reduced motion keeps the quiet end of the clip", is_inf(EnemyMotion.split_time("chaser")))
	EnemyMotion.motion_scale = motion
	EnemyMotion.headless_idle = active
	target.free()
	quit(_t.verdict())


# A machine's own barrel, in plain paint, flies with the kit's pieces or alone.
func _own_part_clears_ball() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var body := Node3D.new()
	scene.add_child(body)
	var barrel := MeshInstance3D.new()
	barrel.mesh = BoxMesh.new()
	barrel.material_override = Palette.solid(Palette.RUST)
	body.add_child(barrel)
	for how in ["with the wreck", "alone"]:
		var wreck: Node3D = EnemyMotion.fling(barrel, scene, Vector3.RIGHT) if how == "alone" \
			else EnemyMotion.scatter(body, "mag_trapper", Vector3.RIGHT, Callable(), 0.0, {"loose": [barrel]})
		var own := wreck.find_children("*", "MeshInstance3D", true, false).filter(func(view) -> bool: return view.mesh == barrel.mesh)
		var paint: ShaderMaterial = own[0].get_active_material(0) as ShaderMaterial if own.size() == 1 else null
		_t.check("a machine's own part clears the ball when it flies " + how, paint != null and EnemyModelKit.uses_sightline(paint.shader)
			and paint.get_shader_parameter("base_albedo") == Palette.RUST, "%d parts, %s" % [own.size(), paint])
	scene.free()


func _scaled_roll(hz: int) -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var shell := Node3D.new()
	scene.add_child(shell)
	shell.scale = Vector3.ONE * 1.2
	var wreck = EnemyMotion.scatter(shell, "plated_brute", Vector3.RIGHT, Callable(), 14.0)
	var sizes := wreck.get_children().map(func(piece: Node3D) -> Vector3: return piece.global_basis.get_scale())
	for tick in roundi(0.3 * hz):
		shell.rotate_z(0.1)
		shell.position.x += 14.0 / hz
		wreck._physics_process(1.0 / hz)
	var line: float = shell.global_position.z
	var pieces: Array = wreck.get_children()
	_t.check("every piece lets go at once and keeps its size at %d Hz" % hz,
		range(pieces.size()).all(func(i: int) -> bool: return pieces[i].global_basis.get_scale().is_equal_approx(sizes[i])))
	_t.check("and leaves the line of the hit to one side at %d Hz" % hz,
		pieces.all(func(piece: Node3D) -> bool: return absf(piece.global_position.z - line) > 1.5), str(pieces.map(func(p): return snappedf(p.global_position.z - line, 0.1))))
	scene.free()


func _landing(kind: String, hz: int) -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var shell := Node3D.new()
	scene.add_child(shell)
	shell.position = Vector3(0, 1.9, 0)
	var floor_height := func(x: float, _z: float) -> float: return x * 0.02
	var wreck = EnemyMotion.scatter(shell, kind, Vector3.RIGHT, floor_height)
	var death: Dictionary = WindupRows.ROWS[kind].death
	var label := "%s at %d Hz" % [kind, hz]
	var meshes := {}
	var spins := {}
	var rest := {}
	var clears_ball := true
	for view: MeshInstance3D in wreck.get_children():
		meshes[view.mesh] = true
		rest[view] = view.basis
		var mat := view.material_override as ShaderMaterial
		clears_ball = clears_ball and mat != null and EnemyModelKit.uses_sightline(mat.shader)
	var burst := wreck.get_node("Motor/ShellBurst") as ShellBurst
	_t.check("one flash below the warnings, wreckage clears the ball on " + label,
		clears_ball and burst.visible and burst.global_position == shell.global_position
		and burst.get_active_material(0).render_priority < Threat.LINE_UNDER_PRIORITY)
	for tick in ceili(hz * ShellBurst.LIFE) + 1:
		burst._physics_process(1.0 / hz)
	_t.check("the flash goes out before the bounce on " + label, not burst.visible)
	wreck._physics_process(1.0 / hz)
	for view: MeshInstance3D in wreck.get_children():
		var turn := (view.basis * (rest[view] as Basis).inverse()).get_rotation_quaternion()
		spins[roundi(turn.get_angle() * hz * 10.0)] = true
	_t.check("separate parts with different spins on " + label, wreck.get_child_count() == EnemyMotion.part_count(death) + ShellBreak.rolls(death.shell).size()
		and meshes.size() >= 4 and spins.size() == wreck.get_child_count())
	var first_contact := {}
	var min_clearance := INF
	var bounced := false
	var dust := false
	for tick in hz:
		wreck._physics_process(1.0 / hz)
		for view: MeshInstance3D in wreck.get_children():
			var clearance: float = view.position.y - wreck.floor_at(view)
			min_clearance = minf(min_clearance, clearance)
			if not first_contact.has(view) and absf(clearance) < 0.001:
				first_contact[view] = tick
				if view.name == "Motor":
					var expected := Vector3(view.global_position.x, floor_height.call(view.global_position.x, view.global_position.z), view.global_position.z)
					dust = burst.visible and burst.get_instance_shader_parameter("dust") and burst.global_position.distance_to(expected) < 0.01
			if first_contact.has(view) and view.name == "Motor":
				bounced = bounced or clearance > 0.07
	var contacts := first_contact.values()
	_t.check("staggered landings above sloped ground on " + label,
		contacts.size() == wreck.get_child_count() and contacts.max() - contacts.min() > hz * 0.1
		and min_clearance >= -0.001, "%s, lowest %.4f m" % [contacts, min_clearance])
	_t.check("the heavy motor kicks dust and bounces on " + label, bounced and dust)
	scene.free()
