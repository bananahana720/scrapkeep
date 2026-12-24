extends RefCounted

# What each part DOES, cut in wood: the ball, the machines and the ground of a park, nothing else. A scene is a line
# of marks on a field 200 wide and 104 high, floor at 96. Later marks lie over earlier ones.
#   B ball x y                     M machine x y [size] [tilt]     W wall x            P pole x top
#   Z spark from to                L lance from to width           S hit x y size      O shock ring x y r
#   V speed x y angle              H hook from to                  A path from to bend D shot x y angle
#   K shield x y                   C charge x y sign               T turret x angle    R refill x y r sign
#   Q turning x y r                F fire x y                      X skid x y length   Y beam x y, far corners
#   N lane x y length              E lane arrow x y                G crate x top       U broken ground x y r
# Signs: z spark, c dash, j jump, p shield, o hit.

const FIELD := Vector2(200.0, 104.0)
const FLOOR := 96.0
const RIM := 2.2

const SCENES := {
	"long_barrel": "B 22 78; A 42 70 146 70 -24; S 152 66 9; M 172 76",
	"focus_lens": "B 22 78; D 56 74 0; D 84 74 0; D 112 74 0; D 140 74 0; S 158 72 9; M 176 76",
	"loose_trigger": "B 22 78; D 52 66 0; D 72 78 0; D 88 64 0; D 106 76 0; D 124 66 0; D 142 78 0; M 174 76",
	"slag_rounds": "B 24 78; L 46 76 104 76 7; S 122 74 22; M 160 66 1 24; V 134 80 0",
	"cross_split": "B 22 56; D 54 56 0; S 104 56 11; D 128 32 -45; D 128 80 45; D 80 32 -135; D 80 80 135",
	"chain_arc": "B 26 78; Z 44 72 88 58; S 92 56 9; M 100 76; Z 112 58 152 58; S 156 56 9; M 164 76",
	"spiral_wave": "B 24 66; Q 92 58 24; D 92 34 0; D 92 82 180; Q 154 58 24; D 154 34 0; D 154 82 180",
	"rivet_plating": "B 82 78; K 112 64; S 126 60 9; D 160 60 180; D 184 72 180",
	"magnet_spool": "B 100 58; O 100 58 32; S 24 84 9; S 176 84 9; A 36 76 70 66 -14; A 164 76 130 66 -14",
	"cogs": "B 34 78; V 10 78 0; P 88 14; P 176 14; K 132 44; A 54 72 112 56 -8",
	"core": "B 34 78; C 104 60 z; S 150 34 13; S 176 58 8; S 152 78 8",
	"s_static_flutter": "B 24 78; M 84 76; M 130 76; M 176 76; Z 38 66 76 50; Z 92 48 122 48; Z 138 48 168 48; S 84 50 9; S 130 50 9; S 176 50 9",
	"s_rail_lance": "M 82 76; M 124 76; M 166 76; B 24 76; L 42 74 200 74 7; S 60 74 11",
	"s_cannonball": "W 16; A 30 60 74 26 -14; B 86 32; Z 98 42 134 58; Z 90 48 104 62; M 146 76; M 108 78 0.8; S 30 60 10",
	"s_beachhead": "W 184; B 28 60; H 44 58 172 40; S 172 40 10",
	"s_coil_hook": "P 60 20; H 60 22 24 74; A 28 80 128 40 26; B 146 36; V 122 46 -20",
	"s_live_wire": "B 84 40; V 62 62 -45; R 152 48 26 z; A 20 92 66 50 -8",
	"s_arc_nest": "W 16; B 40 44; Z 54 44 98 58; Z 122 56 156 56; M 110 76; M 170 76; S 110 52 8; S 170 52 8",
	"s_bulwark": "W 16; B 42 56; K 68 56; D 124 40 180; D 124 58 180; D 124 74 180; S 82 48 9; S 82 68 9; M 168 74",
	"s_hook_charge": "W 184; B 70 58; H 88 52 172 36; O 70 58 34; M 24 76 0.9; Z 52 62 36 66",
	"s_pendulum": "B 100 74; V 100 40 -90; O 100 80 44; M 34 70 1 -24; M 166 70 1 24; Z 82 78 52 68; Z 118 78 148 68",
	"s_echo_gauge": "C 58 50 z; C 116 50 z; B 172 74",
	"s_face_runner": "W 16; S 28 74 9; A 32 72 84 36 -10; B 96 34; J 96 60; A 112 28 166 14 -12",
	"s_twin_prongs": "B 26 60; Z 44 50 142 40; Z 44 68 142 66; M 164 58; S 146 40 8; S 146 66 8",
	"s_overwatch": "W 16; B 42 54; R 116 50 32 z; T 172 0",
	"s_rope_anchor": "W 184; B 100 50; H 116 48 172 48; V 74 50 0; P 156 64",
	"s_siege_plate": "W 100; B 122 50; O 118 50 42; M 176 76 1 18; M 62 74 1 -20; M 28 60 0.8 -40",
	"s_anchor_storm": "P 100 34; H 100 38 58 70; B 48 76; O 100 38 28; O 100 38 46; M 166 76; Z 116 46 150 62",
	"s_winch_ram": "W 188; H 104 60 178 52; B 92 64; V 66 66 0; M 124 60 1 24; S 110 60 13; M 148 40 0.8 50",
	"s_crater": "B 100 66; V 100 36 -90; U 100 92 60; M 28 48 0.9 -40; M 172 48 0.9 40; Z 82 70 48 54; Z 118 70 152 54",
	"s_bounce_battery": "A 14 40 58 88 10; A 62 88 108 50 -14; B 118 42; S 60 88 9; R 170 46 22 z",
	"s_chain_reaction": "B 24 76; O 24 76 26; Z 42 68 74 56; M 84 76; Z 96 54 122 54; M 130 76; Z 142 54 168 54; M 178 76",
	"s_twin_discharge": "B 100 66; O 100 66 28; O 100 66 48; M 26 76; M 174 76; Z 80 66 44 66; Z 120 66 156 66",
	"s_octave_kick": "W 16; W 190; A 30 74 96 34 -10; V 88 44 -28; B 112 30; Z 172 24 172 80; S 172 52 11",
	"s_pole_vault": "M 72 72 1.25; A 74 48 126 18 -10; S 74 48 9; B 142 22; V 118 36 -35",
	"s_storm_caster": "B 22 60; Z 38 56 66 52; M 78 76; Z 88 54 112 54; M 122 76; Z 132 54 156 54; M 168 76; S 78 52 8; S 122 52 8; S 168 52 8",
	"s_air_turret": "B 48 34; A 12 90 36 48 -6; D 78 44 22; D 100 53 22; D 122 62 22; M 156 76; S 140 68 9",
	"s_auto_gauge": "W 16; B 42 54; O 42 54 32; Z 74 54 116 60; M 132 76; R 178 40 18 z",
	"s_turret_fan": "T 34 0; D 70 42 -20; D 96 32 -20; D 72 56 0; D 100 56 0; D 70 70 20; D 96 80 20; M 170 58",
	"s_pylon_relay": "W 188; P 168 56; B 98 56; H 114 54 174 54; V 72 56 0; V 48 56 0",
	"s_sentry_post": "P 34 44; T 56 0; D 88 58 0; D 108 58 0; B 160 40; A 60 34 142 30 -14; M 134 80 0.7",
	"s_fortress": "W 16; B 40 54; O 40 54 30; O 40 54 50; M 128 74 1 14; M 172 76",
	"s_breach_plate": "W 16; B 40 60; S 62 60 16; M 102 50 1 28; M 150 32 1 55; V 78 58 -15; V 124 42 -20",
	"r_gunline": "B 24 60; L 42 52 150 52 5; L 42 68 150 68 5; M 168 60; S 150 52 8; S 150 68 8",
	"r_juggernaut": "B 74 74; V 46 74 0; O 74 74 34; M 128 64 1 26; M 170 48 0.9 48; S 100 66 13",
	"r_tracer": "B 22 62; D 46 60 0; D 66 60 0; M 98 72; F 98 44; A 104 40 146 40 -16; M 156 72; F 156 44",
	"r_run_gun": "B 84 72; V 58 72 0; D 114 62 0; D 134 62 0; M 170 74; S 40 84 7; S 24 78 5; S 12 86 6",
	"r_ram_fins": "M 48 72 1 -22; M 128 72 1 22; B 88 72; V 62 48 0; V 62 90 0; V 118 48 0; A 100 72 194 72 0",
	"r_second_wind": "C 48 50 c; C 104 50 c; B 166 74; V 140 74 0",
	"r_crossfire": "B 24 58; L 42 50 152 18 5; L 42 58 152 58 5; L 42 66 152 90 5; M 172 24 0.8; M 172 58 0.8; M 172 92 0.8",
	"r_magnet_blast": "B 100 62; O 100 62 26; M 28 70 1 14; M 172 70 1 -14; A 46 52 76 56 -6; A 154 52 124 56 -6",
	"r_skid_gunner": "B 64 74; X 14 88 52; D 94 58 0; D 112 66 0; D 130 58 0; D 148 66 0; M 176 74",
	"r_hip_fire": "B 72 72; V 44 72 0; O 72 72 40; M 134 68 1 18; M 172 62 1 30; S 104 66 12",
	"r_bulldozer": "A 14 14 52 74 8; X 48 88 96; B 116 74; S 134 74 12; M 156 62 1 24; M 180 40 0.8 50",
	"r_shrug": "B 58 62; D 14 62 0; S 38 62 12; R 140 52 30 o",
	"r_slipstream": "X 14 88 60; B 74 74; R 146 52 30 c",
	"r_afterburner": "B 60 72; V 32 72 0; R 146 52 30 j",
	"r_rotary": "B 24 58; Q 74 58 22; D 110 40 0; D 134 40 0; D 120 58 0; D 144 58 0; D 110 76 0; D 134 76 0; M 176 60",
	"r_saturation": "B 20 58; Y 38 58 176 10 176 100; M 160 34 0.8; M 160 62 0.8; M 160 90 0.8",
	"r_vortex": "B 100 60; Q 100 60 32; M 34 74 0.9 20; A 48 58 70 58 0; A 132 50 166 26 -4; M 178 30 0.9 40",
	"r_point_blank": "B 60 66; O 60 66 26; S 88 64 20; M 112 64 1.1 16",
	"r_skid_volley": "X 10 88 50; B 60 74; D 92 48 -10; D 116 44 -10; D 92 60 -4; D 116 58 -4; D 92 72 0; D 116 72 0; M 170 62",
	"r_rampage": "M 34 80 0.9 90; S 62 66 12; B 96 74; R 160 50 26 c",
	"r_blast_off": "B 52 66; O 52 66 28; R 142 52 30 c",
	"r_unstoppable": "B 96 66; V 66 66 0; H 40 20 84 52; H 156 14 112 50; S 84 48 8; S 112 46 8",
	"r_demolisher": "X 10 88 60; B 70 74; S 92 72 16; M 128 48 1 40; M 172 24 0.9 70; V 106 62 -30",
	"r_crush_chain": "M 40 86 0.8 90; M 78 86 0.8 90; B 112 74; A 128 72 194 72 0; V 88 66 0",
	"r_iron_will": "B 46 62; D 10 62 0; S 26 62 12; D 80 50 0; D 98 62 0; D 116 50 0; D 134 62 0; M 172 72",
	"r_push_back": "B 46 62; D 104 40 180; S 68 50 10; O 46 62 34; M 156 58 1 30; V 118 66 0",
	"r_perpetual": "Q 100 56 38; B 138 56; V 60 90 0; V 120 90 0",
	"r_nitro": "B 128 70; S 98 72 18; V 70 72 0; V 44 72 0; A 146 68 194 68 0",
	"r_skyline": "A 14 86 58 30 -10; B 76 26; A 92 26 190 56 -10; V 48 22 0; M 120 80 0.8",
	"r_hammer_drop": "X 14 88 70; B 100 70; O 100 70 30; O 100 70 50; S 134 60 14; M 168 56 1 34",
	"r_fan_hammer": "B 22 58; D 48 40 -14; D 68 34 -14; D 50 50 -6; D 72 47 -6; D 50 64 4; D 72 66 4; D 48 76 12; D 68 82 12; M 114 60 0.9; M 148 40 0.9; M 176 76 0.9",
	"r_big_iron": "M 94 74 1 10; M 140 72 1 16; B 24 66; G 180 66; L 46 66 178 66 9; S 60 66 14",
	"c_quick_lane": "N 14 58 150; E 60 58; E 88 58; E 116 58; M 174 60",
	"c_brace_kick": "K 44 58; R 134 52 32 c",
	"c_lane_fever": "M 34 82 0.9 90; S 66 66 11; N 86 58 104; E 112 58; E 140 58; E 166 58",
	"c_spare_kick": "C 50 50 c; C 108 50 c; B 168 74",
	"c_spare_plate": "K 52 58; K 92 58; B 156 72",
	"c_rush_shock": "A 20 16 88 66 14; B 100 72; O 100 80 44; M 32 72 1 -18; M 170 68 1 24",
	"c_kick_shot": "B 96 62; V 124 62 180; D 66 60 180; D 46 60 180; M 18 66 0.8; A 112 40 178 40 -10",
	"c_plate_fever": "K 34 58; N 62 58 130; E 92 58; E 120 58; E 148 58; M 178 60 0.8",
	"c_split_wave": "B 128 64; A 144 60 190 60 0; O 72 66 26; O 72 66 42; M 20 72 0.9 -20",
	"c_kick_hop": "B 58 62; V 32 72 -20; R 142 52 30 j",
	"c_plate_hop": "K 46 58; R 136 52 32 j",
	"c_plate_shock": "B 48 66; K 74 60; O 74 60 36; M 138 66 1 22; M 176 56 0.9 40",
	"c_rush_refill": "A 14 14 54 62 10; B 64 74; S 64 92 10; R 144 50 32 p",
	"c_rush_kick": "A 14 14 54 62 10; B 64 74; S 64 92 10; R 144 50 32 c",
	"c_forked_shot": "B 22 58; D 46 58 0; S 72 58 9; L 78 54 144 26 5; L 78 62 144 88 5; M 164 26 0.9; M 164 86 0.9",
	"c_relay_shot": "B 22 62; L 40 60 84 60 5; M 98 70; S 98 46 9; A 106 42 146 42 -16; M 158 70; S 156 46 9",
	"c_lane_tempo": "N 8 34 186; N 8 80 186; E 60 34; E 96 34; E 132 34; E 60 80; E 96 80; E 132 80",
	"c_quick_plate": "K 40 58; K 76 58; R 146 52 32 p",
	"c_long_kick": "C 34 50 c; C 78 50 c; C 122 50 c; Q 174 50 18",
	"c_wave_shot": "B 110 62; V 138 62 180; D 78 46 180; D 54 46 180; D 78 74 180; D 54 74 180; M 20 62",
	"c_endless_kick": "C 34 50 c; C 78 50 c; C 122 50 c; B 174 74",
	"c_kill_kick": "M 38 82 0.9 90; S 70 66 12; R 142 52 32 c",
	"c_plate_volley": "B 26 60; K 54 58; D 88 44 0; D 116 44 0; D 88 72 0; D 116 72 0; M 168 60",
	"c_quick_brace": "K 28 58; K 60 58; K 92 58; R 156 52 26 p",
	"c_third_plate": "K 36 58; K 76 58; K 116 58; B 170 72",
	"c_brace_break": "B 48 60; H 14 14 36 46; S 34 44 12; R 142 52 32 p",
	"c_rush_volley": "A 10 12 44 60 10; B 54 74; D 88 52 -8; D 116 48 -8; D 88 70 0; D 116 70 0; M 168 62",
	"c_rush_fever": "A 10 12 40 60 10; B 50 74; N 74 58 118; E 102 58; E 130 58; E 158 58",
	"c_rush_hop": "A 14 14 54 62 10; B 64 74; S 64 92 10; R 144 50 32 j",
	"c_unbowed": "B 48 60; H 14 14 36 46; S 34 44 12; R 142 52 32 c",
	"c_snap_battery": "N 10 26 140; N 10 58 140; N 10 88 140; E 70 26; E 90 58; E 60 88; M 176 26 0.7; M 176 58 0.7; M 176 88 0.7",
	"c_siege_rail": "G 170 60; M 74 70; M 112 70; B 20 64; L 40 62 198 62 10; S 146 62 17",
	"turn_s_standing": "P 82 34; P 128 48; P 172 60; B 26 78; H 34 66 80 36; S 82 34 8",
	"turn_s_pass": "W 100; S 88 62 10; A 20 84 84 62 -8; B 146 30; A 112 56 134 38 -4; V 164 24 160",
	"turn_s_fence": "P 44 22; P 156 22; Z 48 30 152 30; M 100 74; Z 100 36 100 54; S 100 54 10",
	"turn_s_drum": "V 24 64 0; B 70 66; S 104 58 24; M 142 46 1.05 34; Z 118 44 172 14; Z 118 78 176 84",
	"turn_s_ride": "P 24 72; P 156 26; L 24 72 156 26 5; B 96 28; V 66 40 -20; A 160 18 194 10 -4",
	"turn_s_home": "B 100 70; P 26 34; P 174 34; P 66 20; Z 30 38 86 64; Z 170 38 114 64; Z 68 24 94 52; U 100 92 44",
	"turn_s_yard": "P 36 38; P 72 38; P 164 38; H 128 70 162 40; B 118 76; S 164 38 8",
	"turn_s_storm": "M 60 70 1 -20; M 146 68 1 26; B 104 60; V 70 34 0; V 70 84 0; Z 122 48 184 36; Z 122 74 184 84",
	"turn_r_through": "M 54 70 1 -20; M 146 70 1 26; B 100 66; V 64 40 0; V 64 92 0; A 116 66 194 66 0",
	"turn_r_trigger": "B 52 72; V 24 72 0; L 70 62 146 62 6; M 166 70; S 148 62 11; A 70 88 138 88 0",
	"turn_c_kick": "D 40 60 180; D 20 60 180; S 62 60 13; B 88 60; A 106 60 188 60 0; V 120 36 0",
	"turn_c_load": "B 24 62; Y 42 62 196 14 196 100; M 116 66; M 164 64 1.1",
}


