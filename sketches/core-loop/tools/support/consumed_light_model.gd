extends SceneTree

const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const ArenaWakingDress := preload("res://src/presentation/arena_waking_dress.gd")
const Palette := preload("res://src/core/palette.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

const CONSUMED := Color("d24bc0")
const CONSUMED_HUE := Vector2(300.0, 330.0)
const CONSUMED_SAT_MIN := 0.6
const MIN_GAP := 25.0
const MOLTEN := Color("ff7a2e")

static func _grey_for_lstar(lstar: float) -> float:
	var y := pow((lstar + 16.0) / 116.0, 3.0)
	return Color(y, y, y).linear_to_srgb().r


static func looks_all() -> Array:
	var result := []
	for stage in range(1, 7):
		for world in [1, 2, 3]:
			result.append({"label": "stage %d %s w%d" % [stage, WorldLook.time_id(stage), world], "rig": rig_of_look(WorldLook.stage_look(stage, world))})
		var map: String = String(ParkDefs.of(stage).get("map", ""))
		if map.begins_with("park_"):
			result.append({"label": "stage %d %s w2 %s" % [stage, WorldLook.time_id(stage), map], "rig": rig_of_look(WorldLook.stage_look(stage, 2, map))})
	result.append({"label": "arena waking", "rig": rig_waking()})
	result.append({"label": "arena mind", "rig": rig_of_look(WorldLook.ARENAS.mind)})
	result.append({"label": "camp", "rig": rig_of_look(WorldLook.CAMP)})
	return result


static func life_colours() -> Array:
	var seen := {}
	var result := []
	for id in AmbientKinds.KINDS:
		var palette: Dictionary = AmbientKinds.KINDS[id].palette
		for name in palette:
			var c: Color = palette[name]
			if AmbientKinds.in_band(c) and not seen.has(c.to_html(false)):
				seen[c.to_html(false)] = true
				result.append(c)
	return result


static func _toward(rotation_deg: Vector3) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(rotation_deg.x), deg_to_rad(rotation_deg.y), 0.0)).z


static func rig_of_look(look: Dictionary) -> Dictionary:
	var l_sun := _toward(look.sun_rotation)
	var l_fill := _toward(Vector3(look.fill_pitch, look.sun_rotation.y + 180.0, 0.0))
	var across := (l_fill - l_sun * l_sun.dot(l_fill)).normalized()
	return {"ambient": look.ambient, "energy": look.energy,
		"lights": [{"color": look.sun_color, "energy": look.sun_energy, "dir": l_sun}, {"color": look.fill_color, "energy": look.fill, "dir": l_fill}],
		"normals": [{"name": "sun-facing", "n": l_sun},
			{"name": "side", "n": (l_sun * cos(PI / 3.0) + across * sin(PI / 3.0)).normalized()},
			{"name": "ambient only", "n": l_sun.cross(l_fill).normalized()},
			{"name": "fill-facing", "n": l_fill}]}


static func rig_waking() -> Dictionary:
	var row: Dictionary = WorldLook.ARENAS.waking
	var normals := []
	for k in [0.0, 0.5, 1.0]:
		for r in [0.0, 0.5, 1.0]:
			normals.append({"name": "key %.1f reactor %.1f" % [k, r], "w": [k, r]})
	return {"ambient": row.ambient, "energy": row.energy,
		"lights": [{"color": row.key, "energy": ArenaWakingDress.LIGHTS.core_key.energy, "dir": Vector3.ZERO},
			{"color": Color("91b4ce"), "energy": ArenaWakingDress.LIGHTS.reactor.energy, "dir": Vector3.ZERO}],
		"normals": normals}


static func lit_linear(albedo: Color, rig: Dictionary, n: int) -> Color:
	var spec: Dictionary = rig.normals[n]
	var amb: Color = rig.ambient.srgb_to_linear()
	var light := Color(amb.r * rig.energy, amb.g * rig.energy, amb.b * rig.energy)
	for i in rig.lights.size():
		var l: Dictionary = rig.lights[i]
		var c: Color = l.color.srgb_to_linear()
		var weight: float = float(spec.w[i]) if spec.has("w") else maxf(0.0, spec.n.dot(l.dir))
		var k: float = l.energy * weight
		light = Color(light.r + c.r * k, light.g + c.g * k, light.b + c.b * k)
	var a := albedo.srgb_to_linear()
	return Color(a.r * light.r, a.g * light.g, a.b * light.b)


static func held_linear(albedo: Color, rig: Dictionary, n: int) -> Color:
	var k: float = WorldLook.CONSUMED_GLOW.albedo_scale
	var lit := lit_linear(Color(albedo.r * k, albedo.g * k, albedo.b * k), rig, n)
	var e: Color = WorldLook.CONSUMED_GLOW.color.srgb_to_linear()
	var g: float = WorldLook.CONSUMED_GLOW.energy
	return Color(lit.r + e.r * g, lit.g + e.g * g, lit.b + e.b * g)


