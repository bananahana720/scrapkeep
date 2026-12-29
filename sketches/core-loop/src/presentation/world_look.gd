extends RefCounted

const StrikeGlow := preload("res://src/presentation/strike_glow.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const VolumetricVolumes := preload("res://src/presentation/volumetric_volumes.gd")
const BakedGIField := preload("res://src/presentation/baked_gi_field.gd")
const GIProbes := preload("res://src/presentation/gi_probes.gd")

const ROWS := {
	1: {"name": "spillway", "sky": "hdri", "background": Color("243b43"),
		"ambient": Color("92adc8"), "energy": 0.28, "ground_fill": 0.30, "exposure": 1.12, "saturation": 1.30,
		"fog": {"color": Color("94b2c8"), "density": 0.00055, "aerial_perspective": 0.60},
		"sun_color": Color("ffd090"), "sun_energy": 2.40, "sun_rotation": Vector3(-36.0, -55.0, 0.0),
		"sun_visible": true, "fill": 0.54, "fill_pitch": -50.0, "fill_color": Color("8cb8e4"),
		"air": {"volumetric_fog_density": 0.0016, "volumetric_fog_albedo": Color("dcd4c6"),
			"volumetric_fog_emission": Color("000000"), "volumetric_fog_anisotropy": 0.55,
			"volumetric_fog_length": 220.0, "volumetric_fog_ambient_inject": 0.18, "volumetric_fog_sky_affect": 0.0}},
	2: {"name": "dig", "sky": "dome", "background": Color("0a1018"),
		"ambient": Color("bbcee7"), "energy": 0.12, "ground_fill": 0.255, "horizon_fill": 0.49, "exposure": 1.12, "saturation": 1.22,
		"fog": {"color": Color("3f546b"), "density": 0.018},
		"sun_color": Color("ffcb88"), "sun_energy": 0.7, "sun_rotation": Vector3(-36.0, -55.0, 0.0),
		"sun_visible": true, "fill": 0.18, "fill_pitch": -50.0, "fill_color": Color("7ea8d8"),
		"air": {"volumetric_fog_density": 0.018, "volumetric_fog_albedo": Color("486078"),
			"volumetric_fog_emission": Color("04080e"), "volumetric_fog_anisotropy": 0.28,
			"volumetric_fog_length": 125.0, "volumetric_fog_ambient_inject": 0.2, "volumetric_fog_sky_affect": 0.0},
		"lamps": {"count": 6, "energy": 5.2, "range": 34.0, "attenuation": 0.95, "every": 0.25}},
	3: {"name": "highdraft", "sky": "hdri", "background": Color("1f3444"),
		"ambient": Color("ece7da"), "energy": 0.32, "ground_fill": 0.08, "exposure": 1.08, "saturation": 1.24,
		"fog": {},
		"sun_color": Color("ffd2a6"), "sun_energy": 1.9, "sun_rotation": Vector3(-16.0, 20.0, 0.0),
		"sun_visible": true, "fill": 0.46, "fill_pitch": -40.0, "fill_color": Color("96aec4"), "haze": Color("6d86a0"), "cloud": Color("ece7da"),
		"air": {"volumetric_fog_density": 0.0022, "volumetric_fog_albedo": Color("ffebd0"),
			"volumetric_fog_emission": Color("000000"), "volumetric_fog_anisotropy": 0.68,
			"volumetric_fog_length": 300.0, "volumetric_fog_ambient_inject": 0.26, "volumetric_fog_sky_affect": 0.0}},
	4: {"name": "kilns", "sky": "hdri", "background": Color("0c1424"),
		"ambient": Color("5b6c96"), "energy": 0.42, "ground_fill": 0.24, "exposure": 1.10, "saturation": 1.26,
		"fog": {"color": Color("2c3a54"), "density": 0.0004, "aerial_perspective": 0.45},
		"sun_color": Color("9db2dc"), "sun_energy": 1.45, "sun_rotation": Vector3(-52.0, 140.0, 0.0),
		"sun_visible": true, "fill": 0.80, "fill_pitch": -15.0, "fill_color": Color("6a80ae"),
		"air": {"volumetric_fog_density": 0.0016, "volumetric_fog_albedo": Color("8ea2c4"),
			"volumetric_fog_emission": Color("060a12"), "volumetric_fog_anisotropy": 0.56,
			"volumetric_fog_length": 220.0, "volumetric_fog_ambient_inject": 0.18, "volumetric_fog_sky_affect": 0.0}},
}
const PARK_ROWS := {
	2: {"bounce": {"ambient_light_energy": 0.46, "adjustment_contrast": 1.02},
		"sky": "hdri", "background": Color("0f1b2b"), "ambient": Color("4c6b90"), "energy": 0.15,
		"exposure": 0.96, "saturation": 1.2, "sun_color": Color("ffc882"), "sun_energy": 1.15,
		"fill": 0.24, "fill_pitch": -48.0, "fill_color": Color("6a94c4"), "air": {},
		"grade": {"top": Color("182d4a"), "horizon": Color("667c96"), "recolor": 0.72, "highlight": 1.18,
			"glow": Color("b86e30"), "energy": 0.56},
		# Rain leaves the park rock wet, so a lamp close over a ridge would mirror as a white patch: no more than a trace of shine.
		"lamps": {"count": 6, "energy": 5.0, "range": 38.0, "attenuation": 0.90, "every": 0.25,
			"specular": 0.03, "colour": Color("ffe3bf")}},
	3: {"sky": "hdri", "fill": 0.42, "fill_pitch": -42.0, "fill_color": Color("b4bbc4"), "ground_color": Color("e4e8ec"),
		"exposure": 1.06, "saturation": 1.24, "fog_sky_affect": 0.18, "cloud": Color("efe9dc"),
		"air": {"volumetric_fog_density": 0.0018, "volumetric_fog_albedo": Color("f6e4ca"),
			"volumetric_fog_emission": Color("000000"), "volumetric_fog_anisotropy": 0.68,
			"volumetric_fog_length": 280.0, "volumetric_fog_ambient_inject": 0.22, "volumetric_fog_sky_affect": 0.0}},
}
const PARK_DIR := "res://src/world/park/"
static var _park_fog := {}
const ARENAS := {
	"waking": {"name": "waking",
		"bounce_energy": 0.68, "bounce": {
			"adjustment_contrast": 0.985, "fog_light_color": Color("415876"),
			"fog_light_energy": 0.57, "background_color": Color("435776")}, "sky": "dome", "background": Color("0e1722"),
		"ambient": Color("829bbe"), "energy": 0.16, "exposure": 1.15, "saturation": 1.28,
		"fog": {"color": Color("162434"), "density": 0.0072, "light_energy": 0.36, "sun_scatter": 0.0},
		"sun_color": Color("ffd090"), "sun_energy": 2.40, "sun_rotation": Vector3(-36.0, -55.0, 0.0),
		"sun_visible": false, "fill": 0.52, "fill_pitch": -50.0, "fill_color": Color("7baae0"),
		"key": Color("b6cade"), "floor_accent": Palette.AMBER,
		"air": {"volumetric_fog_density": 0.022, "volumetric_fog_albedo": Color("425b70"),
			"volumetric_fog_emission": Color("04080e"), "volumetric_fog_anisotropy": 0.42,
			"volumetric_fog_length": 95.0, "volumetric_fog_ambient_inject": 0.15, "volumetric_fog_sky_affect": 0.0}},
	"mind": {"name": "mind", "sky": "own", "background": Color("182438"),
		"ambient": Color("9097bd"), "energy": 0.34, "ground_fill": 0.30, "exposure": 1.16, "saturation": 1.32,
		"fog": {},
		"sun_color": Color("ffc280"), "sun_energy": 2.30, "sun_rotation": Vector3(-14.0, 60.0, 0.0),
		"sun_visible": true, "fill": 0.50, "fill_pitch": -40.0, "fill_color": Color("7488cc"),
		"seam_accent": Palette.ANCIENT, "air": {},
		"grade": {"top": Color("4654a8"), "horizon": Color("ffaa62"), "recolor": 0.54, "highlight": 2.2,
			"glow": Color("c8682c"), "energy": 0.96}},
	# The last of the evening, low and warm: the fires, the ring and the glowing stone are the brightest things in it.
	"great": {"name": "great", "sky": "dome", "background": Color("3a4468"),
		"ambient": Color("8289b0"), "energy": 0.42, "ground_fill": 0.16, "horizon_fill": 0.24, "exposure": 1.10, "saturation": 1.20,
		"fog": {"color": Color("2a2c42"), "density": 0.0011, "light_energy": 0.5, "sun_scatter": 0.0},
		"sun_color": Color("ffb27a"), "sun_energy": 0.95, "sun_rotation": Vector3(-20.0, 62.0, 0.0),
		"sun_visible": true, "fill": 0.20, "fill_pitch": -40.0, "fill_color": Color("6b7cc0"),
		"air": {"volumetric_fog_density": 0.0020, "volumetric_fog_albedo": Color("c8b4a4"),
			"volumetric_fog_emission": Color("0b0c14"), "volumetric_fog_anisotropy": 0.62,
			"volumetric_fog_length": 180.0, "volumetric_fog_ambient_inject": 0.18, "volumetric_fog_sky_affect": 0.0}},
}
const BOWL_SCRIPT := "res://src/boss/arena.gd"
const DAYLIT_ARENAS := {"brindle": {"world": 1, "time": "noon", "over": {
	"ground_fill": 0.10, "sun_rotation": Vector3(-28.0, -32.0, 0.0), "sun_color": Color("f6e8d4"), "sun_energy": 2.30,
	"ambient": Color("96aec6"), "energy": 1.0, "fog_tint": Color("b8b8b8"),
	"exposure": 1.06, "saturation": 1.12,
	"grade": {"top": Color("9cb2c8"), "horizon": Color("e6dfd2"), "recolor": 0.24, "highlight": 6.0,
		"glow": Color("48443e"), "energy": 1.02},
	"fog": {"color": Color("9ea0a0"), "density": 0.0014, "aerial_perspective": 0.36}, "fill_color": Color("8daac8")}}}
# Last light. A low, warm sun comes in from the side, so everything in Camp has a bright side and a shaded one.
# `last_sun` still burns on the top of the wall, see camp_light.gdshaderinc.
const CAMP := {"name": "camp", "sky": "hdri", "background": Color("1d2f55"),
	"ambient": Color("7688c2"), "energy": 0.58, "ground_fill": 0.12, "horizon_fill": 0.12, "exposure": 1.12, "saturation": 1.18, "contact_radius": 1.1,
	"fog": {"color": Color("51689a"), "density": 0.0011, "light_energy": 0.5, "sun_scatter": 0.0}, "fog_sky_affect": 0.1,
	"sun_color": Color("ffb07c"), "sun_energy": 1.4, "sun_rotation": Vector3(-17.0, 112.0, 0.0),
	"sun_visible": true, "fill": 0.22, "fill_pitch": -40.0, "fill_color": Color("7f9ad6"),
	"air": {"volumetric_fog_density": 0.0020, "volumetric_fog_albedo": Color("e2c4a8"),
		"volumetric_fog_emission": Color("100c0a"), "volumetric_fog_anisotropy": 0.64,
		"volumetric_fog_length": 200.0, "volumetric_fog_ambient_inject": 0.16, "volumetric_fog_sky_affect": 0.0},
	"time": "dusk", "grade": {"top": Color("12245b"), "horizon": Color("ee8791"), "recolor": 0.76, "highlight": 1.6,
		"glow": Color("b55231"), "energy": 0.48},
	"last_sun": {"last_sun_way": Vector3(0.937, 0.070, -0.341), "last_sun_colour": Color("ffa06c"), "last_sun_energy": 0.8, "shade_y": 27.0}}
# The title's picture was taken a little later the same evening. The sun is behind the east rim, so what falls on
# Camp is the evening sky: `sun` is that sky's bright side, broad and blue. Only the top of the wall still burns.
const CAMP_TITLE := {"name": "camp", "sky": "hdri", "background": Color("1d2f55"),
	"ambient": Color("7688c2"), "energy": 0.60, "ground_fill": 0.12, "horizon_fill": 0.12, "exposure": 1.12, "saturation": 1.18, "contact_radius": 1.1,
	"fog": {"color": Color("51689a"), "density": 0.0011, "light_energy": 0.5, "sun_scatter": 0.0}, "fog_sky_affect": 0.1,
	"sun_color": Color("aeb9dc"), "sun_energy": 0.30, "sun_rotation": Vector3(-52.0, 118.0, 0.0),
	"sun_visible": true, "fill": 0.22, "fill_pitch": -40.0, "fill_color": Color("7f9ad6"),
	"air": {"volumetric_fog_density": 0.0018, "volumetric_fog_albedo": Color("c8c6d8"),
		"volumetric_fog_emission": Color("090a10"), "volumetric_fog_anisotropy": 0.58,
		"volumetric_fog_length": 210.0, "volumetric_fog_ambient_inject": 0.14, "volumetric_fog_sky_affect": 0.0},
	"time": "dusk", "grade": {"top": Color("12245b"), "horizon": Color("ee8791"), "recolor": 0.76, "highlight": 1.6,
		"glow": Color("b55231"), "energy": 0.48},
	"last_sun": {"last_sun_way": Vector3(0.937, 0.070, -0.341), "last_sun_colour": Color("ffa06c"), "last_sun_energy": 2.2, "shade_y": 27.0}}
# The same yard before the first light: a deep sky with one warm line along the plateau, and no sun yet.
const CAMP_DAWN := {"name": "camp", "sky": "hdri", "background": Color("0f1a38"),
	"ambient": Color("5b6fb4"), "energy": 0.40, "ground_fill": 0.10, "horizon_fill": 0.10, "exposure": 1.12, "saturation": 1.12, "contact_radius": 1.1,
	"fog": {"color": Color("3a4c80"), "density": 0.0013, "light_energy": 0.32, "sun_scatter": 0.0}, "fog_sky_affect": 0.1,
	"sun_color": Color("8fa4dc"), "sun_energy": 0.16, "sun_rotation": Vector3(-46.0, 150.0, 0.0),
	"sun_visible": true, "fill": 0.10, "fill_pitch": -40.0, "fill_color": Color("7f9ad6"),
	"air": {"volumetric_fog_density": 0.0022, "volumetric_fog_albedo": Color("b8c4dc"),
		"volumetric_fog_emission": Color("080b14"), "volumetric_fog_anisotropy": 0.60,
		"volumetric_fog_length": 190.0, "volumetric_fog_ambient_inject": 0.16, "volumetric_fog_sky_affect": 0.0},
	"time": "dawn", "grade": {"top": Color("0a1538"), "horizon": Color("e8946a"), "recolor": 0.80, "highlight": 1.4,
		"glow": Color("c8622c"), "energy": 0.30},
	"last_sun": {"last_sun_way": Vector3(0.937, 0.070, -0.341), "last_sun_colour": Color("ffa06c"), "last_sun_energy": 0.0, "shade_y": 27.0}}
# The very old hole: late sun low over the rim, and a warm haze that the far parks stand in.
const HOLE := {"name": "hole", "sky": "hdri", "background": Color("1c2a48"),
	"ambient": Color("93a4d6"), "energy": 0.6, "exposure": 1.02, "saturation": 1.12,
	"fog": {"color": Color("c99a80"), "density": 0.0007, "light_energy": 0.62, "sun_scatter": 0.08}, "fog_sky_affect": 0.2,
	"sun_color": Color("ffb272"), "sun_energy": 1.55, "sun_rotation": Vector3(-36.0, -128.0, 0.0),
	"sun_visible": true, "fill": 0.24, "fill_pitch": -45.0, "fill_color": Color("8aa6d8"),
	"air": {"volumetric_fog_density": 0.0016, "volumetric_fog_albedo": Color("e4c6a6"),
		"volumetric_fog_emission": Color("000000"), "volumetric_fog_anisotropy": 0.66,
		"volumetric_fog_length": 260.0, "volumetric_fog_ambient_inject": 0.18, "volumetric_fog_sky_affect": 0.0},
	"time": "golden", "grade": {"top": Color("2c4a86"), "horizon": Color("f2a86e"), "recolor": 0.74, "highlight": 1.3,
		"glow": Color("a8552f"), "energy": 0.6}}
const TITLE := {"energy": 1.15, "saturation": 1.38, "sun_energy": 3.8, "sun_rotation": Vector3(-17.0, -134.0, 0.0),
	"fill": 0.7, "background": Color("122b36"), "ambient": Color("499298"), "exposure": 1.1, "contrast": 1.32,
	"sun_color": Color("ffa44c"), "fill_rotation": Vector3(-35.0, 26.0, 0.0), "fill_color": Color("75c4d8"),
	"lamp_color": Color("ffbf78"), "lamp_energy": 2.8}
const ENDING := {"sky": "workshop", "energy": 0.9, "fog": 0.0008, "sun_energy": 1.2, "sun_rotation": Vector3(-38.0, 118.0, 0.0)}
const PREVIEW := {"energy": 0.6, "sun_energy": 1.4, "sun_rotation": Vector3(-48.0, 32.0, 0.0),
	"rim_energy": 1.6, "rim_rotation": Vector3(-20.0, 200.0, 0.0)}
const NODE := "WorldLook"

const TIME_ORDER := ["dawn", "morning", "noon", "afternoon", "golden", "dusk"]
const STAGE_TIME := {1: "dawn", 2: "morning", 3: "noon", 4: "afternoon", 5: "golden", 6: "dusk"}
# In the Spillway, ambient carries the cool sky. The light opposite the
# sun stands in for warm sandstone across the cut, strongest on steep faces.
const TIME_ROWS := {
	"dawn": {"sun_rotation": Vector3(-8.0, -100.0, 0.0), "sun_color": Color("ffb878"), "sun_energy": 1.45, "saturation": 1.26,
		"ground_color": Color("f0e2cc"), "fill_color": Color("c4b8ac"), "fill": 0.51, "horizon_fill": 0.10, "contact_radius": 1.15,
		"ambient": Color("a09fb8"), "energy": 0.28, "ground_fill": 0.265, "fog_tint": Color("d8ccb8"),
		"grade": {"top": Color("587ec4"), "horizon": Color("ffd09c"), "recolor": 0.44, "highlight": 1.6,
			"glow": Color("c87638"), "energy": 0.84}},
	"morning": {"sun_rotation": Vector3(-28.0, -70.0, 0.0), "sun_color": Color("fff4e6"), "sun_energy": 1.6, "saturation": 1.33,
		"ground_color": Color("dfe4ec"), "fill_color": Color("b4bcc8"), "fill": 0.51, "horizon_fill": 0.10, "contact_radius": 1.15,
		"ambient": Color("b8cbc8"), "energy": 0.26, "ground_fill": 0.265, "fog_tint": Color("c6e6e2"),
		"grade": {"top": Color("bfeaf0"), "horizon": Color("f6d4b4"), "recolor": 0.24, "highlight": 6.5,
			"glow": Color("5a3818"), "energy": 1.0}},
	"noon": {"sun_rotation": Vector3(-62.0, -40.0, 0.0), "sun_color": Color("fff1dc"), "sun_energy": 1.4,
		"ambient": Color("dbe6ec"), "energy": 0.32, "fog_tint": Color("dfe6ea"),
		"grade": {"top": Color("ffffff"), "horizon": Color("ffffff"), "recolor": 0.0, "highlight": 65504.0,
			"glow": Color("000000"), "energy": 1.05}},
	"afternoon": {"sun_rotation": Vector3(-45.0, -15.0, 0.0), "sun_color": Color("ffd7a0"), "sun_energy": 1.7,
		"ambient": Color("c9c0a8"), "energy": 0.29, "ground_add": 0.06, "fog_tint": Color("e6dcc8"),
		"grade": {"top": Color("fbf6ee"), "horizon": Color("ffe6c4"), "recolor": 0.1, "highlight": 8.0,
			"glow": Color("2c1e0e"), "energy": 1.0}},
	"golden": {"sun_rotation": Vector3(-16.0, 20.0, 0.0), "sun_color": Color("ffd2a6"), "sun_energy": 1.9,
		"ambient": Color("c6c4c0"), "energy": 0.36, "ground_add": 0.125, "horizon_fill": 0.145, "saturation": 1.10, "fog_tint": Color("f0b886"),
		"grade": {"top": Color("c9c2c8"), "horizon": Color("ffb47a"), "recolor": 0.45, "highlight": 2.0,
			"glow": Color("c8652a"), "energy": 1.25, "away_lift": 0.5}},
	"dusk": {"sun_rotation": Vector3(-6.0, 60.0, 0.0), "sun_color": Color("f0946c"), "sun_energy": 1.7, "ground_add": 0.285, "horizon_fill": 0.27, "saturation": 1.12,
		"ambient": Color("6e747e"), "energy": 0.27, "fog_tint": Color("8a7a9e"),
		"grade": {"top": Color("4c5290"), "horizon": Color("e88a6a"), "recolor": 0.6, "highlight": 1.0,
			"glow": Color("b04a26"), "energy": 0.6}},
}
# Hours no stage of the run is set in. A park names its own in "time_of_day".
const NIGHT_ROWS := {
	"night": {"sun_rotation": Vector3(-52.0, 140.0, 0.0), "sun_color": Color("7894d8"), "sun_energy": 1.65,
		"ambient": Color("4e6394"), "energy": 0.55, "exposure": 1.02, "saturation": 1.1, "fog_tint": Color("1f3152"),
		"fog": {"color": Color("2c3c5c"), "density": 0.0005, "aerial_perspective": 0.45}, "fill": 0.86, "fill_color": Color("5a72a8"),
		"grade": {"top": Color("0c1630"), "horizon": Color("34446a"), "recolor": 0.85, "highlight": 1.0,
			"glow": Color("2a2c40"), "energy": 0.26}},
	"before_dawn": {"sun_rotation": Vector3(-46.0, 125.0, 0.0), "sun_color": Color("8ea6dc"), "sun_energy": 1.3,
		"ambient": Color("5a6e9c"), "energy": 0.46, "exposure": 1.02, "saturation": 0.95, "fog_tint": Color("465678"),
		"fog": {"color": Color("465678"), "density": 0.0009, "aerial_perspective": 0.45}, "fill": 0.75, "fill_color": Color("5c74a8"),
		"grade": {"top": Color("101b38"), "horizon": Color("6c7690"), "recolor": 0.85, "highlight": 1.0,
			"glow": Color("5a3e48"), "energy": 0.32}},
}
const WEATHER_SKY := {
	"clear": {"cloud": 0.0, "tint": Color("ffffff")},
	"dust": {"cloud": 0.1, "tint": Color("c9a36b")},
	"storm_build": {"cloud": 0.6, "tint": Color("6b7480")},
}
const LOOK_ROWS := {
	"dam_night": {"sun_rotation": Vector3(-40.0, 150.0, 0.0), "sun_color": Color("8fa8dc"), "sun_energy": 1.18, "ground_fill": 0.22,
		"ground_color": SAND_BOUNCE, "saturation": 1.30,
		"ambient": Color("4e6394"), "energy": 0.65, "fog_tint": Color("1f3152"), "fog_color": Color("24344f"),
		"fill": 0.78, "fill_pitch": -15.0, "fill_color": Color("5a72a8"),
		"grade": {"top": Color("16244a"), "horizon": Color("2c4a6c"), "recolor": 0.8, "highlight": 1.0,
			"glow": Color("152436"), "energy": 0.8},
		"floods": {"model": "res://assets/models/camp/camp_lamp_post.glb", "socket": "light_0", "scale": 1.5,
			"card_m": 2.2, "fade_m": 450.0,
			"at": [[76, -372, 89], [24, -320, 89], [-47, -265, 89], [158, -180, 270], [165, -240, 270], [180, -120, 270], [165, 36, 270],
				[95, 132, 89], [162, 144, 270], [28, 170, 89], [203, 186, 270], [-207, 240, 89]],
			"lamps": {"color": Palette.SODIUM, "count": 6, "energy": 6.0, "range": 36.0, "attenuation": 0.9, "drop": 0.4, "every": 0.25},
			"dam": {"at": [[-70.0, 118.0, 632.0], [0.0, 124.0, 632.0], [70.0, 118.0, 632.0]], "aim_z": 470.0,
				"color": Palette.SODIUM, "energy": 4.0, "range": 260.0, "angle": 24.0}},
		"seams": {"energy": 6.0}},
}
const DISTRICT_GRADES := {
	"dam_intake": {"time": "dawn", "ambient": Color("a09fb8"), "fog_tint": Color("c8d4e0"),
		"grade": {"top": Color("4e74c4"), "horizon": Color("ffd8ae"), "glow": Color("b4703c")},
		"exposure_add": -0.04, "saturation_add": -0.04},
	"dam_apron": {"time": "dawn", "ambient": Color("a3a1b2"), "fog_tint": Color("e4cca8"),
		"grade": {"top": Color("6c88bc"), "horizon": Color("ffc084"), "glow": Color("d27c34")},
		"exposure_add": -0.02, "saturation_add": -0.02},
	"dam_pump": {"time": "dawn", "ambient": Color("9a98b0"), "fog_tint": Color("b4c2ce"),
		"grade": {"top": Color("48629c"), "horizon": Color("e8b688"), "glow": Color("965a34")},
		"exposure_add": -0.08, "saturation_add": -0.06},
	"flume_weir": {"time": "morning", "ambient": Color("aabcc3"), "fog_tint": Color("b6d8e8"),
		"grade": {"top": Color("b4e8f4"), "horizon": Color("e8d2c2"), "glow": Color("382618")},
		"exposure_add": -0.06, "saturation_add": -0.03},
	"flume_trestle": {"time": "morning", "ambient": Color("becac6"), "fog_tint": Color("dce8d8"),
		"grade": {"top": Color("d4eee6"), "horizon": Color("f8cca8"), "glow": Color("683e18")},
		"exposure_add": -0.04, "saturation_add": -0.04},
	"flume_headhouse": {"time": "morning", "ambient": Color("bcccd1"), "fog_tint": Color("dcf0ec"),
		"grade": {"top": Color("98d2ee"), "horizon": Color("fae0b8"), "glow": Color("543616")},
		"exposure_add": -0.03, "saturation_add": -0.02},
	"pit_moab_rim": {"time": "noon", "ambient": Color("bed1de"), "fog_tint": Color("d8d7cb"),
		"grade": {"top": Color("80b6e4"), "horizon": Color("f9e4c8"), "glow": Color("50361a")},
		"exposure_add": -0.02, "saturation_add": -0.02},
	"pit_copper_benches": {"time": "noon", "ambient": Color("cfc3b8"), "fog_tint": Color("e0c5a0"),
		"grade": {"top": Color("90b0cc"), "horizon": Color("f5d1a2"), "glow": Color("76401a")},
		"exposure_add": -0.04, "saturation_add": 0.02},
	"pit_headframe_collar": {"time": "noon", "ground_add": 0.035, "ambient": Color("a8b9ce"), "fog_tint": Color("bcc1c2"),
		"grade": {"top": Color("608dc0"), "horizon": Color("e1c9aa"), "glow": Color("413028")},
		"exposure_add": -0.06, "saturation_add": -0.04},
	"sinkhole_malpais_tube": {"time": "afternoon", "ambient": Color("9a7c5e"), "fog_tint": Color("6b5d4e"),
		"grade": {"top": Color("8fb4d8"), "horizon": Color("e8d8c0"), "glow": Color("50361a")},
		"exposure_add": 0.0, "saturation_add": 0.0},
	"sinkhole_cenote_room": {"time": "afternoon", "ambient": Color("917e6d"), "fog_tint": Color("625f5c"),
		"grade": {"top": Color("7ab6e7"), "horizon": Color("dcdacf"), "glow": Color("4a3827")},
		"exposure_add": 0.0, "saturation_add": 0.0},
	"sinkhole_caisson_gallery": {"time": "afternoon", "ambient": Color("a27a50"), "fog_tint": Color("725b40"),
		"grade": {"top": Color("a0b2c9"), "horizon": Color("f2d6b1"), "glow": Color("55340b")},
		"exposure_add": 0.0, "saturation_add": 0.0},
	"islands_mesas": {"time": "golden", "ambient": Color("bcc2ca"), "fog_tint": Color("9db4cc"),
		"grade": {"top": Color("4a74a8"), "horizon": Color("d8cdb8"), "glow": Color("6a5a44")},
		"exposure_add": 0.02, "saturation_add": 0.02},
	"islands_fins": {"time": "golden", "ground_add": 0.16, "ambient": Color("a6aeb6"), "fog_tint": Color("bcc8d0"),
		"grade": {"top": Color("466ea4"), "horizon": Color("e6c6a2"), "glow": Color("7a5c3a")},
		"exposure_add": -0.02, "saturation_add": -0.02},
	"islands_net": {"time": "golden", "ground_add": 0.23, "ambient": Color("949ca6"), "fog_tint": Color("a8b4c0"),
		"grade": {"top": Color("2c4a7c"), "horizon": Color("d4a67c"), "glow": Color("584638")},
		"exposure_add": -0.05, "saturation_add": -0.04},
	"crown_bajada": {"time": "dusk", "ambient": Color("868e98"), "fog_tint": Color("b0bac8"),
		"grade": {"top": Color("344880"), "horizon": Color("dc9c7c"), "glow": Color("9a5234")},
		"exposure_add": 0.0, "saturation_add": -0.02},
	"crown_hoodoos": {"time": "dusk", "ambient": Color("8c8782"), "fog_tint": Color("a89c94"),
		"grade": {"top": Color("424886"), "horizon": Color("e89872"), "glow": Color("b25c36")},
		"exposure_add": -0.03, "saturation_add": 0.02},
	"crown_spire": {"time": "dusk", "ambient": Color("6c747e"), "fog_tint": Color("7a8492"),
		"grade": {"top": Color("223062"), "horizon": Color("b4849a"), "glow": Color("7a424c")},
		"exposure_add": -0.06, "saturation_add": -0.04},
}
# What sunlit sand throws back into the shade. A world over something else names its own ground_color.
const SAND_BOUNCE := Color("ffdfba")
const DISTRICT_EVERY_S := 0.25
const DISTRICT_BLEND_S := 1.5
const CONSUMED_HOLDS_HUE := true
const CONSUMED_GLOW := {"color": Color("d936b0"), "energy": 1.0, "albedo_scale": 0.6}

const W2_PROTO_VARIANTS := {
	"dome_rim": {
		"sky": "dome",
		"background": Color("0e1824"),
		"ambient": Color("54769c"),
		"energy": 0.18,
		"exposure": 1.18,
		"saturation": 1.18,
		"fog": {"color": Color("324a64"), "density": 0.0095, "light_energy": 0.65, "sun_scatter": 0.16},
		"sun_color": Color("ffcf8c"),
		"sun_energy": 1.45,
		"sun_rotation": Vector3(-34.0, -55.0, 0.0),
		"sun_visible": true,
		"fill": 0.30,
		"fill_pitch": -50.0,
		"fill_color": Color("749fd0"),
		"air": {
			"volumetric_fog_density": 0.009,
			"volumetric_fog_albedo": Color("446280"),
			"volumetric_fog_emission": Color("050a12"),
			"volumetric_fog_anisotropy": 0.36,
			"volumetric_fog_length": 145.0,
			"volumetric_fog_ambient_inject": 0.22,
			"volumetric_fog_sky_affect": 0.0,
		},
		"lamps": {"count": 6, "energy": 6.4, "range": 38.0, "attenuation": 0.90, "every": 0.25},
	},
	"hdri_graded": {
		"sky": "hdri",
		"background": Color("0f1b2b"),
		"ambient": Color("4c6b90"),
		"energy": 0.15,
		"exposure": 0.96,
		"saturation": 1.16,
		"fog": {"color": Color("2d445c"), "density": 0.0085, "aerial_perspective": 0.55},
		"sun_color": Color("ffc882"),
		"sun_energy": 1.15,
		"sun_rotation": Vector3(-32.0, -52.0, 0.0),
		"sun_visible": true,
		"fill": 0.24,
		"fill_pitch": -48.0,
		"fill_color": Color("6a94c4"),
		"air": {},
		"grade": {
			"top": Color("182d4a"),
			"horizon": Color("667c96"),
			"recolor": 0.72,
			"highlight": 1.18,
			"glow": Color("b86e30"),
			"energy": 0.56,
		},
		"lamps": {"count": 6, "energy": 6.6, "range": 38.0, "attenuation": 0.90, "every": 0.25},
	},
}
const W2_DISTRICT_GRADES := {
	"pit_moab_rim": {"time": "noon", "ambient": Color("567498"), "fog_tint": Color("48627a"),
		"grade": {"top": Color("2c4870"), "horizon": Color("d89254"), "glow": Color("b6682e")},
		"exposure_add": -0.02, "saturation_add": -0.02},
	"pit_copper_benches": {"time": "noon", "ambient": Color("5a6e8a"), "fog_tint": Color("5a585c"),
		"grade": {"top": Color("2a4264"), "horizon": Color("e09652"), "glow": Color("c46e2c")},
		"exposure_add": -0.04, "saturation_add": 0.02},
	"pit_headframe_collar": {"time": "noon", "ambient": Color("486486"), "fog_tint": Color("38506a"),
		"grade": {"top": Color("203654"), "horizon": Color("c4804c"), "glow": Color("9a5226")},
		"exposure_add": -0.06, "saturation_add": -0.04},
	"sinkhole_malpais_tube": {"time": "noon", "ambient": Color("405876"), "fog_tint": Color("2d4056"),
		"grade": {"top": Color("1c2e48"), "horizon": Color("b87442"), "glow": Color("8e4822")},
		"exposure_add": -0.08, "saturation_add": -0.04},
	"sinkhole_cenote_room": {"time": "noon", "ambient": Color("446c88"), "fog_tint": Color("32586c"),
		"grade": {"top": Color("1a3c54"), "horizon": Color("94b0b8"), "glow": Color("4c7884")},
		"exposure_add": -0.10, "saturation_add": -0.06},
	"sinkhole_caisson_gallery": {"time": "noon", "ambient": Color("4a6280"), "fog_tint": Color("3a4e64"),
		"grade": {"top": Color("22344e"), "horizon": Color("cf884a"), "glow": Color("a85c28")},
		"exposure_add": -0.05, "saturation_add": -0.02},
}
static var w2_proto_variant := ""


static func consumed_material(albedo: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	if CONSUMED_HOLDS_HUE:
		var k: float = CONSUMED_GLOW.albedo_scale
		material.albedo_color = Color(albedo.r * k, albedo.g * k, albedo.b * k, albedo.a)
		material.emission_enabled = true
		material.emission = CONSUMED_GLOW.color
		material.emission_energy_multiplier = FlashGuard.emit(CONSUMED_GLOW.energy)
	return material


static func reset_for_tests() -> void:
	_park_fog.clear()
	w2_proto_variant = ""
	BakeLook.reset_world_rim()
	VolumetricVolumes.reset_for_tests()
	GIProbes.reset_for_tests()
	BakedGIField.reset_for_tests()


static func camp_gi_bounds() -> Rect2:
	return BakedGIField.CAMP_BOUNDS


static func settle_gi_on_exit() -> void:
	BakedGIField.settle_all()
	BakedGIField.bind_neutral()


static func bounce_color_for(look: Dictionary) -> Color:
	var ground: Color = look.get("ground_color", SAND_BOUNCE)
	var sun: Color = look.get("sun_color", Color.WHITE)
	var ambient: Color = look.get("ambient", Color.WHITE)
	return ground.lerp(sun, 0.24).lerp(ambient, 0.14)


static func enter_place(owner: Node3D, place_id: String, look: Dictionary, height_fn := Callable(),
		gi_height_fn := Callable(), gi_bounds := Rect2(), origin := Vector3.ZERO) -> void:
	if not is_instance_valid(owner):
		return
	var target: Node3D = owner.get_node_or_null(NODE) as Node3D
	if target == null:
		target = owner
	VolumetricVolumes.enter(target, place_id, look, height_fn, origin)
	GIProbes.enter(target, place_id, height_fn, origin)
	if gi_height_fn.is_valid() and gi_bounds.size.x > 0.0 and gi_bounds.size.y > 0.0:
		BakedGIField.enter(target, gi_height_fn, gi_bounds, sun_way(look), bounce_color_for(look))


static func row(world: int) -> Dictionary:
	return ROWS.get(world, {})


static func time_id(stage: int, park_file := {}) -> String:
	return STAGE_TIME.get(stage, park_file.get("time_of_day", ""))


static func time_row(stage: int, park_file := {}) -> Dictionary:
	var id := time_id(stage, park_file)
	return TIME_ROWS.get(id, NIGHT_ROWS.get(id, {}))


static func arena_look(id: String) -> Dictionary:
	if ARENAS.has(id):
		return ARENAS[id]
	var spec: Dictionary = DAYLIT_ARENAS.get(id, {})
	if spec.is_empty():
		return {}
	var look := row(spec.world).duplicate()
	look.merge(TIME_ROWS[spec.time], true)
	look.merge(spec.get("over", {}), true)
	look["name"] = id
	look["time"] = spec.time
	return look


# On a day without weather the air is clear, now that real land stands behind it. Weather rows keep all their fog.
const CLEAR_AIR := 0.2


static func park_fog(map: String, park_file := {}) -> Dictionary:
	if _park_fog.has(map):
		return _park_fog[map]
	var fog: Dictionary = ROWS[1].fog
	var data = park_file
	if park_file.is_empty():
		var file := FileAccess.open(PARK_DIR + map + ".json", FileAccess.READ)
		data = JSON.parse_string(file.get_as_text()) if file != null else null
	for weather in (data.get("weather_rows", []) if data is Dictionary else []):
		if weather.get("trigger", {}).get("on") == "always" and weather.get("fog", {}).has("density"):
			fog = {"density": float(weather.fog.density) * CLEAR_AIR, "color": Color(String(weather.fog.color))}
			break
	_park_fog[map] = fog
	return fog


static func stage_look(stage: int, world: int, map := "", park_file := {}, look_id := "") -> Dictionary:
	return stage_look_proto(stage, world, map, park_file, w2_proto_variant, look_id)


static func stage_look_proto(stage: int, world: int, map := "", park_file := {}, proto_id := "hdri_graded", look_id := "") -> Dictionary:
	var base := row(world)
	var look := base.duplicate()
	var park: Dictionary = PARK_ROWS.get(world, {}) if map.begins_with("park_") else {}
	if not park.is_empty():
		look.merge(park, true)
		look["fog"] = park_fog(map, park_file)
		base = look.duplicate()
	look.merge(time_row(stage, park_file), true)
	if not time_id(stage, park_file).is_empty():
		look["time"] = time_id(stage, park_file)
	if not park.is_empty():
		for key in Worlds.park_keep_time_keys(world):
			if park.has(key):
				look[key] = park[key]
		var dusk_sun = Worlds.park_dusk_sun_color(world)
		if dusk_sun != null and look.get("time", "") == "dusk":
			look["sun_color"] = dusk_sun
	if base.get("sky") == "dome":
		look.energy = base.energy
		look.sun_energy = base.sun_energy
	if Worlds.park_proto_variants(world) and W2_PROTO_VARIANTS.has(proto_id):
		look.merge(W2_PROTO_VARIANTS[proto_id], true)
		look["w2_proto"] = proto_id
	elif not park.is_empty():
		look.merge(ParkDefs.LIGHT.get(map, {}), true)
	var variant: Dictionary = LOOK_ROWS.get(look_id, {})
	if not variant.is_empty():
		look.merge(variant, true)
		look["fog"] = {"density": float(look.fog.get("density", 0.0)), "color": variant.fog_color}
		look["look_id"] = look_id
	return look


static func district_look(base_look: Dictionary, grade_id: String) -> Dictionary:
	var spec: Dictionary = {}
	if (not w2_proto_variant.is_empty() or base_look.has("w2_proto")) and W2_DISTRICT_GRADES.has(grade_id):
		spec = W2_DISTRICT_GRADES[grade_id]
	if spec.is_empty():
		spec = DISTRICT_GRADES.get(grade_id, {})
	if spec.is_empty() or base_look.get("time", "") != spec.time:
		return base_look
	var look := base_look.duplicate()
	look["exposure"] = float(base_look.get("exposure", 1.0)) + float(spec.exposure_add)
	look["saturation"] = float(base_look.get("saturation", 1.0)) + float(spec.saturation_add)
	look["district"] = grade_id
	if look.has("look_id"):
		return look
	look["ambient"] = spec.ambient
	look["ground_add"] = spec.get("ground_add", base_look.get("ground_add", 0.0))
	look["fog_tint"] = spec.fog_tint
	var sky: Dictionary = base_look.get("grade", {}).duplicate()
	sky.merge(spec.grade, true)
	look["grade"] = sky
	return look


static func district_at(park_file: Dictionary, pos: Vector3) -> String:
	return DistrictGrade.district_in(park_file.get("district_rows", []), pos)


static func _record_fog(ctx) -> void:
	var game = ctx.root if ctx != null else null
	if game != null and game.get("world") != null and game.world.view != null:
		game.world.view.record_fog()


static func air_values(look: Dictionary, air: bool) -> Dictionary:
	var on: bool = air and not look.air.is_empty()
	var values := {"volumetric_fog_enabled": on}
	if on:
		values.merge(look.air)
	return values


static func follow_air(values: Dictionary, look: Dictionary, air: bool) -> void:
	values.erase("volumetric_fog_enabled")
	for key in look.air:
		values.erase(key)
	values.merge(air_values(look, air))


static func environment(look: Dictionary, air: bool) -> Dictionary:
	var fog: Dictionary = look.fog
	var grade_mod = load("res://src/presentation/world_grade.gd")
	var values := {
		"ambient_light_source": Environment.AMBIENT_SOURCE_COLOR,
		"ssao_radius": look.get("contact_radius", 0.72), "ssao_intensity": 1.5, "ssao_detail": 0.52, "ssao_light_affect": 0.12,
		"ambient_light_color": look.ambient, "ambient_light_energy": look.energy,
		"tonemap_exposure": look.exposure, "adjustment_saturation": look.saturation,
		"adjustment_contrast": grade_mod.contrast_for(look) if grade_mod != null else 1.05,
		"fog_enabled": true, "fog_light_energy": fog.get("light_energy", 0.75), "fog_sun_scatter": fog.get("sun_scatter", 0.25),
		"fog_aerial_perspective": float(fog.get("aerial_perspective", 0.0)),
	}
	values.merge(air_values(look, air))
	if fog.has("density"):
		values["fog_density"] = fog.density
		values["fog_light_color"] = fog.color
	if look.has("fog_tint") and look.sky != "dome":
		var haze: Color = fog.get("color", look.fill_color)
		values["fog_light_color"] = haze.lerp(look.fog_tint, 0.5)
	if look.sky == "dome":
		values["background_mode"] = Environment.BG_COLOR
		values["background_color"] = look.background
		values["fog_sky_affect"] = 0.0
		values["reflected_light_source"] = Environment.REFLECTION_SOURCE_DISABLED
	elif look.sky == "workshop" or look.sky == "hdri":
		values["background_mode"] = Environment.BG_SKY
		values["reflected_light_source"] = Environment.REFLECTION_SOURCE_BG
		values["fog_sky_affect"] = look.get("fog_sky_affect", 0.72)
		if look.sky == "hdri":
			values["sky"] = Palette.hdri_sky()
	values.merge(look.get("bounce", {}), true)
	if look.has("bounce_energy"):
		# Keep the arena's ambient control stable across presets. Add indirect light in linear RGB.
		var indirect: Color = look.ambient.srgb_to_linear() * (look.bounce_energy / look.energy)
		values.ambient_light_color = Color(indirect.linear_to_srgb(), 1.0)
	return values


static func grade(look: Dictionary) -> Dictionary:
	var spec: Dictionary = look.get("grade", {})
	if spec.is_empty():
		return {}
	var r: Vector3 = look.sun_rotation
	var toward_sun := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), 0.0)).z
	return {"shader_parameter/top_tint": spec.top, "shader_parameter/horizon_tint": spec.horizon,
		"shader_parameter/recolor": spec.recolor, "shader_parameter/highlight": spec.highlight,
		"shader_parameter/glow": spec.glow, "shader_parameter/sun_dir": toward_sun,
		"shader_parameter/energy": spec.energy, "shader_parameter/away_lift": spec.get("away_lift", 0.0),
		"shader_parameter/own_sky": 1.0 if LOOK_ROWS.get(look.get("look_id", ""), {}).has("grade") else 0.0}


