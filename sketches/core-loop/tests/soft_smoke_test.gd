extends SceneTree

# Dust and steam are soft. No puff is cut out of its card, none shows the web of cells of the atlas, all thin out
# where they meet the floor, and they only get thinner with age. Read from the shader's text and from the atlas itself.
# The lines that thin a puff at a floor and that light it are worked out with numbers, not only looked for.
# Evidence limit: nothing is drawn here, so it does not tell how the smoke looks or what it covers.
# PLANT --plant-cut -> [no part of a puff is cut away]
# PLANT --plant-sharp -> [the atlas is read so far blurred that no cell is left in it]
# PLANT --plant-no-mips -> [the atlas is read so far blurred that no cell is left in it]
# PLANT --plant-flat -> [a puff thins where it meets the floor]
# PLANT --plant-sign -> [a puff thins where it meets the floor]
# PLANT --plant-soft -> [a puff thins over a part of its own width, whichever corner is asked]
# PLANT --plant-spin -> [the dark side of a puff is below, however its card is turned]
# PLANT --plant-flat-soot -> [soot has a lit and a shaded side]
# PLANT --plant-dark-soot -> [the lit side of soot stands off dark rock]
# PLANT --plant-orange -> [soot is dark and brown-grey, never the orange that says hit]

const T := preload("res://tests/support/t.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

# How much light and dark may change over a sixtieth of the atlas. Its sharp cells change by 0.48, and at level 3,
# where they can still be made out, by 0.35.
const STEP := 0.3
const READS := 2
# The brightest channel of soot in linear light, and how far its colour may stand off grey. The old glow had 0.48 and 0.9.
const SOOT_BRIGHT := 0.25
const SOOT_COLOUR := 0.5
# Dark rock in the pit is about this bright, sand 0.56. The lit side is at least so many times the rock.
const ROCK := 0.045
const SOOT_OVER_ROCK := 3.5
# How much brighter its lit side is than its shaded one. At 5 it was a flat dark patch.
const SOOT_RELIEF := 10.0
# A puff thins over this much of half its width: less shows the straight cut at the floor, more makes it a thin veil.
const SOFT_LEAST := 0.02
const SOFT_MOST := 0.75
# Where the light comes from on the screen: from above, a little from the left.
const LIGHT := Vector2(-0.53, 0.85)

var t := T.new("soft_smoke_test")


func _initialize() -> void:
	var code := FxLibrary.look_material("puff").shader.code
	var vertex := code.left(code.find("uniform vec2 lens_fade"))
	code = code.substr(vertex.length())
	if T.plant_active("--plant-cut"):
		code += "\ndiscard;"
	if T.plant_active("--plant-sharp"):
		code = code.replace("SOFT_LOD = ", "SOFT_LOD = 0.0 * ")
	if T.plant_active("--plant-flat"):
		code = code.replace("smoothstep(0.0, v_soft, room)", "1.0")
	if T.plant_active("--plant-sign"):
		code = code.replace("VERTEX.z - behind.z / behind.w", "behind.z / behind.w - VERTEX.z")
	if T.plant_active("--plant-soft"):
		vertex = vertex.replace("abs(VERTEX.x)", "VERTEX.x")
	if T.plant_active("--plant-spin"):
		vertex = vertex.replace("v_light = vec2(-0.53 * c - 0.85 * s, 0.85 * c - 0.53 * s);", "v_light = vec2(-0.53, 0.85);")
	if T.plant_active("--plant-orange"):
		code = code.replace("col_hi = vec3(0.230, 0.190, 0.155);", "col_hi = vec3(0.250, 0.085, 0.030);")
	if T.plant_active("--plant-dark-soot"):
		code = code.replace("col_hi = vec3(0.230, 0.190, 0.155);", "col_hi = vec3(0.118, 0.095, 0.077);")
	t.check("no part of a puff is cut away", not "discard" in code and not "erosion_cutoff" in code)
	t.check("the mask with holes in it is not used", not "radial_mask" in code)
	t.check("a puff reads no more than %d pictures" % READS, code.count("texture(") + code.count("textureLod(") <= READS)
	var lod := _lod(code)
	var sharpest := _sharpest(lod)
	t.check("the atlas is read so far blurred that no cell is left in it",
		"textureLod(erosion_mask" in code and sharpest < STEP and _sharpest(0.0) > STEP * 1.5, "%.2f at level %.1f, %.2f at level 0" % [sharpest, lod, _sharpest(0.0)])
	var floor_line := _floor_line(code)
	t.check("a puff thins where it meets the floor", "hint_depth_texture" in code and floor_line.is_empty(), floor_line)
	var soft_line := _soft_line(vertex)
	t.check("a puff thins over a part of its own width, whichever corner is asked", soft_line.is_empty(), soft_line)
	var light_line := _light_line(vertex, code)
	t.check("the dark side of a puff is below, however its card is turned", light_line.is_empty(), light_line)
	t.check("a puff thins with age and is gone at the end", "1.0 - smoothstep(0.08, 0.78, age)" in code and "body * thin" in code)
	var soot := _soot(code)
	t.check("soot is dark and brown-grey, never the orange that says hit %s" % [soot], soot.size() == 2 and soot.all(func(tone: Color) -> bool:
		return maxf(tone.r, maxf(tone.g, tone.b)) <= SOOT_BRIGHT and tone.s <= SOOT_COLOUR))
	t.check("the lit side of soot stands off dark rock", soot.size() == 2 and soot[0].get_luminance() > ROCK * SOOT_OVER_ROCK)
	if T.plant_active("--plant-flat-soot"):
		soot[1] = soot[0] * 0.2
	t.check("soot has a lit and a shaded side", soot.size() == 2 and soot[0].get_luminance() > soot[1].get_luminance() * SOOT_RELIEF and "lit = smoothstep(0.30, 0.68, light);" in code)
	quit(t.verdict())


# One line of the shader, worked out with numbers. NAN if it is not there or cannot be read.
func _worth(code: String, start: String, names: Dictionary) -> Variant:
	var at := code.find(start)
	if at < 0:
		return NAN
	at += start.length()
	var text := code.substr(at, code.find(";", at) - at).replace("mix(", "lerp(").replace("vec2(", "Vector2(")
	var sum := Expression.new()
	if sum.parse(text, PackedStringArray(names.keys())) != OK:
		return NAN
	var worth: Variant = sum.execute(names.values(), null, false)
	return NAN if sum.has_execute_failed() else worth


# Empty if a floor behind the puff leaves it whole, one at it hides it, and one before it hides it too.
func _floor_line(code: String) -> String:
	if not "smoothstep(0.0, v_soft, room)" in code:
		return "the way to the floor thins nothing"
	# The view looks down -z: the puff is 10 m away, what is behind it 12 m, at it 10 m, before it 8 m.
	for row: Array in [[12.0, 2.0], [10.0, 0.0], [8.0, -2.0]]:
		var room: Variant = _worth(code, "float room = ", {"VERTEX": Vector3(0.0, 0.0, -10.0), "behind": Vector4(0.0, 0.0, -row[0] * 0.5, 0.5)})
		if not is_equal_approx(room, row[1]):
			return "a floor %.0f m away gives a puff at 10 m a way of %.2f m" % [row[0], room]
	return ""


func _soft_line(vertex: String) -> String:
	for age: float in [0.0, 0.1, 0.25, 0.5, 1.0]:
		for corner: float in [-0.5, 0.5]:
			for big: float in [1.0, 4.0]:
				var soft: Variant = _worth(vertex, "v_soft = ", {"VERTEX": Vector3(corner, 0.5, 0.0), "k": big, "INSTANCE_CUSTOM": Vector4(0.0, age, 0.0, 0.0)})
				var part: float = soft / (0.5 * big)
				if not (part >= SOFT_LEAST and part <= SOFT_MOST):
					return "corner %.1f, %.0f times as big, age %.2f: %.2f of half its width" % [corner, big, age, part]
	return ""


# The card is turned as the shader turns it. Its brightest side has to stay where the light is on the screen.
func _light_line(vertex: String, code: String) -> String:
	if not "dot(p, v_light)" in code or not "mat4(vec4(c, -s, 0.0, 0.0), vec4(s, c, 0.0, 0.0)" in vertex:
		return "the light does not follow the turn of the card"
	for step in 12:
		var turn := TAU * step / 12.0
		var c := cos(turn)
		var s := sin(turn)
		var light: Variant = _worth(vertex, "v_light = ", {"c": c, "s": s})
		if not light is Vector2:
			return "the line of the light cannot be read"
		var seen := Vector2(c * light.x + s * light.y, -s * light.x + c * light.y)
		if not seen.is_equal_approx(LIGHT):
			return "turned by %.0f degrees the light comes from %s" % [rad_to_deg(turn), seen]
	return ""


# The light and the dark tone of soot. Each has to be one plain colour: a mix, a glow or a later change of it gives none.
func _soot(code: String) -> Array[Color]:
	var tones: Array[Color] = []
	var from := code.find("else if (fx_style > 1.5)")
	var branch := code.substr(from, code.find("} else", from + 8) - from) if from >= 0 else ""
	var plain := RegEx.create_from_string("col_(?:hi|sh) = vec3\\(([0-9.]+), ([0-9.]+), ([0-9.]+)\\);")
	if branch.count("col_") == 2 and "ALBEDO = mix(col_sh, col_hi, lit);" in code and code.count("ALBEDO") == 1 and not "EMISSION" in code:
		for found in plain.search_all(branch):
			tones.append(Color(found.get_string(1).to_float(), found.get_string(2).to_float(), found.get_string(3).to_float()))
	return tones


func _lod(code: String) -> float:
	var at := code.find("SOFT_LOD = ")
	if at < 0:
		return 0.0
	return 0.0 if "0.0 *" in code.substr(at, 24) else code.substr(at + 11, 5).to_float()


# The biggest change of the light and dark over a sixtieth of the picture, at this level of blur. It reads the levels
# the picture was brought in with. The engine takes the nearest level there is, so a picture without them stays sharp.
func _sharpest(lod: float) -> float:
	var image: Image = FxLibrary.erosion_atlas().get_image().duplicate()
	if T.plant_active("--plant-no-mips"):
		image.clear_mipmaps()
	if image.is_compressed():
		image.decompress()
	var size := image.get_width()
	var level := mini(int(lod), image.get_mipmap_count())
	if level > 0:
		var small := size >> level
		var from := image.get_mipmap_offset(level)
		var bytes := image.get_data().slice(from, image.get_mipmap_offset(level + 1) if level < image.get_mipmap_count() else -1)
		image = Image.create_from_data(small, small, false, image.get_format(), bytes)
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGB8)
	image.resize(size, size, Image.INTERPOLATE_BILINEAR)
	var step := size / 60
	var most := 0.0
	for y in range(0, size, 4):
		for x in range(0, size - step, 4):
			most = maxf(most, absf(image.get_pixel(x, y).r - image.get_pixel(x + step, y).r))
	return most
