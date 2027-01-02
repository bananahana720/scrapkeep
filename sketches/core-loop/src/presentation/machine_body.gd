extends Node3D
# A crew machine: one skinned mesh with a bone for each rigid part, posed from what its enemy is
# doing. Built by tools/blender/machines. The enemy decides, this only shows it.

const FxLibrary := preload("res://src/presentation/fx_library.gd")
const EnemyGait := preload("res://src/presentation/enemy_gait.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const Spring := preload("res://src/core/spring.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const ContactHold := preload("res://src/core/contact_hold.gd")
const CrewLamp := preload("res://src/presentation/crew_lamp.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")

const MachineShadow := preload("res://src/core/machine_shadow.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const DIR := "res://assets/models/machines/"
const SHADOW := "_shadow.res"
const BUILT := ["chaser", "lobber", "hooker", "ramp_flipper", "mag_trapper", "dispatcher", "foreman", "drill_crew", "burrower", "lamp_swarm", "prop_crew", "pit_jaw", "tail_loader", "toller", "pourer", "powder_car", "line_cutter", "kite_drone", "anchor_crew", "gap_net", "ballast_heavy"]
const REST := "rest"
# Seconds to reach each pose from the one before it. The blow is fast, everything else has weight.
const REACH := {"rest": 0.75, "notice": 0.22, "windup": 0.10, "strike": 0.06, "spent": 0.22, "work": 0.4, "off": 0.9,
	"crouch": 0.16, "stumble": 0.10, "wave": 0.26, "brace": 0.2, "hang": 0.16, "lean": 0.16, "hop": 0.08, "open": 0.1, "gather": 0.15, "dragged": 0.12, "haul": 0.2, "heave": 0.2, "release": 0.3}
# Nothing heavy moves all at once. A blow runs out from the machine's foot: what stands on the ground goes first, what it
# carries follows, the tool comes last. The foot sets off this long before the hit for each unit of the machine's weight.
# The hit itself, and the moment the tool is there, stay where the fight has them.
const LEAD_S := 0.024
# What throws has its blow behind it by then: it swings out instead, and the tool sets off so much later than the foot.
const FOLLOW_S := 0.03
# In all that its feet stay on the ground: when it rocks, it rocks on the wheels or the edge it goes over, and gives that
# back this fast in any other pose. What lies this low at rest is a foot.
const PLANTED := ["windup", "strike", "spent"]
const UNPLANT := 0.8
const PLANT := 8.0
const FOOT_M := 0.06
# In any other move the outermost part starts so late, as a share of the move, and all are there at its end.
const TRAIL := 0.3
# And so far behind the foot it climbs the ratchet, as a share of the warning.
const CLIMB_TRAIL := 0.06
# There, a part swings on by this share of its way and back, once in so many seconds for each unit of weight. One that
# comes down on the ground cannot go through it: it jumps instead.
const SWING_ON := 0.09
const SWING_ON_S := 0.034
const SWING_FADE := 16.0
const LATE_TICKS := 2.5
const TOUCHES_M := 0.12
# How late a part is follows from what it hangs on, but for these: the teeth close after the screw is up, and a jib far
# ahead of its hook would drag it through the ground. The kite strikes with its iron; its tail only trails.
const LATE := {"KiteIron": 1.0, "BurrowTeethL": 1.0, "BurrowTeethR": 1.0, "HookerDavit": 0.8}
const MOVES := Vector2(0.01, 0.02)
# What this one carries is real: the fight steers by the drawn roof and drops it from there. It moves in one piece.
const IN_ONE := ["prop_crew"]
const STRIKE_HOLD := 0.16
const SPENT_HOLD := 0.60
# These lie there for as long as their fight says so.
const SLUMPS := ["ballast_heavy"]
const NOTICE_HOLD := 0.7
# A wind-up goes up a ratchet: each tooth is a quick pull and a short stop.
const TEETH := 5.0
const PULL := 0.5
const COCKED := 0.9
const TURN_SPRING := 90.0
const TURN_DAMP := 9.0
# Poses with a side are built for the right. This is the same pose for the left.
const LEFT := ":left"
# These go to and fro between the two sides by themselves, this long on each.
const SWING := {"wave": 0.34, "hang": 0.19}
# A kind with no kicking pose of its own swings everything it has by this much.
const FLAIL := 0.24
const FREE_SPIN := 9.0
# A dent: how wide in radii of the machine, how deep in shares of its width, how much wider after a second blow, and how
# crooked the head sits after it. `sheet`: the least size of a part that takes one, in shares of the biggest.
# What is thrown, the collar in the sand that a digger comes out of, and arms of timber.
const NO_SHEET := [LOAD, "BurrowMarker", "Part_ArmL", "Part_ArmR"]
# These stand on a flat deck, and the wheels stand out from its corners: up to this height the metal keeps its shape.
const DECK := {"foreman": 0.6}
# Where no big sheet comes off by itself, the body itself gives way.
const WELDED := {"tail_loader": "LoaderBody", "toller": "TollerFrame", "pourer": "PourerCar", "powder_car": "PowderCar"}
const DENT := {"wide": 0.7, "deep": 0.6, "again": 1.3, "turn": 0.22, "sheet": 0.3, "reach": 1.6, "small": 2.0}
# Off balance, this wheel turns in the air.
const LOOSE_WHEEL := {"open": "WheelFL", "lean": "WheelFL"}
# What stands in one place is never quite still while it waits: these parts swing to and fro by so many degrees round an
# axis, once in so many seconds. Always across the way they go when it winds up, and all of it is gone before it does.
# Its pipe puffs at its own pace, if `puffs` says so. What works its pipe as a signal has none.
const WAITS := {
	"lobber": {"puffs": true, "parts": {"LobberArm": [Vector3.BACK, 4.5, 4.4], "LobberBucket": [Vector3.BACK, -3.0, 4.4]}},
	"dispatcher": {"puffs": true, "parts": {"DispatcherNeck": [Vector3.UP, 9.0, 6.2], "DispatcherMouth": [Vector3.BACK, 4.0, 3.1]}},
	"tail_loader": {"puffs": true, "parts": {"ClawL": [Vector3.RIGHT, 7.0, 2.6], "ClawR": [Vector3.RIGHT, -7.0, 2.6], "Spout": [Vector3.UP, 5.0, 3.9]}},
	"anchor_crew": {"puffs": true, "parts": {"AnchorMast": [Vector3(0.9285, 0.0, -0.3714), 1.5, 5.6]}},
	"ballast_heavy": {"puffs": true, "parts": {"BallastGate": [Vector3.UP, 2.4, 3.4]}},
	"gap_net": {"puffs": true, "parts": {"NetArmL": [Vector3.UP, 3.0, 4.6], "NetArmR": [Vector3.UP, -3.0, 4.6]}},
	"foreman": {"puffs": false, "parts": {"ForemanClock": [Vector3.BACK, 2.5, 5.2]}},
	"drill_crew": {"puffs": true, "parts": {"DrillBit": [Vector3.UP, 2.5, 4.8]}},
	"prop_crew": {"puffs": true, "parts": {"PropCanopy": [Vector3.BACK, 2.0, 5.6]}},
}
# What these throw, or they themselves, are still on the way when their warning is over, and their mark on the ground runs
# on until it lands. So they wind up by the warning alone, and hold the blow for as long as it flies.
const OUTLASTS_WARNING := ["line_cutter", "kite_drone"]
# This turns ever faster while it winds up, up to so many radians per second.
const SPINS_UP := {"line_cutter": "CutterDisc", "gap_net": "NetFlywheel"}
# This one runs on at full speed through the blow, then down to a stop in so many seconds.
const RUNS_ON := {"gap_net": 1.6}
const SPIN_TOP := 26.0
# What hangs on the wind: its wings beat a little and its tail runs in a wave, but not in a blow.
const SAILS := {"kite_drone": {"wing": "KiteWing", "tail": "KiteTail"}}
const SWOOPS := ["strike", "spent"]
const BITES_M := 0.2
# On level ground a dive ends this far too deep. Past a cliff the ground it remembers may lie higher, and it never floats there.
const SKIMS_M := 1.0
# So fast the drawing comes back to its body at most when it is caught in the middle of that, in metres per second.
const EASES := 14.0
const WING_BEAT := 0.11
const WING_RATE := 4.2
const TAIL_WAVE := 0.26
const TAIL_RATE := 6.0
# This whirls what hangs from it round over its head while it winds up: so many half turns, which leave it straight up
# when it lets go. Slow at first, then ever faster: the end of 2 m of chain passes 27 m/s, as a thrown hammer does.
const WHIRLS := {"anchor_crew": "AnchorChain"}
const WHIRL_HALF_TURNS := 3.0
const WHIRL_EASE := 1.8
# Let go it falls back and swings out as a weight does on a chain of this length, slowed by this share of its speed a second.
const SWING_LENGTH := 1.9
# As heavy as everything that falls here.
const SWING_GRAVITY := 26.0
const SWING_DAMP := 2.0
const SWING_MOST := 7.0
# Wound home, what hangs from it drops off the pull and swings back with this speed.
const SWING_HOME := 2.4
# How much it hangs back when the machine drives off or stops, against the lean of the machine itself.
const SWING_DRAG := 0.05
# The drum its chain comes off.
const REELS := {"anchor_crew": "AnchorDrum"}
# It has stood at rest this long before that begins, then it grows to its full size in this time, and is gone in that.
const WAITS_AFTER := 1.0
const WAITS_IN := 1.2
const WAITS_OUT := 0.15
const PUFF_S := 1.3
# Foot-mounted machines shuffle foot to foot while walking, dragging this part behind.
const SHUFFLE_SWAY := {"hooker": "HookerDavit"}
const SHUFFLE_RATE := 4.4
const SHUFFLE_ROLL := 0.13
const SHUFFLE_YAW := 0.14
const SHUFFLE_HOP := 0.15
const SHUFFLE_LAG_ROLL := 0.24
const SHUFFLE_LAG_PITCH := 0.11
# Landed badly, it reels from side to side this often, less each time.
const REEL_S := 0.8
const REEL_TIMES := 2.0
const REEL := 0.24
# While it answers a ball like this its head stays on that ball.
const WATCHING := ["notice", "windup", "strike", "crouch", "lean", "hop", "open", "stumble", "gather"]
# It looks a little over the ball, at whoever sits behind it.
const LOOK_OVER := 1.6
# Its lamp burns red in these, and this fast it gets there and back, in parts per second.
const RED := ["gather", "windup", "strike", "release"]
# The dark half of a flicker: nearly out, and not yet a lamp that stays out.
const FLICKER_DIM := -0.9
const LAMP_RATE := Vector2(14.0, 5.0)
# A kind that throws has a pose "release". So far along the wind-up its arm starts up from behind,
# and it gets there in the tick in which the shot leaves.
const SWING_AT := 0.86
const LEAN := 0.022
const LEAN_MAX := 0.16
# The hardest push it feels, in metres a second each second, and the most speed that one tick can take or give.
const PUSH_MAX := 30.0
const JERK_MAX := PUSH_MAX / 90.0
const TREMBLE := 0.010
const STRAIN := 0.045
const STRAIN_LIFT := 0.1
# What stands on springs leans this much more than the wagon under it, and rocks longer.
const SPRUNG := 2.3
const SPRUNG_DAMP := 4.0
const THROW_KICK := 2.6
const HIT_KICK := Vector2(2.4, 1.7)
# When the drawn machine has caught up with its body after being held where it was struck.
const CATCH_UP := 0.125
# The head turns like a lamp on a joint: quick, with a short stop at each end.
const HEAD := "Look"
# The piece that is what it throws.
const LOAD := "load"
const HEAD_YAW := 2.4
const HEAD_UP := 0.7
const HEAD_DOWN := 0.6
const HEAD_RATE := 7.0
const IDLE_LOOK_S := 2.3
const IDLE_LOOK := 0.85
# It stands on the slope under it, as steep as one that walks leans, and gets there in about 0.15 s.
const TILT_MAX := EnemyGait.GROUND_MAX
const TILT_RATE := 16.0

# A machine that tips over rolls on the outline of each of its parts: the outermost points in this many directions.
const OUTLINE_WAYS := 32
const OUTLINE_GRID := 0.08
const UPRIGHT := 0.99999
const BOWLED_OVER := 0.94
# So little its own walk rocks it. Then the slope it stands on is ground enough, and nobody searches for more.
const WALKS := 0.994
# So far down it looks for the ground while it is tipped over.
const GROUND_SEEK_M := 12.0
# It feels the ground at four spots this far out, from this far over its middle. One ray would take the side of a stone
# for a cliff. No spot counts as lower than the steepest slope a machine stands on would have it.
const GROUND_SPREAD_M := 1.2
const GROUND_FROM_M := 1.0
# When the ground under it changes, by a stone or an edge, what it rolls on follows this fast: metres per second, and
# slope per second. The drawing then rides up a stone and never jumps on it.
const GROUND_RISE := 12.0
const GROUND_TURN := 4.0
# A machine that slams into a wall is whipped out of its tumble in a few steps. Then the drawing rises and comes down this
# fast at most, in metres per second.
const LIFT_UP := 50.0
const LIFT_DOWN := 25.0
# Hangs on a joint and has no solid: it swings round its foot out of a ball's way, with all that hangs on it.
const GIVES_WAY := {"hooker": "HookerDavit", "mag_trapper": "MagStack", "anchor_crew": "AnchorMast"}
# These are hoisted instead, and only while they hang: in a blow and after it they are down and solid.
const HOISTED := ["mag_trapper"]
const HOIST_OVER := 0.4
# So much air it leaves round the ball, and so far ahead it sees it come.
const GIVE_AIR := 0.2
const GIVE_AHEAD_S := 0.05
const GIVE_MOST := 2.6
const GIVE_REACH := 5.0
# Out of the way at once, back with a slow swing. Radians per second.
const GIVE_OUT := 40.0
const GIVE_BACK := 2.2
# The arm's outline: one point for each cube of this size.
const GIVE_GRID := 0.2
# A small puff of smoke leaves its pipe while it waits.
signal puffed(pipe: Node3D)

static var enabled := true
static var _stock := {}

var kind := ""
var enemy: Node3D
# The name of what it is doing now. Read by tools and tests.
var clip := REST
var clip_time := 0.0
var skeleton: Skeleton3D
var skin: MeshInstance3D

var _row: Dictionary
var _pose := REST
# Where the skeleton stands when nothing rocks.
var _seat := Vector3.ZERO
var _reach := 0.0
var _off := PackedVector3Array()
var _rot: Array[Quaternion] = []
var _from_off := PackedVector3Array()
var _from_rot: Array[Quaternion] = []
# Where the wind-up has it, before the first parts set off for the blow.
var _wound_off := PackedVector3Array()
var _wound_rot: Array[Quaternion] = []
# Seconds since the hit, below 0 before it. How far the warning was a tick ago, to tell when it ends.
var _beat := 0.0
var _progress := 0.0
var _pace := 0.0
var _led := false
var _planted := 0.0
var _tick := 0.0
var _wheels := PackedFloat32Array()
# How far its enemy has moved a part from its place, by bone.
var _slides: Dictionary[int, Vector3] = {}
var _strike_age := -1.0
var _notice_left := 0.0
# Time that has passed since it was last drawn anew.
var _owed := 0.0
# How many steps its last pose could have lasted.
var _lasts := 1
var _was_working := false
var _answer := ""
# The pose the wind-up starts climbing from.
var _risen_from := "notice"
var _answer_left := false
# Other poses in place of the usual ones, for a kind with a second attack.
var _instead := {}
var _strain := 0.0
# Where it has been told to look, or INF when it looks about by itself.
var _look_point := Vector3.INF
# While this says yes its lamp is out.
var _dazed := Callable()
var _head := Vector2.ZERO
var _head_bone := -1
var _sprung_bone := -1
var _sway_bone := -1
var _give_bone := -1
var _give := 0.0
var _clock := 0.0
var _last_at := Vector3.INF
var _speed := 0.0
var _lean := Vector2.ZERO
# How far it lies over in a turn, told by one that flies.
var bank := 0.0
var _spin := 0.0
# How fast that runs, 0 to 1, for one that runs on after the blow.
var _run := 0.0
# How far what hangs from it has gone round, how fast that swings, and how it lags fore and aft.
var _whirl := 0.0
var _whirl_speed := 0.0
var _lag := 0.0
var _lag_speed := 0.0
# What it threw comes back, and it holds its arm up for it.
var _catching := false
# What it threw is still out on its chain, and how hard it pulls just now, 0 to 1.
var _hauling := false
var _tug := 0.0
# So far its drum has turned, in radians, told by whoever pays out the chain.
var reeled := 0.0
var _lean_speed := Vector2.ZERO
var _push_room := JERK_MAX
# How much of its waiting it shows, 0 to 1.
var _waits := 0.0
var _chip := -1.0
# So far along its warning it lets go of what it throws, for a kind whose shot is on its way before the warning ends.
var _throws_at := 1.0
var _arm_falls_at := 1.0
var _load := 1.0
var _lamp := 0.0
var _panics := false
var _flicker := 0.0
var number := 0
# Names of the parts that are off.
var _gone := {}
# Parts it has laid down somewhere for a while: not on it, but not lost either.
var _lent := {}
# Parts that grow back after they came off: how much of each is there, 0 to 1.
var _growing := {}
var _grow_s := 1.0
# What its enemy moves by itself, on top of every pose: [turn, shift], by part.
var _stirs := {}
var _feet := 0.0
# The ground it rolls on while it is tipped over: its rise along the world's X, its height under the middle, its rise
# along Z.
var _rolls_on := Vector3.ZERO
var _rolling := false
var _was_at := Vector3.ZERO
var _lift := 0.0
# The ground a dive ends on: its slope in x and z, its height in the world in y.
var _skims := Vector3.INF
var _skims_from := Vector3.ZERO
var _yaw := 0.0
# The ground's normal as it stands on it now, and what of the enemy touches the ground.
var _up := Vector3.UP
var _hull: Shape3D
# Seconds since a blow pinned what is drawn to `_struck_at`, or -1.
var _held_age := -1.0
var _hold := 0.0
var _struck_at := Vector3.ZERO
# What a hard blow of the ball left: {bone, part, folds, at, way, wide}, on that bone, and how crooked the head sits.
var _dent := {}
# A blow whose dent is still to be made: where it struck, which way and how wide, in the machine's own measure.
var _dent_due := []
var _askew := Quaternion.IDENTITY


static func reset_for_tests() -> void:
	_stock.clear()
	enabled = true


static func built(kind_name: String) -> bool:
	return enabled and kind_name in BUILT


# What a machine of this kind falls into: a scene with one named mesh for each part. Null if it stands in
# another body or has no such file.
static func parts_scene(kind_name: String) -> PackedScene:
	var path := DIR + kind_name + "_parts.glb"
	return load(path) if built(kind_name) and ResourceLoader.exists(path) else null


# One part of a machine by itself, in its own paint. Null if that kind has no such part.
static func part_view(kind_name: String, part_name: String) -> MeshInstance3D:
	var file := parts_scene(kind_name)
	if file == null:
		return null
	var all := file.instantiate()
	var found := all.find_child(part_name, true, false) as MeshInstance3D
	var view: MeshInstance3D = null
	if found != null:
		view = MeshInstance3D.new()
		view.mesh = found.mesh
		_dress(view)
	all.free()
	return view


# feet is the height of the ground in the parent's space.
static func stand(kind_name: String, parent: Node3D, feet: float, yaw := 0.0) -> Node3D:
	var row := stock(kind_name)
	var body: Node3D = (load("res://src/presentation/machine_body.gd") as GDScript).new()
	body.name = "Machine"
	body.kind = kind_name
	body._row = row
	body._feet = feet
	body._yaw = yaw
	body.transform = body._upright()
	var scene := (row.scene as PackedScene).instantiate()
	body.skeleton = scene.find_child("Skeleton3D", true, false)
	body._seat = body.skeleton.position
	var own_skin := scene.find_child("Machine*", true, false) as MeshInstance3D
	body.skin = own_skin
	body.add_child(scene)
	_dress(own_skin)
	body._wear_number(_crew_number(kind_name, parent))
	body._head_bone = body.skeleton.find_bone(HEAD)
	body._sprung_bone = body.skeleton.find_bone(String(row.table.get("sprung", "")))
	body._sway_bone = body.skeleton.find_bone(String(SHUFFLE_SWAY.get(kind_name, "")))
	body._give_bone = body.skeleton.find_bone(String(GIVES_WAY.get(kind_name, "")))
	body._add_sockets()
	parent.add_child(body)
	MachineShadow.stand_in(own_skin, row.shadow)
	body.settle()
	return body


static func _dress(part: MeshInstance3D) -> void:
	for i in part.mesh.get_surface_count():
		var slot := part.mesh.surface_get_material(i)
		part.set_surface_override_material(i, WornPaint.glass() if slot != null and slot.resource_name == "lamp_glass" else WornPaint.material())


# What every machine of a kind shares.
static func stock(kind_name: String) -> Dictionary:
	if _stock.has(kind_name):
		return _stock[kind_name]
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind_name + ".json"))
	var scene: PackedScene = load(DIR + kind_name + ".glb")
	var built_scene := scene.instantiate()
	var bones := built_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var row := {"scene": scene, "table": table, "names": PackedStringArray(), "origins": PackedVector3Array(),
		"into": [] as Array[Quaternion], "own": [] as Array[Quaternion], "poses": {}, "rolls": PackedFloat32Array(),
		"pieces": {}, "root": 0}
	for i in bones.get_bone_count():
		var rest := bones.get_bone_rest(i)
		var up := bones.get_bone_parent(i)
		row.names.append(bones.get_bone_name(i))
		row.origins.append(rest.origin)
		row.into.append(bones.get_bone_global_rest(up).basis.get_rotation_quaternion().inverse() if up >= 0 else Quaternion.IDENTITY)
		row.own.append(bones.get_bone_global_rest(i).basis.get_rotation_quaternion())
		row.rolls.append(float(table.rolls.get(bones.get_bone_name(i), 0.0)))
		if up < 0:
			row.root = i
	var at_rest: Dictionary = table.poses.get(REST, {})
	for pose_name in table.poses:
		var off := PackedVector3Array()
		var rot: Array[Quaternion] = []
		for bone in row.names:
			var move: Array = table.poses[pose_name].get(bone, at_rest.get(bone, [0, 0, 0, 0, 0, 0, 1]))
			off.append(Vector3(move[0], move[1], move[2]))
			rot.append(Quaternion(move[3], move[4], move[5], move[6]).normalized())
		row.poses[pose_name] = [off, rot]
		row.poses[pose_name + LEFT] = _mirrored(row.names, off, rot)
	if not table.poses.has("hang"):
		row.poses["hang"] = _flailing(row, 1.0)
		row.poses["hang" + LEFT] = _flailing(row, -1.0)
	row["outline"] = _outline(built_scene, bones)
	row["late"] = _lateness(row, bones)
	row["lands"] = _landing(row, bones)
	row["trail"] = 0.0 if kind_name in IN_ONE else 1.0
	row["feet"] = _feet_of(row, bones) if row.trail > 0.0 else []
	row["throws"] = row.poses.has("release")
	row["weight"] = 0.0
	for piece: Dictionary in table.breaks:
		row.weight += float(piece.weight) if piece.name != LOAD else 0.0
	if GIVES_WAY.has(kind_name):
		row["arm"] = _arm_outline(built_scene, bones, GIVES_WAY[kind_name], kind_name in HOISTED)
	row["mouth"] = _spot_in(row, bones, "release" if row.poses.has("release") else REST, "Muzzle")
	row["shadow"] = load(DIR + kind_name + SHADOW)
	built_scene.free()
	var parts_file := parts_scene(kind_name)
	if parts_file != null:
		var loose := parts_file.instantiate()
		for piece in table.breaks:
			var part := loose.find_child(piece.name, true, false) as MeshInstance3D
			row.pieces[piece.name] = {"mesh": part.mesh, "bone": piece.bone, "weight": piece.weight, "rolls": piece.rolls, "tool": piece.tool,
				"heart": Vector3(piece.heart[0], piece.heart[1], piece.heart[2])}
		loose.free()
	_stock[kind_name] = row
	return row


