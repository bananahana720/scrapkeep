extends SceneTree

# How high the cave roof is over a place, read in one lookup by whoever has to stay under it.

const CaveVault := preload("res://src/presentation/cave_vault.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "park_sinkhole"
# Steepest the lookup may climb, so a camera under it rises and does not jump.
const CLIMB := 2.0
const READS := 100000


func _initialize() -> void:
	var t := T.new("cave_vault_roof_test")
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % PARK))
	var row: Dictionary = CaveVault.PARKS[PARK]
	var box: Rect2 = row["box"]
	# Open ground up to 40 m from the box, rock beyond.
	var height := func(at: Vector2) -> float:
		return -100.0 if box.grow(-40.0).has_point(at) else 0.0
	var vault := CaveVault.new(row, park["park_rows"], height)
	t.check("no roof before it is built", is_inf(vault.roof_at(0.0, -100.0)))
	vault.start()
	var parent := Node3D.new()
	root.add_child(parent)
	while vault.build_next(parent):
		pass
	var above := 0
	var under := 0.0
	var climb := 0.0
	var reads := 0
	var step := CaveVault.CELL_M
	for j in range(15, int(box.size.y / step) - 15, 3):
		for i in range(15, int(box.size.x / step) - 15, 3):
			var at := box.position + Vector2(i, j) * step
			var got: float = vault.roof_at(at.x, at.y)
			if is_inf(got):
				continue
			var rock: float = vault.ceiling(at.x, at.y)
			reads += 1
			above += int(got > rock + 0.01)
			under += rock - got
			var next: float = vault.roof_at(at.x + 1.0, at.y)
			if is_finite(next):
				climb = maxf(climb, absf(next - got))
	t.check("it never stands above the drawn rock", reads > 1000 and above == 0, "%d of %d" % [above, reads])
	t.check("it has no steps", climb < CLIMB, "%.2f m in one metre" % climb)
	for hole: Dictionary in row["holes"]:
		var at: Vector2 = hole["at"]
		t.check("hole at %s is %s" % [at, "open" if hole.has("open") else "shut"], is_inf(vault.roof_at(at.x, at.y)) == hole.has("open"))
	var from := Time.get_ticks_usec()
	for i in READS:
		vault.roof_at(float(i % 300), -200.0)
	print("MEASURE roof_at %.2f us a read, %.1f m under the rock on average, steepest %.2f" % [float(Time.get_ticks_usec() - from) / READS, under / reads, climb])
	quit(t.verdict())
