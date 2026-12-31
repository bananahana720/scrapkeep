extends SceneTree

# src/world/run_out.gd: the flat run-out beside a low edge, on level ground, on ground that falls away and on ground that
# rises again. What a ball does on one is rolled in tests/snag_sweep_test.gd.

const RunOut := preload("res://src/world/run_out.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var t := T.new("run_out_test")
	var grounds := {
		"level ground": func(_x: float, _z: float) -> float: return 0.0,
		"ground that falls 1 in 40": func(_x: float, z: float) -> float: return -0.025 * absf(z),
		"a dip": func(_x: float, z: float) -> float: return -0.2 if absf(z) < 3.0 else 0.5,
	}
	for name: String in grounds:
		for side: float in [-1.0, 1.0]:
			for turned: bool in [false, true]:
				var edge := PackedVector3Array([Vector3(0, 0.1, 0), Vector3(2, 0.1, 0), Vector3(4, 0.2, 0)])
				if turned:
					edge.reverse()
				var faces := RunOut.beside(edge, Vector3(0, 0, side), grounds[name])
				var up := true
				var buried := true
				var flat := true
				for i in range(0, faces.size(), 3):
					# A drawn face shows its front where its corners run clockwise.
					up = up and (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).y > 0.0
				for p in faces:
					if p in edge:
						continue
					buried = buried and p.y <= float(grounds[name].call(p.x, p.z)) - RunOut.FOOT_M + 0.001 and p.z * side > 0.0
					for from in edge:
						if is_equal_approx(from.x, p.x):
							flat = flat and is_equal_approx((from.y - p.y) / absf(p.z), RunOut.SLOPE)
				t.check("%s, side %+d%s: every face looks up" % [name, int(side), ", edge turned round" if turned else ""], faces.size() == 12 and up)
				t.check("%s, side %+d%s: it falls evenly and ends under the ground" % [name, int(side), ", edge turned round" if turned else ""], buried and flat)
	var endless := RunOut.beside(PackedVector3Array([Vector3(0, 0.1, 0), Vector3(2, 0.1, 0)]), Vector3.BACK, func(_x: float, z: float) -> float: return -z)
	t.check("on ground that falls away faster it ends all the same", absf(endless[-1].z) <= RunOut.MAX_M + 0.001 and absf(endless[-2].z) <= RunOut.MAX_M + 0.001)
	quit(t.verdict())
