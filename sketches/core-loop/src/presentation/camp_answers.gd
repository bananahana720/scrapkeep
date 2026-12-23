extends Node3D

# What the ball touches in Camp answers as itself: the fire throws sparks and its kettle swings, the lockers rattle, the
# generator coughs and the lamps dip. Light things have no hold on a ball at speed: they go up over it and come down
# where they stood. Heavy ones stop it as any wall does. A nudge answers less than a ram, and nothing breaks.

const Layout := preload("res://src/world/camp_layout.gd")
const Breath := preload("res://src/world/camp_breath.gd")
const PropHeaves := preload("res://src/presentation/prop_heaves.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")

const KIND := "camp_answer"
const NUDGE_SPEED := 0.8
const FULL_SPEED := 15.0
# A ram, as against a nudge: from this share on it also throws something off.
const RAM := 0.4
const DB := [-9.0, 2.0]
const PITCH := [1.12, 0.94]
const TOUCH_M := 0.1
const LEAVE_M := 0.4
# From this speed on a light thing makes way. Its body is gone this long before the ball is there.
const GIVE_SPEED := 5.0
const GIVE_LEAD_S := 0.12
const GIVE_M := 0.6
# Behind a fast ball it stays away until the camera is through as well.
const BACK_M := 12.0
const NEAR_M := 26.0
const CALM_SHARE := 0.25
const FLARE_REST := 2.6
const FLARE := 1.5
const DIP_REST := 3.2
const PREWARM_AT := Vector3(0.0, -60.0, 0.0)

# Whoever sits in the ball's way hops aside and comes back once it is through.
const HOP_SPEED := 2.5
const HOP_LEAD_S := 0.6
const HOP_ROOM_M := 2.0
const HOP_M := 2.4
const HOP_S := 0.2
const HOP_HIGH := 0.5
const HOP_WAIT_S := 0.9
const HOP_SEAT := 0.55

# place: which of the yard's places, and `in` the part of it that is meant. `light` makes way. `parts` turn on their own:
# how far at a full ram, how fast they swing, how soon they rest, round which axis (without one they give way along the
# ball's push), and `shut` for a door that stops at its frame. "" is the whole thing. `off` is what a ram throws off. `db` evens out how loud the sample is.
const ROWS := {
	"fire": {"sound": "slag_sizzle", "at": Vector3(0.0, 2.2, 0.0), "flare": true, "off": [["brass_spark", 16], ["cache_ember", 24]],
		"parts": {"Kettle": {"amp": 0.75, "rate": 5.2, "rest": 0.9}}},
	"wagon": {"sound": "destructible_timber", "db": -4.0, "off": [["slam_dust", 14]],
		"parts": {"": {"amp": 0.045, "rate": 7.5, "rest": 1.6}, "Door": {"amp": 0.8, "rate": 3.4, "rest": 0.9, "axis": Vector3.UP, "shut": -1.0}}},
	"lockers": {"light": true, "sound": "chain_crash", "db": 5.0, "off": [["slam_dust", 12]],
		"parts": {"Door0": {"amp": 1.0, "rate": 4.6, "rest": 1.3, "axis": Vector3.DOWN, "shut": 0.0},
			"Door3": {"amp": 1.3, "rate": 4.1, "rest": 1.2, "axis": Vector3.DOWN, "shut": 0.0},
			"Door4": {"amp": 0.8, "rate": 5.2, "rest": 1.4, "axis": Vector3.DOWN, "shut": 0.0}}},
	"generator": {"sound": "wear_sputter", "db": 7.0, "smoke": "smoke", "dip": true, "off": [["brass_spark", 6]],
		"parts": {"": {"amp": 0.09, "rate": 24.0, "rest": 2.4}}},
	"music": {"sound": "lounge_flip", "off": [["brass_spark", 5]],
		"parts": {"": {"amp": 0.1, "rate": 11.0, "rest": 2.2}, "Horn": {"amp": 0.5, "rate": 15.0, "rest": 1.8}, "Record": {"hop": 0.7, "rate": 9.0, "rest": 3.0}}},
	"radio": {"light": true, "sound": "zipline_snap", "off": [["slam_dust", 8]], "parts": {}},
	"board": {"light": true, "sound": "destructible_wood", "off": [["slam_dust", 8]],
		"parts": {"Papers": {"amp": 0.7, "rate": 13.0, "rest": 1.5, "axis": Vector3.LEFT, "shut": 0.0}}},
	"pen": {"light": true, "sound": "clank", "off": [["slam_dust", 14]], "parts": {}},
	"bench": {"place": "pen", "in": "Bench", "sound": "bench_clank", "off": [["slam_dust", 8]],
		"parts": {"": {"amp": 0.16, "rate": 13.0, "rest": 2.8}}},
	"slab": {"sound": "line_twang", "db": 3.0, "at_hit": true, "off": [["crack_debris", 14]],
		"parts": {"Rods": {"amp": 0.24, "rate": 24.0, "rest": 2.0}}},
}
const DOWN_SOUND := "anchor_clunk"

