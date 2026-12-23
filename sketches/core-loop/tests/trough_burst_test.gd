extends SceneTree

# The pieces of a half of the Flume's trough that has burst (trough_burst.gd), over flat ground and without a game.
# (a) none of them is mirrored, from the moment it flies until it lies: turning a mirrored one is an engine error a tick;
# (b) every stave comes to lie on its flat side.

const Trough := preload("res://src/world/trough.gd")
const TroughBurst := preload("res://src/world/trough_burst.gd")

const HZ := 60
const SECONDS := 8.0
const UPRIGHT := 0.98

var _t := preload("res://tests/support/t.gd").new("trough_burst_test")


func _initialize() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough := Trough.from_row(Trough.row_in(park, "trough_big"))
	var burst := TroughBurst.new()
	root.add_child(burst)
	burst.setup(trough, [null, null], null, func(_x: float, _z: float) -> float: return 0.0)
	var span := trough.spans[2]
	var reach := Vector2(span.x, lerpf(span.x, span.y, 0.4))
	var stands := Transform3D(Basis.IDENTITY, trough.line.at((reach.x + reach.y) * 0.5))
	var lies := Transform3D(Basis.IDENTITY, stands.origin * Vector3(1.0, 0.0, 1.0))
	burst.burst(reach, stands, lies, lies.origin, trough.line.tangent(reach.x) * 25.0)
	var pieces := burst.get_children().filter(func(piece: Node3D) -> bool: return piece.visible)
	var mirrored := {}
	for tick in int(SECONDS * HZ):
		for piece: Node3D in pieces:
			if piece.basis.determinant() < 0.9:
				mirrored[piece] = true
		burst.step(1.0 / HZ)
	_t.check("(a) no piece is mirrored", pieces.size() > 30 and mirrored.is_empty(), "%d of %d" % [mirrored.size(), pieces.size()])
	var on_edge := pieces.slice(0, TroughBurst.STAVES).filter(func(piece: Node3D) -> bool: return absf(piece.basis.z.y) < UPRIGHT)
	_t.check("(b) every stave lies flat", on_edge.is_empty(), "%d of %d on edge" % [on_edge.size(), TroughBurst.STAVES])
	burst.free()
	quit(_t.verdict())