static func held_hs(albedo: Color, rig: Dictionary, n: int) -> Vector2:
	return _hs_of(held_linear(albedo, rig, n))


static func held_warning_gaps(rig: Dictionary, n: int) -> Dictionary:
	var lin := {"sample": held_linear(CONSUMED, rig, n)}
	for name in ["HAZARD", "AMBER", "MOLTEN"]:
		lin[name] = lit_linear({"HAZARD": Palette.HAZARD, "AMBER": Palette.AMBER, "MOLTEN": MOLTEN}[name], rig, n)
	var peak := 0.0
	for name in lin:
		peak = maxf(peak, _peak(lin[name]))
	var srgb := {}
	for name in lin:
		var c: Color = lin[name]
		srgb[name] = Color(c.r / peak, c.g / peak, c.b / peak).linear_to_srgb()
	var gaps := {}
	for name in ["HAZARD", "AMBER", "MOLTEN"]:
		gaps[name] = cie76(srgb.sample, srgb[name])
	return gaps


static func clamps(albedo: Color, rig: Dictionary, n: int) -> bool:
	return _peak(lit_linear(albedo, rig, n)) > cell_scale(rig, n) * (1.0 + 1e-6)


static func gap_ok(gap: float) -> bool:
	return gap >= MIN_GAP


static func _peak(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b))


static func lit_hs(albedo: Color, rig: Dictionary, n: int) -> Vector2:
	return _hs_of(lit_linear(albedo, rig, n))


static func _hs_of(lin: Color) -> Vector2:
	var peak := _peak(lin)
	if peak <= 0.0:
		return Vector2.ZERO
	var c := Color(lin.r / peak, lin.g / peak, lin.b / peak).linear_to_srgb()
	return Vector2(c.h * 360.0, c.s)


static func in_consumed_band(hue: float, sat: float) -> bool:
	return hue >= CONSUMED_HUE.x and hue <= CONSUMED_HUE.y and sat >= CONSUMED_SAT_MIN


static func lit_group(sample: Color, rig: Dictionary, n: int) -> Dictionary:
	var named := {"sample": sample, "HAZARD": Palette.HAZARD, "AMBER": Palette.AMBER, "MOLTEN": MOLTEN}
	var lin := {}
	var peak := 0.0
	for name in named:
		lin[name] = lit_linear(named[name], rig, n)
		peak = maxf(peak, _peak(lin[name]))
	var out := {}
	for name in lin:
		var c: Color = lin[name]
		out[name] = Color(c.r / peak, c.g / peak, c.b / peak).linear_to_srgb() if peak > 0.0 else Color.BLACK
	return out


static func in_life_region(hue: float, sat: float) -> bool:
	return hue >= AmbientKinds.LIFE_HUE.x and hue <= AmbientKinds.LIFE_HUE.y and sat >= AmbientKinds.LIFE_SAT.x and sat <= AmbientKinds.LIFE_SAT.y


static func cell_scale(rig: Dictionary, n: int) -> float:
	var peak := 0.0
	for c in [CONSUMED, Palette.HAZARD, Palette.AMBER, MOLTEN]:
		peak = maxf(peak, _peak(lit_linear(c, rig, n)))
	return peak


static func lit_scaled(albedo: Color, rig: Dictionary, n: int) -> Color:
	var k := cell_scale(rig, n)
	var lin := lit_linear(albedo, rig, n)
	if k <= 0.0:
		return Color.BLACK
	return Color(minf(lin.r / k, 1.0), minf(lin.g / k, 1.0), minf(lin.b / k, 1.0)).linear_to_srgb()


static func pair_gap(a: Color, b: Color, rig: Dictionary, n: int) -> float:
	return cie76(lit_scaled(a, rig, n), lit_scaled(b, rig, n))


static func warning_gaps(sample: Color, rig: Dictionary, n: int) -> Dictionary:
	var group := lit_group(sample, rig, n)
	var gaps := {}
	for name in ["HAZARD", "AMBER", "MOLTEN"]:
		gaps[name] = cie76(group.sample, group[name])
	return gaps


static func cie76(a: Color, b: Color) -> float:
	return _lab(a).distance_to(_lab(b))


static func _lab(c: Color) -> Vector3:
	var lin := c.srgb_to_linear()
	var x := (lin.r * 0.4124564 + lin.g * 0.3575761 + lin.b * 0.1804375) / 0.95047
	var y := lin.r * 0.2126729 + lin.g * 0.7151522 + lin.b * 0.0721750
	var z := (lin.b * 0.9503041 + lin.g * 0.1191920 + lin.r * 0.0193339) / 1.08883
	return Vector3(116.0 * _f(y) - 16.0, 500.0 * (_f(x) - _f(y)), 200.0 * (_f(y) - _f(z)))


static func _f(t: float) -> float:
	return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