var hub
var _things := {}
var _was := Vector3.ZERO
var _flare := 0.0
var _dip := 0.0
var _flames: Node3D
var _flames_size := Vector3.ONE
var _crew := {}


class Swing:
	var node: Node3D
	var spec: Dictionary
	var base: Transform3D
	var axis := Vector3.RIGHT
	var x := 0.0
	var v := 0.0

	func kick(share: float, along: Vector3) -> void:
		if spec.has("axis"):
			axis = spec["axis"]
		elif absf(x) < 0.02 * reach():
			axis = Vector3.UP.cross(along).normalized() if along.length() > 0.01 else Vector3.RIGHT
		v = clampf(v + reach() * float(spec["rate"]) * share, 0.0, reach() * float(spec["rate"]))

	func reach() -> float:
		return float(spec.get("amp", spec.get("hop", 1.0)))

	# The exact swing of a spring that comes to rest, so that it is the same at any frame rate.
	func step(delta: float) -> void:
		var rest: float = spec["rest"]
		var rate: float = spec["rate"]
		var w := sqrt(maxf(rate * rate - rest * rest, 0.01))
		var fade := exp(-rest * delta)
		var c := cos(w * delta)
		var s := sin(w * delta)
		var next := fade * (x * c + (v + rest * x) / w * s)
		v = fade * (v * c - (rest * v + rate * rate * x) / w * s)
		x = next
		var stop: float = spec.get("shut", -INF if spec.has("amp") else 0.0)
		if x < stop:
			x = stop
			v = absf(v) * 0.35
		if absf(x) < 0.002 * reach() and absf(v) < 0.02 * reach() * rate:
			x = 0.0
			v = 0.0
		var shown := x * (CALM_SHARE if MotionPrefs.reduced_motion else 1.0)
		node.transform = base.translated(Vector3.UP * shown) if spec.has("hop") else base * Transform3D(Basis(axis, shown), Vector3.ZERO)

	func rest() -> void:
		x = 0.0
		v = 0.0
		node.transform = base

	func still() -> bool:
		return x == 0.0 and v == 0.0


class Thing:
	var row: Dictionary
	var holder: Node3D
	var shell: Node3D
	var bodies: Array = []
	var layers: Array = []
	var box := AABB()
	var swings: Array[Swing] = []
	var heaves: PropHeaves
	var touching := false
	var gone := false
	var most := 0.0


static func attach(to) -> void:
	var answers := new()
	answers.name = "Answers"
	answers.hub = to
	to.root.add_child(answers)
	for id: String in ROWS:
		answers._take(id, ROWS[id])
	answers._ready_for_hits()


func thing_ids() -> Array:
	return _things.keys()


# In the thing's own metres, and where that is in the world.
func box_of(id: String) -> AABB:
	return _things[id].box