static func sky_rows(look: Dictionary) -> Array:
	var values := grade(look)
	if values.is_empty() or look.get("sky") != "hdri":
		return []
	return [{"object": Palette.hdri_sky().sky_material, "values": values}]


# Where the light of a look falls, as a direction.
static func sun_way(look: Dictionary) -> Vector3:
	var r: Vector3 = look.sun_rotation
	return -Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), 0.0)).z


# Bounce follows the key azimuth. Cancel the key pitch locally so light
# always comes from below, even at noon. It cannot light an upward flat.
static func ground_light(look: Dictionary) -> Dictionary:
	var energy := float(look.get("ground_fill", 0.0)) + float(look.get("ground_add", 0.0))
	return {"light_energy": energy, "visible": energy > 0.0 and look.sun_visible, "light_color": look.get("ground_color", SAND_BOUNCE),
		"rotation": Vector3(deg_to_rad(19.0 - look.sun_rotation.x), 0.0, 0.0)}


static func lights(look: Dictionary, sun: DirectionalLight3D) -> Array:
	var result := []
	if sun == null:
		return result
	BakeLook.apply_world_rim(String(look.get("name", "")))
	var r: Vector3 = look.sun_rotation
	result.append({"object": sun, "values": {"shadow_normal_bias": 0.30, "light_color": look.sun_color, "light_energy": look.sun_energy,
		"visible": look.sun_visible, "rotation": Vector3(deg_to_rad(r.x), deg_to_rad(r.y), 0.0)}})
	if look.has("shadow_reach"):
		result[-1]["values"]["directional_shadow_max_distance"] = look.shadow_reach
	var ground := sun.get_node_or_null("GroundBounce") as DirectionalLight3D
	if ground != null:
		result.append({"object": ground, "values": ground_light(look)})
	var fill := sun.get_parent().get_node_or_null("SkyFill") as DirectionalLight3D if sun.get_parent() != null else null
	if fill != null:
		# Add light from the horizon to the existing sky vector. Only the
		# horizontal component changes, so level ground gets the same light.
		var sky := Vector2.from_angle(deg_to_rad(look.fill_pitch)) * float(look.fill)
		sky.x += float(look.get("horizon_fill", 0.0))
		result.append({"object": fill, "values": {"light_energy": sky.length(), "light_color": look.fill_color,
			"visible": look.sun_visible, "rotation": Vector3(sky.angle(), deg_to_rad(r.y + 180.0), 0.0)}})
	return result


