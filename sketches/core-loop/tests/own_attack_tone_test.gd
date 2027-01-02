extends SceneTree
# guards: src/core/palette.gd mine
# guards: src/combat/effects.gd arc ring spark beam bolt ribbon ball_ribbon shut_plate bow_wave bit_hit shockwave
# guards: src/combat/bolts.gd tint
# guards: src/combat/telegraph.gd own_ring
# guards: src/combat/sticky.gd fuse_ring_color
# guards: src/movement/indicator.gd style

# What the player's own attack draws is never red, rust, copper or amber, whatever colour the caller gives: those mean
# danger and the goal. Cool and pale tones stay as given, and so does HAZARD, which is asked for on purpose.

const T := preload("res://tests/support/t.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Effects := preload("res://src/combat/effects.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const Palette := preload("res://src/core/palette.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")

const FADED := 0.5

var _t := T.new("own_attack_tone_test")


class Flat:
	extends RefCounted

	func height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


# Red through amber on the colour circle, and strong enough to be read as that. Written here and not asked of the game.
static func _warm(color: Color) -> bool:
	var degrees := color.h * 360.0
	return color.s >= 0.4 and (degrees <= 50.0 or degrees >= 340.0)


func _run() -> void:
	var given := {"amber": Palette.AMBER, "rust": Palette.RUST, "hazard": Palette.HAZARD}
	for pilot: ClassDef in ClassDef.all():
		given[pilot.id] = pilot.color
	var _ok1 := _t.check("the colours given hold warm and cool ones", given.values().any(_warm) and not given.values().all(_warm), str(given.keys()))

	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	var machine := Node3D.new()
	root.add_child(machine)
	var line := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.ONE])
	var far := Vector3(4.0, 0.0, 0.0)
	# What draws it, and how many marks that leaves.
	var strokes := {
		"arc": [func(c: Color) -> void: effects.arc(Vector3.ZERO, far, c), 1],
		"ring": [func(c: Color) -> void: effects.ring(Vector3.ZERO, 3.0, c), 1],
		"spark": [func(c: Color) -> void: effects.spark(Vector3.ZERO, c), 1],
		"beam": [func(c: Color) -> void: effects.beam(Vector3.ZERO, far, c, 0.2), 1],
		"bolt": [func(c: Color) -> void: effects.bolt(Vector3.ZERO, far, c, 0.5), 1],
		"ribbon": [func(c: Color) -> void: effects.ribbon(line, c, 0.5), 1],
		"ball_ribbon": [func(c: Color) -> void: effects.ball_ribbon(line, c, 0.5), 1],
		"ball_ring": [func(c: Color) -> void: effects.ball_ring(2.0, c), 1],
		"hoop": [func(c: Color) -> void: effects.hoop(machine, 1.0, 2.0, 0.3, c), 1],
		"shut_plate": [func(c: Color) -> void: effects.shut_plate(Vector3.RIGHT, c), 3],
		"bow_wave, its wave and its crest": [func(c: Color) -> void: effects.bow_wave(Vector3.ZERO, Vector3.FORWARD, 3.0, c, c), 4],
		"shockwave": [func(c: Color) -> void: effects.shockwave(Vector3.ZERO, 3.0, c), 1],
	}
	for stroke: String in strokes:
		var draw: Callable = strokes[stroke][0]
		_judge(stroke, given, Palette.LEDGER_CREAM if stroke == "spark" else Palette.ARC, func(color: Color) -> Array:
			effects.clear()
			draw.call(color)
			return _stored(effects), strokes[stroke][1])

	_judge("aim mark", given, Palette.ARC, func(color: Color) -> Array:
		return [Indicator.style({"kind": "ring", "color": color}, 0.0)["edge"]])
	_judge("aim mark's fill", given, Palette.ARC, func(color: Color) -> Array:
		return [Color(Indicator.style({"kind": "ring", "color": color}, 0.0)["fill"], color.a)])
	_judge("bolt in flight", given, Palette.LEDGER_CREAM, func(color: Color) -> Array:
		return [Bolts.tint({"color": color})])
	for held: String in ShotBits.NAMES:
		effects.clear()
		effects.bit_hit(held, Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT)
		var tones := _stored(effects) + [Bolts.tint({"color": Palette.SAND, "bits": ShotBits.BITS[held]})]
		var _ok2 := _t.check("a shot that carries %s" % held, tones.size() == 2 and not tones.any(_warm), str(tones))
	_judge("own ring on the ground", given, Palette.ARC, func(color: Color) -> Array:
		var ring: Telegraph = Telegraph.own_ring(root, Flat.new(), Vector3.ZERO, 3.0, 2.0, color)
		var got: Color = ring.color
		ring.free()
		return [got])

	for charge: Dictionary in [{}, {"snap_state": "waiting", "snap_window": Vector2(0.2, 0.4), "age": 0.1}, {"snap_state": "open"}, {"snap_state": "spent"}]:
		var tone := Sticky.fuse_ring_color(charge)
		var _ok3 := _t.check("fuse ring, %s" % charge.get("snap_state", "no window"), not _warm(tone), "#" + tone.to_html())

	effects.free()
	machine.free()
	quit(_t.verdict())


static func _stored(effects: Effects) -> Array:
	var marks: Array = effects._arcs + effects._rings + effects._sparks + effects._beams + effects._bolts + effects._flair
	return marks.map(func(mark: Dictionary) -> Color: return mark["color"])


# Gives `draw` every colour, whole and faded, and looks at every tone it leaves.
func _judge(label: String, given: Dictionary, own: Color, draw: Callable, marks := 1) -> void:
	var wrong := PackedStringArray()
	for named: String in given:
		for alpha: float in [1.0, FADED]:
			var given_tone: Color = given[named]
			var color := Color(given_tone, alpha)
			var want := Color(own, alpha) if _warm(color) and named != "hazard" else color
			var got: Array = draw.call(color)
			if got.size() != marks or not got.all(func(tone: Color) -> bool: return tone.is_equal_approx(want)):
				var _full := wrong.append("%s %s, want #%s" % [named, got.map(func(tone: Color) -> String: return "#" + tone.to_html()), want.to_html()])
	var _ok4 := _t.check(label, wrong.is_empty(), "; ".join(wrong.slice(0, 3)))