# The points it can roll on: for each bone the outermost in each direction, in the bone's own space, and a ball round them.
static func _outline(scene: Node, bones: Skeleton3D) -> Array:
	var body := scene.find_child("Machine*", true, false) as MeshInstance3D
	var cells := {}
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		@warning_ignore("integer_division")
		var each := joints.size() / verts.size()
		for i in verts.size():
			var bind := joints[i * each]
			if not cells.has(bind):
				cells[bind] = {}
			cells[bind][Vector3i((verts[i] / OUTLINE_GRID).round())] = verts[i]
	var outline := []
	for bind: int in cells:
		var bone := body.skin.get_bind_bone(bind)
		if bone < 0:
			bone = bones.find_bone(body.skin.get_bind_name(bind))
		var outer := {}
		for way in OUTLINE_WAYS:
			var up := 1.0 - (2.0 * way + 1.0) / OUTLINE_WAYS
			var flat := Vector2.from_angle(way * PI * (3.0 - sqrt(5.0))) * sqrt(1.0 - up * up)
			var out := Vector3(flat.x, up, flat.y)
			var best := Vector3.ZERO
			var most := -INF
			for spot: Vector3 in cells[bind].values():
				if spot.dot(out) > most:
					most = spot.dot(out)
					best = spot
			outer[body.skin.get_bind_pose(bind) * best] = true
		var points := PackedVector3Array(outer.keys())
		var middle := Vector3.ZERO
		for spot in points:
			middle += spot / points.size()
		var reach := 0.0
		for spot in points:
			reach = maxf(reach, spot.distance_to(middle))
		outline.append([bone, points, middle, reach])
	return outline


