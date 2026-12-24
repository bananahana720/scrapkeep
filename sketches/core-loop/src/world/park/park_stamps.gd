extends RefCounted

const ParkLay := preload("res://src/world/park/park_lay.gd")

const TERRACE_STEP_M := 20.0

const SURFACE_SLOTS := ["sand", "sandstone", "concrete", "tailings", "basalt", "net"]
const SURFACE_DEFAULT := 0
const LANDFORM_SURFACE := {
	"arroyo": 0, "dry_wash": 0, "saguaro_stand": 0,
	"slot_canyon": 1, "slickrock": 1, "mesa_rim": 1, "butte": 1, "spire": 1, "hoodoo_field": 1,
	"cliff_dwelling": 1, "horseshoe_bend": 1, "river_canyon": 1, "gooseneck": 1, "sky_island": 1,
	"sinkhole": 1, "cenote_pool": 1, "travertine_terrace": 1,
	"canal": 2, "flume": 2, "penstock": 2, "pipeline": 2, "dam_face": 2, "spillway_tunnel": 2,
	"headframe": 2,
	"open_pit": 3, "tailings_bench": 3, "adit": 3, "shaft": 3, "flooded_shaft": 3,
	"lava_tube": 4, "meteor_crater": 4,
}

# The share of a butte's radius its side takes up.
const BUTTE_SIDE := 0.15
const ELLIPSES := ["butte", "spire", "bowl", "crater", "sinkhole"]


static func surface_slot(landform: String) -> int:
	return int(LANDFORM_SURFACE.get(landform, -1))


static func frame(row: Dictionary) -> Dictionary:
	var a := deg_to_rad(float(row["yaw_deg"]))
	var size: Array = row["size"]
	var out := {
		"stamp": String(row["stamp"]),
		"at": Vector2(float(row["at"][0]), float(row["at"][1])),
		"along": Vector2(sin(a), cos(a)),
		"across": Vector2(cos(a), -sin(a)),
		"length": maxf(float(size[0]), 0.001),
		"height": float(size[1]),
		"banked": String(row.get("element", "")) == "flow_line",
		"width": maxf(float(size[2]), 0.001),
		"ellipse": ELLIPSES.has(String(row["stamp"])),
		"canopy": row.get("canopy", {}),
		"catch": row.get("catch", {}),
		"bank": row.get("bank", {}),
		"round_m": maxf(float(row.get("round_m", 0.0)), 0.0),
		"end_slope": maxf(float(row.get("end_slope", 0.0)), 0.0),
		"side_slope": float(row.get("side_slope", 0.25)),
		"rim_rough": maxf(float(row.get("rim_rough", 0.0)), 0.0),
	}
	if String(row["stamp"]) == "lay":
		out["lay"] = ParkLay.prepare(row["lay"])
	return out


static func bounds(f: Dictionary) -> Array:
	if f.has("lay"):
		return ParkLay.bounds(f["lay"])
	var hl: Vector2 = (f["along"] as Vector2) * float(f["length"]) * 0.5
	var hw: Vector2 = (f["across"] as Vector2) * float(f["width"]) * 0.5
	var ex := absf(hl.x) + absf(hw.x)
	var ez := absf(hl.y) + absf(hw.y)
	var c: Vector2 = f["at"]
	return [c.x - ex, c.y - ez, c.x + ex, c.y + ez]


static func local(f: Dictionary, x: float, z: float) -> Vector2:
	var rel: Vector2 = Vector2(x, z) - (f["at"] as Vector2)
	return Vector2(rel.dot(f["along"]) / float(f["length"]), rel.dot(f["across"]) / float(f["width"]))


static func inside(f: Dictionary, x: float, z: float) -> bool:
	if f.has("lay"):
		return ParkLay.inside(f["lay"], x, z)
	var p := local(f, x, z)
	if f["ellipse"]:
		return 4.0 * (p.x * p.x + p.y * p.y) <= 1.0
	return absf(p.x) <= 0.5 and absf(p.y) <= 0.5


# The ground at (x, z) after this row's stamp, from the ground before it.
static func height(f: Dictionary, x: float, z: float, ground: float) -> float:
	return ParkLay.height(f["lay"], x, z, ground) if f.has("lay") else ground + offset(f, x, z)