static func hook(ctx) -> void:
	ctx.events.stage_entered.connect(_on_stage_entered.bind(ctx))
	ctx.events.boss_arena_entered.connect(_on_arena_entered.bind(ctx))


static func _on_arena_entered(ctx) -> void:
	var boss = ctx.get("boss") if "boss" in ctx else ctx.get_meta("boss", null)
	var arena = boss.get("arena") if boss != null else null
	if not is_instance_valid(arena) or arena.get_script() == null or arena.get_script().resource_path != BOWL_SCRIPT:
		return
	if ctx.terrain == null or ctx.terrain.environment == null:
		return
	var look := arena_look("brindle")
	BakeLook.apply_world_rim(String(look.get("name", "brindle")))
	load("res://src/presentation/graphics_preset.gd").enter_world(arena, ctx.terrain.environment, look, "arena")
	enter_place(arena, "brindle", look)


static func _thread_safe_height(terrain, stage: int) -> Callable:
	if terrain.has_method("still_height"):
		var still: Callable = terrain.still_height(stage)
		if still.is_valid():
			return still
	if terrain.has_method("park_ground"):
		var pg = terrain.park_ground(stage)
		if is_instance_valid(pg) and "heights" in pg and not (pg.heights as PackedFloat32Array).is_empty():
			var h_copy: PackedFloat32Array = pg.heights.duplicate()
			var holes_copy: PackedByteArray = pg.holes.duplicate() if "holes" in pg else PackedByteArray()
			var under_copy: PackedFloat32Array = pg.under.duplicate() if "under" in pg else PackedFloat32Array()
			return _sample_park_grid.bind(terrain.get_script(), h_copy, holes_copy, under_copy)
	return Callable()