# Which points stand for the arm that gives way: [bone, place on that bone], one for each cube of the grid. Of a part
# that is hoisted only the underside counts, the lowest point for each square.
static func _arm_outline(scene: Node, bones: Skeleton3D, arm: String, underside: bool) -> Array:
	var body := scene.find_child("Machine*", true, false) as MeshInstance3D
	var seen := {}
	var lowest := {}
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var each := joints.size() / verts.size()
		for i in verts.size():
			var bind := joints[i * each]
			var bone := body.skin.get_bind_bone(bind)
			if bone < 0:
				bone = bones.find_bone(body.skin.get_bind_name(bind))
			var cell := Vector3i((verts[i] / GIVE_GRID).round())
			var cube := [bone, Vector3i(cell.x, 0, cell.z) if underside else cell]
			if seen.has(cube) and (not underside or verts[i].y >= lowest[cube]):
				continue
			var up := bone
			while up >= 0 and bones.get_bone_name(up) != arm:
				up = bones.get_bone_parent(up)
			if up >= 0:
				lowest[cube] = verts[i].y
				seen[cube] = [bone, body.skin.get_bind_pose(bind) * verts[i]]
	return seen.values()


# How late in a blow each part moves, 0 for what stands on the ground to 1 for the outermost: by how many parts between it
# and the ground move too.
static func _lateness(row: Dictionary, bones: Skeleton3D) -> PackedFloat32Array:
	var late := PackedFloat32Array()
	var most := 1.0
	var moving: Array[int] = []
	for i in bones.get_bone_count():
		var rank := 0.0
		var up := bones.get_bone_parent(i)
		while up >= 0:
			rank += 1.0 if _moves(row, up) else 0.0
			up = bones.get_bone_parent(up)
		var _full := late.append(rank)
		if _moves(row, i):
			most = maxf(most, rank)
			moving.append(i)
	# With nothing else to set off before it, the one part that moves is the tool.
	if moving.size() == 1:
		late[moving[0]] = most
	for i in late.size():
		late[i] = LATE.get(row.names[i], minf(1.0, late[i] / most))
	return late


# Whether a blow moves this part on the one that carries it.
static func _moves(row: Dictionary, bone: int) -> bool:
	var from_off: PackedVector3Array = row.poses.windup[0]
	var to_off: PackedVector3Array = row.poses.strike[0]
	var from_rot: Array[Quaternion] = row.poses.windup[1]
	var to_rot: Array[Quaternion] = row.poses.strike[1]
	return from_off[bone].distance_to(to_off[bone]) > MOVES.x or from_rot[bone].angle_to(to_rot[bone]) > MOVES.y


# Which parts come down on the ground in a blow, by themselves or with what they carry.
static func _landing(row: Dictionary, bones: Skeleton3D) -> PackedByteArray:
	var lands := PackedByteArray()
	var _sized := lands.resize(bones.get_bone_count())
	for part: Array in row.outline:
		var bone: int = part[0]
		if row.rolls[bone] <= 0.0 and _lowest(row, bones, "strike", part) < TOUCHES_M and _lowest(row, bones, "windup", part) >= TOUCHES_M:
			while bone >= 0:
				lands[bone] = 1
				bone = bones.get_bone_parent(bone)
	return lands


# What it stands on: [bone, place, radius, the joints between it and the root], places seen from the root's joint. The
# wheels if it has any. What lies in the ground already when it rests, the bed of a pit jaw, does not sink in a blow.
static func _feet_of(row: Dictionary, bones: Skeleton3D) -> Array:
	var feet := []
	var middle: Vector3 = row.origins[row.root]
	for i in bones.get_bone_count():
		if row.rolls[i] > 0.0:
			var joints := []
			var up := bones.get_bone_parent(i)
			while up >= 0 and up != row.root:
				joints.append([up, bones.get_bone_global_rest(up).origin - middle])
				up = bones.get_bone_parent(up)
			feet.append([i, bones.get_bone_global_rest(i).origin - middle, row.rolls[i], joints])
	if feet.is_empty():
		for part: Array in row.outline:
			for spot: Vector3 in part[1]:
				var at := _posed(row, bones, REST, part[0], spot)
				if part[0] == row.root and at.y < FOOT_M:
					feet.append([row.root, at - middle, minf(at.y, 0.0), []])
	return feet


static func _lowest(row: Dictionary, bones: Skeleton3D, pose_name: String, part: Array) -> float:
	var low := INF
	for spot: Vector3 in part[1]:
		low = minf(low, _posed(row, bones, pose_name, part[0], spot).y)
	return low


# Where a socket is in one pose, in the space of the skeleton.
static func _spot_in(row: Dictionary, bones: Skeleton3D, pose_name: String, socket_name: String) -> Vector3:
	if not row.table.get("sockets", {}).has(socket_name):
		return Vector3.ZERO
	var spot: Array = row.table.sockets[socket_name]
	var bone := bones.find_bone(spot[0])
	return _posed(row, bones, pose_name, bone, (row.own[bone] as Quaternion).inverse() * Vector3(spot[1], spot[2], spot[3]))


# Where a spot on one bone is in one pose, in the space of the skeleton.
static func _posed(row: Dictionary, bones: Skeleton3D, pose_name: String, bone: int, at: Vector3) -> Vector3:
	while bone >= 0:
		at = row.origins[bone] + row.into[bone] * (row.poses[pose_name][0][bone] + row.poses[pose_name][1][bone] * row.own[bone] * at)
		bone = bones.get_bone_parent(bone)
	return at


static func _flailing(row: Dictionary, side: float) -> Array:
	var rot: Array[Quaternion] = (row.poses[REST][1] as Array[Quaternion]).duplicate()
	for i in rot.size():
		if row.rolls[i] <= 0.0:
			rot[i] = Quaternion(Vector3.BACK if i == row.root else Vector3.RIGHT, FLAIL * side * (1.0 if i & 1 else -1.0)) * rot[i]
	return [(row.poses[REST][0] as PackedVector3Array).duplicate(), rot]


static func _mirrored(names: PackedStringArray, off: PackedVector3Array, rot: Array[Quaternion]) -> Array:
	var other := off.duplicate()
	var turned := rot.duplicate()
	for i in names.size():
		var twin := names.find(names[i].left(-1) + {"L": "R", "R": "L"}.get(names[i].right(1), "-"))
		var from := twin if twin >= 0 else i
		other[i] = Vector3(-off[from].x, off[from].y, off[from].z)
		turned[i] = Quaternion(rot[from].x, -rot[from].y, -rot[from].z, rot[from].w)
	return [other, turned]


# One surface at rest, in the space of `pivot`, for a crowd's batch.
func crowd_mesh(pivot: Node3D) -> ArrayMesh:
	var at := _upright()
	var up: Node = get_parent()
	while up != null and up != pivot:
		at = (up as Node3D).transform * at
		up = up.get_parent()
	var scene := (load(DIR + kind + "_far.glb") as PackedScene).instantiate()
	var mesh := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var tool := SurfaceTool.new()
	for i in mesh.get_surface_count():
		tool.append_from(mesh, i, at)
	scene.free()
	var whole := tool.commit()
	whole.set_meta("paint", WornPaint.material())
	return whole


func _add_sockets() -> void:
	for socket_name in _row.table.get("sockets", {}):
		var spot: Array = _row.table.sockets[socket_name]
		var holder := BoneAttachment3D.new()
		holder.name = "On" + socket_name
		skeleton.add_child(holder)
		holder.bone_name = spot[0]
		var socket := Node3D.new()
		socket.name = socket_name
		holder.add_child(socket)
		var turn: Quaternion = _row.own[skeleton.find_bone(spot[0])].inverse()
		var aim := Vector3(spot[4], spot[5], spot[6])
		var side := Vector3.UP if absf(aim.y) < 0.95 else Vector3.RIGHT
		socket.transform = Transform3D(Basis(turn) * Basis.looking_at(aim, side), turn * Vector3(spot[1], spot[2], spot[3]))