static func offset(f: Dictionary, x: float, z: float) -> float:
	var p := local(f, x, z)
	var u := p.x
	var v := p.y
	var h: float = f["height"]
	var length: float = f["length"]
	var width: float = f["width"]
	if f["ellipse"]:
		var r := 2.0 * sqrt(u * u + v * v)
		if r > 1.0:
			return 0.0
		match f["stamp"]:
			"butte":
				# A floating deck ends at the lip. The catch net takes the drop.
				if f.get("side_slope", 0.25) == 0.0:
					return h
				if (f["catch"] as Dictionary).is_empty():
					return h * clampf((1.0 - r) / BUTTE_SIDE, 0.0, 1.0)
				var side := butte_side_m(f)
				return h + catch_rise(f["catch"], clampf((1.0 - r) * minf(length, width) * 0.5 / side, 0.0, 1.0), side)
			"spire":
				return h * smoothstep(1.0, 0.4, r)
			"bowl":
				return -h * (1.0 - r * r)
			"crater":
				var cut := 0.0
				if r < 0.8:
					cut = -h * (1.0 - (r / 0.8) * (r / 0.8))
				return cut + 0.2 * h * maxf(0.0, 1.0 - absf(r - 0.85) / 0.15)
			"sinkhole":
				return -h * clampf((1.0 - r) / 0.1, 0.0, 1.0)
		return 0.0
	if absf(u) > 0.5 or absf(v) > 0.5:
		return 0.0
	var side_m := (0.5 - absf(v)) * width
	var end_m := (0.5 - absf(u)) * length
	match f["stamp"]:
		"plateau":
			return h
		"mesa":
			return h * clampf(minf(side_m, end_m) / maxf(0.3 * h, 0.001), 0.0, 1.0)
		"ramp":
			# A cut through a terrace needs a rideable bank where another line crosses it.
			var r_u := _round_u(u, length, float(f.get("round_m", 0.0)))
			var rise := h * (0.5 - r_u)
			return maxf(rise, -side_m) if f["banked"] else rise
		"catch":
			return h + catch_rise(f["catch"], 0.5 + u, length)
		"talus_ramp":
			var tr_u := _round_u(u, length, float(f.get("round_m", 0.0)))
			var cur := h * (0.5 - tr_u)
			var side_k := clampf(side_m / maxf(0.45 * absf(cur), 0.001), 0.0, 1.0)
			var back_k := clampf((0.5 + u) * length / 2.0, 0.0, 1.0)
			return cur * side_k * back_k
		"talus_mesa":
			var ss := maxf(float(f.get("side_slope", 0.25)), 0.05)
			var side_k := clampf(side_m / maxf(ss * absf(h), 0.001), 0.0, 1.0)
			var es := float(f.get("end_slope", 0.0))
			var end_k := 1.0 if es <= 0.0 else clampf(end_m / maxf(es * absf(h), 0.001), 0.0, 1.0)
			var rough := float(f.get("rim_rough", 0.0))
			if rough > 0.0:
				var w := sin(x * 0.037 + z * 0.029) * 0.45 + sin(x * 0.089 - z * 0.071) * 0.35 + sin(x * 0.017 - z * 0.023) * 0.55
				var notch := sin(x * 0.061 + z * 0.053) * 0.5 + sin(x * 0.131 - z * 0.107) * 0.3
				var rim_h := h + rough * (w * 3.8 + notch * 2.1)
				var face_k := clampf(minf(side_k, end_k) + rough * notch * 0.08 * (1.0 - minf(side_k, end_k)), 0.0, 1.0)
				return rim_h * smoothstep(0.0, 1.0, face_k)
			return h * side_k * end_k
		"ridge":
			var t := 2.0 * v
			return h * (1.0 - t * t) * clampf(end_m / (0.5 * width), 0.0, 1.0)
		"wash":
			var t := absf(2.0 * v)
			var depth := 1.0
			if t > 0.4:
				var w := (t - 0.4) / 0.6
				depth = 1.0 - w * w
			return -h * depth * _open_end(end_m, length, width)
		"channel":
			var wall := maxf(minf(0.2 * h, 0.25 * width), 0.001)
			return -h * clampf(side_m / wall, 0.0, 1.0) * _open_end(end_m, length, width)
		"terrace":
			var n := maxi(1, roundi(h / TERRACE_STEP_M))
			var s := minf(1.0 - absf(2.0 * u), 1.0 - absf(2.0 * v))
			var k := mini(n, int(floor(s * 2.0 * n)) + 1)
			return -h * float(k) / float(n) + bank_rise(f["bank"], u * length, v * width, h * float(k) / float(n))
		"canopy":
			var c: Dictionary = f["canopy"]
			var y_end := float(c.get("y_end", h))
			var t := 0.5 + u
			# Above 1 the deck drops steeply at its high end and levels off toward its low one.
			var flat := lerpf(y_end, h, pow(1.0 - t, float(c.get("curve", 1.0))))
			var across_m := v * width
			var sag := float(c.get("sag", 0.0))
			var sag_ramp := clampf(t * length / maxf(float(c.get("sag_ramp_m", 60.0)), 0.001), 0.0, 1.0)
			var gate := 1.0
			var gap_side := float(c.get("gap_side", 0.0))
			if gap_side != 0.0 and signf(across_m) == signf(gap_side):
				gate = smoothstep(float(c.get("gap_inner", 16.0)), float(c.get("gap_outer", 40.0)), absf(u * length - float(c.get("gap_at", 0.0))))
			var end_lift := maxf(0.0, float(c.get("end_lip_m", 0.0)) - (0.5 - u) * length) * float(c.get("end_slope", 0.0))
			return flat + sag * across_m * across_m * sag_ramp * gate + end_lift
	return 0.0


