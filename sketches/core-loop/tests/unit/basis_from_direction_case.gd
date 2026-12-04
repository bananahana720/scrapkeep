extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")
const MathUtil := preload("res://src/core/math_util.gd")
const Juice := preload("res://src/presentation/juice.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")

const TOLERANCE := 1e-6
const SQUASH := 0.3
const DISPATCHER := "res://src/combat/dispatcher.gd"
const BOSS_CRAFT := "res://src/presentation/craft/enemy_boss_craft.gd"
const DIRECTIONS: Array[Vector3] = [
	Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK,
	Vector3(1.0, 1.0, 0.0), Vector3(1.0, 0.0, 1.0), Vector3(0.0, 1.0, 1.0), Vector3(1.0, 1.0, 1.0),
	Vector3(-1.0, 1.0, -1.0), Vector3(1.0, -1.0, 1.0), Vector3(-1.0, -1.0, 0.0),
	Vector3(0.001, 1.0, 0.0005), Vector3(-0.0004, -1.0, 0.0009),
	Vector3(0.9, 0.43588989, 0.0), Vector3(0.89, 0.45596052, 0.0), Vector3(2.5, -0.4, 7.0),
]
const REFERENCE_PICK := "RIGHT if absf?\\(\\w+\\.dot\\(Vector3\\.RIGHT\\)\\) < \\d+(?:\\.\\d+)?"
const REFERENCE_PICK_OWNERS := ["combat/dispatcher.gd", "core/math_util.gd", "presentation/craft/enemy_boss_craft.gd"]
const STRUT_LINES := [
	"var y := d.normalized()",
	"var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD",
	"var x := y.cross(ref).normalized()",
	"var z := x.cross(y).normalized()",
	"return Transform3D(Basis(x, y, z), (p0 + p1) * 0.5)",
]
const POD_LINES := [
	"var y_axis := pod_vel.normalized()",
	"var ref := Vector3.RIGHT if absf(y_axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD",
	"var x_axis := y_axis.cross(ref).normalized()",
	"var z_axis := x_axis.cross(y_axis).normalized()",
	"_pod.global_basis = Basis(x_axis, y_axis, z_axis).scaled(_pod.scale)",
]


func _same(a: Basis, b: Basis) -> bool:
	for i in 3:
		for j in 3:
			if absf(a[i][j] - b[i][j]) > TOLERANCE:
				return false
	return true


func _quarter_turn(owner: Basis) -> Basis:
	return Basis(-owner.z, owner.y, owner.x)


func _has_lines(t, path: String, lines: Array) -> Array:
	var have := {}
	for line in SourceScan.text(t, path).split("\n"):
		have[line.strip_edges()] = true
	return lines.filter(func(line: String) -> bool: return not have.has(line))


func run(t) -> void:
	var vfx = Vfx.new()
	var squash_off := []
	var facing_off := []
	var strut_off := []
	for dir in DIRECTIONS:
		var owner := MathUtil.basis_up(dir)
		t.check("MathUtil.basis_up(%s) is orthonormal with its y along the direction" % str(dir),
			owner.is_conformal() and _same(owner.orthonormalized(), owner)
			and owner.y.is_equal_approx(dir.normalized()) and is_equal_approx(owner.determinant(), 1.0), str(owner))
		var side := 1.0 + SQUASH * 0.5
		var squash_want := owner * Basis.from_scale(Vector3(side, 1.0 - SQUASH, side)) * owner.transposed()
		if not _same(Juice._axis_scale(dir, SQUASH), squash_want):
			squash_off.append(str(dir))
		for silhouette in ["ring", "wave"]:
			if not _same(vfx._facing_basis(silhouette, dir), owner):
				facing_off.append("%s %s" % [silhouette, str(dir)])
		if not _same(EnemyBossCraft._strut_xf(Vector3.ZERO, dir).basis, _quarter_turn(owner)):
			strut_off.append(str(dir))
	vfx.free()
	t.eq("Juice squash along an axis matches MathUtil.basis_up for every direction", squash_off, [])
	t.eq("Vfx ring and wave facing matches MathUtil.basis_up for every direction", facing_off, [])
	t.eq("EnemyBossCraft strut basis is MathUtil.basis_up turned a quarter about the direction", strut_off, [])
	t.eq("EnemyBossCraft._strut_xf keeps its cross-first build", _has_lines(t, BOSS_CRAFT, STRUT_LINES), [])
	t.eq("Dispatcher pod flight builds its basis the way _strut_xf does", _has_lines(t, DISPATCHER, POD_LINES), [])
	t.eq("fixture control: a RIGHT reference pick is found with abs or absf and any threshold",
		SourceScan.search(t, "var ref := Vector3.RIGHT if abs(d.dot(Vector3.RIGHT)) < 0.8 else Vector3.FORWARD\n", REFERENCE_PICK).size(), 1)
	var pickers := SourceScan.matching(t, ["res://src"], REFERENCE_PICK).map(
		func(p: String) -> String: return p.trim_prefix("res://src/"))
	pickers.sort()
	t.eq("only MathUtil and the two quarter-turn builds pick Vector3.RIGHT as the reference by a dot threshold",
		pickers, REFERENCE_PICK_OWNERS)