# Straight to rest, with nothing left over from an earlier life.
func settle() -> void:
	var rest: Array = _row.poses[REST]
	_off = (rest[0] as PackedVector3Array).duplicate()
	_rot = (rest[1] as Array[Quaternion]).duplicate()
	_from_off = _off.duplicate()
	_from_rot = _rot.duplicate()
	_wound_off = _off.duplicate()
	_wound_rot = _rot.duplicate()
	_beat = 0.0
	_progress = 0.0
	_pace = 0.0
	_led = false
	_planted = 0.0
	_give = 0.0
	_wheels.resize(_off.size())
	_wheels.fill(0.0)
	_pose = REST
	clip = REST
	clip_time = 0.0
	_reach = 1.0
	_strike_age = -1.0
	_notice_left = 0.0
	_was_working = false
	_answer = ""
	_instead = {}
	_strain = 0.0
	_risen_from = "notice"
	_look_point = Vector3.INF
	_head = Vector2.ZERO
	_last_at = Vector3.INF
	_speed = 0.0
	_lean = Vector2.ZERO
	bank = 0.0
	_spin = 0.0
	_run = 0.0
	_whirl = 0.0
	_whirl_speed = 0.0
	_lag = 0.0
	_lag_speed = 0.0
	_catching = false
	_hauling = false
	_tug = 0.0
	reeled = 0.0
	_lean_speed = Vector2.ZERO
	_push_room = JERK_MAX
	_waits = 0.0
	_load = 1.0
	_throws_at = 1.0
	_arm_falls_at = 1.0
	_burn(0.0)
	_gone.clear()
	_lent.clear()
	_growing.clear()
	_stirs.clear()
	_askew = Quaternion.IDENTITY
	_dent.clear()
	_dent_due.clear()
	skin.set_instance_shader_parameter("inst_dent", Vector4.ZERO)
	_up = Vector3.UP
	_rolling = false
	_lift = 0.0
	_skims = Vector3.INF
	transform = _upright()
	skeleton.position = _seat
	show_wear(0.0)
	_write_sizes()
	_write()


# The two figures painted on its side, by the run and by which machine of the run it is. One that stands in no
# enemy, a model on show, wears that of its kind.
static func _crew_number(kind_name: String, parent: Node) -> int:
	var from: Variant = kind_name
	while parent != null:
		if parent.has_method("lod_slot_id"):
			var game = parent.get("world_root")
			var run = game.get("run") if is_instance_valid(game) else null
			from = [int(run.get("run_seed")) if run != null else 0, parent.lod_slot_id()]
			break
		parent = parent.get_parent()
	return absi(hash(from)) % 90 + 10


func _wear_number(figures: int) -> void:
	number = figures
	skin.set_instance_shader_parameter("inst_number", number)


# Called by EnemyClips.seat(). Up to then the machine stands at rest.
func seat(body: Node3D) -> void:
	enemy = body
	_clock = float(absi(hash(Vector3i(body.global_position.round()))) % 97) * 0.07
	_hull = (body.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape
	if body.has_signal("attack_phase"):
		body.connect("attack_phase", _on_attack_phase)
	set_physics_process(true)


func _ready() -> void:
	set_physics_process(enemy != null)


func _on_attack_phase(facts: Dictionary) -> void:
	if String(facts.get("phase", "")) == TelegraphRecord.PHASE_ACTIVE:
		_strike_age = 0.0
		if _sprung_bone >= 0:
			_lean_speed.x -= THROW_KICK * EnemyMotion.motion_scale


# Turns its head to a point in the world and keeps it there. Vector3.INF lets it look about again.
# Once it commits to a blow it looks at the ball, whatever it was told.
func gaze(point: Vector3) -> void:
	_look_point = point


# Its lamp is out and its head turned to this point for as long as `asked` says yes.
func daze(point: Vector3, asked: Callable) -> void:
	_dazed = asked
	gaze(point)
	# At once: further off the body stops moving with the end of its blow, and its lamp would stay red.
	_burn(-1.0)


func _is_dazed() -> bool:
	if _dazed.is_null():
		return false
	if _dazed.is_valid() and _dazed.call():
		return true
	_dazed = Callable()
	gaze(Vector3.INF)
	return false


# Whether its lamp is out.
func dark() -> bool:
	return _lamp <= -1.0


# Its lamp goes out for good and it stops moving by itself.
func go_dark() -> void:
	set_physics_process(false)
	_burn(-1.0)


# It has lost: for this step the lamp flickers, and never in the colour of danger.
func panic(delta: float, motion: float) -> void:
	_panics = true
	_flicker = fmod(_flicker + delta * FlashGuard.rate(CrewLamp.PANIC_HZ), 1.0) if motion > 0.0 else 0.0


# How its lamp burns: 1 is red, 0 as always, -1 out.
func lamp() -> float:
	return _lamp


func _burn(red: float) -> void:
	if red != _lamp:
		_lamp = red
		skin.set_instance_shader_parameter("inst_lamp", red)


# Where in the world the shot leaves: the mouth of its tool in the pose of the release, whatever the
# tool is doing just now.
func mouth() -> Vector3:
	return skeleton.global_transform * (_row.mouth as Vector3)


# The top of its exhaust pipe, or null.
func exhaust() -> Node3D:
	return skeleton.get_node_or_null("OnExhaust/Exhaust")


# One load of what it throws, ready to fly. Null if this kind throws nothing.
func shot() -> MeshInstance3D:
	if not _row.pieces.has(LOAD):
		return null
	var stones := MeshInstance3D.new()
	stones.mesh = _row.pieces[LOAD].mesh
	_dress(stones)
	return stones


# Where its load hangs now, in the world, at full size: also when it, or what it hangs on, is off.
func load_at() -> Transform3D:
	var bone := skeleton.find_bone(_row.pieces[LOAD].bone)
	var turn: Quaternion = _row.own[bone].inverse()
	var at := Transform3D(Basis(turn), turn * (_row.pieces[LOAD].heart as Vector3))
	while bone >= 0:
		at = Transform3D(Basis(skeleton.get_bone_pose_rotation(bone)), skeleton.get_bone_pose_position(bone)) * at
		bone = skeleton.get_bone_parent(bone)
	return skeleton.global_transform * at


# Where that load is now, in the world, standing as shot() stands.
func load_spot() -> Transform3D:
	return _part(LOAD).at


# From the next wind-up on its arm is up and lets go at this share of the warning, not at its end. It comes down
# this much later, when what it threw is clear of it.
func throw_at(share: float, clear_after := 0.0) -> void:
	_throws_at = share
	_arm_falls_at = share + clear_after


# Splinters, dust or sparks at a place in the world.
func burst(id: String, at: Vector3, count := -1) -> void:
	if enemy == null:
		return
	var root: Node = enemy.get("world_root")
	var _made := FxLibrary.burst(root, id, at, count)


# A part whose turn about its axle the enemy itself works out: a bell, a boom that swings free.
func turn_part(part_name: String, angle: float) -> void:
	var names: PackedStringArray = _row.names
	_wheels[names.find(part_name)] = angle


# A part that its enemy moves along: right, up and back, in metres.
func slide_part(part_name: String, off: Vector3) -> void:
	var names: PackedStringArray = _row.names
	_slides[names.find(part_name)] = off


# How much of what it throws is lying ready, 0 to 1.
func show_load(amount: float) -> void:
	_load = clampf(amount, 0.0, 1.0)
	_write_sizes()


# Whether what it throws is drawn on it now.
func shows_load() -> bool:
	return _load > 0.5 and not _gone.has(LOAD)


# 0 is the Fleet's paint as issued, 1 is the old crew colours with the number showing.
func show_wear(amount: float) -> void:
	if is_equal_approx(amount, _chip):
		return
	_chip = amount
	skin.set_instance_shader_parameter("inst_chip", amount)


# How it answers a ball that comes at it, until told "": "lean", "crouch", "hop", "open" and "stumble"
# have a side, "wave" swings from side to side by itself, "brace" digs in, "gather" ducks before a wind-up. Every kind
# has "hang", kicking on a hook. False if this kind has no such pose.
func answer(pose_name: String, left := false) -> bool:
	if pose_name != "" and not _row.poses.has(pose_name):
		return false
	_answer = pose_name
	_answer_left = left
	return true


# What it shows in place of its usual poses from now on: {"windup": "clench"}. {} is as built.
func play_instead(poses: Dictionary) -> void:
	_instead = poses


# How hard it pulls at what holds it, 0 to 1. It shakes and lifts a little.
func strain(amount: float) -> void:
	_strain = amount


func _drawn_as(pose_name: String) -> Array:
	return _row.poses[_instead.get(pose_name, pose_name)]


func _physics_process(delta: float) -> void:
	if not is_instance_valid(enemy):
		return
	_owed += delta
	if _may_wait():
		return
	delta = _owed
	_owed = 0.0
	_clock += delta
	_tick = delta
	_stand_on_ground(delta)
	travel(delta)
	var next := _choose(delta)
	if next != _pose:
		# A warning that ends out of the blue has no blow under way: that starts from where the machine is drawn.
		_led = _led and _pose == "windup" and next == "strike" and _beat > -LATE_TICKS * delta
		_from_off = _wound_off.duplicate() if _led else _off.duplicate()
		_from_rot = _wound_rot.duplicate() if _led else _rot.duplicate()
		_beat = maxf(_beat, 0.0) if _led else (-INF if next == "windup" else 0.0)
		if next == "strike" and _whirl != 0.0:
			# From here on it tips over forward with the mast. Seen from the front it is the same either way round.
			var names: PackedStringArray = _row.names
			var hang := names.find(String(WHIRLS[kind]))
			_from_rot[hang] = _from_rot[hang] * Quaternion(Vector3.BACK, _whirl) * Quaternion(Vector3.UP, PI)
			_whirl = 0.0
		if next == "windup":
			_risen_from = "gather" if _pose == "gather" else "notice"
		_pose = next
		_reach = 0.0
		clip_time = 0.0
	clip = _pose
	clip_time += delta
	_reach = minf(1.0, _reach + delta / float(REACH[_pose.trim_suffix(LEFT)]))
	_keep_time(delta)
	_aim()
	if SPINS_UP.has(kind):
		if RUNS_ON.has(kind):
			var wanted := _warned() if _pose == "windup" else (1.0 if _pose == "strike" else 0.0)
			_run = maxf(wanted, _run - delta / float(RUNS_ON[kind]))
			_spin = fposmod(_spin + SPIN_TOP * _run * delta * EnemyMotion.motion_scale, TAU)
		else:
			_spin = fposmod(_spin + SPIN_TOP * _warned() * delta * EnemyMotion.motion_scale, TAU) if _pose == "windup" else 0.0
	if WHIRLS.has(kind):
		_swing(delta)
	_wait(delta)
	_grow(delta)
	_turn_head(delta)
	_give_way(delta)
	var red := -1.0 if _is_dazed() else (1.0 if _pose in RED else 0.0)
	if _panics:
		_panics = false
		_burn(0.0 if _flicker < 0.5 else FLICKER_DIM)
	else:
		_burn(move_toward(_lamp, red, (LAMP_RATE.x if red > _lamp else LAMP_RATE.y) * delta))
	show_wear(snappedf(1.0 - clampf(enemy.hp / maxf(enemy.max_hp, 0.001), 0.0, 1.0), 0.05))
	dent_now()
	_write()
	skeleton.position = _seat + global_basis.orthonormalized().inverse() * _up * _rock_lift(delta)
	_hold_still(delta)


# In a crowd one that only stands or drives, some way from the ball, is drawn anew every other step or so. The first
# step back on its feet is always drawn: there it meets the ground.
func _may_wait() -> bool:
	var before := _lasts
	_lasts = 1
	if _pose != REST or _answer != "" or _held_age >= 0.0 or _strain > 0.0 or _lift > 0.0:
		return false
	_lasts = enemy.call(&"pose_ticks")
	var every := mini(_lasts, before)
	return every > 1 and (get_parent() as Node3D).basis.y.y > WALKS and (Engine.get_physics_frames() + number) % every != 0


# What hangs from it goes round with the warning. While its chain is out it points along the mast. Otherwise it falls
# and swings by its own weight.
func _swing(delta: float) -> void:
	var still := EnemyMotion.motion_scale <= 0.0
	if _pose == "windup":
		var turns := 1.0 if still else WHIRL_HALF_TURNS
		var before := _whirl
		_whirl = PI * turns * pow(clampf(_warned(), 0.0, 1.0), WHIRL_EASE)
		_whirl_speed = (_whirl - before) / maxf(delta, 0.0001)
	elif _pose == "strike" or _hauling:
		_whirl = 0.0
		_whirl_speed = 0.0
	else:
		_whirl = wrapf(_whirl, -PI, PI)
		if still:
			_whirl = move_toward(_whirl, 0.0, SWING_MOST * delta)
			_whirl_speed = 0.0
		else:
			_whirl_speed = clampf(_whirl_speed, -SWING_MOST, SWING_MOST)
			_whirl_speed -= (SWING_GRAVITY / SWING_LENGTH * sin(_whirl) + SWING_DAMP * _whirl_speed) * delta
			_whirl += _whirl_speed * delta
	var held: bool = _pose in ["windup", "strike"] or _hauling or still
	var push := 0.0 if held else (_lean.x / LEAN) * SWING_DRAG
	_lag_speed += ((push - _lag) * SWING_GRAVITY / SWING_LENGTH - SWING_DAMP * _lag_speed) * delta
	_lag = move_toward(_lag, 0.0, 6.0 * delta) if held else _lag + _lag_speed * delta


# How far round what hangs from it is, in radians: 0 hangs down, PI stands straight up along its mast.
func whirled() -> float:
	return _whirl


# It holds its arm where it let go, for what comes back to it.
func catches(coming: bool) -> void:
	_catching = coming


# What it threw is out on its chain, and it pulls it home: `tug` from 0, paid out, to 1, heaving.
func haul(out: bool, tug := 0.0) -> void:
	if _hauling and not out:
		_lag_speed = -SWING_HOME * EnemyMotion.motion_scale
	_hauling = out
	_tug = clampf(tug, 0.0, 1.0)


# What it is painted with, for a part of it that something else draws.
func paint() -> Material:
	return WornPaint.material()


# Where one of its sockets is now, in the world.
func socket_at(socket_name: String) -> Vector3:
	return (skeleton.get_node("On%s/%s" % [socket_name, socket_name]) as Node3D).global_position


# Where a part of it turns now, in the world.
func part_at(bone: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func _wait(delta: float) -> void:
	if not WAITS.has(kind):
		return
	var waits: bool = _pose == REST and clip_time > WAITS_AFTER and not enemy.gives_warning() and EnemyMotion.motion_scale > 0.0
	_waits = move_toward(_waits, 1.0 if waits else 0.0, delta / (WAITS_IN if waits else WAITS_OUT))
	if waits and WAITS[kind].puffs and fposmod(_clock, PUFF_S) < delta:
		puffed.emit(exhaust())


# How much it shows that it waits, from 0 to 1.
func waiting() -> float:
	return _waits


func _waiting_turn(part_name: String) -> Quaternion:
	var row: Array = WAITS[kind].parts[part_name]
	return Quaternion(row[0], deg_to_rad(row[1]) * sin(_clock / float(row[2]) * TAU) * smoothstep(0.0, 1.0, _waits) * EnemyMotion.motion_scale)


func _upright() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _yaw), Vector3(0.0, _feet, 0.0))


