extends SceneTree

# What a mine drives, drips and spills on its ground. Reads the works of a park file and the baked heights and
# writes assets/park/<map_id>/works.bin, zstd: the world x and z of the first texel as two 32-bit floats, then layer 0
# and layer 1, SIDE x SIDE texels each, one byte per channel:
#
#   layer 0  R  distance to the nearest haul road's centre, 1.0 at two half widths
#            G  distance to the nearest single pair of tyre tracks, 1.0 at TRACK_M
#            B  spilled ore, 1.0 in the middle of a heap's skirt and 0.0 at its reach
#            A  standing brine, 1.0 in the middle of a pool and 0.0 at the end of its crust
#   layer 1  R  damp strips on a haul road, signed metres inside the strip, 0.5 at its edge
#            G  distance back from a bench lip, measured on the upper bench only, 1.0 at LIP_M
#            B  ground drilled for a blast, 1.0 inside; the shader sets the holes on a grid of its own
#            A  free
#
# works.json holds the hashes scripts/park-bakes.mjs compares. assets/shaders/mine_ground.gdshaderinc draws the map.
#
#   godot --headless --path sketches/core-loop --script res://tools/park_works.gd -- --map=park_pit

const TOOL_FILES := ["res://tools/park_works.gd"]
const SCHEMA := "scrapkeep-works/1"
const SIDE := 1024
const GROUND_SIDE := 801
const GROUND_STEP := 2.0
const GROUND_HALF := 800.0
const TRACK_M := 8.0
const LIP_M := 12.0
const DAMP_M := 2.0
# How much slower a strip dries from its two ends than from its sides: the last four metres fade.
const DRY_END := 0.07
const LIP_DROP_M := 5.0


