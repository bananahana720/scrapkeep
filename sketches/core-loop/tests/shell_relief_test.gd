extends SceneTree

# An earned shell and an earned paint show on the ball the player really rolls (--ball-look=forged) and on every plated one.
#   - every shell in the table has fittings of its own, and no two shells share them;
#   - they ride the rolling body, throw no shadow, keep their own colours, and stay clear of the window;
#   - taking the shell off, or repainting, leaves exactly the fittings that belong there;
#   - the plating and the coat that rolls over it both take the paint, on every pilot, and give it back.

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const ShellRelief := preload("res://src/presentation/shell_relief.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const PAINT := Color("2a4fd6")
# The most corners one shell may add to the ball: a third of what a whole shell model weighs.
const MOST_CORNERS := 14000

var t := T.new("shell_relief_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_every_shell_has_its_own()
	for look in ["forged", "cutaway"]:
		var painter := HeroAssets.new()
		root.add_child(painter)
		var tuning := Tuning.new()
		tuning.apply_args(PackedStringArray(["--ball-look=" + look]))
		painter.ctx = {"tuning": tuning}
		for pilot in HeroAssets.SHELLS:
			_worn(painter, look, pilot)
		painter.free()
	quit(t.verdict())


func _shell_rows(pilot := "") -> Array:
	return Cosmetics.ROWS.values().filter(func(row): return row.slot == "shell" and (pilot == "" or row.pilot == pilot))


func _every_shell_has_its_own() -> void:
	var seen := {}
	for row in _shell_rows():
		if not t.check("%s has fittings" % row.name, ShellRelief.has(row.asset)):
			continue
		var mesh := ShellRelief.mesh_of(row.asset)
		var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var reach := 0.0
		for point in points:
			reach = maxf(reach, point.length())
		t.check("%s stands out of the ball, no farther than its limit" % row.name, reach > 1.05 and reach <= ShellRelief.REACH + 0.001, "%.3f" % reach)
		t.check("%s stays light" % row.name, points.size() > 0 and points.size() <= MOST_CORNERS, "%d corners" % points.size())
		t.check("%s keeps its own colours under any paint" % row.name, Array(colors).all(func(tone): return tone.a == 0.0))
		seen[hash(points)] = true
	t.eq("no two shells share their fittings", seen.size(), _shell_rows().size())


func _worn(painter: HeroAssets, look: String, pilot: String) -> void:
	var label := "%s: %s" % [look, pilot]
	var mount := Node3D.new()
	root.add_child(mount)
	var glass := RollGlass.new()
	mount.add_child(glass)
	var rows := _shell_rows(pilot)
	var asset: String = rows[0].asset if not rows.is_empty() else ""
	var shell := painter.fit_shell_into(mount, pilot, asset, 1, {"class": Color.WHITE, "paint": PAINT})
	var core: Node3D = shell.core
	for when in ["fitted", "repainted"]:
		if when == "repainted":
			painter.repaint_shell(shell, {"class": Color.WHITE, "paint": PAINT})
		var on := core.find_children(ShellRelief.NODE + "*", "MeshInstance3D", true, false)
		t.eq("%s, %s: one set of fittings on the rolling body" % [label, when], on.size(), 1 if asset != "" else 0)
		for view: MeshInstance3D in on:
			var mat := view.get_active_material(0) as ShaderMaterial
			t.check("%s, %s: the fittings are cut out of the window and sink before it" % [label, when],
				view.layers != 0 and mat != null and mat.shader == BallLooks.CUTAWAY_SHADER_RES
				and mat.get_shader_parameter("sink_from") == BallLooks.FITTINGS_SINK and mat.get_shader_parameter("inside") == false)
			t.check("%s, %s: no circle cuts the fittings off, and the plate's wear is on them" % [label, when],
				mat.get_shader_parameter("round_at") in [null, 0.0] and mat.get_shader_parameter("plated") == true)
			t.eq("%s, %s: the fittings throw no shadow" % [label, when], view.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		glass.show_speed(18.0, false)
		t.eq("%s, %s: the rolling coat wears the paint" % [label, when], glass.coat.get_shader_parameter("worn_paint"), PAINT)
		t.eq("%s, %s: the rolling coat lies under the fittings" % [label, when], glass.coat.get_shader_parameter("under_fittings"), asset != "")
	painter.repaint_shell(shell, {"class": Color.WHITE})
	glass.show_speed(18.0, false)
	t.eq("%s: without a paint the rolling coat is its own again" % label, glass.coat.get_shader_parameter("worn_paint"), Color.TRANSPARENT)
	mount.free()

	var bare := Node3D.new()
	root.add_child(bare)
	var plain := painter.fit_shell_into(bare, pilot, "", 1, {"class": Color.WHITE})
	t.check("%s: the plain ball has no fittings" % label, not (plain.core as Node).has_node(ShellRelief.NODE))
	bare.free()