# Only what is drawn tilts. The collision body stays upright, rests on a slope with its uphill edge
# and hangs over the ground in the middle, so the machine goes down by that gap too.
func _stand_on_ground(delta: float) -> void:
	var want := Vector3.UP
	if enemy.is_on_floor() and not enemy.hangs:
		want = enemy.get_floor_normal()
		var steep := want.angle_to(Vector3.UP)
		if steep > TILT_MAX:
			want = Vector3.UP.slerp(want, TILT_MAX / steep)
	if _up == Vector3.UP and want.is_equal_approx(Vector3.UP):
		return
	_up = _up.lerp(want, 1.0 - exp(-TILT_RATE * delta)).normalized()
	if want == Vector3.UP and _up.y > 0.99999:
		_up = Vector3.UP
	# The heading alone: a knock may be rocking the parent just now.
	var ahead := (get_parent() as Node3D).global_basis.z
	var up := _up.rotated(Vector3.UP, -atan2(ahead.x, ahead.z))
	transform = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _yaw), Vector3(0.0, _feet - _gap(), 0.0))


func _gap() -> float:
	if _hull is BoxShape3D:
		var across := enemy.global_basis.orthonormalized().inverse() * _up
		return (absf(across.x) * _hull.size.x + absf(across.z) * _hull.size.z) * 0.5 / _up.y
	return _hull.radius * (1.0 / _up.y - 1.0) if _hull is CapsuleShape3D else 0.0


func _turn_head(delta: float) -> void:
	if _head_bone < 0:
		return
	var point := _look_point
	if _pose.trim_suffix(LEFT) in WATCHING and enemy.target != null:
		point = enemy.target.shown_position() + Vector3.UP * LOOK_OVER
	var want := Vector2.ZERO
	if point.is_finite():
		var to := skeleton.global_basis.orthonormalized().inverse() * (point - skeleton.to_global(skeleton.get_bone_global_pose(_head_bone).origin))
		want = Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	else:
		# A new spot every so often, and still in between.
		want.x = (absi(hash(int(_clock / IDLE_LOOK_S) * 31 + number)) % 200 / 100.0 - 1.0) * IDLE_LOOK
	want = Vector2(clampf(want.x, -HEAD_YAW, HEAD_YAW), clampf(want.y, -HEAD_DOWN, HEAD_UP))
	_head = _head.lerp(want, 1.0 - exp(-HEAD_RATE * delta))


func _give_way(delta: float) -> void:
	if _give_bone < 0 or not is_instance_valid(enemy.target):
		return
	# A machine that has lost sight of the ball is pushed aside by it all the same.
	var player = enemy.target.player if "player" in enemy.target else enemy.target
	if not is_instance_valid(player) or not player.has_method("shown_position"):
		return
	var into := skeleton.global_transform.affine_inverse()
	var ball: Vector3 = into * player.shown_position()
	var size := 1.0 / skeleton.global_basis.x.length()
	var wide := (Tuning.RADIUS + GIVE_AIR) * size
	var want := 0.0
	var foot := skeleton.get_bone_global_pose(_give_bone).origin
	if Vector2(ball.x - foot.x, ball.z - foot.z).length() < GIVE_REACH + wide:
		var ahead: Vector3 = into * (player.shown_position() + player.planar_velocity() * GIVE_AHEAD_S)
		want = _clear_lift([ball, ahead], wide) if kind in HOISTED else _clear_turn(foot, [ball, ahead], wide)
	_give = move_toward(_give, want, (GIVE_BACK if gives_way() and (want == 0.0 or absf(want) < absf(_give) and want * _give > 0.0) else GIVE_OUT) * delta)


# How high the hanging part must be hoisted so that these spots are free.
func _clear_lift(spots: Array, wide: float) -> float:
	var lift := 0.0
	if not gives_way():
		return lift
	var hangs: Array[Vector3] = []
	var low := INF
	for row in _row.arm:
		hangs.append(skeleton.get_bone_global_pose(row[0]) * (row[1] as Vector3) - Vector3.UP * _give)
		low = minf(low, hangs[-1].y)
	for spot: Vector3 in spots:
		# Not for a ball that comes from above.
		if spot.y > low + HOIST_OVER:
			continue
		for at in hangs:
			var across := wide * wide - (at.x - spot.x) * (at.x - spot.x) - (at.z - spot.z) * (at.z - spot.z)
			if across > 0.0:
				lift = maxf(lift, spot.y + sqrt(across) - at.y)
	return lift


# Whether its arm or its hoist gets out of the ball's way now.
func gives_way() -> bool:
	return _give_bone >= 0 and not (kind in HOISTED and is_instance_valid(enemy) and enemy.solid_pose() in ["strike", "spent"])


# How far the arm has swung out of the ball's way, in radians, or been hoisted, in the machine's own metres.
func arm_turn() -> float:
	return _give


# How far what it turns in its warning has turned, in radians.
func spun() -> float:
	return _spin


# Where the arm turns to, round its foot, so that these spots are free: back to its pose as far as nothing stands
# in between, or the short way out if it is in one now.
func _clear_turn(foot: Vector3, spots: Array, wide: float) -> float:
	# Each point of the arm is barred from the turns that would carry it into a spot.
	var from := PackedFloat32Array()
	var to := PackedFloat32Array()
	for row in _row.arm:
		var at := skeleton.get_bone_global_pose(row[0]) * (row[1] as Vector3) - foot
		var out := Vector2(at.x, at.z).length()
		for spot in spots:
			var off: Vector3 = spot - foot
			var far := Vector2(off.x, off.z).length()
			var across := wide * wide - (at.y - off.y) * (at.y - off.y)
			if across <= 0.0 or out + far < 0.01 or absf(out - far) >= sqrt(across):
				continue
			var half := acos(clampf((out * out + far * far - across) / maxf(2.0 * out * far, 0.0001), -1.0, 1.0))
			var middle := wrapf(atan2(off.x, off.z) - atan2(at.x, at.z) + _give, -PI, PI)
			from.append(middle - half)
			to.append(middle + half)
	var left := _free_from(from, to, 1.0)
	var right := _free_from(from, to, -1.0)
	if left != _give or right != _give:
		var near := left if left - _give <= _give - right else right
		if absf(near) > GIVE_MOST:
			near = right if near == left else left
		return clampf(near, -GIVE_MOST, GIVE_MOST)
	var back := 0.0
	for i in from.size():
		if _give > 0.0 and to[i] <= _give + 0.0001:
			back = maxf(back, to[i])
		elif _give < 0.0 and from[i] >= _give - 0.0001:
			back = minf(back, from[i])
	return back


# From where the arm is now, the first free turn this way round.
func _free_from(from: PackedFloat32Array, to: PackedFloat32Array, way: float) -> float:
	var turn := _give
	var moved := true
	while moved and absf(turn) <= PI:
		moved = false
		for i in from.size():
			if turn > from[i] + 0.0001 and turn < to[i] - 0.0001:
				turn = to[i] if way > 0.0 else from[i]
				moved = true
	return turn


func _choose(delta: float) -> String:
	var phase: String = enemy.attack_phase_now()
	if _catching:
		_strike_age = STRIKE_HOLD
		return "release"
	if phase == TelegraphRecord.PHASE_STARTUP:
		_strike_age = -1.0
		if kind in OUTLASTS_WARNING and String(enemy.call(&"state_name")) == "live":
			return "strike"
		return "windup" if _throws_at >= 1.0 or enemy.attack_progress() < _arm_falls_at else "strike"
	if _strike_age >= 0.0:
		_strike_age += delta
		if _hauling and _strike_age >= STRIKE_HOLD:
			_strike_age = STRIKE_HOLD
			return "haul"
		if phase != "" or _strike_age < STRIKE_HOLD:
			return "strike"
		if _pose == "strike":
			_strike_age = STRIKE_HOLD
		if _strike_age < STRIKE_HOLD + SPENT_HOLD or (kind in SLUMPS and enemy.call(&"strike_held")):
			return "spent"
		_strike_age = -1.0
	if _answer != "":
		var left: bool = fposmod(_clock, SWING[_answer] * 2.0) < SWING[_answer] if SWING.has(_answer) else _answer_left
		return _answer + LEFT if left else _answer
	var working: bool = enemy.at_work()
	if _was_working and not working:
		_notice_left = NOTICE_HOLD
	_was_working = working
	if working:
		return "work" if fposmod(_clock, 2.4) < 1.3 else REST
	if _notice_left > 0.0:
		_notice_left -= delta
		return "notice"
	return REST


