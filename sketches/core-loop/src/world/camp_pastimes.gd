extends "res://src/world/camp_salvage_mesh.gd"

const KITS := {
	"pylon_engineer": ["Glider", 2.4, Vector3(0.8, 1.27, -0.78)],
	"runner_gunner": ["Flywheel", 3.1, Vector3(0.77, 0.94, -0.48)],
	"demolitions_caster": ["Teacup", 1.7, Vector3(-0.52, 1.08, -0.69)],
	"tarn": ["Kickball", 3.6, Vector3(0.86, 0.42, -0.53)],
	"tally": ["Logbook", 2.2, Vector3(0, 1.06, -0.76)],
	"remembered_cannon": ["Biscuit", 2.7, Vector3(-0.86, 1.07, -0.64)],
	"line_splicer": ["CableReel", 1.9, Vector3(0.78, 0.89, -0.48)],
}
const CORAL := Color("f75035")

var _props := {}


func equip(holder: Node3D, pilot: String, fade: float, ground: float) -> void:
	if not KITS.has(pilot):
		return
	var label: String = KITS[pilot][0]
	_begin()
	match label:
		"Glider":
			for side: float in [-1.0, 1.0]:
				var wing := Vector3(side * 0.59, 0.18, 0.29)
				var tip := Vector3.FORWARD * 0.69
				_panel(tip, wing, Vector3.BACK * 0.32, tip, CREAM, BRASS)
				_panel(tip, Vector3.BACK * 0.32, Vector3(0, -0.21, 0.41), tip, CORAL, BRASS)
		"Flywheel":
			var axle := Basis(Vector3.RIGHT, PI * 0.5)
			_turned(Vector3.ZERO, axle, [[-0.12, 0.36, INK], [-0.08, 0.46, LEATHER], [0.09, 0.46, INK],
				[0.13, 0.37, BRASS], [0.12, 0.3, BRASS], [-0.12, 0.3, ENAMEL], [-0.12, 0.36, INK]], 12)
			for spoke in 3:
				_oval(Vector3.ZERO, Vector3(0.38, 0.053, 0.08), ENAMEL, 5, spoke * PI / 3.0)
			_oval(Vector3.ZERO, Vector3.ONE * 0.14, BRASS)
		"Teacup":
			_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.21, 0, CREAM], [-0.21, 0.17, ENAMEL], [-0.06, 0.28, CREAM],
				[0.2, 0.3, CREAM], [0.23, 0.27, BRASS], [0.18, 0.24, LEATHER], [0.18, 0, LEATHER]], 10)
			_oval(Vector3(-0.29, 0.01, 0), Vector3(0.13, 0.15, 0.073), BRASS)
			for puff in 3:
				_oval(Vector3(sin(4 * puff) * 0.09, 0.35 + puff * 0.15, 0), Vector3.ONE * (0.085 - 0.018 * puff), CREAM)
		"Kickball":
			_oval(Vector3.ZERO, Vector3.ONE * 0.41, CORAL, 10)
			for stripe in [0.0, PI * 0.5]:
				_oval(Vector3.ZERO, Vector3(0.424, 0.091, 0.424), CREAM, 12, stripe)
		"Logbook":
			for side: float in [-1.0, 1.0]:
				var corner := Vector3(0.48 * side, 0.17, 0)
				var edge := Vector3.BACK * 0.32
				_panel(-edge, corner - edge, corner + edge, edge, BRASS, CREAM)
				_panel(-edge, corner - edge, corner - edge + Vector3.DOWN * 0.11, -edge + Vector3.DOWN * 0.11, ENAMEL, INK)
				for row in 3:
					var start := corner * 0.17 + Vector3(0, 0.012, row * 0.14 - 0.16)
					_oval(start + corner * 0.34, Vector3(0.16, 0.017, 0.026), LEATHER, 5, side * 0.34)
		"Biscuit":
			_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.06, 0, BRASS], [-0.06, 0.34, LEATHER], [0.06, 0.34, BRASS], [0.06, 0, CREAM]], 9)
			for chip in 6:
				_oval(Vector3(0.2, 0.07, 0).rotated(Vector3.UP, chip * TAU / 6), Vector3.ONE * 0.048, LEATHER)
		"CableReel":
			_turned(Vector3.ZERO, Basis(Vector3.BACK, PI * 0.5), [[-0.31, 0, INK], [-0.31, 0.4, BRASS], [-0.24, 0.4, BRASS],
				[-0.23, 0.29, ENAMEL], [0.23, 0.29, ENAMEL], [0.24, 0.4, BRASS], [0.31, 0.4, BRASS], [0.31, 0, INK]], 10)
			for turn in 4:
				_oval(Vector3(0.12 * turn - 0.18, 0, 0), Vector3(0.062, 0.33, 0.33), CORAL)
	var prop := _mount(holder, label, _finish())
	prop.visibility_range_end = fade
	prop.visibility_range_end_margin = 5.0
	_props[pilot] = [prop, KITS[pilot][2] + Vector3.UP * (ground - holder.position.y)]
	step(pilot, 0.0)


# hands: where the pilot's cupped hands are, in the holder's space, if they are sitting with them up.
func step(pilot: String, clock: float, nearby := 0.0, hands = null) -> void:
	if not _props.has(pilot):
		return
	var prop: MeshInstance3D = _props[pilot][0]
	var rest: Vector3 = _props[pilot][1]
	var phase: float = clock * KITS[pilot][1]
	var wave := sin(phase)
	match KITS[pilot][0]:
		"Glider":
			prop.position = rest + Vector3(0.65 * wave, 0.71 * (1 - cos(phase)), -0.56 * wave) * (1.0 + nearby)
			prop.rotation = Vector3(wave * 0.56, -phase, 0.44 + nearby * sin(phase * 2.0))
		"Flywheel":
			prop.position = rest + Vector3.UP * (0.12 * wave + nearby * (0.9 - 0.6 * cos(phase)))
			prop.rotation = Vector3(nearby * wave, -0.44, phase * 2.6)
		"Teacup":
			var sip := smoothstep(-0.3, 0.92, wave)
			prop.position = rest + (Vector3(0.49, 0.41, 0.12) * sip).lerp(Vector3(-0.23, 0.84 + 0.16 * wave, -0.46), nearby)
			prop.rotation.x = 0.48 * sip * (1.0 - nearby)
			# In cupped hands it goes where they go, until it floats up to greet a visitor.
			if hands != null:
				prop.position = (hands as Vector3).lerp(prop.position, nearby)
				prop.rotation.x *= nearby
		"Kickball":
			prop.position = rest + Vector3(0, 0.97 + 0.7 * nearby, -1.5 * nearby) * absf(wave)
			prop.rotation.z = phase
		"Logbook":
			prop.position = rest + Vector3(0, 0.045 * wave + 0.45 * nearby, -0.45 * nearby)
			prop.rotation = Vector3(0.48 - 1.68 * nearby, wave * 0.32, 0.08)
		"Biscuit":
			var toss := maxf(0, wave)
			prop.position = rest + Vector3(0, 1.42 + nearby, -0.9 * nearby) * toss
			prop.rotation.x = 0.78 + TAU * smoothstep(0, PI, fposmod(phase, TAU))
		"CableReel":
			prop.position = rest + Vector3(-0.19 * wave, nearby * (0.23 + 0.6 * wave), -nearby * (0.94 - cos(phase)))
			prop.rotation = Vector3(wave * 2.6, 0.29, 0.3 * cos(phase))
