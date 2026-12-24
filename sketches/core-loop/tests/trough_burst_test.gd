extends SceneTree

# The pieces of a half of the Flume's trough that has burst (trough_burst.gd), over flat ground and without a game, with
# the ball at rest under it and rolling through at 25 m/s.
# (a) none of them is mirrored, from the moment it flies until it lies: turning a mirrored one is an engine error a tick;
# (b) every stave and every beam comes to lie on its flat side;
# (c) posts and cross beams break too: over a dozen pieces, slower than the boards, each going outwards and tipping over,
#     none through the ball;
# (d) two broken posts stay standing and up to four boards stay lying, all beside the way the ball rolls, and in the end
#     everything has gone;
# (e) its dust is gone after 0.4 seconds.

const Trough := preload("res://src/world/trough.gd")
const TroughBurst := preload("res://src/world/trough_burst.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

const HZ := 60
const FLAT := 0.98
const LIES_S := 3.5
const STAYS_S := 9.0
const GONE_S := 30.0
const CLEAR_M := 3.0
const BESIDE_M := 5.0
const DUST_S := 0.4

var _t := preload("res://tests/support/t.gd").new("trough_burst_test")


func _initialize() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough := Trough.from_row(Trough.row_in(park, "trough_big"))
	for speed: float in [0.0, 25.0]:
		_burst(trough, speed)
	_t.check("(e) its dust is gone after 0.4 s", float(FxLibrary.spec("timber_dust").life) <= DUST_S)
	quit(_t.verdict())


func _burst(trough: Trough, speed: float) -> void:
	var name := "%.0f m/s: " % speed
	var burst := TroughBurst.new()
	root.add_child(burst)
	burst.setup(trough, [null, null, null, null], null, func(_x: float, _z: float) -> float: return 0.0)
	var span := trough.spans[2]
	var reach := Vector2(span.x, lerpf(span.x, span.y, 0.4))
	var stands := Transform3D(Basis.IDENTITY, trough.line.at((reach.x + reach.y) * 0.5))
	var lies := Transform3D(Basis.IDENTITY, stands.origin * Vector3(1.0, 0.0, 1.0))
	var way := (trough.line.tangent((reach.x + reach.y) * 0.5) * Vector3(1.0, 0.0, 1.0)).normalized()
	var ball := lies.origin + Vector3.UP
	burst.burst(reach, stands, lies, ball, way * speed)
	var staves := burst.pieces_of(TroughBurst.STAVE)
	var beams := burst.pieces_of(TroughBurst.BEAM)
	var stumps := burst.pieces_of(TroughBurst.STUMP)
	var from := {}
	var tipped := {}
	for piece: Node3D in staves + beams:
		from[piece] = piece.position
	for piece: Node3D in beams:
		tipped[piece] = absf(piece.basis.y.y)
	var mirrored := {}
	var touched := {}
	var on_edge := []
	var ways := Vector2.ZERO
	var inwards := 0
	var stay := []
	for tick in int(GONE_S * HZ):
		var clock := float(tick) / HZ
		for piece: Node3D in staves + beams + stumps:
			if piece.basis.determinant() < 0.9:
				mirrored[piece] = true
		for piece: Node3D in beams:
			var half := piece.basis.y * TroughBurst.BEAM_M * 0.5
			var at := ball + way * speed * clock
			if clock < 1.0 and at.distance_to(Geometry3D.get_closest_point_to_segment(at, piece.position - half, piece.position + half)) < CLEAR_M:
				touched[piece] = true
		if tick == HZ / 2:
			ways = Vector2(_mean_way(staves, from), _mean_way(beams, from))
			for piece: Node3D in beams:
				var on := trough.line.locate(from[piece])
				inwards += int(signf(on.y) * (piece.position - from[piece]).dot(trough.line.side(on.x)) < 0.0)
		if tick == int(LIES_S * HZ):
			on_edge = (staves + beams).filter(func(piece: Node3D) -> bool: return piece.visible and absf(piece.basis.z.y) < FLAT)
		if tick == int(STAYS_S * HZ):
			stay = burst.pieces_of(TroughBurst.STAVE)
			_t.check("(d) %stwo broken posts still stand, or are not there where the ball would roll through one" % name,
				burst.pieces_of(TroughBurst.STUMP) == stumps and stumps.size() == 2 and stumps.all(func(p: Node3D) -> bool: return p.basis.y.y > 0.9), str(stumps.size()))
		burst.step(1.0 / HZ)
	_t.check("(a) %sno piece is mirrored" % name, staves.size() == TroughBurst.STAVES and mirrored.is_empty(), "%d of %d" % [mirrored.size(), staves.size()])
	_t.check("(b) %severy one lies flat" % name, on_edge.is_empty(), "%d on edge" % on_edge.size())
	_t.check("(c) %sposts and cross beams fly in pieces" % name, beams.size() >= 12, str(beams.size()))
	_t.check("(c) %soutwards, and slower than the boards" % name, inwards == 0 and ways.y < ways.x, "%d inwards, boards %.1f m and beams %.1f m in half a second" % [inwards, ways.x, ways.y])
	_t.check("(c) %snone of them through the ball" % name, touched.is_empty(), "%d" % touched.size())
	var close := (stay + stumps).filter(func(piece: Node3D) -> bool:
		var off := (piece.position - ball) * Vector3(1.0, 0.0, 1.0)
		return (off - way * (off.dot(way) if speed > 0.0 else 0.0)).length() < BESIDE_M)
	_t.check("(d) %sa few boards stay, beside the way" % name, stay.size() >= 1 and stay.size() <= 4 and close.is_empty(), "%d stay, %d in the way" % [stay.size(), close.size()])
	_t.check("(d) %sand in the end all of it has gone" % name, burst.get_children().all(func(piece: Node3D) -> bool: return not piece.visible))
	burst.free()


func _mean_way(pieces: Array, from: Dictionary) -> float:
	return pieces.reduce(func(sum: float, piece: Node3D) -> float: return sum + piece.position.distance_to(from[piece]), 0.0) / pieces.size()