func _warned() -> float:
	var run: float = enemy.call(&"windup_run") if kind in OUTLASTS_WARNING else -1.0
	return run if run >= 0.0 else float(enemy.attack_progress())


# Counts down to the hit in the wind-up and on from it in the blow.
func _keep_time(delta: float) -> void:
	if _pose != "windup":
		_beat += delta
		return
	var now := _warned()
	# A clock that jumps or stands still for a tick tells nothing.
	var pace := minf(_pace, (now - _progress) / delta)
	_pace = (now - _progress) / delta
	_progress = now
	if pace <= 0.0 or _reach < 1.0:
		return
	# The next tick is the one that counts as the hit when the warning is over in this one.
	_beat = (now - 1.0) / pace + delta
	# What throws has swung already when its shot leaves.
	_led = not WHIRLS.has(kind) and _beat > -LEAD_S * float(_row.weight) and String(_row.table.load) == "" and not _row.throws


# How far along the wind-up is, as the ratchet shows it, for a part that moves so late.
func _pull(late: float) -> float:
	var trail: float = CLIMB_TRAIL * _row.trail
	var cocked := COCKED * _throws_at * (SWING_AT if _row.throws else 1.0) - trail
	var teeth := clampf((_progress - trail * late) / cocked, 0.0, 1.0) * TEETH
	return (floorf(teeth) + smoothstep(0.0, PULL, fposmod(teeth, 1.0))) / TEETH


# How far a part that moves so late is on its way into the blow. 1 is there, and past it it swings on.
func _blow(late: float, lands: bool) -> float:
	var from := -LEAD_S * float(_row.weight) * (1.0 - late) if _led else FOLLOW_S * late * float(_row.trail)
	var there: float = REACH.strike * sqrt(late) if _led else from + REACH.strike
	if _beat < there:
		var way := clampf((_beat - from) / (there - from), 0.0, 1.0)
		return way * way
	var on := _beat - there
	var swing: float = _row.trail * SWING_ON * sin(on / (SWING_ON_S * float(_row.weight)) * TAU) * exp(-SWING_FADE * on) * EnemyMotion.motion_scale
	return 1.0 - absf(swing) if lands else 1.0 + swing


func _aim() -> void:
	var goal := _drawn_as(_pose)
	var blow := _drawn_as("strike")
	var near_off: PackedVector3Array = _drawn_as(_risen_from)[0]
	var near_rot: Array[Quaternion] = _drawn_as(_risen_from)[1]
	var winds := _pose == "windup"
	var throws: bool = winds and _row.throws
	var top: Array = _drawn_as("release") if throws else goal
	var trail: float = _row.trail
	if _pose == "haul":
		near_off = _drawn_as("heave")[0]
		near_rot = _drawn_as("heave")[1]
	for i in _off.size():
		var late: float = _row.late[i]
		var off: Vector3 = goal[0][i]
		var rot: Quaternion = goal[1][i]
		if winds:
			var pull := _pull(late)
			off = near_off[i].lerp(off, pull)
			rot = near_rot[i].slerp(rot, pull)
		elif _pose == "haul":
			off = near_off[i].lerp(off, 1.0 - _tug)
			rot = near_rot[i].slerp(rot, 1.0 - _tug)
		if throws:
			# The whole swing is over in the tick in which the shot leaves, and the wagon under it is there first.
			var from := lerpf(SWING_AT, 1.0, 0.4 * late * trail)
			var swing := clampf((_progress - from) / (lerpf(SWING_AT, 1.0, 1.0 - 0.5 * (1.0 - late) * trail) - from), 0.0, 1.0)
			off = off.lerp(top[0][i], swing * swing)
			rot = rot.slerp(top[1][i], swing * swing)
		var mix := _blow(late, _row.lands[i] > 0) if _pose == "strike" else smoothstep(TRAIL * trail * late, 1.0 - TRAIL * trail * (1.0 - late), _reach)
		_off[i] = _from_off[i].lerp(off, mix)
		_rot[i] = _from_rot[i].slerp(rot, mix)
		if winds:
			_wound_off[i] = _off[i]
			_wound_rot[i] = _rot[i]
			if _led:
				var sets_off := _blow(late, false)
				_off[i] = _off[i].lerp(blow[0][i], sets_off)
				_rot[i] = _rot[i].slerp(blow[1][i], sets_off)


# Wheels turn with the ground they cover. The body leans back when it pulls away and nods when it stops.
func travel(delta: float) -> void:
	var at := enemy.global_position
	if _last_at == Vector3.INF or delta <= 0.0:
		_last_at = at
		return
	var step := global_basis.orthonormalized().inverse() * (at - _last_at)
	_last_at = at
	if step.length_squared() > 4.0:
		return
	var loose := String(LOOSE_WHEEL.get(_answer, ""))
	if _answer_left and loose != "":
		loose = loose.left(-1) + "R"
	for i in _wheels.size():
		if _row.rolls[i] > 0.0:
			var free: bool = _answer == "hang" or _row.names[i] == loose
			var turned: float = FREE_SPIN * delta if free else step.z / _row.rolls[i]
			_wheels[i] = fposmod(_wheels[i] + turned, TAU)
	var speed := -step.z / delta
	# A stop within one tick pushes as hard at every frame rate.
	_push_room = minf(_push_room + PUSH_MAX * delta, JERK_MAX)
	var change := clampf(speed - _speed, -_push_room, _push_room)
	_push_room -= absf(change)
	var push := change / delta
	_speed = speed
	var sway := EnemyMotion.motion_scale
	var want := Vector2(push * LEAN, 0.0) * sway
	var swing := Spring.over(TURN_SPRING, SPRUNG_DAMP if _sprung_bone >= 0 else TURN_DAMP, delta)
	var gap := _lean - want
	_lean = (want + gap * swing.x + _lean_speed * swing.y).limit_length(LEAN_MAX)
	_lean_speed = gap * swing.z + _lean_speed * swing.w


# How far it leans on its springs, forward and sideways, in radians.
func leaning() -> Vector2:
	return _lean


# How fast it is drawn driving, forward.
func drawn_speed() -> float:
	return _speed


func _write() -> void:
	var root: int = _row.root
	var sway := EnemyMotion.motion_scale
	var shuffling: bool = SHUFFLE_SWAY.has(kind) and absf(_speed) > 0.25 and _pose != "windup" and _pose != "strike"
	var moving_flat: bool = absf(_speed) > 0.25 and _pose != "windup" and _pose != "strike" and _answer != "hang"
	var prop_walk: bool = kind == "prop_crew" and moving_flat
	var lamp_walk: bool = kind == "lamp_swarm" and moving_flat
	var gait := clampf(absf(_speed) / 3.8, 0.0, 1.35) * sway if shuffling else 0.0
	var flat_gait := clampf(absf(_speed) / 3.4, 0.0, 1.2) * sway if (prop_walk or lamp_walk) else 0.0
	var beat := fposmod(_clock * SHUFFLE_RATE, TAU)
	var step_side := tanh(sin(beat) * 3.5)
	var step_lift := pow(absf(cos(beat)), 0.7)
	var lag_side := tanh(sin(beat - 0.85) * 3.2)
	# Prop crew: ~1 short flat shove per second (zero roll/hop); roof load lags behind & pitches back 4-6 deg.
	var shove_phase := fposmod(_clock * 1.05, 1.0)
	var shove_push := (1.0 - exp(-shove_phase * 8.0)) * (1.0 - shove_phase) * 0.16 * flat_gait if prop_walk else 0.0
	var roof_lag := sin(maxf(0.0, shove_phase - 0.14) * TAU) * deg_to_rad(5.0) * flat_gait if prop_walk else 0.0
	# Lamp swarm: lamp nods & 3-phase turn-taking sway (arms/heads 120 deg apart; feet stay grounded).
	var lamp_cycle := _clock * 5.2
	var sails: Dictionary = SAILS.get(kind, {})
	var beats := (0.0 if _pose in RED else 1.0) * sway
	if not sails.is_empty():
		_lean.y = bank * sway
	for i in _off.size():
		var off := _off[i]
		var rot := _rot[i]
		var bone_name := String(_row.names[i])
		if i == root:
			var shake := 0.0
			if _pose == "windup":
				shake = TREMBLE * _reach * sin(_clock * 70.0) * sway
			if _answer == "open" and clip_time < REEL_S:
				shake += REEL * sin(clip_time / REEL_S * REEL_TIMES * TAU) * (1.0 - clip_time / REEL_S) * sway
			if _strain > 0.0:
				shake += STRAIN * _strain * sin(_clock * 34.0) * sway
				off.y += STRAIN_LIFT * _strain * sway
			var jolt := sin(_clock * 23.0) * minf(absf(_speed), 8.0) * 0.0016 * sway
			if gait > 0.0:
				rot = Quaternion(Vector3.UP, step_side * SHUFFLE_YAW * gait) * Quaternion(Vector3.RIGHT, _lean.x + (step_lift - 0.5) * 0.08 * gait) * Quaternion(Vector3.BACK, _lean.y + shake + step_side * SHUFFLE_ROLL * gait) * rot
				off.y += step_lift * SHUFFLE_HOP * gait
			elif prop_walk:
				# Picture-only flat shove on the skids: no roll, no vertical hop.
				off.z -= shove_push
				rot = Quaternion(Vector3.RIGHT, _lean.x * 0.25) * Quaternion(Vector3.BACK, shake) * rot
			elif lamp_walk:
				var leg_turn := sin(lamp_cycle) * 0.07 * flat_gait
				var leg_push := absf(cos(lamp_cycle * 1.5)) * 0.06 * flat_gait
				off.z -= leg_push
				rot = Quaternion(Vector3.UP, leg_turn) * Quaternion(Vector3.RIGHT, _lean.x * 0.35 + sin(lamp_cycle * 1.5) * 0.025 * flat_gait) * Quaternion(Vector3.BACK, shake + cos(lamp_cycle) * 0.022 * flat_gait) * rot
			else:
				rot = Quaternion(Vector3.RIGHT, _lean.x + jolt) * Quaternion(Vector3.BACK, _lean.y + shake) * rot
				off.y += absf(jolt) * 1.5
		elif prop_walk and bone_name == "PropCanopy":
			rot = Quaternion(Vector3.RIGHT, roof_lag) * Quaternion(Vector3.BACK, sin(shove_phase * TAU - 0.6) * deg_to_rad(2.2) * flat_gait) * rot
		elif lamp_walk and bone_name == "Look":
			rot = Quaternion(Vector3.RIGHT, sin(lamp_cycle * 1.5 - 0.4) * deg_to_rad(9.0) * flat_gait) * rot
		elif lamp_walk and bone_name.begins_with("LampArm"):
			var idx := bone_name.right(1).to_int()
			var phase := lamp_cycle + float(idx) * TAU / 3.0
			rot = Quaternion(Vector3.RIGHT, sin(phase) * deg_to_rad(8.0) * flat_gait) * Quaternion(Vector3.UP, cos(phase) * deg_to_rad(6.0) * flat_gait) * rot
		elif lamp_walk and bone_name.begins_with("Lamp") and bone_name.length() == 5:
			var idx := bone_name.right(1).to_int()
			var phase := lamp_cycle + float(idx) * TAU / 3.0 - 0.55
			rot = Quaternion(Vector3.RIGHT, sin(phase) * deg_to_rad(10.0) * flat_gait) * rot
		elif i == _sway_bone and gait > 0.0:
			rot = Quaternion(Vector3.BACK, -lag_side * SHUFFLE_LAG_ROLL * gait) * Quaternion(Vector3.RIGHT, sin(beat * 2.0 - 0.7) * SHUFFLE_LAG_PITCH * gait) * rot
		elif i == _sprung_bone:
			rot = Quaternion(Vector3.RIGHT, _lean.x * SPRUNG) * Quaternion(Vector3.BACK, _lean.y * SPRUNG) * rot
		elif i == _head_bone:
			rot = Quaternion(Vector3.UP, _head.x) * Quaternion(Vector3.RIGHT, _head.y) * rot
		if _waits > 0.0 and WAITS[kind].parts.has(bone_name):
			rot = _waiting_turn(bone_name) * rot
		if i == _give_bone and _give != 0.0:
			if kind in HOISTED:
				off.y += _give
			else:
				rot = Quaternion(Vector3.UP, _give) * rot
		if _slides.has(i):
			off += _slides[i]
		if _stirs.has(bone_name):
			rot *= _stirs[bone_name][0]
			off += _stirs[bone_name][1]
		if bone_name == WHIRLS.get(kind, ""):
			rot = rot * Quaternion(Vector3.BACK, _whirl) * Quaternion(Vector3.RIGHT, _lag)
		elif bone_name == REELS.get(kind, ""):
			rot = Quaternion(Vector3.RIGHT, reeled) * rot
		if _spin != 0.0 and bone_name == SPINS_UP[kind]:
			rot *= Quaternion(Vector3.UP, _spin)
		elif not sails.is_empty():
			if bone_name.begins_with(sails.wing):
				rot *= Quaternion(Vector3.BACK, WING_BEAT * sin(_clock * WING_RATE) * (1.0 if bone_name.ends_with("R") else -1.0) * beats)
			elif bone_name.begins_with(sails.tail):
				rot *= Quaternion(Vector3.UP, TAIL_WAVE * sin(_clock * TAIL_RATE - 1.1 * bone_name.right(1).to_int()) * sway)
		if i == root:
			_planted = move_toward(_planted, _sunk(off, rot) * (smoothstep(0.0, 1.0, _reach) if _pose == "windup" else 1.0), PLANT * _tick) if _pose in PLANTED else maxf(0.0, _planted - UNPLANT * _tick)
			off.y += _planted
		if _wheels[i] != 0.0:
			rot *= Quaternion(Vector3.RIGHT, _wheels[i])
		if i == _head_bone:
			rot = _askew * rot
		skeleton.set_bone_pose_position(i, _row.origins[i] + _row.into[i] * off)
		skeleton.set_bone_pose_rotation(i, _row.into[i] * rot * _row.own[i])
	if not _dent.is_empty():
		_show_dent(skin, skin.global_transform.affine_inverse() * _dent_stand())
		skin.set_instance_shader_parameter("inst_dent_part", _dent.part)


