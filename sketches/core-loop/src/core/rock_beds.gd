extends RefCounted

# Shared by cliff geometry and the surface shader. Heights start at the
# bottom of each bed in metres. Colours are linear dry rock albedos.
const DIP := Vector2(0.029, -0.017)
const PERIOD := 48.0
const ROWS := [
	{"height": 0.0, "thickness": 3.4, "hardness": 0.52, "color": Color(0.26, 0.126, 0.083)},
	{"height": 3.4, "thickness": 1.1, "hardness": 0.18, "color": Color(0.18, 0.072, 0.052)},
	{"height": 4.5, "thickness": 8.3, "hardness": 0.86, "color": Color(0.34, 0.204, 0.147)},
	{"height": 12.8, "thickness": 1.2, "hardness": 0.24, "color": Color(0.22, 0.091, 0.065)},
	{"height": 14.0, "thickness": 3.6, "hardness": 0.61, "color": Color(0.31, 0.169, 0.110)},
	{"height": 17.6, "thickness": 2.4, "hardness": 0.39, "color": Color(0.28, 0.114, 0.073)},
	{"height": 20.0, "thickness": 0.9, "hardness": 0.14, "color": Color(0.16, 0.067, 0.050)},
	{"height": 20.9, "thickness": 10.5, "hardness": 0.92, "color": Color(0.36, 0.234, 0.162)},
	{"height": 31.4, "thickness": 1.4, "hardness": 0.27, "color": Color(0.23, 0.097, 0.064)},
	{"height": 32.8, "thickness": 3.2, "hardness": 0.68, "color": Color(0.31, 0.172, 0.125)},
	{"height": 36.0, "thickness": 1.0, "hardness": 0.19, "color": Color(0.18, 0.076, 0.055)},
	{"height": 37.0, "thickness": 6.8, "hardness": 0.79, "color": Color(0.31, 0.182, 0.120)},
	{"height": 43.8, "thickness": 3.1, "hardness": 0.48, "color": Color(0.28, 0.125, 0.088)},
	{"height": 46.9, "thickness": 1.1, "hardness": 0.15, "color": Color(0.17, 0.067, 0.051)},
]


static func dip(x: float, z: float) -> float:
	return x * DIP.x + z * DIP.y


static func at(p: Vector3) -> Dictionary:
	var h := fposmod(p.y + dip(p.x, p.z), PERIOD)
	for i in range(ROWS.size() - 1, -1, -1):
		if h >= ROWS[i].height:
			return ROWS[i]
	return ROWS[0]