func frame_of(id: String) -> Transform3D:
	return (_things[id].holder as Node3D).global_transform


# The layers its bodies are on. 0 while it makes way.
func solids_of(id: String) -> Array:
	return _things[id].bodies.map(func(body: StaticBody3D) -> int: return body.collision_layer)


# What of it moves as one.
func shell_of(id: String) -> Node3D:
	return _things[id].shell


func makes_way(id: String) -> bool:
	return _things[id].row.get("light", false)


# How far it moves now, as a share of a full ram's swing.
func stir(id: String) -> float:
	var thing: Thing = _things[id]
	var most := 0.0
	for swing in thing.swings:
		most = maxf(most, absf(swing.x) / swing.reach())
	if thing.heaves != null and thing.heaves.live_count() > 0:
		most = maxf(most, 1.0 if thing.heaves.place_of(0).basis.get_euler().length() > 0.05 or thing.heaves.place_of(0).origin.length() > 0.05 else 0.0)
	return most


func still() -> bool:
	return _things.values().all(func(thing: Thing) -> bool:
		return thing.swings.all(func(swing: Swing) -> bool: return swing.still()) and (thing.heaves == null or thing.heaves.live_count() == 0))


func _take(id: String, row: Dictionary) -> void:
	var holder: Node3D = hub.yard.places[row.get("place", id)]
	if row.has("in"):
		holder = holder.get_node(row["in"])
	var thing := Thing.new()
	thing.row = row
	thing.holder = holder
	thing.shell = Node3D.new()
	thing.shell.name = "Shell"
	for child in holder.get_children():
		if child is StaticBody3D:
			thing.bodies.append(child)
			thing.layers.append((child as StaticBody3D).collision_layer)
		elif child is Node3D and not child is Light3D and String(child.name) not in ["Sockets", "Bench", "Foot", "Records"]:
			holder.remove_child(child)
			thing.shell.add_child(child)
	holder.add_child(thing.shell)
	thing.box = _box(thing.bodies)
	for part: String in row["parts"]:
		var swing := Swing.new()
		swing.node = thing.shell.get_node(part) if part != "" else thing.shell
		swing.base = swing.node.transform
		swing.spec = row["parts"][part]
		thing.swings.append(swing)
	if row.get("light", false):
		thing.heaves = PropHeaves.new()
		thing.heaves.shoved_m = 0.0
		thing.heaves.adopt(thing.shell, thing.box)
	if row.get("flare", false):
		_flames = thing.shell.get_node("Flames")
		_flames_size = _flames.scale
	_things[id] = thing


static func _box(bodies: Array) -> AABB:
	var out := AABB()
	for body: StaticBody3D in bodies:
		for solid: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			var part := body.transform * solid.transform * solid.shape.get_debug_mesh().get_aabb()
			out = part if not out.has_volume() else out.merge(part)
	return out


func _ready_for_hits() -> void:
	var presentation = hub.game.get("presentation")
	if presentation != null and presentation.juice != null:
		presentation.juice.bump_answered = answered
	hub.game.events.bumped.connect(_on_bumped)
	hub.walk_left.connect(_rest)
	# What a ram throws off is made now, and not in the frame of the first hit.
	for row: Dictionary in ROWS.values():
		for off: Array in row["off"]:
			FxLibrary.burst(hub.root, off[0], hub.root.position + PREWARM_AT, 1)


# The menu and the opening show the same Camp. So everything stands as it was built in the frame the walk ends.
func _rest() -> void:
	for thing: Thing in _things.values():
		for swing in thing.swings:
			swing.rest()
		if thing.heaves != null:
			thing.heaves.settle()
		thing.touching = false
		_set_solid(thing, true)
	_flare = 0.0
	_dip = 0.0
	_burn()
	hub.lamps.flicker(0.0, false)
	for id: String in _crew:
		var figure: Node3D = hub.crew_figure(id)
		if figure != null:
			figure.position = _crew[id]["home"]
	_crew.clear()