# How deep its lowest foot would be in the ground with its body like this.
func _sunk(off: Vector3, rot: Quaternion) -> float:
	var low := 0.0
	var middle: float = _row.origins[_row.root].y + off.y
	for foot: Array in _row.feet:
		var bone: int = foot[0]
		var at: Vector3 = foot[1]
		if bone != _row.root:
			at += _off[bone]
		for joint: Array in foot[3]:
			var link: int = joint[0]
			var pivot: Vector3 = joint[1]
			at = pivot + _off[link] + _rot[link] * (at - pivot)
		low = minf(low, middle + (rot * at).y - float(foot[2]))
	return -low


# A hard knock tips the machine about its middle, and its foot would swing through the ground. So it rocks on the edge
# it tips over: this much higher, in its own metres.
func _rock_lift(delta: float) -> float:
	var pivot := get_parent() as Node3D
	var upright: bool = pivot.basis.y.y > UPRIGHT
	var hung: bool = enemy.hangs or _answer == "hang"
	if hung or (upright and not _rolling):
		_rolling = false
		if SAILS.has(kind) and not hung and _pose in SWOOPS:
			_lift = _off_the_ground(pivot, delta)
		else:
			_lift = move_toward(_lift, 0.0, EASES * delta) if SAILS.has(kind) else 0.0
			_skims = Vector3.INF
		return _lift
	var stands_on := Vector3(-_up.x / _up.y, _feet - _gap(), -_up.z / _up.y)
	var here: Vector3 = enemy.global_position
	if not _rolling:
		_rolls_on = stands_on
		_was_at = here
		_rolling = true
	# The ground stays where it is while the machine flies or falls: only a change of the ground itself is slowed.
	var went := here - _was_at
	_was_at = here
	_rolls_on.y += (_rolls_on.x * went.x + _rolls_on.z * went.z - went.y) / enemy.scale.y
	# What it holds under the ground while it stands upright, a shovel that digs, is no reason to lift it. Bowled over it
	# holds nothing there.
	var digs := smoothstep(BOWLED_OVER, UPRIGHT, pivot.basis.y.y)
	# A machine in the crowd's ranks stands without having swept the floor.
	var stands: bool = enemy.call(&"on_its_feet")
	var goal := stands_on
	if not (stands and pivot.basis.y.y > WALKS):
		goal = _ground_below(stands_on if stands else Vector3(_rolls_on.x, -GROUND_SEEK_M / enemy.scale.y, _rolls_on.z))
		if stands:
			goal = goal.lerp(stands_on, digs)
	var turn := Vector2(_rolls_on.x, _rolls_on.z).move_toward(Vector2(goal.x, goal.z), GROUND_TURN * delta)
	# A machine never falls past the ground it remembers: that goes down as fast as the machine, down to the real one.
	var falls := maxf(0.0, -went.y) / enemy.scale.y if goal.y < _rolls_on.y else 0.0
	_rolls_on = Vector3(turn.x, move_toward(_rolls_on.y, goal.y, GROUND_RISE * delta + falls), turn.y)
	var stood := transform * Transform3D(Basis.IDENTITY, _seat)
	var lift := maxf(0.0, _deep_under(pivot.transform * stood, _rolls_on) - (_deep_under(stood, stands_on) * digs if digs > 0.0 else 0.0))
	_lift = move_toward(_lift, lift, (LIFT_UP if lift > _lift else LIFT_DOWN) * delta)
	_rolling = not upright or _lift > 0.0 or not _rolls_on.is_equal_approx(stands_on)
	return _lift


# A dive ends with the middle of the machine close to the ground, and the machine hangs lower than that. So the drawing
# stops with its iron in the ground, while the fight goes on with the body where it was.
func _off_the_ground(pivot: Node3D, delta: float) -> float:
	var here := enemy.global_position.y
	var size := enemy.scale.y
	var went := enemy.global_position - _skims_from
	_skims_from = enemy.global_position
	var ground := _ground_below(Vector3(0.0, -GROUND_SEEK_M / size, 0.0))
	ground.y = here + ground.y * size
	# Over an edge the ground is there in one tick and gone in the next, so what it skims over follows no faster than this.
	# A slope goes on under it as it flies along.
	if _skims.is_finite():
		_skims.y += _skims.x * went.x + _skims.z * went.z
		var turn := Vector2(_skims.x, _skims.z).move_toward(Vector2(ground.x, ground.z), GROUND_TURN * delta)
		ground = Vector3(turn.x, move_toward(_skims.y, ground.y, GROUND_RISE * delta), turn.y)
	_skims = ground
	ground.y = (ground.y - here) / size
	return clampf(_deep_under(pivot.transform * transform * Transform3D(Basis.IDENTITY, _seat), ground) - BITES_M, 0.0, SKIMS_M)


# How far the drawing is moved off its seat, along the world's axes.
func lifted() -> Vector3:
	return global_basis.orthonormalized() * (skeleton.position - _seat)


# The ground under it as _rolls_on has it, from four spots round its middle; `otherwise` where there is none.
func _ground_below(otherwise: Vector3) -> Vector3:
	var middle: Vector3 = enemy.global_position
	var space := enemy.get_world_3d().direct_space_state
	var highs := PackedFloat32Array()
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var from := middle + way * GROUND_SPREAD_M + Vector3.UP * GROUND_FROM_M
		var struck := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * GROUND_SEEK_M, 1))
		highs.append(-INF if struck.is_empty() else (struck.position as Vector3).y - middle.y)
	var top := maxf(maxf(highs[0], highs[1]), maxf(highs[2], highs[3]))
	if top == -INF:
		return otherwise
	var across := GROUND_SPREAD_M * 2.0
	for i in highs.size():
		highs[i] = maxf(highs[i], top - across * tan(TILT_MAX))
	var rise := Vector2(highs[0] - highs[1], highs[2] - highs[3]) / across
	# Without the highest and the lowest: one spot on a stone does not lift the whole ground.
	highs.sort()
	return Vector3(rise.x, (highs[1] + highs[2]) * 0.5 / enemy.scale.y, rise.y)


# How far the drawn machine, seated like this, goes under a ground written as _rolls_on.
func _deep_under(stood: Transform3D, ground: Vector3) -> float:
	var up := Vector3(-ground.x, 1.0, -ground.z).normalized()
	return _deepest(stood, enemy.global_basis.orthonormalized().inverse() * up, ground.y * up.y)


# How far the drawn machine, seated like this, goes under a plane.
func _deepest(stands: Transform3D, up: Vector3, ground: float) -> float:
	var deep := 0.0
	for part: Array in _row.outline:
		var at := stands * skeleton.get_bone_global_pose(part[0])
		if ground - (at * (part[2] as Vector3)).dot(up) + part[3] <= deep:
			continue
		# The plane in the space of the bone: one product for each point.
		var way := up * at.basis
		var level := ground - at.origin.dot(up)
		for spot: Vector3 in part[1]:
			deep = maxf(deep, level - spot.dot(way))
	return deep


func _write_sizes() -> void:
	for part_name in _row.pieces:
		_shrink(_row.pieces[part_name].bone, 0.0 if _gone.has(part_name) or _lent.has(part_name) else float(_growing.get(part_name, 1.0)))
	_shrink(String(_row.table.load), 0.0 if _gone.has(LOAD) else _load)


# Moves one part on top of whatever pose it is in, until told otherwise: a drill that runs, a plate that rattles. Both
# along the part's own axes at rest.
func stir(bone_name: String, turn: Quaternion, shift := Vector3.ZERO) -> void:
	_stirs[bone_name] = [turn, shift]


# Has parts that came off grow out of their joints again.
func grow_back(part_names: Array, seconds: float) -> void:
	_grow_s = maxf(seconds, 0.001)
	for part_name: String in part_names:
		if _gone.erase(part_name):
			_growing[part_name] = 0.0
	_write_sizes()


func _grow(delta: float) -> void:
	if _growing.is_empty():
		return
	for part_name: String in _growing.keys():
		_growing[part_name] += delta / _grow_s
		if _growing[part_name] >= 1.0:
			var _whole := _growing.erase(part_name)
	_write_sizes()


# While `away`, the part is not drawn on it, because its owner shows it somewhere else.
func lend(part_name: String, away: bool) -> void:
	if away == _lent.has(part_name):
		return
	if away:
		_lent[part_name] = true
	else:
		_lent.erase(part_name)
	_write_sizes()


# A part that is not there is drawn too small to see.
func _shrink(bone_name: String, size: float) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone >= 0:
		skeleton.set_bone_pose_scale(bone, Vector3.ONE * maxf(size, 0.001))


# What can come off it, biggest first: {name, mesh, weight, rolls, tool, at}. `at` is where the part is
# now, in the world. "look" is the head with the lamp, "load" what it would have thrown. A tool is what the machine hits with; it still stands and drives without one.
func parts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for part_name in _row.pieces:
		if not _gone.has(part_name) and not _lent.has(part_name) and (part_name != LOAD or _load > 0.5):
			out.append(_part(part_name))
	return out