static func _sample_park_grid(x: float, z: float, terrain_script: GDScript,
		heights: PackedFloat32Array, holes: PackedByteArray, under: PackedFloat32Array) -> float:
	return float(terrain_script.grid_height(heights, x, z, holes, under))


static func _on_stage_entered(stage: int, _retry: bool, ctx) -> void:
	var terrain = ctx.terrain
	if terrain == null or terrain.environment == null:
		return
	var root: Node3D = terrain.geometry_root(stage)
	var world: int = ctx.stages.world_of(stage)
	var GraphicsPreset := load("res://src/presentation/graphics_preset.gd")
	var loaded = terrain.map_for(stage)
	var look_id: String = ctx.flow.stage_look_id() if ctx.get("flow") != null else ""
	var park: Dictionary = loaded.park if loaded != null and "park" in loaded else {}
	var map_id := String(ctx.stages.of(stage).get("map", ""))
	var look := stage_look(stage, world, map_id, park, look_id)
	BakeLook.apply_world_rim(String(look.get("name", "")))
	GraphicsPreset.enter_world(root, terrain.environment, look)
	NightShift.enter(root, terrain, look, ctx.player)
	var place_id := map_id if not map_id.is_empty() else String(look.get("name", ""))
	var height_fn := Callable(terrain, "height") if terrain.has_method("height") else Callable()
	var gi_height := _thread_safe_height(terrain, stage)
	var gi_bounds := BakedGIField.DEFAULT_BOUNDS if gi_height.is_valid() else Rect2()
	enter_place(root, place_id, look, height_fn, gi_height, gi_bounds)
	_record_fog(ctx)
	DistrictGrade.attach(root, park, look, ctx)
	# Light RIDs belong to the session, including across retries and stage reaping.
	if park.get("event_rows", []).any(func(row): return row.effect.has("needles")) and not ctx.root.has_node("StrikeGlow"):
		var glow := StrikeGlow.new()
		glow.name = "StrikeGlow"
		glow.setup(ctx, LampPool.lamp(), LampPool.lamp())
		ctx.root.add_child(glow)
	LampPool.enter(root, look.get("lamps", {}), ctx.player)


