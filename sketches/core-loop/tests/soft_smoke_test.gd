extends SceneTree

# Dust and steam are soft. No puff is cut out of its card, none shows the web of cells of the atlas, all thin out
# where they meet the floor, and they only get thinner with age. Read from the shader's text and from the atlas itself.
# Evidence limit: nothing is drawn here, so it does not tell how the smoke looks or what it covers.
# PLANT --plant-cut -> [no part of a puff is cut away]
# PLANT --plant-sharp -> [the atlas is read so far blurred that no cell is left in it]
# PLANT --plant-flat -> [a puff thins where it meets the floor]
# PLANT --plant-orange -> [soot is dark and brown-grey, never the orange that says hit]

const T := preload("res://tests/support/t.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

# How much light and dark may change over a sixtieth of the atlas. Its sharp cells change by 0.48, and at level 3,
# where they can still be made out, by 0.35.
const STEP := 0.3
const READS := 2
# The brightest channel of soot in linear light, and how far its colour may stand off grey. The old glow had 0.48 and 0.9.
const SOOT_BRIGHT := 0.12
const SOOT_COLOUR := 0.5

var t := T.new("soft_smoke_test")


func _initialize() -> void:
	var code := FxLibrary.look_material("puff").shader.code
	code = code.substr(code.find("uniform vec2 lens_fade"))
	if T.plant_active("--plant-cut"):
		code += "\ndiscard;"
	if T.plant_active("--plant-sharp"):
		code = code.replace("SOFT_LOD = ", "SOFT_LOD = 0.0 * ")
	if T.plant_active("--plant-flat"):
		code = code.replace("room", "size")
	if T.plant_active("--plant-orange"):
		code = code.replace("col_hi = vec3(0.105, 0.079, 0.060);", "col_hi = vec3(0.250, 0.085, 0.030);")
	t.check("no part of a puff is cut away", not "discard" in code and not "erosion_cutoff" in code)
	t.check("the mask with holes in it is not used", not "radial_mask" in code)
	t.check("a puff reads no more than %d pictures" % READS, code.count("texture(") + code.count("textureLod(") <= READS)
	var lod := _lod(code)
	var sharpest := _sharpest(lod)
	t.check("the atlas is read so far blurred that no cell is left in it (%.2f at level %.1f, %.2f at level 0)" % [sharpest, lod, _sharpest(0.0)],
		"textureLod(erosion_mask" in code and sharpest < STEP and _sharpest(0.0) > STEP * 1.5)
	t.check("a puff thins where it meets the floor", "hint_depth_texture" in code and "smoothstep(0.0, v_soft, room)" in code)
	t.check("a puff thins with age and is gone at the end", "1.0 - smoothstep(0.08, 0.78, age)" in code and "body * thin" in code)
	var soot := _soot(code)
	t.check("soot is dark and brown-grey, never the orange that says hit %s" % [soot], soot.size() == 2 and soot.all(func(tone: Color) -> bool:
		return maxf(tone.r, maxf(tone.g, tone.b)) <= SOOT_BRIGHT and tone.s <= SOOT_COLOUR))
	quit(t.verdict())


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


# The biggest change of the light and dark over a sixtieth of the picture, at this level of blur.
func _sharpest(lod: float) -> float:
	var image: Image = FxLibrary.erosion_atlas().get_image().duplicate()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGB8)
	var size := image.get_width()
	var small := maxi(1, int(size / pow(2.0, floorf(lod))))
	if small < size:
		image.generate_mipmaps()
		image.resize(small, small, Image.INTERPOLATE_TRILINEAR)
		image.clear_mipmaps()
	image.resize(size, size, Image.INTERPOLATE_BILINEAR)
	var step := size / 60
	var most := 0.0
	for y in range(0, size, 4):
		for x in range(0, size - step, 4):
			most = maxf(most, absf(image.get_pixel(x, y).r - image.get_pixel(x + step, y).r))
	return most