# Takes a part off with everything that hangs on it and hands it over, standing where it was.
# The caller puts it in the world and decides where it goes. Null if it is off already.
func take_off(part_name: String) -> Node3D:
	if _gone.has(part_name) or not _row.pieces.has(part_name) or (part_name == LOAD and _load <= 0.5):
		return null
	var row := _part(part_name)
	var loose := MeshInstance3D.new()
	loose.name = part_name
	loose.mesh = row.mesh
	loose.transform = row.at
	_dress(loose)
	loose.set_instance_shader_parameter("inst_chip", _chip)
	loose.set_instance_shader_parameter("inst_number", number)
	loose.set_instance_shader_parameter("inst_lamp", -1.0)
	if not _dent.is_empty() and skeleton.get_bone_name(_dent.bone) == String(_row.pieces[part_name].bone):
		_show_dent(loose, loose.transform.affine_inverse() * _dent_stand())
	_gone[part_name] = true
	var _stopped := _growing.erase(part_name)
	for other in _row.pieces:
		if not _gone.has(other) and _hangs_on(String(_row.pieces[other].bone), String(_row.pieces[part_name].bone)):
			var hung := take_off(other)
			if hung == null:
				continue
			hung.transform = loose.transform.affine_inverse() * hung.transform
			loose.add_child(hung)
	_write_sizes()
	return loose


func _part(part_name: String) -> Dictionary:
	var piece: Dictionary = _row.pieces[part_name]
	var bone := skeleton.find_bone(piece.bone)
	var turn: Quaternion = _row.own[bone].inverse()
	return {"name": part_name, "mesh": piece.mesh, "weight": piece.weight, "rolls": piece.rolls, "tool": piece.tool,
		"at": skeleton.global_transform * skeleton.get_bone_global_pose(bone) * Transform3D(Basis(turn), turn * (piece.heart as Vector3))}


func _hangs_on(bone_name: String, on: String) -> bool:
	var up := bone_name
	while up != "":
		if up == on:
			return true
		up = String(_row.table.parts[up][0])
	return false


# What the enemy asks of whatever plays its body.
func hit() -> void:
	var side := 1.0 if (int(_clock * 10.0) & 1) == 0 else -1.0
	_lean_speed += Vector2(HIT_KICK.x, HIT_KICK.y * side) * EnemyMotion.motion_scale


# Metal does not spring back: where the ball struck, the skin stays caved in along straight folds, and the head sits
# crooked. It lasts as long as the machine and goes with its pieces. A second blow makes the dent wider where it lands.
# `at` and `way` are in the world, `radius` is that of the machine.
func dent(at: Vector3, way: Vector3, radius: float) -> void:
	var into := skeleton.global_transform.affine_inverse()
	var wide: float = radius / skeleton.global_basis.get_scale().x * DENT.wide * (DENT.again if not _dent.is_empty() else 1.0)
	var struck := _metal_at(into * at, (into.basis * way).normalized(), wide)
	if struck.is_empty() or way.is_zero_approx():
		return
	var bone: int = struck.bone
	var spot: Vector3 = struck.at
	var frame := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
	_dent = {"bone": bone, "part": _bind_of(bone), "folds": fposmod(spot.dot(Vector3(7.0, 5.0, 3.0)), TAU), "at": spot, "way": (frame.basis.inverse() * way).normalized(),
		"wide": struck.wide}
	var turn := Vector3.UP.cross(into.basis * way)
	if _head_bone >= 0 and not turn.is_zero_approx():
		_askew = Quaternion(turn.normalized(), DENT.turn)
	_write()


# For the many that one blow strikes: the dent shows after the machine's own next step.
func dent_soon(at: Vector3, way: Vector3, radius: float) -> void:
	if not is_physics_processing():
		dent(at, way, radius)
		return
	var into := skeleton.global_transform.affine_inverse()
	_dent_due = [into * at, into.basis * way, radius]


# The dent that is still due. A body that is broken or let go has no step of its own left to make it in.
func dent_now() -> void:
	if _dent_due.is_empty():
		return
	var out_of := skeleton.global_transform
	var at: Vector3 = _dent_due[0]
	var way: Vector3 = _dent_due[1]
	var wide: float = _dent_due[2]
	_dent_due.clear()
	dent(out_of * at, out_of.basis * way, wide)


# The metal nearest to a place on the machine: {bone, at, wide} on that bone. A corner or an edge gives way first.
# Only the big sheets take a dent. A wheel, a tool, a lamp or a rod behind them keeps its shape, so the metal that
# carries one holds: near it the dent is small, or it lands a little further off, but always on the side that was struck.
func _metal_at(spot: Vector3, way: Vector3, wide: float) -> Dictionary:
	# Every machine of a kind has the same sheets.
	if not _row.has("sheets"):
		_row["sheets"] = _big_sheets()
	var best := {}
	var least := INF
	var deck: float = DECK.get(kind, -INF)
	for sheet: Array in _row.sheets:
		var bone: int = sheet[0]
		var into := skeleton.get_bone_global_pose(bone).affine_inverse()
		var local := into * spot
		var inward := into.basis * way
		var middle: Vector3 = sheet[2]
		var mounts := _mounts_on(bone)
		for point: Vector3 in sheet[1]:
			if (point - middle).dot(inward) > 0.0:
				continue
			var held := minf(wide, ((skeleton.get_bone_global_rest(bone) * point).y - deck) / DENT.reach)
			if held <= 0.0:
				continue
			for mount in mounts:
				held = minf(held, point.distance_to(mount) / DENT.reach)
			var cost := point.distance_to(local) + (wide - held) * DENT.small
			if cost < least:
				least = cost
				best = {"bone": bone, "at": point, "wide": held}
	return best


# The sheets that take a dent: [bone, its outermost points, its middle].
func _big_sheets() -> Array:
	var sheets := []
	var biggest := 0.0
	for part: Array in _row.outline:
		if part[0] == _head_bone or not _is_sheet(skeleton.get_bone_name(part[0])):
			continue
		var points: PackedVector3Array = part[1]
		var box := AABB(points[0], Vector3.ZERO)
		for point in points:
			box = box.expand(point)
		sheets.append([part[0], points, box.get_center(), box.get_volume()])
		biggest = maxf(biggest, box.get_volume())
	return sheets.filter(func(sheet: Array) -> bool: return float(sheet[3]) >= biggest * DENT.sheet)


# Where other parts are fixed to this one, in its own measure. What it only carries to throw is not fixed.
func _mounts_on(bone: int) -> PackedVector3Array:
	var into := skeleton.get_bone_global_pose(bone).affine_inverse()
	var mounts := PackedVector3Array()
	for part_name: String in _row.pieces:
		var other := skeleton.find_bone(_row.pieces[part_name].bone)
		if other != bone and part_name != LOAD and _hangs_on(skeleton.get_bone_name(other), skeleton.get_bone_name(bone)):
			@warning_ignore("return_value_discarded")
			mounts.append(into * skeleton.get_bone_global_pose(other).origin)
	return mounts


# A part that comes off by itself, and neither turns nor works nor is thrown.
func _is_sheet(bone_name: String) -> bool:
	if WELDED.has(kind):
		return bone_name == WELDED[kind]
	for part_name: String in _row.pieces:
		var piece: Dictionary = _row.pieces[part_name]
		if piece.bone == bone_name:
			return not (piece.rolls or piece.tool or part_name in NO_SHEET)
	return false


# The number the mesh knows a bone by.
func _bind_of(bone: int) -> int:
	if skin.skin == null:
		return bone
	for i in skin.skin.get_bind_count():
		if skin.skin.get_bind_bone(i) == bone or skin.skin.get_bind_name(i) == skeleton.get_bone_name(bone):
			return i
	return bone


func _dent_stand() -> Transform3D:
	var bone: int = _dent.bone
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone)


# The dent stays on its part however that moves. `into` leads from the bone to what is drawn.
func _show_dent(on: MeshInstance3D, into: Transform3D) -> void:
	var spot: Vector3 = _dent.at
	var blow: Vector3 = _dent.way
	var at := into * spot
	var size := into.basis.get_scale().x
	on.set_instance_shader_parameter("inst_dent", Vector4(at.x, at.y, at.z, float(_dent.wide) * size))
	var way: Vector3 = (into.basis * blow).normalized() * DENT.deep
	on.set_instance_shader_parameter("inst_dent_way", Vector4(way.x, way.y, way.z, _dent.folds))


func contact_held_s() -> float:
	return _hold


# Only what is drawn waits where it was struck. The body is already on its way, and a wind-up is never held.
func hold_contact(seconds: float) -> void:
	seconds = ContactHold.picture(seconds)
	if seconds <= 0.0 or _pose in ["windup", "strike"] or EnemyMotion.motion_scale <= 0.0:
		return
	_hold = seconds
	_held_age = 0.0
	_struck_at = (enemy.reaction_pivot as Node3D).global_position


func _hold_still(delta: float) -> void:
	if _held_age < 0.0:
		return
	var caught_up := 1.0 if _pose in ["windup", "strike"] else smoothstep(_hold, CATCH_UP, _held_age)
	(enemy.reaction_pivot as Node3D).global_position = _struck_at.lerp(enemy.global_position, caught_up)
	_held_age = -1.0 if caught_up >= 1.0 else _held_age + delta


# What it leaves behind is not its own business.
func die(_direction: Vector3, _land := Callable(), _wreck := {}, _late := 0.0) -> bool:
	return false


func follow_hulk(_hulk: Dictionary) -> void:
	pass


func is_procedural() -> bool:
	return true


func owns_bone(_skeleton: Skeleton3D, _bone: int) -> bool:
	return false


# The machine's current ground-tilt and lean relative to visual_root (without model yaw),
# so bolted equipment faces forward and rides flush in motion.
func chassis_tilt_transform() -> Transform3D:
	var slope := transform.basis * Basis(Vector3.UP, -_yaw)
	var lean := Basis(Vector3.RIGHT, _lean.x) * Basis(Vector3.BACK, _lean.y)
	return Transform3D(slope * lean, transform * (skeleton.position - _seat))


# Transform of a seat at height `mount_y` (relative to enemy center, feet at -half_height)
# rigidly carried by a moving skeleton bone such as ramp_flipper's RampPlate.
func bone_mount_transform(bone_name: String, mount_y: float, half_height: float) -> Transform3D:
	var idx := skeleton.find_bone(bone_name) if skeleton != null else -1
	if idx < 0:
		return chassis_tilt_transform()
	var seat_in_skel := Vector3(0.0, mount_y + half_height, 0.0)
	var rest_global := skeleton.get_bone_global_rest(idx)
	var pose_global := skeleton.get_bone_global_pose(idx)
	var delta_bone := pose_global * rest_global.affine_inverse()
	var at_in_parent := transform * (delta_bone * seat_in_skel)
	var bone_rot := (transform.basis * delta_bone.basis * Basis(Vector3.UP, -_yaw)).orthonormalized()
	var lean := Basis(Vector3.RIGHT, _lean.x) * Basis(Vector3.BACK, _lean.y)
	# Return a transform such that `result * Vector3(0, mount_y + half_height, 0) == at_in_parent`.
	var basis_out := bone_rot * lean
	var local_seat := Vector3(0.0, mount_y + half_height, 0.0)
	return Transform3D(basis_out, at_in_parent - basis_out * local_seat)


func state() -> Dictionary:
	return {"clip": clip, "time": clip_time, "dying": false}
