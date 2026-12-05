extends SceneTree

const T := preload("res://tests/support/t.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")

const PARKS := ["park_pit", "park_sinkhole", "park_test"]
const AUTO_BIT := 1
const HOLE_BIT := 4
const CELLS := 800
const REGION := 1024
const SAMPLES := 2500
const CELL_SAMPLES := 150
const BYTE := 1.0 / 255.0 + 0.0001
const TOL := 2.0 / 255.0 + 0.0001
const DEEP := 5
const MARGIN := 8
const BASALT_RENDERED_LAB := [Vector3(52.49, 7.1, 12.2), Vector3(52.27, 7.2, 12.2)]
const BASALT_BOARD := Vector3(101, 93, 93)
const BASALT_UNCORRECTED := Color(0.610, 0.685, 1.0, 0.5)
const BASALT_CORRECTED_LSTAR := 34.9
const TAILINGS_SCALE := 0.65
const TAILINGS_UNSCALED := Color(1.0, 0.861, 0.843, 0.5)
const TAILINGS_SCALED_LSTAR := 49.7

var t := T.new("park_ground_surface_test")
var _mults := {}
var _floor_mean := Color.WHITE
var _hole_cells_seen := 0
var _bite := PackedByteArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_pin_floor_mean()
	_pin_mults()
	_pin_render_correction()
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	for id in PARKS:
		await process_frame
		var render: Node3D = ParkTerrain.make_render(holder, "Render_" + id)
		var ground := ParkTerrain.new()
		holder.add_child(ground)
		ground.start(id, null, false, render)
		await process_frame
		_check_park(id, render, ground.heights)
		ground.queue_free()
		render.queue_free()
		await process_frame
	_check_planted()
	t.check("some park checked has hole cells", _hole_cells_seen > 0, str(_hole_cells_seen))
	quit(t.verdict())


func _pin_floor_mean() -> void:
	var row: Dictionary = MaterialSlots.row("ground")
	# quirk: Godot's headless dummy renderer hands back a texture's own image from get_image(), so the decompress and convert run on a copy.
	var img: Image = PaletteMaterials.look_texture(row.textures.floor_map).get_image().duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var data := img.get_data()
	var n := data.size() / 4
	var sum := [0, 0, 0]
	for p in n:
		sum[0] += data[p * 4]
		sum[1] += data[p * 4 + 1]
		sum[2] += data[p * 4 + 2]
	var mean := Color(sum[0] / 255.0 / n, sum[1] / 255.0 / n, sum[2] / 255.0 / n)
	var declared = (ParkTerrain as GDScript).get_script_constant_map().get("GROUND_FLOOR_MEAN", Color.MAGENTA)
	t.check("GROUND_FLOOR_MEAN = floor texture mean over %d pixels, within 2/255" % n, absf(declared.r - mean.r) <= 2.0 / 255.0 and absf(declared.g - mean.g) <= 2.0 / 255.0 and absf(declared.b - mean.b) <= 2.0 / 255.0, "got %s, want %s" % [declared, mean])
	_floor_mean = mean


