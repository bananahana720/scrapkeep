extends RefCounted

# What the ore bin at the end of a throwing line and the deck beside it look like. Only a picture.

const ThrowLook := preload("res://src/world/throw_look.gd")
const TipDeck := preload("res://src/world/tip_deck.gd")

const HEAP_Y := 7.2
const DEEP := Color(0.4, 0.4, 0.42)
const TONE := Color(0.8, 0.8, 0.8)
const PLATES := 4


# A riveted hopper on beams that reach out from one iron mast. Returns the heap in it, which stands lower the emptier it is.
static func dress_bin(body: Node3D, look: ThrowLook, mast_r: float, mast_out: float) -> Node3D:
	var iron := look.iron()
	var beam := look.beam()
	var cream := look.cream()
	var weld := ThrowLook.Weld.new()
	weld.rod(iron, Vector3(0.0, 0.0, mast_out), Vector3(0.0, 9.6, mast_out), mast_r - 0.03, 20)
	for y: float in [0.5, 3.0, 5.6, 9.4]:
		weld.rod(iron, Vector3(0.0, y - 0.16, mast_out), Vector3(0.0, y + 0.16, mast_out), mast_r, 20, Color.WHITE)
	for x: float in [-2.4, 2.4]:
		weld.box(beam, Vector3(0.5, 0.6, mast_out + 2.6), Vector3(x, 6.6, (mast_out - 2.6) * 0.5), Basis.IDENTITY, TONE)
		weld.bar(iron, Vector3(x * 0.2, 4.6, mast_out - 0.2), Vector3(x, 6.4, 1.6), 0.24, 0.24)
		weld.bar(iron, Vector3(x, 6.9, mast_out - 0.1), Vector3(x * 0.2, 9.3, mast_out), 0.2, 0.2)
	weld.box(beam, Vector3(5.6, 0.8, 0.8), Vector3(0.0, 6.6, mast_out), Basis.IDENTITY, TONE)
	weld.box(iron, Vector3(7.6, 0.3, 5.4), Vector3(0.0, 7.0, 0.0))
	for x: float in [-3.7, 3.7]:
		var out := signf(x)
		weld.box(iron, Vector3(0.2, 2.9, 5.4), Vector3(x, 8.5, 0.0))
		for z: float in [-2.45, -0.85, 0.85, 2.45]:
			weld.box(iron, Vector3(0.3, 2.9, 0.34), Vector3(x + out * 0.1, 8.5, z))
			weld.rivets(iron, Vector3(x + out * 0.25, 7.3, z), Vector3(x + out * 0.25, 9.7, z), 5, Vector3.RIGHT * out)
		weld.box(cream, Vector3(0.44, 0.3, 5.5), Vector3(x, 9.95, 0.0))
	for z: float in [-2.6, 2.6]:
		var out := signf(z)
		var tall := 2.9 if z < 0.0 else 1.7
		weld.box(iron, Vector3(7.4, tall, 0.2), Vector3(0.0, 7.05 + tall * 0.5, z))
		for x: float in [-3.5, -1.2, 1.2, 3.5]:
			weld.box(iron, Vector3(0.34, tall, 0.3), Vector3(x, 7.05 + tall * 0.5, z + out * 0.05))
			weld.rivets(iron, Vector3(x, 7.3, z + out * 0.2), Vector3(x, 6.9 + tall, z + out * 0.2), 4, Vector3.BACK * out)
		weld.box(cream, Vector3(7.5, 0.28, 0.4), Vector3(0.0, 7.05 + tall, z))
	weld.mount(body, "Hopper")
	var heap := Node3D.new()
	heap.position.y = HEAP_Y
	body.add_child(heap)
	var pile := ThrowLook.Weld.new()
	pile.box(look.ore(), Vector3(6.9, 1.9, 4.7), Vector3(0.0, 0.95, 0.0), Basis.IDENTITY, DEEP)
	for i in 48:
		var at := Vector2(-3.0 + 6.0 * fposmod(i * 0.618, 1.0), -1.95 + 3.9 * (i + 0.5) / 48.0)
		var up := 2.0 + 1.5 * maxf(0.0, 1.0 - Vector2(at.x / 3.4, at.y / 2.5).length())
		pile.lump(look.ore(), Vector3(at.x, up, at.y), 0.62 + 0.3 * absf(sin(i * 4.3)), i, Color(1.0, 0.93, 0.84) * (0.8 + 0.2 * absf(sin(i * 1.7))))
	pile.mount(heap, "Ore")
	return heap


# Riveted plate with rubbed edges, and the spoil it comes up on, which fills the slopes a ball can roll on.
static func dress_deck(deck: TipDeck, look: ThrowLook) -> void:
	var weld := ThrowLook.Weld.new()
	var iron := look.iron()
	var long := deck.length / PLATES
	for k in PLATES:
		for side: float in [-1.0, 1.0]:
			weld.box(iron, Vector3(deck.width * 0.5 - 0.04, 0.3, long - 0.04), Vector3(side * deck.width * 0.25, -0.16, long * (k + 0.5)))
		weld.rivets(iron, Vector3(-deck.width * 0.5, -0.02, long * k + 0.25), Vector3(deck.width * 0.5, -0.02, long * k + 0.25), 28, Vector3.UP, 0.08)
	for side: float in [-1.0, 1.0]:
		weld.box(look.cream(), Vector3(0.5, 0.3, deck.length), Vector3(side * (deck.width * 0.5 - 0.26), -0.15, deck.length * 0.5))
	# Two arrows up the ramp.
	for k in 2:
		for side: float in [-1.0, 1.0]:
			weld.box(look.cream(), Vector3(4.4, 0.3, 0.8), Vector3(side * 1.5, -0.145, 4.2 + k * 3.6), Basis(Vector3.UP, side * deg_to_rad(38.0)))
	var c := deck.corners()
	for face: Array in [[0, 2, 6, 4, Vector3(-1, 1, 0)], [1, 3, 7, 5, Vector3(1, 1, 0)], [2, 3, 7, 6, Vector3(0, 1, 1)]]:
		var n: Vector3 = (c[face[1]] - c[face[0]]).cross(c[face[2]] - c[face[0]]).normalized()
		var down := Vector3.DOWN * 0.3
		weld.quad(look.ore(), [c[face[0]] + down, c[face[1]] + down, c[face[2]] + down, c[face[3]] + down], n if n.dot(face[4]) > 0.0 else -n, TONE)
	weld.mount(deck, "Plates")