static func has(id: String) -> bool:
	return SCENES.has(id)


static func draw(canvas: CanvasItem, box: Rect2, id: String, paper: Color, ink: Color) -> void:
	var s := minf(box.size.x / FIELD.x, box.size.y / FIELD.y)
	var pen := Pen.new()
	pen.canvas = canvas
	pen.base = Transform2D(0.0, Vector2.ONE * s, 0.0, box.get_center() - FIELD * s * 0.5)
	pen.paper = paper
	pen.ink = ink
	pen.stroke([Vector2(0.0, FLOOR), Vector2(FIELD.x, FLOOR)], 2.6)
	for mark in String(SCENES[id]).split("; "):
		var words := mark.split(" ")
		pen.mark(words[0], Array(words.slice(1)))


class Pen:
	var canvas: CanvasItem
	var base := Transform2D.IDENTITY
	var paper := Color.WHITE
	var ink := Color.BLACK

	func stroke(points: Array, width: float, tone := paper) -> void:
		canvas.draw_polyline(base * PackedVector2Array(points), tone, width * base.x.x, true)

	func cut(points: Array, tone := paper, rim := RIM) -> void:
		var out := base * PackedVector2Array(points)
		canvas.draw_colored_polygon(out, tone)
		out.append(out[0])
		canvas.draw_polyline(out, ink, rim * base.x.x, true)

	func disc(at: Vector2, r: float, tone := paper) -> void:
		canvas.draw_circle(base * at, r * base.x.x, tone, true, -1.0, true)

	static func put(points: Array, at: Vector2, size := 1.0, angle := 0.0) -> Array:
		var to := Transform2D(deg_to_rad(angle), Vector2.ONE * size, 0.0, at)
		return points.map(func(p: Vector2) -> Vector2: return to * p)

	static func bow(at: Vector2, r: float, from: float, to: float, steps := 20) -> Array:
		return range(steps + 1).map(func(i: int) -> Vector2: return at + Vector2.from_angle(deg_to_rad(lerpf(from, to, float(i) / steps))) * r)

	func tip(at: Vector2, angle: float, size := 1.0) -> void:
		cut(put([Vector2(10, 0), Vector2(-4, -8), Vector2(-4, 8)], at, size, angle))

	func burst(at: Vector2, r: float) -> void:
		var points := []
		for i in 16:
			var reach := 0.42 if i % 2 == 1 else (1.0 if i % 4 == 2 else 0.78)
			points.append(at + Vector2.from_angle(deg_to_rad(i * 22.5 + 10.0)) * r * reach)
		cut(points)

	func sign_of(kind: String, at: Vector2, size: float) -> void:
		match kind:
			"z":
				cut(put([Vector2(3, -12), Vector2(-8, 3), Vector2(-1, 3), Vector2(-4, 12), Vector2(8, -3), Vector2(1, -3)], at, size))
			"c":
				for d: float in [-6.0, 4.0]:
					cut(put([Vector2(d - 4, -10), Vector2(d + 2, -10), Vector2(d + 9, 0), Vector2(d + 2, 10), Vector2(d - 4, 10), Vector2(d + 3, 0)], at, size))
			"j":
				for d: float in [-5.0, 5.0]:
					cut(put([Vector2(-10, d + 4), Vector2(0, d - 6), Vector2(10, d + 4), Vector2(10, d + 9), Vector2(0, d - 1), Vector2(-10, d + 9)], at, size))
			"p":
				cut(put([Vector2(-5, -12), Vector2(3, -9), Vector2(5, 0), Vector2(3, 9), Vector2(-5, 12)], at, size * 1.1))
			"o":
				burst(at, 12.0 * size)

	func mark(kind: String, words: Array) -> void:
		var n: Array = words.map(func(w: String) -> float: return w.to_float())
		var at := Vector2(n[0], n[1] if n.size() > 1 else 0.0)
		match kind:
			"B":
				disc(at, 15.5, ink)
				disc(at, 14.0)
				disc(at, 8.4, ink)
				disc(at, 4.0)
			"M":
				_machine(at, n[2] if n.size() > 2 else 1.0, n[3] if n.size() > 3 else 0.0)
			"W":
				cut([Vector2(at.x - 9, -2), Vector2(at.x + 9, -2), Vector2(at.x + 9, FLOOR), Vector2(at.x - 9, FLOOR)])
				for i in 6:
					if i > 0:
						stroke([Vector2(at.x - 9, i * 16), Vector2(at.x + 9, i * 16)], 1.8, ink)
					var x := at.x + (3.0 if i % 2 == 1 else -3.0)
					stroke([Vector2(x, i * 16), Vector2(x, i * 16 + 16)], 1.8, ink)
			"P":
				cut([Vector2(at.x - 3.2, at.y), Vector2(at.x + 3.2, at.y), Vector2(at.x + 3.2, FLOOR), Vector2(at.x - 3.2, FLOOR)])
				cut([at + Vector2(-8, -6), at + Vector2(8, -6), at + Vector2(8, 4), at + Vector2(-8, 4)])
			"Z":
				_spark(at, Vector2(n[2], n[3]))
			"L":
				_lance(at, Vector2(n[2], n[3]), n[4])
			"S":
				burst(at, n[2])
			"O":
				for i in 8:
					stroke(bow(at, n[2], i * 45 + 6, i * 45 + 36, 6), 3.4)
			"V":
				for line: Array in [[-7.0, 8.0], [0.0, 12.0], [7.0, 8.0]]:
					stroke(put([Vector2(-line[1], line[0]), Vector2(line[1], line[0])], at, 1.0, n[2]), 3.0)
			"H":
				var end := Vector2(n[2], n[3])
				var claw := put(bow(Vector2(-2, -6), 6.0, 90, -110, 8), end, 1.2, rad_to_deg((end - at).angle()))
				for pass_of: Array in [[6.0, 7.0, ink], [3.0, 3.6, paper]]:
					stroke([at, end], pass_of[0], pass_of[2])
					stroke(claw, pass_of[1], pass_of[2])
			"A":
				_path(at, Vector2(n[2], n[3]), n[4])
			"D":
				cut(put([Vector2(-8, -3), Vector2(3, -3), Vector2(9, 0), Vector2(3, 3), Vector2(-8, 3)], at, 1.05, n[2]))
			"K":
				cut(put([Vector2(-7, -30), Vector2(3, -26), Vector2(8, 0), Vector2(3, 26), Vector2(-7, 30)], at))
				for y: float in [-18.0, 0.0, 18.0]:
					disc(at + Vector2(-2, y), 2.0, ink)
			"C":
				cut(put([Vector2(-17, -24), Vector2(17, -24), Vector2(17, 30), Vector2(-17, 30)], at))
				cut(put([Vector2(-7, -31), Vector2(7, -31), Vector2(7, -24), Vector2(-7, -24)], at))
				cut(put([Vector2(-12, -18), Vector2(12, -18), Vector2(12, 24), Vector2(-12, 24)], at), ink)
				sign_of(words[2], at + Vector2(0, 3), 1.0)
			"T":
				cut([Vector2(at.x - 13, FLOOR), Vector2(at.x - 7, 72), Vector2(at.x + 7, 72), Vector2(at.x + 13, FLOOR)])
				cut(put([Vector2(0, -5), Vector2(26, -4), Vector2(26, 4), Vector2(0, 5)], Vector2(at.x, 62), 1.0, n[1]))
				disc(Vector2(at.x, 62), 13.2, ink)
				disc(Vector2(at.x, 62), 11.4)
				disc(Vector2(at.x, 62), 4.0, ink)
			"R":
				var ring := bow(at, n[2], -60, 215)
				stroke(ring, 6.5)
				tip(ring[0], -150.0, 1.25)
				sign_of(words[3], at, n[2] / 19.0)
			"U":
				for side: float in [-1.0, 1.0]:
					cut([[-1.0, 3.0], [-0.8, -9.0], [-0.62, -1.0], [-0.4, -6.0], [-0.25, 3.0]].map(func(p: Array) -> Vector2: return at + Vector2(p[0] * side * n[2], p[1])))
			"Q":
				for from: float in [0.0, 180.0]:
					var turn := bow(at, n[2], from + 20, from + 155)
					stroke(turn, 5.0)
					tip(turn[-1], from + 245.0)
			"F":
				cut(put([Vector2(-9, 10), Vector2(-10, -1), Vector2(-5, 2), Vector2(-3, -13), Vector2(3, -2), Vector2(6, -8), Vector2(10, 2), Vector2(8, 10)], at))
			"X":
				for i in 3:
					stroke([at + Vector2(i * 9, i * 3.2), at + Vector2(n[2] - (2 - i) * 4, i * 3.2)], 2.6)
			"Y":
				cut([at + Vector2(0, -3), Vector2(n[2], n[3]), Vector2(n[4], n[5]), at + Vector2(0, 3)])
			"N":
				for y: float in [-11.0, 11.0]:
					stroke([at + Vector2(0, y), at + Vector2(n[2], y)], 3.0)
			"E":
				cut(put([Vector2(-6, -8), Vector2(1, -8), Vector2(9, 0), Vector2(1, 8), Vector2(-6, 8), Vector2(2, 0)], at))
			"G":
				cut([at + Vector2(-13, -30), at + Vector2(13, -30), Vector2(at.x + 13, FLOOR), Vector2(at.x - 13, FLOOR)])
				for line: Array in [[-13, -30, 13, 0], [13, -30, -13, 0], [-13, 0, 13, 0]]:
					stroke([at + Vector2(line[0], line[1]), at + Vector2(line[2], line[3])], 2.4, ink)

	func _machine(at: Vector2, size: float, tilt: float) -> void:
		for x: float in [-8.0, 8.0]:
			cut(put([Vector2(x - 5, 14), Vector2(x + 5, 14), Vector2(x + 5, 20), Vector2(x - 5, 20)], at, size, tilt))
		cut(put([Vector2(-15, 15)] + bow(Vector2(0, -4), 15.0, 180, 360, 12) + [Vector2(15, 15)], at, size, tilt))
		for x: float in [-6.0, 6.0]:
			cut(put([Vector2(x - 3.4, -5), Vector2(x + 3.4, -5), Vector2(x + 3.4, 3), Vector2(x - 3.4, 3)], at, size, tilt), ink)

	func _spark(from: Vector2, to: Vector2) -> void:
		var length := from.distance_to(to)
		var turns := maxi(2, roundi(length / 16.0))
		var points := [Vector2.ZERO]
		for i in turns:
			points.append(Vector2(length * (i + 0.5) / turns, 5.5 if i % 2 == 0 else -5.5))
		points.append(Vector2(length, 0.0))
		points = put(points, from, 1.0, rad_to_deg((to - from).angle()))
		stroke(points, 7.5, ink)
		stroke(points, 4.2)

	func _lance(from: Vector2, to: Vector2, w: float) -> void:
		var length := from.distance_to(to)
		var neck := length - w * 3.0
		cut(put([Vector2(0, -w * 0.6), Vector2(neck, -w * 0.5), Vector2(neck, -w * 1.25), Vector2(length, 0), Vector2(neck, w * 1.25), Vector2(neck, w * 0.5), Vector2(0, w * 0.6)],
			from, 1.0, rad_to_deg((to - from).angle())), paper, 3.0)

	func _path(from: Vector2, to: Vector2, bend: float) -> void:
		var middle := (from + to) * 0.5 + Vector2(0.0, bend * 1.6)
		var points := range(21).map(func(i: int) -> Vector2: return from.lerp(middle, i / 20.0).lerp(middle.lerp(to, i / 20.0), i / 20.0))
		for i in range(0, 18, 4):
			stroke(points.slice(i, i + 3), 3.4)
		tip(points[-1], rad_to_deg((points[-1] - points[-3]).angle()), 0.9)