func _pin_mults() -> void:
	var fm := _floor_mean
	var boards := {
		2: [Vector3(239, 194, 148), Vector3(243, 167, 102.5), 59.5],
		3: [Vector3(245, 172, 116), Vector3(245, 172, 116), TAILINGS_SCALED_LSTAR],
		4: [Vector3(101, 92.5, 93), Vector3(153, 126, 111), BASALT_CORRECTED_LSTAR],
	}
	_mults = {}
	for slot in boards:
		var b: Array = boards[slot]
		var target := _derive(b[0], b[1], fm)
		var want := Color(target.x / fm.r, target.y / fm.g, target.z / fm.b, 0.5)
		if slot == 4:
			want = ParkTerrain.render_corrected(want, _basalt_rendered(), BASALT_BOARD)
		elif slot == 3:
			want = ParkTerrain.linear_scaled(want, ParkTerrain.TAILINGS_NOON_SCALE)
		_mults[slot] = want
		var got := ParkTerrain.slot_tint(slot)
		t.check("slot %d multiplier = the rule on the raw patches %s, within 0.003" % [slot, want], absf(got.r - want.r) <= 0.003 and absf(got.g - want.g) <= 0.003 and absf(got.b - want.b) <= 0.003, "got %s" % got)
		t.near("slot %d target L* (the stored multiplier times the floor mean)" % slot, _lstar(Vector3(got.r * fm.r, got.g * fm.g, got.b * fm.b)), b[2], 0.3)
		t.near("slot %d multiplier alpha is Terrain3D's default 127/255" % slot, got.a, 127.0 / 255.0, 0.0001)
		t.check("slot %d multiplier is at most 1 per channel (a colour map cannot brighten)" % slot, got.r <= 1.0 and got.g <= 1.0 and got.b <= 1.0)
		var park_target := _park_target(slot)
		_near_color("slot %d target = multiplier * floor mean" % slot, park_target, Color(got.r * fm.r, got.g * fm.g, got.b * fm.b))
	t.check("the tailings multiplier darkens red, green and blue and keeps red the largest", ParkTerrain.slot_tint(3).r < 1.0 and ParkTerrain.slot_tint(3).r > ParkTerrain.slot_tint(3).g and ParkTerrain.slot_tint(3).g >= ParkTerrain.slot_tint(3).b)
	t.check("the tailings target is much lighter than the old charcoal tint", _park_target(3).g > 0.40, str(_park_target(3)))
	for slot in _mults:
		if slot == 4 or slot == 3:
			continue
		var m := ParkTerrain.slot_tint(slot)
		t.check("slot %d: some channel of the multiplier is 1 (the cap)" % slot, m.r == 1.0 or m.g == 1.0 or m.b == 1.0, str(m))


func _basalt_rendered() -> Vector3:
	return (BASALT_RENDERED_LAB[0] + BASALT_RENDERED_LAB[1]) * 0.5


func _pin_render_correction() -> void:
	var fm := _floor_mean
	var b := _derive(Vector3(101, 92.5, 93), Vector3(153, 126, 111), fm)
	var base := Color(b.x / fm.r, b.y / fm.g, b.z / fm.b, 0.5)
	var want := ParkTerrain.render_corrected(base, _basalt_rendered(), BASALT_BOARD)
	var got: Color = ParkTerrain.MULT_BASALT
	t.check("MULT_BASALT = render_corrected(board_multiplier, mean of the two poses, board patch), within 0.002", _near(got, want, 0.002), "got %s, want %s" % [got, want])
	t.check("the correction lands near the linear-light value (0.426, 0.535, 0.898)", _near(want, Color(0.426, 0.535, 0.898, 0.5), 0.003), str(want))
	var same := ParkTerrain.render_corrected(base, Vector3(40.2, 2.7, 0.7), Vector3(101, 93, 93))
	t.check("a render equal to the board returns the multiplier (identity), within 0.01", _near(same, base, 0.01), "got %s, want %s" % [same, base])
	var mid := Color(0.8, 0.8, 0.8, 0.5)
	var warm := ParkTerrain.render_corrected(mid, Vector3(52.0, 12.0, 20.0), Vector3(101, 93, 93))
	var cool := ParkTerrain.render_corrected(mid, Vector3(52.0, 0.0, 0.0), Vector3(101, 93, 93))
	t.check("a render warmer than the board lowers red relative to blue", warm.r / warm.b < cool.r / cool.b, "%s vs %s" % [warm, cool])
	t.check("the result is clamped to [0, 1]", ParkTerrain.render_corrected(Color(1, 1, 1, 0.5), Vector3(10, 0, 0), Vector3(200, 200, 200)).b <= 1.0)
	var scaled := ParkTerrain.linear_scaled(TAILINGS_UNSCALED, TAILINGS_SCALE)
	t.check("MULT_TAILINGS = linear_scaled(board_multiplier, 0.65), within 0.002", _near(ParkTerrain.MULT_TAILINGS, scaled, 0.002), "got %s, want %s" % [ParkTerrain.MULT_TAILINGS, scaled])
	t.near("TAILINGS_NOON_SCALE is the cited 0.65", ParkTerrain.TAILINGS_NOON_SCALE, TAILINGS_SCALE, 0.0001)
	t.check("planted control: the unscaled tailings literal fails the new pin", not _near(TAILINGS_UNSCALED, scaled, 0.002))
	t.check("linear_scaled(m, 1) is the identity", _near(ParkTerrain.linear_scaled(Color(0.3, 0.6, 0.9, 0.5), 1.0), Color(0.3, 0.6, 0.9, 0.5), 0.001))
	t.check("planted control: the old literal %s fails the new pin" % BASALT_UNCORRECTED, not _near(BASALT_UNCORRECTED, want, 0.002), str(want))