func _initialize() -> void:
	var map_id := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_id = arg.trim_prefix("--map=")
	var park_path := "res://src/world/park/%s.json" % map_id
	var dir := "res://assets/park/%s" % map_id
	var park = JSON.parse_string(FileAccess.get_file_as_string(park_path)) if FileAccess.file_exists(park_path) else null
	if not park is Dictionary or not park.has("works"):
		printerr("park_works: %s has no works" % map_id)
		quit(2)
		return
	var raw := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if raw == null or raw.get_length() != GROUND_SIDE * GROUND_SIDE * 4:
		printerr("park_works: %s/ground.bin is missing, run tools/park_bake.gd first" % dir)
		quit(1)
		return
	var ground := raw.get_buffer(raw.get_length()).to_float32_array()
	var out := FileAccess.open_compressed(dir + "/works.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	for at: float in park.works.origin:
		out.store_float(at)
	out.store_buffer(bake(park.works, ground))
	out.close()
	var info := {
		"schema": SCHEMA,
		"map": map_id,
		"park_sha256": FileAccess.get_sha256(park_path),
		"bake_json_sha256": FileAccess.get_sha256(dir + "/bake.json"),
		"tool_sha256": tool_sha256(),
		"files": {"works.bin": FileAccess.get_sha256(dir + "/works.bin")},
	}
	var meta := FileAccess.open(dir + "/works.json", FileAccess.WRITE)
	meta.store_string(JSON.stringify(info, "  ", true) + "\n")
	meta.close()
	print("park_works: %s, %d rows" % [map_id, park.works.rows.size()])
	quit(0)


static func tool_sha256() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for path in TOOL_FILES:
		ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


static func bake(works: Dictionary, ground: PackedFloat32Array) -> PackedByteArray:
	var origin := Vector2(works.origin[0], works.origin[1])
	var marks := PackedByteArray()
	marks.resize(SIDE * SIDE * 4)
	var water := PackedByteArray()
	water.resize(SIDE * SIDE * 4)
	for i in SIDE * SIDE:
		marks[i * 4] = 255
		marks[i * 4 + 1] = 255
	for row: Dictionary in works.rows:
		match row.kind:
			"haul", "track":
				_lane(marks, water, row, origin)
			"spill":
				_patch(marks, 2, row, origin)
			"brine":
				_patch(marks, 3, row, origin)
			"holes":
				_field(water, 2, row, origin)
	_lips(water, ground, origin)
	marks.append_array(water)
	return marks


# Two rounds of corner cutting turn a drawn line into one a truck can steer.
static func smooth(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p in points:
		line.append(Vector2(p[0], p[1]))
	for round in 3:
		var cut := PackedVector2Array([line[0]])
		for i in line.size() - 1:
			if i > 0:
				cut.append(line[i].lerp(line[i + 1], 0.25))
			if i < line.size() - 2:
				cut.append(line[i].lerp(line[i + 1], 0.75))
		cut.append(line[-1])
		line = cut
	return line


static func _lane(marks: PackedByteArray, water: PackedByteArray, row: Dictionary, origin: Vector2) -> void:
	var haul: bool = row.kind == "haul"
	var half := float(row.width_m) * 0.5 if haul else TRACK_M * 0.5
	var reach := half * 2.0
	var channel := 0 if haul else 1
	var line := smooth(row.points)
	var length := 0.0
	for i in line.size() - 1:
		length += line[i].distance_to(line[i + 1])
	var rng := RandomNumberGenerator.new()
	rng.seed = String(row.id).hash()
	var strips: Array[Vector4] = []
	var at := rng.randf_range(0.0, 30.0)
	while haul and at < length:
		var run := rng.randf_range(18.0, 64.0)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var inner := rng.randf_range(0.02, 0.2) * half
		strips.append(Vector4(at, at + run, side * inner, side * rng.randf_range(0.55, 0.92) * half))
		at += run * rng.randf_range(0.6, 1.5)
	var before := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var d := line[i + 1] - a
		var span := d.length()
		if span < 0.001:
			continue
		var lo := (a.min(line[i + 1]) - Vector2.ONE * reach - origin).floor().max(Vector2.ZERO)
		var hi := (a.max(line[i + 1]) + Vector2.ONE * reach - origin).ceil().min(Vector2.ONE * (SIDE - 1))
		for z in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var rel := Vector2(x + 0.5, z + 0.5) + origin - a
				var t := clampf(rel.dot(d) / (span * span), 0.0, 1.0)
				var away := (rel - d * t).length()
				if away >= reach:
					continue
				var k := (z * SIDE + x) * 4
				var value := roundi(255.0 * away / reach)
				if value > marks[k + channel]:
					continue
				marks[k + channel] = value
				if not haul:
					continue
				var across := rel.dot(Vector2(-d.y, d.x) / span)
				var along := before + t * span
				var damp := -DAMP_M
				for strip in strips:
					var low := minf(strip.z, strip.w)
					var high := maxf(strip.z, strip.w)
					damp = maxf(damp, minf(minf(across - low, high - across), DRY_END * minf(along - strip.x, strip.y - along)))
				water[k] = roundi(255.0 * clampf(0.5 + 0.5 * damp / DAMP_M, 0.0, 1.0))
		before += span


static func _patch(marks: PackedByteArray, channel: int, row: Dictionary, origin: Vector2) -> void:
	var centre := Vector2(row.at[0], row.at[1])
	var half := Vector2(row.size[0], row.size[1]) * 0.5
	var turn := -deg_to_rad(float(row.get("yaw_deg", 0.0)))
	var reach := Vector2.ONE * half.length()
	var lo := (centre - reach - origin).floor().max(Vector2.ZERO)
	var hi := (centre + reach - origin).ceil().min(Vector2.ONE * (SIDE - 1))
	for z in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var p := (Vector2(x + 0.5, z + 0.5) + origin - centre).rotated(turn) / half
			var k := (z * SIDE + x) * 4 + channel
			marks[k] = maxi(marks[k], roundi(255.0 * clampf(1.0 - p.length(), 0.0, 1.0)))


static func _field(marks: PackedByteArray, channel: int, row: Dictionary, origin: Vector2) -> void:
	var half := Vector2(row.size[0], row.size[1]) * 0.5
	var corner := Vector2(row.at[0], row.at[1]) - half - origin
	for z in range(maxi(0, floori(corner.y)), mini(SIDE, ceili(corner.y + half.y * 2.0))):
		for x in range(maxi(0, floori(corner.x)), mini(SIDE, ceili(corner.x + half.x * 2.0))):
			marks[(z * SIDE + x) * 4 + channel] = 255


# A lip is ground with a drop beside it. Its distance runs back over the upper bench and never down the face.
static func _lips(water: PackedByteArray, ground: PackedFloat32Array, origin: Vector2) -> void:
	var far := PackedFloat32Array()
	far.resize(GROUND_SIDE * GROUND_SIDE)
	far.fill(LIP_M)
	var steps := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	var edge: Array[Vector2i] = []
	for z in range(1, GROUND_SIDE - 1):
		for x in range(1, GROUND_SIDE - 1):
			var here := ground[z * GROUND_SIDE + x]
			for step: Vector2i in steps:
				if here - ground[(z + step.y) * GROUND_SIDE + x + step.x] > LIP_DROP_M:
					far[z * GROUND_SIDE + x] = 0.0
					edge.append(Vector2i(x, z))
					break
	while not edge.is_empty():
		var next: Array[Vector2i] = []
		for cell in edge:
			var from := far[cell.y * GROUND_SIDE + cell.x]
			var level := ground[cell.y * GROUND_SIDE + cell.x]
			for step: Vector2i in steps:
				var to := cell + step
				if to.x < 1 or to.y < 1 or to.x >= GROUND_SIDE - 1 or to.y >= GROUND_SIDE - 1:
					continue
				var k := to.y * GROUND_SIDE + to.x
				var there := from + GROUND_STEP * Vector2(step).length()
				if there < far[k] and absf(ground[k] - level) < 2.5:
					far[k] = there
					next.append(to)
		edge = next
	for z in SIDE:
		for x in SIDE:
			var p := (Vector2(x + 0.5, z + 0.5) + origin + Vector2.ONE * GROUND_HALF) / GROUND_STEP
			var cell := Vector2i(p.floor()).clampi(0, GROUND_SIDE - 2)
			var f := p - Vector2(cell)
			var k := cell.y * GROUND_SIDE + cell.x
			var value := lerpf(lerpf(far[k], far[k + 1], f.x), lerpf(far[k + GROUND_SIDE], far[k + GROUND_SIDE + 1], f.x), f.y)
			water[(z * SIDE + x) * 4 + 1] = roundi(255.0 * clampf(value / LIP_M, 0.0, 1.0))