# A round bank inside a pit: level out to `flat_m` from the middle, then a curve of radius `round_m` up to `slope`, then
# on at `shelf`, the gentler slope of the corners, never above `top`, the pit's edge. Between the two gap angles (degrees from the row's across side toward its along
# side) the floor stays level, so a way out can start there.
static func bank_rise(bank: Dictionary, along_m: float, across_m: float, top: float) -> float:
	if bank.is_empty():
		return 0.0
	var out := sqrt(along_m * along_m + across_m * across_m) - float(bank["flat_m"])
	if out <= 0.0:
		return 0.0
	var radius := float(bank["round_m"])
	var slope := float(bank["slope"])
	var bend := radius * slope / sqrt(1.0 + slope * slope)
	var rise := radius - sqrt(radius * radius - minf(out, bend) * minf(out, bend)) + maxf(0.0, out - bend) * float(bank["shelf"])
	var middle := deg_to_rad((float(bank["gap_from"]) + float(bank["gap_to"])) * 0.5)
	var half := (float(bank["gap_to"]) - float(bank["gap_from"])) * 0.5
	var beside := absf(rad_to_deg(angle_difference(middle, atan2(along_m, across_m)))) - half
	return minf(rise, top) * smoothstep(0.0, float(bank["gap_ease"]), beside)


# How far a butte's side reaches in from its foot. A landing curve can name its own "side_m".
static func butte_side_m(f: Dictionary) -> float:
	return float((f["catch"] as Dictionary).get("side_m", minf(f["length"], f["width"]) * 0.5 * BUTTE_SIDE))


# A landing curve: `drop` metres below the edge at its foot (t 0), then up, flatter and flatter, onto the edge (t 1).
static func catch_rise(row: Dictionary, t: float, length: float) -> float:
	var foot := (2.0 * t - 3.0) * t * t + 1.0
	var climb := ((t - 2.0) * t + 1.0) * t * float(row["foot_slope"]) + (t - 1.0) * t * t * float(row["edge_slope"])
	return length * climb - float(row["drop"]) * foot


static func _open_end(end_m: float, length: float, width: float) -> float:
	var run := maxf(minf(width, 0.25 * length), 0.001)
	return clampf(end_m / run, 0.0, 1.0)


# Optional ease-in/out on the first and last round_m metres of a ramp so entries and exits carry no sharp crease.
# When round_m <= 0 (default), returns u unchanged so existing parks bake byte-identical.
static func _round_u(u: float, length: float, round_m: float) -> float:
	if round_m <= 0.0:
		return u
	var t := clampf(u + 0.5, 0.0, 1.0)
	var r := clampf(round_m / maxf(length, 0.001), 0.001, 0.49)
	var span := 1.0 - r
	if t < r:
		return (0.5 * t * t / (r * span)) - 0.5
	if t > span:
		var d := 1.0 - t
		return (1.0 - 0.5 * d * d / (r * span)) - 0.5
	return ((t - 0.5 * r) / span) - 0.5