# The lamps of the Dig nearest to the ball. They stand beside the stages, because a Light3D freed with one crashes the
# renderer on the next boss entry.
class LampPool extends Node3D:
	const DigFx := preload("res://src/presentation/dig_fx.gd")
	var _spec: Dictionary
	var _stage: Node3D
	var _player
	var _lights: Array[OmniLight3D] = []
	var _wait := 0.0

	static func find(stage_root: Node) -> LampPool:
		var host := stage_root.get_parent()
		return host.get_node_or_null("LampPool") as LampPool if host != null else null

	static func enter(stage_root: Node3D, spec: Dictionary, player) -> void:
		var pool := find(stage_root)
		if spec.is_empty() or player == null or stage_root.get_parent() == null:
			if pool != null:
				pool.go_dark()
			return
		if pool == null:
			pool = LampPool.new()
			pool.name = "LampPool"
			stage_root.get_parent().add_child(pool)
		pool.light(spec, stage_root, player)

	static func lamp() -> OmniLight3D:
		var made := OmniLight3D.new()
		made.shadow_enabled = false
		made.light_specular = 0.2
		return made

	func light(spec: Dictionary, stage_root: Node3D, player) -> void:
		_spec = spec
		_stage = stage_root
		_player = player
		var colour: Color = spec.get("colour", load("res://src/presentation/dig_scenery.gd").LAMP_LIGHT)
		while _lights.size() < int(spec.count):
			var made := lamp()
			made.name = "Lamp%d" % _lights.size()
			add_child(made)
			_lights.append(made)
		for one in _lights:
			one.light_color = colour
			one.light_energy = spec.energy
			one.omni_range = spec.range
			one.omni_attenuation = spec.attenuation
			one.light_specular = spec.get("specular", 0.2)
		_hide()
		set_process(true)

	func go_dark() -> void:
		_stage = null
		_hide()
		set_process(false)

	func _hide() -> void:
		_wait = 0.0
		for one in _lights:
			one.visible = false

	func _process(delta: float) -> void:
		if not is_instance_valid(_stage) or not _stage.is_visible_in_tree():
			_hide()
			return
		_wait -= delta
		if _wait > 0.0:
			return
		_wait = _spec.every
		var fx: DigFx = _stage.get_node_or_null("DigScenery/DigFx")
		if fx == null or _player == null:
			return
		var ball := fx.to_local(_player.shown_position())
		var order := fx.lamp_centres.duplicate()
		order.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(ball) < b.distance_squared_to(ball))
		for i in _lights.size():
			_lights[i].visible = i < mini(int(_spec.count), order.size())
			if _lights[i].visible:
				_lights[i].global_position = fx.to_global(order[i])


