extends SceneTree
# smoke: timeout=360s

# The dam's canyon walls (park_dam.json canyon_wall_*, mesa_rim ground rows, unit 10 "park edge"). On 0e2bc2f0 the ground
# ran flat to the play square's edge and a ball held outward was snapped 39 m back to the play rect at +-799 m
# (flow.gd _rescue_if_fallen) with nothing to read; four rolls, one or two snaps each. The walls stand inside the square:
# a 32 m mesa stamp whose face rises over 9.6 m from its foot, then a flat top out to the edge, which the apron rim carries
# on. Anchor fields stop 12 m short of each foot, so no post stands on a face.
#
# The real Game on the park table (stage 1, park_dam, calm, no Warden), the real ball and its scripted stick, set in the
# camera's frame each tick as a person's keys are. Two opposite corners (north-east, south-west) carry all four walls,
# and a corner, two faces meeting, is where a ball could wedge. Each starts at a rest LEAD_M inside both feet and runs:
#   press   the stick held diagonally into the corner for PRESS_S: the ball reaches both faces (a control that the walls
#           are really there) and is held: its centre never gets HOLD_M past a foot and it is never snapped back.
#   escape  from where press left it, straight back and along each wall (away from the other) for ESCAPE_S: the ball
#           leaves by LEAVE_M at least, so the corner holds no wedge.
#   launch  from the rest, the ball sent square at each of the two walls at LAUNCH_MPS, past a cracked build's top speed:
#           SETTLE_S later it rolls on the basin floor inside the feet, never snapped back.
# Every wall's crest stands at least RISE_MIN_M over its foot along its length (read from the ground, no play). The
# 25 Oct fin-foot spot (98, 103, 137) is park_dam_fin_foot_probe_test's, which stays green. Each spot costs a far
# teleport (the cloud's 4 vCPU box runs this scene several times slower than real time), so the shots are short and few.
# PLANT --plant-walls-in -> [south-west: the ball reaches the west face (control)], every wall 4 m nearer than its foot says
# PLANT --plant-walls-out -> [every wall's crest stands at least 25 m over its foot], every wall 4 m further out

