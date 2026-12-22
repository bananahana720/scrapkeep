extends RefCounted

# Camp's land and yard without a game: enough to roll, break and measure things on.

const Ground := preload("res://src/world/camp_ground.gd")
const Yard := preload("res://src/world/camp_yard.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

var root: Node3D
var land: Ground
var yard: Yard


# `only` names the places to build, everything when empty. The drawn land is left out unless `drawn`.
static func stand(parent: Node, only: Array = [], drawn := false):
	var made := new()
	made.root = Node3D.new()
	parent.add_child(made.root)
	made.land = Ground.new()
	made.root.add_child(made.land)
	for piece: Callable in made.land.pieces(Vector3.ZERO, WorldLook.CAMP.last_sun, WorldSurface.new()):
		if drawn or piece.get_method() == &"_make_solid":
			piece.call()
	made.yard = Yard.new()
	for piece: Callable in made.yard.pieces(made.root, made.land):
		if only.is_empty() or String(piece.get_method()) in only:
			piece.call()
	return made
