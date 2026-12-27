extends SceneTree
# smoke: timeout=240s fixed-fps=60
# The cream of a hit on a large body is a second drawing of the plates it lies on. It lies on every plate the struck
# place reaches and on no other, so the picture is that of a layer over the whole body and costs a few plates.
# The Flume's Warden in its yard, and every other large machine.
# Plants: --plant-everywhere lays it over the whole body, --plant-short lets it reach a part too few,
# --plant-first keeps the plates of the first of two blows, --plant-again chooses them anew in every picture.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const StruckCream := preload("res://src/combat/struck_cream.gd")
const T := preload("res://tests/support/t.gd")
const CREAM := Color(1.0, 1.0, 0.85)
const PLACES := 12
# Of a body's plates, at the place where the most of them meet.
const MOST_SHARE := 0.6


class Everywhere extends StruckCream:
	func paint(body: Node3D, spot: Vector3, _reach: float, cream: Color, weight: float, glow: Color, energy: float) -> void:
		super(body, spot, 1000.0, cream, weight, glow, energy)


class Short extends StruckCream:
	func paint(body: Node3D, spot: Vector3, reach: float, cream: Color, weight: float, glow: Color, energy: float) -> void:
		super(body, spot, reach * 0.4, cream, weight, glow, energy)


class First extends StruckCream:
	func _lay(body: Node3D, spot: Vector3, reach: float) -> void:
		if _covered.is_empty():
			super(body, spot, reach)


class Again extends StruckCream:
	func paint(body: Node3D, spot: Vector3, reach: float, cream: Color, weight: float, glow: Color, energy: float) -> void:
		lift()
		super(body, spot, reach, cream, weight, glow, energy)


var t := T.new("struck_cream_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	while not game.ctx.terrain.is_ready(2) or game.flow.warden == null:
		await physics_frame
	for i in 20:
		await physics_frame
	_look_at("the Flume's Warden", game.flow.warden)
	var home: Vector3 = game.player.ball_position()
	for kind: String in Roster.ROWS:
		var machine = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(home.x + 12.0, home.z, 2.0))
		if machine == null:
			continue
		await physics_frame
		if is_instance_valid(machine) and machine.hit_cream_reach() > machine.HIT_CREAM_M:
			_look_at(kind, machine)
		if is_instance_valid(machine):
			machine.free()
	game.free()
	await physics_frame
	quit(t.verdict())


func _look_at(who: String, body) -> void:
	body.set_physics_process(false)
	var cream: StruckCream = Everywhere.new() if T.plant_active("--plant-everywhere") else Short.new() if T.plant_active("--plant-short") \
			else First.new() if T.plant_active("--plant-first") else Again.new() if T.plant_active("--plant-again") \
			else StruckCream.new()
	var plates := _plates(body)
	if plates.is_empty():
		return
	var reach: float = body.hit_cream_reach()
	var missed := PackedStringArray()
	var most := 0
	var idle := 0
	for i in PLACES:
		# One blow after another without a pause, each while the last still glows.
		@warning_ignore("integer_division")
		var plate: MeshInstance3D = plates.keys()[i * plates.size() / PLACES]
		var spot: Vector3 = plates[plate][0]
		cream.paint(body, spot, reach, CREAM, 0.5, CREAM, 1.0)
		most = maxi(most, cream.laid().size())
		for other: MeshInstance3D in plates:
			var on: bool = other.material_overlay != null
			if not on and _meets(plates[other], spot, reach):
				missed.append("%s at place %d" % [other.name, i])
			var box := other.global_transform * other.get_aabb()
			idle += int(on and not box.grow(reach + StruckCream.MARGIN_M).has_point(spot))
	t.check("%s: every plate the struck place reaches is cream" % who, missed.is_empty(), "%d missed %s" % [missed.size(), missed.slice(0, 3)])
	t.eq("%s: no plate out of its reach is drawn twice" % who, idle, 0)
	if plates.size() > 40:
		t.check("%s: most plates are drawn once" % who, most < plates.size() * MOST_SHARE, "%d of %d" % [most, plates.size()])
	# Asking every plate again in every picture costs a quarter of a millisecond, so one blow chooses once.
	var chosen: MeshInstance3D = cream.laid()[0] if not cream.laid().is_empty() else null
	if chosen != null:
		@warning_ignore("integer_division")
		var last: MeshInstance3D = plates.keys()[(PLACES - 1) * plates.size() / PLACES]
		var spot: Vector3 = plates[last][0]
		var stood := chosen.global_transform
		chosen.global_position += Vector3.UP * 50.0
		cream.paint(body, spot, reach, CREAM, 0.4, CREAM, 1.0)
		t.check("%s: the plates are chosen once for a blow" % who, chosen.material_overlay != null)
		chosen.global_transform = stood
	# A plate torn off while it glows is no trouble, and the rest comes clean.
	var torn: MeshInstance3D = cream.laid()[0] if cream.laid().size() > 1 else null
	if torn != null:
		var spot: Vector3 = plates[torn][0]
		plates.erase(torn)
		torn.free()
		cream.paint(body, spot, reach, CREAM, 0.4, CREAM, 1.0)
	cream.lift()
	t.check("%s: afterwards no plate wears it" % who, cream.laid().is_empty() and plates.keys().all(func(view) -> bool: return view.material_overlay == null))
	# A machine that comes back for another life has other parts by then.
	var late := MeshInstance3D.new()
	late.mesh = BoxMesh.new()
	late.material_override = StandardMaterial3D.new()
	body.add_child(late)
	cream.forget_parts()
	cream.paint(body, late.global_position, reach, CREAM, 0.5, CREAM, 1.0)
	t.check("%s: a part it has gained is cream too" % who, late.material_overlay != null)
	cream.lift()
	late.free()


# Each plate with its corners in the world.
func _plates(body: Node3D) -> Dictionary:
	var out := {}
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if StruckCream.is_plate(view):
			var corners := PackedVector3Array()
			for surface in view.mesh.get_surface_count():
				corners.append_array(view.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
			if not corners.is_empty():
				out[view] = view.global_transform * corners
	return out


func _meets(corners: PackedVector3Array, spot: Vector3, reach: float) -> bool:
	for corner in corners:
		if corner.distance_squared_to(spot) < reach * reach:
			return true
	return false