class DistrictGrade extends Node3D:
	const NAME := "DistrictGrade"
	const LOOK := "res://src/presentation/world_look.gd"

	var _rows: Array = []
	var _base: Dictionary = {}
	var _ctx
	var _look: GDScript
	var _grade := ""
	var _started := false
	var _from: Dictionary = {}
	var _to: Dictionary = {}
	var _shown: Dictionary = {}
	var _blend := 1.0
	var _wait := 0.0

	static func attach(stage_root: Node3D, park: Dictionary, look: Dictionary, ctx) -> void:
		var holder := stage_root.get_node_or_null(NODE)
		var grade := holder.get_node_or_null(NAME) as DistrictGrade if holder != null else null
		var rows: Array = park.get("district_rows", [])
		if rows.is_empty() or holder == null or ctx == null or ctx.player == null:
			if grade != null:
				holder.remove_child(grade)
				grade.queue_free()
			return
		if grade == null:
			grade = DistrictGrade.new()
			grade.name = NAME
			holder.add_child(grade)
		grade.start(rows, look, ctx)

	func start(rows: Array, look: Dictionary, ctx) -> void:
		_rows = rows
		_base = look
		_ctx = ctx
		_look = load(LOOK)
		_shown = look
		_from = look
		_to = look
		_grade = ""
		_started = false
		_blend = 1.0
		_wait = 0.0
		set_process(true)

	func grade_id() -> String:
		return _grade

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait > 0.0:
			return
		_wait = DISTRICT_EVERY_S
		step()

	func step() -> void:
		if not is_visible_in_tree() or _ctx == null or not is_instance_valid(_ctx.player):
			return
		var environment: Environment = _ctx.terrain.environment if _ctx.terrain != null else null
		if environment == null or not _on_top(environment):
			return
		var grade := district_in(_rows, _ctx.player.shown_position())
		if not _started:
			_started = true
			_grade = grade
			_to = _look.district_look(_base, grade)
			_blend = 1.0
			_show(environment, _to)
			return
		if grade != _grade:
			_grade = grade
			_from = _shown
			_to = _look.district_look(_base, grade)
			_blend = 0.0
		if _blend >= 1.0:
			return
		_blend = minf(1.0, _blend + DISTRICT_EVERY_S / DISTRICT_BLEND_S)
		_show(environment, _to if _blend >= 1.0 else mix(_from, _to, _blend))

	static func district_in(rows: Array, pos: Vector3) -> String:
		var at := Vector2(pos.x, pos.z)
		for row in rows:
			var r = row.get("rect") if row is Dictionary else null
			if r is Array and r.size() == 4 and Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).has_point(at):
				return String(row.get("grade", ""))
		return ""

	func _on_top(environment: Environment) -> bool:
		return environment.ambient_light_color == _shown.ambient and is_equal_approx(environment.tonemap_exposure, float(_shown.exposure))

	func _show(environment: Environment, look: Dictionary) -> void:
		load("res://src/presentation/graphics_preset.gd").enter_world(get_parent().get_parent(), environment, look)
		_shown = look
		_look._record_fog(_ctx)

	static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
		var look := b.duplicate()
		look["ambient"] = (a.ambient as Color).lerp(b.ambient, t)
		look["ground_add"] = lerpf(a.get("ground_add", 0.0), b.get("ground_add", 0.0), t)
		look["exposure"] = lerpf(float(a.exposure), float(b.exposure), t)
		look["saturation"] = lerpf(float(a.saturation), float(b.saturation), t)
		if a.has("fog_tint") and b.has("fog_tint"):
			look["fog_tint"] = (a.fog_tint as Color).lerp(b.fog_tint, t)
		var from_sky: Dictionary = a.get("grade", {})
		var sky: Dictionary = b.get("grade", {}).duplicate()
		for key in ["top", "horizon", "glow"]:
			if from_sky.has(key) and sky.has(key):
				sky[key] = (from_sky[key] as Color).lerp(sky[key], t)
		look["grade"] = sky
		return look


