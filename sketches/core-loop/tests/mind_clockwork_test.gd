extends SceneTree
# guards: src/boss/mind.gd _lay

# PLANT --plant-early-contact -> [mind_lane_0 at 60 Hz contact starts on release]
# PLANT --plant-stuck-heat -> [mind_lane_0 at 60 Hz cools to an ember]
# PLANT --plant-slice-ahead -> [mind_plate_0 at 60 Hz follows committed geometry]

const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const T := preload("res://tests/support/t.gd")
# The front of a slice ends exactly on the slice's edge, where rounding alone decides what is inside.
const EDGE_M := 0.001

var t := T.new("mind_clockwork_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for family in MindAttacks.FAMILIES:
			for d in MindAttacks.commit(family, 7, Vector3.BACK * 21.0, Vector3(2, 0, -3), 3):
				var h := MindAttacks.build(d)
				root.add_child(h)
				var mark := MindDress.attach_contact(h)
				var honest := true
				var aligned := true
				var peak := 0.0
				while h.age < h.warn_seconds + h.live_seconds + 0.4:
					h.step(1.0 / hz)
					mark.sync()
					if T.plant_active("--plant-early-contact"):
						mark.show()
					if not h.is_live() and not h.is_done():
						honest = honest and not mark.visible
					if h.is_live():
						honest = honest and mark.visible
						peak = maxf(peak, mark.heat.emission_energy_multiplier)
						var at := mark.global_position
						if h.shape == h.Shape.SECTOR:
							at += mark.basis.x * 0.5
							var middle: float = (h.a_from + h.a_to) * 0.5
							at += Vector3(-sin(middle), 0, cos(middle)) * signf(middle - h.sweep_angle()) * EDGE_M
							if T.plant_active("--plant-slice-ahead"):
								at = h.centre + (at - h.centre).rotated(Vector3.UP, -0.01 * signf(h.a_to - h.a_from))
							var ray := Vector3(cos(h.sweep_angle()), 0, sin(h.sweep_angle()))
							aligned = aligned and mark.basis.x.normalized().is_equal_approx(ray)
						elif h.shape == h.Shape.ANNULUS:
							at += mark.basis.x
						else:
							aligned = aligned and (-mark.basis.z).normalized().is_equal_approx(h.heading)
						aligned = aligned and h.contains(at)
				if T.plant_active("--plant-stuck-heat"):
					mark.heat.emission_energy_multiplier = peak
				var label := "%s at %d Hz" % [h.attack_id, hz]
				t.check(label + " contact starts on release", honest and peak > 1.0)
				t.check(label + " follows committed geometry", aligned)
				t.check(label + " cools to an ember", mark.visible and mark.heat.emission_energy_multiplier < peak * 0.25)
				h.free()
	quit(t.verdict())
