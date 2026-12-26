extends "res://src/world/flume_chute.gd"

# The ore chute of ore_ride.gd: a round timber tube with lamps down it, then an open trough down to the park's floor.
# Rough version: two pieces of the flume's trough.

const OreRide := preload("res://src/world/park/ore_ride.gd")
const Palette := preload("res://src/core/palette.gd")
const OreLamps := preload("res://src/world/ore_lamps.gd")
const RADIUS_M := 7.0
const LAMP_EVERY_M := 12.0
const LIGHT_EVERY_M := 24.0
const LAMP := Color(1.0, 0.76, 0.46)
const LAMP_GLOW := 2.2
const NIGHT := Color(0.012, 0.010, 0.009)

var covered := false


# Both pieces. The first one's trough is where the ball comes in.
static func raise(parent: Node, map, ground: Callable, dress: Callable) -> Array:
	var row := OreRide.chute_of(map.title)
	if row.is_empty():
		return []
	var out := []
	var line := OreRide.line_of(row, map.spawn, map.heading)
	var cut := int(row["covered"])
	for part in [line.slice(0, cut), line.slice(cut - 1)]:
		var chute = (load("res://src/world/ore_chute.gd") as Script).new()
		chute.covered = out.is_empty()
		parent.add_child(chute)
		chute.setup(piece_row(part, chute.covered), ground, null, dress)
		chute.name = "OreTube" if chute.covered else "OreTrough"
		out.append(chute)
	return out


static func piece_row(part: Array, tube: bool) -> Dictionary:
	var last: Array = part[-1]
	return {"id": "ore_tube" if tube else "ore_trough", "points": part, "radius_m": RADIUS_M, "flat_m": 3.0,
		"arc_deg": 176.0 if tube else 100.0, "bend_radius_m": 40.0, "ease_m": 0.0 if tube else 9.0,
		"boards": [last[0], last[2]] if tube else [part[0][0], part[0][2]], "rails": [], "logs": []}


# Where a ball comes in, and which way: {"at", "way"}.
static func entry(map) -> Dictionary:
	var row := OreRide.chute_of(map.title)
	if row.is_empty():
		return {}
	var tube := trough_of(piece_row(OreRide.line_of(row, map.spawn, map.heading).slice(0, int(row["covered"])), true))
	var d := float(row["starts_m"])
	return {"at": tube.line.at(d) + Vector3.UP * 1.15, "way": tube.line.tangent(d)}


func _breakables(_row: Dictionary, _pieces: Node, _draw: bool) -> void:
	pass


func _trickle() -> void:
	if covered:
		_lamps()


func _head_gate(row: Dictionary) -> void:
	if covered:
		super(row)


func _show_shell(inside: PackedVector3Array) -> void:
	if not covered:
		super(inside)
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _two_sided(inside, 0.0))
	var view := MeshInstance3D.new()
	view.name = "Tube"
	view.mesh = mesh
	view.material_override = _material.call("trough_staves")
	add_child(view)
	# The way back is shut: it was the other park.
	var lid := MeshInstance3D.new()
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * RADIUS_M * 2.6
	lid.mesh = disc
	lid.material_override = Palette.solid(NIGHT, 0.0, false)
	lid.transform = Transform3D(Basis.looking_at(-trough.line.tangent(0.0), Vector3.UP), trough.line.at(0.0) + Vector3.UP * RADIUS_M)
	add_child(lid)


func _lamps() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.35, 1.3)
	for d in _every(LAMP_EVERY_M, 5.0):
		var along := trough.line.tangent(d)
		for angle: float in [-1.25, 1.25]:
			var at := trough.line.at(d) + trough.line.side(d) * (RADIUS_M * sin(angle) + 1.5 * signf(angle)) * 0.96 + Vector3.UP * RADIUS_M * (1.0 - cos(angle))
			tool.append_from(box, 0, Transform3D(Basis.looking_at(along, Vector3.UP), at))
	var view := MeshInstance3D.new()
	view.name = "Lamps"
	view.mesh = tool.commit()
	view.material_override = Palette.solid(LAMP, LAMP_GLOW, false)
	add_child(view)
	OreLamps.of(get_parent()).shine(self, _every(LIGHT_EVERY_M, 14.0).map(func(d: float) -> Vector3: return trough.line.at(d) + Vector3.UP * RADIUS_M * 1.45), LAMP)


func _exit_tree() -> void:
	var lamps := get_parent().get_node_or_null(OreLamps.NAME)
	if lamps != null:
		lamps.rest(self)