func _derive(material: Vector3, ground: Vector3, floor_mean: Color) -> Vector3:
	var m := material / 255.0
	var g := ground / 255.0
	var want := _luma(Vector3(floor_mean.r, floor_mean.g, floor_mean.b)) * _luma(m) / _luma(g)
	var lo := 0.0
	var hi := 4.0
	for i in 60:
		var mid := (lo + hi) * 0.5
		if _luma(Vector3(mid, mid * m.y / m.x, mid * m.z / m.x)) < want:
			lo = mid
		else:
			hi = mid
	var target := Vector3(lo, lo * m.y / m.x, lo * m.z / m.x)
	var worst := maxf(target.x / floor_mean.r, maxf(target.y / floor_mean.g, target.z / floor_mean.b))
	return target / worst if worst > 1.0 else target


func _decode(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


func _luma(srgb: Vector3) -> float:
	return 0.2126 * _decode(srgb.x) + 0.7152 * _decode(srgb.y) + 0.0722 * _decode(srgb.z)


func _lstar(srgb: Vector3) -> float:
	var y := _luma(srgb)
	return 116.0 * (pow(y, 1.0 / 3.0) if y > 0.008856 else 7.787 * y + 16.0 / 116.0) - 16.0


func _park_target(slot: int) -> Color:
	var script: GDScript = ParkTerrain
	var has := script.get_script_method_list().any(func(m): return m.name == "slot_target")
	return script.call("slot_target", slot) if has else Color.MAGENTA


func _near_color(label: String, got: Color, want: Color) -> void:
	t.check(label, absf(got.r - want.r) <= BYTE and absf(got.g - want.g) <= BYTE and absf(got.b - want.b) <= BYTE, "got %s, want %s" % [got, want])


func _tint(slot: int) -> Color:
	if not _mults.has(slot):
		return Color(1.0, 1.0, 1.0, 0.5)
	return _mults[slot]


func _near(a: Color, b: Color, tol: float) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol and absf(a.a - b.a) <= tol


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= BYTE and absf(a.g - b.g) <= BYTE and absf(a.b - b.b) <= BYTE and absf(a.a - b.a) <= BYTE


func _slot_at(surface: PackedByteArray, x: int, z: int) -> int:
	if x < -CELLS or x >= CELLS or z < -CELLS or z >= CELLS:
		return -1
	return surface[((z + CELLS) >> 1) * CELLS + ((x + CELLS) >> 1)]


func _mark_bite(h: PackedFloat32Array) -> void:
	var side := CELLS + 1
	var steep := PackedByteArray()
	steep.resize(side * side)
	for j in side:
		for i in side:
			var idx := j * side + i
			var left: float = h[idx - (1 if i > 0 else 0)]
			var right: float = h[idx + (1 if i < side - 1 else 0)]
			var back: float = h[idx - (side if j > 0 else 0)]
			var front: float = h[idx + (side if j < side - 1 else 0)]
			if Vector3(left - right, 4.0, back - front).normalized().y < 0.866:
				steep[idx] = 1
	_bite.resize(CELLS * CELLS)
	for j in CELLS:
		for i in CELLS:
			var a := j * side + i
			_bite[j * CELLS + i] = 1 if steep[a] + steep[a + 1] + steep[a + side] + steep[a + side + 1] > 0 else 0


func _check_park(id: String, render: Node3D, heights: PackedFloat32Array) -> void:
	_mark_bite(heights)
	var dir := "res://assets/park/" + id
	var surface := FileAccess.get_file_as_bytes(dir + "/surface.bin")
	var holes := FileAccess.get_file_as_bytes(dir + "/holes.bin")
	t.eq(id + " surface.bin size", surface.size(), CELLS * CELLS)
	var deep := _deep_cells(surface)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261022
	var bad_auto := 0
	var bad_color := 0
	var first := ""
	var seen := {}
	for loc in ParkTerrain.REGIONS:
		var region: Object = render.data.get_region(loc)
		if not t.check("%s region %s exists" % [id, loc], region != null):
			continue
		var control: Image = region.get_control_map()
		var color: Image = region.get_color_map()
		t.eq("%s region %s colour map format RGBA8" % [id, loc], color.get_format(), Image.FORMAT_RGBA8)
		print("%s region %s colour map mipmaps (added by Terrain3D): %s" % [id, loc, color.has_mipmaps()])
		var x0 := loc.x * REGION
		var z0 := loc.y * REGION
		var points: Array[Vector2i] = [Vector2i(0, 0), Vector2i(REGION - 1, 0), Vector2i(0, REGION - 1), Vector2i(REGION - 1, REGION - 1)]
		for edge in [-CELLS - 9, -CELLS - 8, -CELLS, -CELLS + 1, CELLS - 2, CELLS - 1, CELLS, CELLS + 1, CELLS + MARGIN - 1, CELLS + MARGIN, CELLS + MARGIN + 1]:
			for along in [-CELLS, -1, 0, 1, CELLS - 1, CELLS]:
				points.append(Vector2i(edge - x0, along - z0))
				points.append(Vector2i(along - x0, edge - z0))
		for n in SAMPLES:
			points.append(Vector2i(rng.randi_range(0, REGION - 1), rng.randi_range(0, REGION - 1)))
		var checked := 0
		for p in points:
			if p.x < 0 or p.x >= REGION or p.y < 0 or p.y >= REGION:
				continue
			var x := x0 + p.x
			var z := z0 + p.y
			var word := control.get_data().decode_u32((p.y * REGION + p.x) * 4)
			checked += 1
			if word & AUTO_BIT == 0:
				bad_auto += 1
				if first.is_empty():
					first = "no auto bit at (%d, %d)" % [x, z]
			var slot := _slot_at(surface, x, z)
			var want := Color(1.0, 1.0, 1.0, 0.5)
			if slot >= 0:
				if deep[((z + CELLS) >> 1) * CELLS + ((x + CELLS) >> 1)] == 0:
					continue
				want = _tint(slot)
			elif x > -CELLS - MARGIN and x < CELLS + MARGIN - 1 and z > -CELLS - MARGIN and z < CELLS + MARGIN - 1:
				continue
			seen[slot] = int(seen.get(slot, 0)) + 1
			if not _near(color.get_pixel(p.x, p.y), want, TOL):
				bad_color += 1
				if first.is_empty():
					first = "colour %s at (%d, %d) slot %d, want %s" % [color.get_pixel(p.x, p.y), x, z, slot, want]
		t.check("%s region %s checked 2000+ vertices" % [id, loc], checked >= 2000, str(checked))
	var colour_checked := 0
	for slot in seen:
		colour_checked += int(seen[slot])
	print("%s: random vertices colour-checked per slot (feathered ones skipped, -1 is the far apron): %s" % [id, seen])
	t.check(id + " colour-checked 2000+ deep or far-apron vertices", colour_checked >= 2000, str(colour_checked))
	t.eq(id + " vertices without the auto bit", bad_auto, 0)
	t.eq(id + " vertices with the wrong colour " + first, bad_color, 0)
	_check_blit(id, render, surface, rng)
	_check_cells(id, render, surface, deep, rng)
	_check_boundaries(id, render, surface, rng)
	_check_holes(id, render, holes)


func _vertex(render: Node3D, x: int, z: int) -> Array:
	var loc := Vector2i(floori(x / float(REGION)), floori(z / float(REGION)))
	var region: Object = render.data.get_region(loc)
	var px := x - loc.x * REGION
	var pz := z - loc.y * REGION
	return [region.get_control_map().get_data().decode_u32((pz * REGION + px) * 4), region.get_color_map().get_pixel(px, pz)]


func _deep_cells(surface: PackedByteArray) -> PackedByteArray:
	var edge := PackedInt32Array()
	edge.resize(CELLS * CELLS)
	for j in CELLS:
		for i in CELLS:
			var k := j * CELLS + i
			var slot := surface[k]
			if _bite[k] == 1:
				edge[k] = 1
			if (i < CELLS - 1 and surface[k + 1] != slot) or (j < CELLS - 1 and surface[k + CELLS] != slot):
				edge[k] = 1
				if i < CELLS - 1 and surface[k + 1] != slot:
					edge[k + 1] = 1
				if j < CELLS - 1 and surface[k + CELLS] != slot:
					edge[k + CELLS] = 1
	var wide := 2 * DEEP + 1
	var rows := PackedInt32Array()
	rows.resize(CELLS * CELLS)
	for j in CELLS:
		var run := 0
		for i in range(0, mini(DEEP, CELLS)):
			run += edge[j * CELLS + i]
		for i in CELLS:
			if i + DEEP < CELLS:
				run += edge[j * CELLS + i + DEEP]
			if i - DEEP - 1 >= 0:
				run -= edge[j * CELLS + i - DEEP - 1]
			rows[j * CELLS + i] = run
	var deep := PackedByteArray()
	deep.resize(CELLS * CELLS)
	for i in CELLS:
		var run := 0
		for j in range(0, mini(DEEP, CELLS)):
			run += rows[j * CELLS + i]
		for j in CELLS:
			if j + DEEP < CELLS:
				run += rows[(j + DEEP) * CELLS + i]
			if j - DEEP - 1 >= 0:
				run -= rows[(j - DEEP - 1) * CELLS + i]
			if run == 0 and i >= DEEP and i < CELLS - DEEP and j >= DEEP and j < CELLS - DEEP:
				deep[j * CELLS + i] = 1
	return deep


func _check_cells(id: String, render: Node3D, surface: PackedByteArray, deep: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var by_slot := {}
	for k in surface.size():
		if not by_slot.has(surface[k]):
			by_slot[surface[k]] = []
		by_slot[surface[k]].append(k)
	var counts := {}
	for slot in by_slot:
		var pool: Array = by_slot[slot].filter(func(k): return deep[k] == 1)
		var bad := 0
		var n := mini(CELL_SAMPLES, pool.size())
		for s in n:
			var k: int = pool[rng.randi_range(0, pool.size() - 1)]
			for dz in 2:
				for dx in 2:
					var v := _vertex(render, -CELLS + 2 * (k % CELLS) + dx, -CELLS + 2 * (k / CELLS) + dz)
					if not _near(v[1], _tint(slot), TOL):
						bad += 1
		counts[slot] = n
		t.eq("%s slot %d cells (%d in the bake, %d deep) wear their multiplier on all four vertices" % [id, slot, by_slot[slot].size(), pool.size()], bad, 0)
		if n >= 100:
			t.check("%s slot %d: at least 100 deep cells checked" % [id, slot], true, "%d checked of %d deep" % [n, pool.size()])
			continue
		var near_bad := 0
		var calm: Array = by_slot[slot].filter(func(k): return _bite[k] == 0)
		var near_n := mini(CELL_SAMPLES, calm.size())
		var lo := Color(1, 1, 1)
		var hi := Color(0, 0, 0)
		for other in by_slot:
			var m := _tint(other)
			lo = Color(minf(lo.r, m.r), minf(lo.g, m.g), minf(lo.b, m.b))
			hi = Color(maxf(hi.r, m.r), maxf(hi.g, m.g), maxf(hi.b, m.b))
		for s in near_n:
			var k: int = calm[rng.randi_range(0, calm.size() - 1)]
			var c: Color = _vertex(render, -CELLS + 2 * (k % CELLS), -CELLS + 2 * (k / CELLS))[1]
			if c.r < lo.r - TOL or c.r > hi.r + TOL or c.g < lo.g - TOL or c.g > hi.g + TOL or c.b < lo.b - TOL or c.b > hi.b + TOL:
				near_bad += 1
		t.eq("%s slot %d has only %d deep cells; %d of its cells stay inside the multiplier hull (cells off it)" % [id, slot, pool.size(), near_n], near_bad, 0)
		t.check("%s slot %d: at least 100 cells checked against the hull" % [id, slot], near_n >= 100, str(near_n))
	print("%s: deep cells checked per slot: %s" % [id, counts])


func _full_diff(slots: Array) -> Array:
	var diff := [0.0, 0.0, 0.0]
	for a in slots:
		for b in slots:
			var ca := _tint(a)
			var cb := _tint(b)
			diff[0] = maxf(diff[0], absf(ca.r - cb.r))
			diff[1] = maxf(diff[1], absf(ca.g - cb.g))
			diff[2] = maxf(diff[2], absf(ca.b - cb.b))
	return diff


func _max_step(read: Callable, x0: int, z0: int, w: int, h: int) -> Array:
	var step := [0.0, 0.0, 0.0]
	for z in range(z0, z0 + h):
		for x in range(x0, x0 + w):
			var c: Color = read.call(x, z)
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var o: Color = read.call(x + d.x, z + d.y)
				step[0] = maxf(step[0], absf(c.r - o.r))
				step[1] = maxf(step[1], absf(c.g - o.g))
				step[2] = maxf(step[2], absf(c.b - o.b))
	return step


func _check_boundaries(id: String, render: Node3D, surface: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var pick := -1
	var best := 0.0
	var present_slots := {}
	for v in surface:
		present_slots[v] = true
	for slot in present_slots:
		if not _mults.has(slot):
			continue
		var m: Color = _mults[slot]
		var d := maxf(1.0 - m.r, maxf(1.0 - m.g, 1.0 - m.b))
		if d > best:
			best = d
			pick = slot
	if best < 0.05:
		t.check("%s has no tinted slot differing from white by 0.05 (best %.3f): border bound skipped" % [id, best], true)
		return
	var found: Array[int] = []
	for k in surface.size():
		if surface[k] == pick and k % CELLS > 30 and k % CELLS < CELLS - 30 and k / CELLS > 30 and k / CELLS < CELLS - 30 and surface[k + 1] != pick:
			found.append(k)
	if not t.check("%s has a slot %d cell with another slot to its +x side" % [id, pick], not found.is_empty()):
		return
	var read := func(x: int, z: int) -> Color: return _vertex(render, x, z)[1]
	var worst := [0.0, 0.0, 0.0]
	var worst_diff := [0.0, 0.0, 0.0]
	var done := 0
	var tries := 0
	while done < 3 and tries < 4000:
		tries += 1
		var k := found[rng.randi_range(0, found.size() - 1)]
		var cx := -CELLS + 2 * (k % CELLS)
		var cz := -CELLS + 2 * (k / CELLS)
		var present := {}
		var biting := false
		for dj in range(-14, 15):
			for di in range(-14, 15):
				present[surface[k + dj * CELLS + di]] = true
				biting = biting or _bite[k + dj * CELLS + di] == 1
		if biting:
			continue
		done += 1
		var diff := _full_diff(present.keys())
		var step := _max_step(read, cx - 24, cz - 24, 48, 48)
		for c in 3:
			t.check("%s border near vertex (%d, %d) channel %d: max step %.4f <= diff %.4f / 8 + 2/255" % [id, cx, cz, c, step[c], diff[c]], step[c] <= diff[c] / 8.0 + 2.0 / 255.0 + 0.0001)
			worst[c] = maxf(worst[c], step[c])
			worst_diff[c] = maxf(worst_diff[c], diff[c])
		if maxf(diff[0], maxf(diff[1], diff[2])) >= 0.05:
			t.check("%s border near (%d, %d) is a real border (some channel steps 1/255 or more)" % [id, cx, cz], maxf(step[0], maxf(step[1], step[2])) >= 1.0 / 255.0)
	t.eq("%s: real borders without a pylon bite in the window, of 3 wanted (%d draws)" % [id, tries], done, 3)
	print("%s: max 1 m step over 3 real borders (r, g, b): %s of full difference %s" % [id, worst, worst_diff])


func _check_blit(id: String, render: Node3D, surface: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var script: GDScript = ParkTerrain
	if not script.get_script_method_list().any(func(m): return m.name == "feather"):
		t.check(id + " blit: park_terrain.gd declares feather()", false)
		return
	var margin: int = script.get_script_constant_map().get("FEATHER_MARGIN", 8)
	var bytes := PackedByteArray()
	bytes.resize(CELLS * CELLS * 4)
	for k in surface.size():
		var m := ParkTerrain.slot_tint(surface[k])
		bytes[k * 4] = roundi(m.r * 255.0)
		bytes[k * 4 + 1] = roundi(m.g * 255.0)
		bytes[k * 4 + 2] = roundi(m.b * 255.0)
		bytes[k * 4 + 3] = 127
	var img: Image = script.call("feather", Image.create_from_data(CELLS, CELLS, false, Image.FORMAT_RGBA8, bytes))
	var lo := -CELLS - margin
	var hi := CELLS + margin - 1
	var points: Array[Vector2i] = []
	for edge in [lo, lo + 1, -CELLS - 1, -CELLS, -CELLS + 1, CELLS - 2, CELLS - 1, CELLS, hi - 1, hi]:
		for n in 40:
			var along := rng.randi_range(lo, hi)
			points.append(Vector2i(edge, along))
			points.append(Vector2i(along, edge))
	for n in 3000:
		points.append(Vector2i(rng.randi_range(lo, hi), rng.randi_range(lo, hi)))
	t.check(id + " blit: feather()'s image has no mipmaps and is RGBA8", not img.has_mipmaps() and img.get_format() == Image.FORMAT_RGBA8)
	var regions := {}
	var counted := 0
	var bad := 0
	var shifted_x := 0
	var shifted_z := 0
	for p in points:
		if p.x >= -CELLS and p.x < CELLS and p.y >= -CELLS and p.y < CELLS and _bite[((p.y + CELLS) >> 1) * CELLS + ((p.x + CELLS) >> 1)] == 1:
			continue
		counted += 1
		var loc := Vector2i(floori(p.x / float(REGION)), floori(p.y / float(REGION)))
		regions[loc] = true
		var got: Color = _vertex(render, p.x, p.y)[1]
		var at := Vector2i(p.x + CELLS + margin, p.y + CELLS + margin)
		if got != img.get_pixel(at.x, at.y):
			bad += 1
		if at.x + 1 < img.get_width() and got != img.get_pixel(at.x + 1, at.y):
			shifted_x += 1
		if at.y + 1 < img.get_height() and got != img.get_pixel(at.x, at.y + 1):
			shifted_z += 1
	t.eq("%s blit: sampled vertices (%d, all four regions) off feather()'s pixel m + margin" % [id, counted], bad, 0)
	t.eq("%s blit: regions sampled" % id, regions.size(), 4)
	t.check("%s blit control: a one-pixel shift in x would mismatch %d vertices" % [id, shifted_x], shifted_x > 0)
	t.check("%s blit control: a one-pixel shift in z would mismatch %d vertices" % [id, shifted_z], shifted_z > 0)


func _check_planted() -> void:
	var white := Color(1.0, 1.0, 1.0, 0.5)
	var tailings := _tint(3)
	var cells := Image.create(CELLS, CELLS, false, Image.FORMAT_RGBA8)
	cells.fill(Color8(255, 255, 255, 127))
	var script: GDScript = ParkTerrain
	if not t.check("park_terrain.gd declares feather()", script.get_script_method_list().any(func(m): return m.name == "feather")):
		return
	cells.set_pixel(400, 400, Color(tailings.r, tailings.g, tailings.b, 127.0 / 255.0))
	var img: Image = script.call("feather", cells)
	var margin: int = script.get_script_constant_map().get("FEATHER_MARGIN", 8)
	t.eq("feather() of 800 cells is 1600 plus a margin each side", img.get_width(), CELLS * 2 + 2 * margin)
	var read := func(x: int, z: int) -> Color: return img.get_pixel(x + CELLS + margin, z + CELLS + margin)
	var diff := [absf(white.r - tailings.r), absf(white.g - tailings.g), absf(white.b - tailings.b)]
	var step := _max_step(read, -20, -20, 40, 40)
	for c in 3:
		t.check("planted isolated cell channel %d: max step %.4f <= diff %.4f / 8 + 2/255" % [c, step[c], diff[c]], step[c] <= diff[c] / 8.0 + 2.0 / 255.0 + 0.0001)
		if diff[c] >= 0.01:
			t.check("planted isolated cell channel %d: no step reaches the full difference %.4f" % [c, diff[c]], step[c] < diff[c])
	cells.fill(Color8(255, 255, 255, 127))
	for j in range(400, 404):
		for i in range(400, 404):
			cells.set_pixel(i, j, Color(tailings.r, tailings.g, tailings.b, 127.0 / 255.0))
	var block: Image = script.call("feather", cells)
	var block_read := func(x: int, z: int) -> Color: return block.get_pixel(x + CELLS + margin, z + CELLS + margin)
	var block_step := _max_step(block_read, -20, -20, 48, 48)
	for c in [1, 2]:
		t.check("planted 4 by 4 block channel %d: step %.4f within [diff / 16, diff / 8 + 2/255]" % [c, block_step[c]], block_step[c] <= diff[c] / 8.0 + 2.0 / 255.0 + 0.0001 and block_step[c] >= diff[c] / 16.0)
		t.check("planted 4 by 4 block channel %d: no step reaches the full difference" % c, block_step[c] < diff[c])
	cells.fill(Color(tailings.r, tailings.g, tailings.b, 127.0 / 255.0))
	t.check("planted isolated cell: alpha stays 127", img.get_pixel(CELLS + margin, CELLS + margin).a8 == 127 and img.get_pixel(0, 0).a8 == 127)
	t.check("planted isolated cell: pixels 20 m away are white", _near(read.call(20, 0), white, TOL) and _near(read.call(0, -20), white, TOL))
	var all: Image = script.call("feather", cells)
	var edge_read := func(x: int, z: int) -> Color: return all.get_pixel(x + CELLS + margin, z + CELLS + margin)
	for c in 3:
		var along := 0.0
		for x in range(-CELLS - margin, -CELLS + 12):
			var a: Color = edge_read.call(x, 0)
			var b: Color = edge_read.call(x + 1, 0)
			var dc := [absf(a.r - b.r), absf(a.g - b.g), absf(a.b - b.b)]
			along = maxf(along, dc[c])
		t.check("tint up to the edge, channel %d: max step %.4f <= diff %.4f / 8 + 2/255" % [c, along, diff[c]], along <= diff[c] / 8.0 + 2.0 / 255.0 + 0.0001)
	t.check("tint up to the edge: 8 m outside it the colour is white", _near(edge_read.call(-CELLS - margin, 0), white, TOL), str(edge_read.call(-CELLS - margin, 0)))
	t.check("tint up to the edge: the edge vertex is partway", edge_read.call(-CELLS, 0).g < white.g - 0.01, str(edge_read.call(-CELLS, 0)))
	t.check("tint up to the edge: 8 m inside it is the full tint", _near(edge_read.call(-CELLS + 8, 0), tailings, TOL), str(edge_read.call(-CELLS + 8, 0)))
	t.check("tint up to the far edge: 8 m outside it is white", _near(edge_read.call(CELLS + margin - 1, 0), white, TOL), str(edge_read.call(CELLS + margin - 1, 0)))


func _check_holes(id: String, render: Node3D, holes: PackedByteArray) -> void:
	var seen := 0
	var bad := 0
	for k in holes.size():
		if holes[k] != 1 or k % 7 != 0:
			continue
		seen += 1
		for dz in 2:
			for dx in 2:
				var word: int = _vertex(render, -CELLS + 2 * (k % CELLS) + dx, -CELLS + 2 * (k / CELLS) + dz)[0]
				if word & HOLE_BIT == 0:
					bad += 1
	_hole_cells_seen += seen
	t.eq(id + " hole vertices missing the hole bit", bad, 0)