const Game := preload("res://src/game.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The walls' feet and crests (the face rises 0.3 x 32 m from the foot), from the rows in park_dam.json.
const FOOT := {"east": 255.0, "west": -230.0, "north": -480.0, "south": 715.0}
# North of z 150 the west wall stands nearer (canyon_wall_west), with two blind cuts let into it (slot_cut_north and
# slot_cut_south): each span is [from z, to z, foot x], and FOOT.west holds south of them all. A cut's back wall is one
# 2 m cell wide, so its foot is the last grid column on the cut's floor.
const WEST_SPANS := [[-214.0, -178.0, -106.0], [-38.0, -2.0, -106.0], [-510.0, 150.0, -50.0]]
const RISE_M := 9.6
const RISE_MIN_M := 25.0
# How far past a foot a held ball's centre may reach: it rests in the crease within its radius (0.03 to 0.52 m in the
# first runs). On the base, with no wall, the press carries it 3.6 m past in the north-east (the base fails 8 of 28).
const HOLD_M := 2.0
const CORNERS := [["north", "east"], ["south", "west"]]
const LEAD_M := 12.0
const PRESS_S := 2.0
const ESCAPE_S := 1.5
const LEAVE_M := 8.0
const LAUNCH_MPS := 45.0
const SETTLE_S := 4.5
# The bake fills the one cell where two walls meet (park_bake.gd close_slits), so a wall's foot is the
# lower of the ground at the foot line and a cell inside it, and a ball pressed into the corner stands off each foot
# line by up to its radius and that cell.
const CELL_M := 2.0
const FACE_SLACK_M := Tuning.RADIUS + CELL_M
const SNAP_M := 8.0
const FLOOR_SLACK_M := 3.0
# The play rect stands within this of every foot, so a rescue lands at the wall and no ground runs on past it (the south
# edge stood at z 700, 65 m short of the foot, until the w20 line-rider fix).
const RECT_GAP_M := 10.0

const PLANT_M := 4.0

var t := T.new("park_dam_rim_roll_test")
var feet := FOOT.duplicate()
var game
var source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shift := PLANT_M * (int(T.plant_active("--plant-walls-in")) - int(T.plant_active("--plant-walls-out")))
	for side: String in feet:
		feet[side] += shift * signf(feet[side])
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var terrain = game.ctx.terrain
	t.eq("real Game plays the dam on the park table", terrain.map().title, "park_dam")
	var rect: Rect2 = terrain.map().play_rect
	var edges := {"east": rect.end.x, "west": rect.position.x, "north": rect.position.y, "south": rect.end.y}
	for side: String in FOOT:
		t.check("the play rect meets the %s wall's foot" % side, absf(float(edges[side]) - float(FOOT[side])) <= RECT_GAP_M,
				"rect %.0f, foot %.0f" % [edges[side], FOOT[side]])
	var low := INF
	var low_at := ""
	for side: String in FOOT:
		for s in range(-740, 741, 20):
			var foot := _point([side], s, 0.0)
			var crest := _point([side], s, -RISE_M)
			if side == "west":
				# The nearer wall ends with the play rect; no ground north of it can be reached.
				if s < rect.position.y:
					continue
				foot.x = _west_foot(s)
				crest.x = foot.x - RISE_M
			var out := _outward(side)
			var floor_at := foot - Vector2(out.x, out.z) * CELL_M
			var rise: float = terrain.height(crest.x, crest.y) - minf(terrain.height(foot.x, foot.y), terrain.height(floor_at.x, floor_at.y))
			if rise < low:
				low = rise
				low_at = "%s %d" % [side, s]
	t.check("every wall's crest stands at least %.0f m over its foot" % RISE_MIN_M, low >= RISE_MIN_M, "lowest %.1f m at %s" % [low, low_at])
	var rolled := await _drop(false)
	var slung := await _drop(true)
	t.check("the overhead line rewards the faster route", slung > 1.5 * rolled, "roll %.1f m/s, sling %.1f m/s" % [rolled, slung])
	await _tailwater(false)
	await _tailwater(true)
	for point in [Vector2(22, 436), Vector2(-55, 445), Vector2(36, 508), Vector2(-54, 537),
			Vector2(50, 540), Vector2(52, 580), Vector2(-50, 581)]:
		var shelf := Vector3(point.x, terrain.height(point.x, point.y) + Tuning.RADIUS + 0.1, point.y)
		var downhill := Vector3.LEFT if point.x > 0 else Vector3.RIGHT
		var bank := await _shot(shelf, downhill, 1.6, downhill * 14.0)
		t.check("the shoulder at %s rolls down into the wash" % point,
				(bank.end - shelf).dot(downhill) > 14.0 and bank.snaps == 0, str(bank))
	for corner: Array in CORNERS:
		await _corner(corner)
	_check_gate_slots()
	game.free()
	quit(t.verdict())


# Bonus gates widen the landing beyond the beacon line.
func _check_gate_slots() -> void:
	var terrain = game.ctx.terrain
	var map = terrain.map()
	var centre: Vector2 = map.gate_slots[1].at
	var parts := ["impact_driver", "riveted_shell", "boost_coil", "rivet_plating", "hot_rivets", "arc_coil"]
	for count in range(2, parts.size() + 1):
		var offers: Array = game.build.gates.open(parts.slice(0, count), Vector3(0, 0, 500), Vector3.BACK)
		t.check("%d gates fit the dam row" % count, offers.size() == count and offers.all(
				func(offer): return is_equal_approx(offer.at.z, centre.y)))
		game.build.gates.close()


# Follow the bend at the west support, then take the inside line with a hop under the crown.
func _tailwater(hop: bool) -> void:
	var terrain = game.ctx.terrain
	var player = game.player
	var x := -8.0 if hop else -30.0
	var heading := Vector3.BACK if hop else Vector3(0.60, 0.0, 1.0).normalized()
	var start := Vector3(x, terrain.height(x, 448) + Tuning.RADIUS + 0.1, 448)
	player.reset_to(start, heading * 22.0)
	var jumped := false
	var clearance := 0.0
	var threw_spray := false
	var clear_of_water := false
	var dust := game.find_child("Fx_roll_dust_0", true, false) as GPUParticles3D
	var contact := game.find_child("RollContact", true, false) as MeshInstance3D
	var slowest := INF
	var end := start
	for tick in 3 * Engine.physics_ticks_per_second:
		_steer(heading)
		if hop and not jumped and end.z >= 458.0:
			source.press["jump_pressed"] = true
			jumped = true
		await physics_frame
		end = player.shown_position()
		slowest = minf(slowest, player.state.velocity.dot(heading))
		if WorldFx.on_water() and WorldFx.current.wake.any(func(p): return p.emitting):
			threw_spray = threw_spray or (dust != null and not dust.visible and contact != null and contact.visible)
		if not WorldFx.on_water() and end.y - terrain.height(end.x, end.z) > Tuning.RADIUS + 2.0:
			clear_of_water = true
		if end.z >= 463.0 and end.z <= 473.0:
			clearance = maxf(clearance, end.y - terrain.height(end.x, end.z) - Tuning.RADIUS)
		if end.z >= 481.0:
			break
	source.hold = {}
	t.check("crossing the tailwater keeps forward speed, hop %s" % hop, end.z >= 481.0 and slowest > 8.0,
			"end %s, slowest %.2f m/s" % [end, slowest])
	if hop:
		t.check("the ball rises clear of the water under the crown", jumped and clearance > 2.5 and clear_of_water, str(clearance))
	else:
		t.check("spray replaces dry dust and the contact shadow follows", threw_spray)


func _drop(hook: bool) -> float:
	var terrain = game.ctx.terrain
	var heading: Vector3 = terrain.entry_heading(1)
	var start: Vector3 = terrain.spawn_point(1) + Vector3.UP * game.flow.ENTRY_LIFT
	var speed: float = game.tuning.f("cruise") * game.flow.FIRST_DROP_SPEED
	var player = game.player
	player.reset_to(start, heading * speed)
	game.camera.snap(heading)
	await physics_frame
	source.hold = {"move": Vector2.DOWN}
	var hz := Engine.physics_ticks_per_second
	var exit_speed := 0.0
	var caught := false
	var height := 0.0
	var distance := 0.0
	var cue_at := -1.0
	var dropped := false
	for i in 5 * hz:
		var at: Vector3 = player.shown_position()
		distance = (at - start).dot(heading)
		if hook and i == ceili(0.22 * hz):
			source.press = {"harpoon_pressed": true}
			source.hold["harpoon_held"] = true
		if hook and player.kit.hooked:
			caught = true
			if "LET GO" in game.hud.key_glyphs.drawn_words():
				if cue_at < 0.0:
					cue_at = distance
			elif cue_at >= 0.0:
				dropped = true
			source.hold["winch_held"] = distance > 10.0
			if distance >= 42.0:
				source.press = {"harpoon_released": true}
				source.hold = {"move": Vector2.DOWN}
		if distance >= 40.0 and exit_speed == 0.0:
			exit_speed = player.state.velocity.dot(heading)
		if distance >= 47.0:
			height = maxf(height, at.y - terrain.height(at.x, at.z))
		if distance >= 62.0:
			break
		await physics_frame
	source.hold = {}
	if hook:
		t.check("the release cue waits for the swing and stays visible under the hook",
			cue_at > 10.0 and cue_at < 40.0 and not dropped, "first seen at %.1f m, lost %s" % [cue_at, dropped])
		t.check("the starting view catches a line and releases into open air", caught and not player.kit.hooked and height > 3.0, str(height))
	t.check("driving through the intake clears both piers, hook %s" % hook, distance >= 62.0 and exit_speed >= speed, str(distance))
	return exit_speed


func _corner(sides: Array) -> void:
	var terrain = game.ctx.terrain
	var name := "%s-%s" % sides
	var start := _point(sides, 0.0, LEAD_M)
	var rest := Vector3(start.x, terrain.height(start.x, start.y) + Tuning.RADIUS + 0.2, start.y)
	var out := (_outward(sides[0]) + _outward(sides[1])).normalized()
	var press := await _shot(rest, out, PRESS_S)
	print("  %s press: end=%s outmost=%.2f snaps=%d" % [name, press["end"], press["outmost"], press["snaps"]])
	for side: String in sides:
		t.check("%s: the ball reaches the %s face (control)" % [name, side], _beyond(side, press["end"]) > -FACE_SLACK_M, "end %s" % press["end"])
	t.check("%s: the walls hold it at their feet" % name, press["outmost"] < HOLD_M, "outmost %.2f m past a foot" % press["outmost"])
	t.check("%s: no snap back" % name, press["snaps"] == 0, "%d snaps" % press["snaps"])
	var aways := {"back": -out}
	for side: String in sides:
		aways["along %s" % side] = -_outward(sides[1] if side == sides[0] else sides[0])
	for away: String in aways:
		var shot := await _shot(press["end"], aways[away], ESCAPE_S)
		print("  %s escape %s: moved=%.1f m" % [name, away, shot["moved"]])
		t.check("%s: escapes %s" % [name, away], shot["moved"] >= LEAVE_M, "moved %.1f m in %.1f s" % [shot["moved"], ESCAPE_S])
	for side: String in sides:
		var launch := await _shot(rest, Vector3.ZERO, SETTLE_S, _outward(side) * LAUNCH_MPS)
		var end: Vector3 = launch["end"]
		var floor_y: float = terrain.height(end.x, end.z)
		print("  %s launch at %s: end=%s climbed=%.2f snaps=%d" % [name, side, end, launch["outmost"], launch["snaps"]])
		t.check("%s: a ball launched at the %s wall ends inside the feet" % [name, side], not _past(sides, end, 0.0), "end %s" % end)
		t.check("%s: a ball launched at the %s wall is never snapped back" % [name, side], launch["snaps"] == 0, "%d snaps" % launch["snaps"])
		t.check("%s: a ball launched at the %s wall ends on the basin floor" % [name, side], end.y - floor_y < Tuning.RADIUS + FLOOR_SLACK_M,
				"%.1f m over the ground" % (end.y - floor_y))


func _west_foot(z: float) -> float:
	for span: Array in WEST_SPANS:
		if z >= span[0] and z <= span[1]:
			return span[2]
	return feet["west"]


# A point `inset` metres inside the feet of `sides` (negative: past the foot, toward the edge), `s` along the first side.
func _point(sides: Array, s: float, inset: float) -> Vector2:
	var p := Vector2.ZERO
	for side: String in ["east", "west", "north", "south"]:
		if not sides.has(side):
			continue
		var foot: float = feet[side] - signf(feet[side]) * inset
		if side == "east" or side == "west":
			p.x = foot
		else:
			p.y = foot
	if sides.size() == 1:
		if sides[0] == "east" or sides[0] == "west":
			p.y = s
		else:
			p.x = s
	return p


func _outward(side: String) -> Vector3:
	match side:
		"east": return Vector3.RIGHT
		"west": return Vector3.LEFT
		"north": return Vector3.FORWARD
	return Vector3.BACK


# Whether `at` lies past (outward of) any of `sides`' feet by more than `slack` metres.
func _past(sides: Array, at: Vector3, slack: float) -> bool:
	for side: String in sides:
		if _beyond(side, at) > slack:
			return true
	return false


func _beyond(side: String, at: Vector3) -> float:
	var foot: float = feet[side]
	var c := at.x if side == "east" or side == "west" else at.z
	return (c - foot) * signf(foot)


func _steer(want: Vector3) -> void:
	var yaw: float = game.camera.yaw
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	source.hold = {"move": Vector2(want.dot(right), want.dot(forward)).normalized()}


func _shot(from: Vector3, want: Vector3, secs: float, velocity := Vector3.ZERO) -> Dictionary:
	var player = game.player
	var sides := ["east", "west", "north", "south"]
	player.reset_to(from, velocity)
	source.hold = {}
	await physics_frame
	var prev: Vector3 = player.ball_position()
	var outmost := -INF
	var snaps := 0
	for tick in int(secs * Engine.physics_ticks_per_second):
		if want != Vector3.ZERO:
			_steer(want)
		await physics_frame
		var b: Vector3 = player.ball_position()
		if Vector2(b.x - prev.x, b.z - prev.z).length() > SNAP_M:
			snaps += 1
		for side: String in sides:
			outmost = maxf(outmost, _beyond(side, b))
		prev = b
	source.hold = {}
	return {"end": prev, "moved": Vector2(prev.x - from.x, prev.z - from.z).length(), "outmost": outmost, "snaps": snaps}