# Light3D freed with a stage crashes Godot 4.7.2 Forward+ on the next boss entry.
class NightShift extends Node3D:
	const DRESS := "NightDress"
	const LIGHTS := "NightLights"
	const SEAM_SLOT := "night"
	const SEAM_SURFACE := "ancient_lens"
	const SEAM_TRIES := 40
	const SEAM_EVERY_S := 0.5

	var _spec: Dictionary
	var _player
	var _heads := PackedVector3Array()
	var _pool: Array[OmniLight3D] = []
	var _dam: Array[SpotLight3D] = []
	var _wait := 0.0

	static func enter(stage_root: Node3D, terrain, look: Dictionary, player) -> void:
		var host := stage_root.get_parent()
		var holder := stage_root.get_node_or_null(NODE)
		var dress := holder.get_node_or_null(DRESS) if holder != null else null
		var lights := host.get_node_or_null(LIGHTS) as NightShift if host != null else null
		var spec: Dictionary = look.get("floods", {})
		if spec.is_empty() or holder == null or host == null:
			if dress != null:
				holder.remove_child(dress)
				dress.queue_free()
			if lights != null:
				lights.go_dark()
			return
		if dress == null:
			dress = Dress.new()
			dress.name = DRESS
			holder.add_child(dress)
			dress.build(look, terrain)
		if lights == null:
			lights = NightShift.new()
			lights.name = LIGHTS
			host.add_child(lights)
		lights.light(spec, dress.heads(), player)

	func light(spec: Dictionary, heads: PackedVector3Array, player) -> void:
		_spec = spec
		_heads = heads
		_player = player
		var lamps: Dictionary = spec.lamps
		while _pool.size() < int(lamps.count):
			var omni := OmniLight3D.new()
			omni.name = "NightLamp%d" % _pool.size()
			omni.shadow_enabled = false
			omni.light_specular = 0.2
			add_child(omni)
			_pool.append(omni)
		for omni in _pool:
			omni.light_color = lamps.color
			omni.light_energy = lamps.energy
			omni.omni_range = lamps.range
			omni.omni_attenuation = lamps.attenuation
			omni.visible = false
		var dam: Dictionary = spec.dam
		while _dam.size() < (dam.at as Array).size():
			var spot := SpotLight3D.new()
			spot.name = "NightDamLamp%d" % _dam.size()
			spot.shadow_enabled = false
			spot.light_specular = 0.1
			add_child(spot)
			_dam.append(spot)
		for i in _dam.size():
			var spot := _dam[i]
			var at: Array = dam.at[i] if i < (dam.at as Array).size() else []
			spot.visible = not at.is_empty()
			if at.is_empty():
				spot.light_energy = 0.0
				continue
			var from := Vector3(at[0], at[1], at[2])
			spot.light_color = dam.color
			spot.light_energy = dam.energy
			spot.spot_range = dam.range
			spot.spot_angle = dam.angle
			spot.spot_attenuation = 0.6
			spot.global_transform = Transform3D(Basis.looking_at(Vector3(at[0] * 0.5, 0.0, dam.aim_z) - from), from)
		_wait = 0.0
		set_process(true)

	func go_dark() -> void:
		for omni in _pool:
			omni.visible = false
			omni.light_energy = 0.0
		for spot in _dam:
			spot.visible = false
			spot.light_energy = 0.0
		_heads = PackedVector3Array()
		set_process(false)

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait > 0.0 or _heads.is_empty() or not is_instance_valid(_player):
			return
		_wait = _spec.lamps.every
		var ball: Vector3 = _player.shown_position()
		var order := Array(_heads)
		order.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(ball) < b.distance_squared_to(ball))
		for i in _pool.size():
			_pool[i].visible = i < order.size()
			if i < order.size():
				_pool[i].global_position = order[i] + Vector3.DOWN * float(_spec.lamps.drop)

	class Dress extends Node3D:
		var _heads := PackedVector3Array()
		var _seams := 0.0
		var _environment: Environment
		var _tries := 0
		var _next := 0.0

		func heads() -> PackedVector3Array:
			return _heads

		func build(look: Dictionary, terrain) -> void:
			var spec: Dictionary = look.floods
			var model := load(String(spec.model)) as PackedScene
			var card := _card(float(spec.card_m), spec.lamps.color)
			for i in (spec.at as Array).size():
				var row: Array = spec.at[i]
				var ground: float = terrain.height(float(row[0]), float(row[1])) if terrain != null else 0.0
				var mast := model.instantiate() as Node3D
				for node in mast.find_children("*-col", "", true, false):
					node.get_parent().remove_child(node)
					node.free()
				mast.name = "Mast%d" % i
				mast.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(row[2]))).scaled(Vector3.ONE * float(spec.scale)),
					Vector3(float(row[0]), ground, float(row[1])))
				for view: GeometryInstance3D in mast.find_children("*", "GeometryInstance3D", true, false):
					view.visibility_range_end = float(spec.fade_m)
					view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mast)
				var socket := mast.find_child(String(spec.socket), true, false) as Node3D
				var head: Vector3 = socket.global_position if socket != null else mast.global_position + Vector3.UP * 6.0
				_heads.append(head)
				var glow := MeshInstance3D.new()
				glow.name = "Glow%d" % i
				glow.mesh = card
				glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				glow.visibility_range_end = float(spec.fade_m)
				add_child(glow)
				glow.global_position = head
			_seams = float(look.get("seams", {}).get("energy", 0.0))
			_environment = terrain.environment if terrain != null else null
			set_process(_seams > 0.0)

		func _process(delta: float) -> void:
			_next -= delta
			if _next > 0.0:
				return
			_next = SEAM_EVERY_S
			_tries += 1
			var stage_root := get_parent().get_parent()
			var placer := stage_root.get_node_or_null("ParkRows")
			if placer != null and placer.has_method("is_ready") and not placer.is_ready():
				if _tries >= SEAM_TRIES:
					set_process(false)
				return
			var rows := []
			var seen := {}
			for view: MeshInstance3D in stage_root.find_children("*", "MeshInstance3D", true, false):
				var mesh := view.mesh as ArrayMesh
				if mesh == null:
					continue
				for s in mesh.get_surface_count():
					var material := view.get_active_material(s) as StandardMaterial3D
					if material != null and material.emission_enabled and mesh.surface_get_name(s) == SEAM_SURFACE and not seen.has(material):
						seen[material] = true
						rows.append({"object": material, "values": {"emission_energy_multiplier": FlashGuard.emit(_seams)}})
			if not rows.is_empty() and _environment != null:
				load("res://src/presentation/graphics_preset.gd").set_lighting(self, _environment, {}, rows, SEAM_SLOT)
			if not rows.is_empty() or _tries >= SEAM_TRIES:
				set_process(false)

		static func _card(size: float, colour: Color) -> QuadMesh:
			var fade := Gradient.new()
			fade.set_color(0, Color(colour, 1.0))
			fade.set_color(1, Color(colour, 0.0))
			var tex := GradientTexture2D.new()
			tex.gradient = fade
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(0.5, 0.0)
			tex.width = 64
			tex.height = 64
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			material.albedo_texture = tex
			material.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
			var quad := QuadMesh.new()
			quad.size = Vector2(size, size)
			quad.material = material
			return quad