# Whether one of the things here speaks for itself where the ball hit. The plain thud then stays low.
func answered(at: Vector3) -> bool:
	return hub.walking and _things.values().any(func(thing: Thing) -> bool:
		return thing.box.grow(0.5).has_point(thing.holder.global_transform.affine_inverse() * at))


func _physics_process(delta: float) -> void:
	if not hub.walking:
		return
	var ball: Vector3 = hub.game.player.shown_position()
	var velocity: Vector3 = hub.game.player.state.velocity
	for id: String in _things:
		_step(_things[id], id, ball, velocity, delta)
	_was = velocity
	_mind_the_crew(delta, ball - hub.root.position, velocity)
	_flare *= exp(-FLARE_REST * delta)
	_dip *= exp(-DIP_REST * delta)
	_burn()


# The flames as high as they burn now.
func _burn() -> void:
	if _flames != null:
		_flames.scale = _flames_size * Vector3(1.0 + 0.25 * _flare, 1.0 + _flare, 1.0 + 0.25 * _flare)
		_flames.position.y = 0.62 + _flames.scale.y * 0.5
	hub.lamps.dip = _dip


func _step(thing: Thing, id: String, ball: Vector3, velocity: Vector3, delta: float) -> void:
	for swing in thing.swings:
		if not swing.still():
			swing.step(delta)
	var into := thing.holder.global_transform.affine_inverse()
	var here := into * ball
	if here.distance_to(thing.box.get_center()) > NEAR_M and (thing.heaves == null or thing.heaves.live_count() == 0):
		return
	var going := into.basis * velocity
	var nearest := here.clamp(thing.box.position, thing.box.end)
	var away := here - nearest
	if thing.heaves != null:
		_give_way(thing, going, away)
		for heave: Dictionary in thing.heaves.step(delta, here, going, Tuning.RADIUS):
			if heave["what"] == "up":
				_answer(thing, id, ball, going, clampf(float(heave["speed"]) / FULL_SPEED, RAM, 1.0))
			else:
				_sound(DOWN_SOUND, thing.holder.global_transform * thing.box.get_center(), clampf(float(heave["speed"]) / 12.0, 0.0, 1.0))
				hub.puff(hub.to_local_point(thing.holder.global_transform * (heave["at"] as Vector3)), 6, Breath.DUST)
	if thing.gone or thing.row.get("at_hit", false):
		return
	var far := away.length()
	if far > Tuning.RADIUS + LEAVE_M:
		thing.touching = false
	elif not thing.touching and far <= Tuning.RADIUS + TOUCH_M:
		var straight := -(into.basis * _was).dot(away.normalized() if far > 0.01 else -going.normalized())
		if straight >= NUDGE_SPEED:
			thing.touching = true
			_answer(thing, id, ball, into.basis * _was, clampf(straight / FULL_SPEED, 0.0, 1.0))


# The slab is also a ramp, and a ball that rolls up it touches it all the way. Only a knock counts there.
func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	if not hub.walking:
		return
	for id: String in _things:
		var thing: Thing = _things[id]
		if thing.row.get("at_hit", false):
			var into := thing.holder.global_transform.affine_inverse()
			if thing.box.grow(0.5).has_point(into * at):
				_answer(thing, id, at, into.basis * -normal, clampf(speed / FULL_SPEED, 0.0, 1.0))


func _give_way(thing: Thing, going: Vector3, away: Vector3) -> void:
	var speed := Vector2(going.x, going.z).length()
	var far := away.length() - Tuning.RADIUS
	var comes := speed >= GIVE_SPEED and going.dot(away) < 0.0 and far <= speed * GIVE_LEAD_S + GIVE_M
	# Its body comes back only when the ball is out of it.
	var room := BACK_M if speed >= GIVE_SPEED else (LEAVE_M if thing.heaves.live_count() > 0 else TOUCH_M)
	var gone := comes or (thing.gone and far < room)
	if gone == thing.gone:
		return
	_set_solid(thing, not gone)


func _set_solid(thing: Thing, solid: bool) -> void:
	thing.gone = not solid
	for k in thing.bodies.size():
		(thing.bodies[k] as StaticBody3D).collision_layer = thing.layers[k] if solid else 0


func _answer(thing: Thing, id: String, at: Vector3, push: Vector3, share: float) -> void:
	var row := thing.row
	_sound(row["sound"], at, share, row.get("db", 0.0))
	for swing in thing.swings:
		swing.kick(maxf(share, 0.12), Vector3(push.x, 0.0, push.z))
	if row.get("flare", false):
		_flare = maxf(_flare, FLARE * share * (CALM_SHARE if MotionPrefs.reduced_motion else 1.0))
	if row.get("dip", false):
		_dip = maxf(_dip, share)
	if row.has("smoke"):
		hub.puff(hub.yard.point(id, row["smoke"]), ceili(Breath.MOST * share), Breath.SOOT)
	if share < RAM:
		return
	if not MotionPrefs.reduced_motion:
		var from: Vector3 = thing.holder.global_transform * (row["at"] as Vector3) if row.has("at") else at
		for off: Array in row["off"]:
			FxLibrary.burst(hub.root, off[0], from, ceili(float(off[1]) * share))
	hub.trigger_camp_reaction(id, at)


func _sound(sound: String, at: Vector3, share: float, db := 0.0) -> void:
	var audio = hub.game.audio()
	if audio != null:
		audio.play_at(KIND, at, lerpf(DB[0], DB[1], share) + db, lerpf(PITCH[0], PITCH[1], share), "SFX", sound)


func _mind_the_crew(delta: float, here: Vector3, velocity: Vector3) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	for id: String in Layout.AWAY:
		var figure: Node3D = hub.crew_figure(id)
		if figure == null or not figure.visible:
			continue
		var seat: Dictionary = _crew.get_or_add(id, {"home": figure.position, "to": Vector3.ZERO, "wait": 0.0, "t": 0.0})
		var home: Vector3 = seat["home"]
		var off := Vector3(home.x - here.x, 0.0, home.z - here.z)
		if off.length() < HOP_ROOM_M and float(seat["t"]) > 0.0:
			seat["wait"] = HOP_WAIT_S
		elif speed >= HOP_SPEED:
			var ahead := off.dot(flat / speed)
			var beside := off - flat / speed * ahead
			if ahead > 0.0 and ahead < HOP_ROOM_M + speed * HOP_LEAD_S and beside.length() < HOP_ROOM_M:
				if float(seat["t"]) == 0.0:
					seat["to"] = _free_side(home, flat / speed, beside)
				seat["wait"] = HOP_WAIT_S
		seat["wait"] = maxf(float(seat["wait"]) - delta, 0.0)
		var before: float = seat["t"]
		seat["t"] = move_toward(before, 1.0 if float(seat["wait"]) > 0.0 else 0.0, delta / HOP_S)
		var t: float = seat["t"]
		if t == before:
			continue
		var over := 0.0 if MotionPrefs.reduced_motion else HOP_HIGH * sin(PI * t)
		figure.position = home.lerp(seat["to"], smoothstep(0.0, 1.0, t)) + Vector3.UP * over


# Away from the ball's line, unless something stands there.
func _free_side(home: Vector3, way: Vector3, beside: Vector3) -> Vector3:
	var side := way.cross(Vector3.UP).normalized()
	if beside.dot(side) < 0.0:
		side = -side
	for one: float in [1.0, -1.0]:
		var to := home + side * HOP_M * one
		to.y = hub.land.height(to.x, to.z) + HOP_SEAT
		var world: Vector3 = hub.root.position + to
		if not _things.values().any(func(thing: Thing) -> bool:
				return thing.box.grow(0.7).has_point(thing.holder.global_transform.affine_inverse() * world)):
			return to
	return home + side * HOP_M
