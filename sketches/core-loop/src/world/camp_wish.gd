extends Node

const Layout := preload("res://src/world/camp_layout.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

# The wishes as Camp shows them: a post that stands empty while somebody wishes for what belongs on it, and the
# thing itself once it is home, at what it does every morning.

const NEAR_M := 15.0
const PUFFS := 9
const FIRST_OFF := 0.16
const CLOSER := -0.6
# What a thing can do in Camp, by the name its row gives.
const DOES := {"whistle": "_whistle", "spin": "_spin", "sit": "_sit", "gauge": "_gauge", "horn": "_horn", "bell": "_bell", "peg": "_peg"}
# How long somebody takes to put their whole weight on a seat of their own, in seconds.
const SIT_S := 6.0
# A ball sets a thing on a pole whirling each time it rolls by: radians a second at first, and how long until half of it is gone.
const WHIRL := 15.0
const WHIRL_HALF_S := 1.6
# Once in a turn its bright side throws the light back, so that it is found from anywhere in the yard.
const FLASH_SHARP := 26.0

var hub
var _posts := {}
var _done := {}
var _whirl := 0.0
var _flashes := {}
# How far along everybody is who sits down right now, 0 to 1.
var _sitting := {}
var _clock := 0.0


static func attach(to) -> void:
	var wish := new()
	wish.name = "Wishes"
	wish.hub = to
	to.root.add_child(wish)
	to.walk_entered.connect(wish.settle)
	to.pilot_quipped.connect(wish._on_said)


func settle() -> void:
	for id: String in _posts:
		_posts[id].queue_free()
	_posts.clear()
	_flashes.clear()
	_done.clear()
	_sitting.clear()
	var profile = hub.camp_store
	if profile == null:
		return
	var there: Array = hub.crew_standing()
	var homes: Array = Wishes.ids().filter(func(id: String): return Wishes.is_home(profile, id))
	for id: String in Wishes.ids().filter(func(id: String): return WishThing.is_seat(id) and not id in homes):
		hub.seat_crew(id)
	var fresh: Array = homes.filter(func(id: String): return id in there and not Wishes.thanked(profile, id))
	var open := Wishes.open(profile)
	# Its post stands empty even while the pilot who wishes is out at the gate and says nothing.
	var waits: Array = [open] if open != "" else []
	if homes.is_empty() and waits.is_empty():
		return
	profile.transact(func() -> bool:
		for id: String in homes:
			Wishes.wake(profile, id)
		if open in there:
			Wishes.visit(profile, open)
		# Whoever has no thanks to say has said it by saying nothing.
		for id: String in fresh:
			if _line(id, "thanks") == "":
				Wishes.thank(profile, id)
		return profile.save())
	for id: String in homes + waits:
		var yard: Dictionary = Wishes.row(id)["yard"]
		var at: Vector2 = yard["at"]
		var foot := Layout.place(Vector3(at.x, hub.land.height(at.x, at.y), at.y), deg_to_rad(yard["yaw"]))
		foot = foot.scaled_local(Vector3.ONE * float(yard.get("tall", 1.0)))
		_posts[id] = WishThing.arm(hub.root, foot) if WishThing.is_seat(id) else WishThing.post(hub.root, foot, id, float(yard.get("pole", WishThing.POST_M)))
	for id: String in homes:
		var thing := WishThing.hang(_posts[id], id, true)
		if thing == null:
			continue
		if WishThing.is_seat(id):
			# So far they only perch on it.
			_weigh(id, 1.0 if MotionPrefs.reduced_motion else 0.0)
			continue
		if WishThing.stands(id) or WishThing.glints(id):
			_flashes[id] = WishThing.add_flash(_posts[id])
		if not WishThing.stands(id):
			thing.rotation.y = PI * (Wishes.mornings(profile, id) - 1)
	for id: String in fresh:
		hub.ask(id, "thanks_" + id, _line(id, "thanks"))
	if open in there and Wishes.due(profile, open):
		hub.ask(open, "wish_" + open, _line(open, "wish"))


static func _line(id: String, which: String) -> String:
	return String(Wishes.row(id).get(which, ""))


# A line counts once it is spoken, not when the walk begins.
func _on_said(_speaker: String, row_id: String, _words: String) -> void:
	var profile = hub.camp_store
	for id: String in _posts:
		if profile != null and row_id in ["wish_" + id, "thanks_" + id]:
			profile.transact(func() -> bool:
				if row_id.begins_with("wish_"):
					Wishes.heard(profile, id)
				else:
					Wishes.thank(profile, id)
				return profile.save())
			return


# The ids whose post stands in the yard, and whether their thing hangs on it.
func posts() -> Dictionary:
	var out := {}
	for id: String in _posts:
		out[id] = _posts[id].has_node("Thing")
	return out


# The post of one of them in the yard, or null.
func post_of(id: String) -> Node3D:
	return _posts.get(id)


func _process(delta: float) -> void:
	if not hub.walking:
		return
	_turn(delta)
	for id: String in _sitting.keys():
		_sitting[id] = minf(_sitting[id] + delta / SIT_S, 1.0)
		_weigh(id, smoothstep(0.0, 1.0, _sitting[id]))
		if _sitting[id] >= 1.0:
			_sitting.erase(id)
	var ball: Vector3 = hub.to_local_point(hub.ball.shown_position()) if hub.ball != null else Vector3.INF
	for id: String in _posts:
		var far: bool = ball.distance_to(_posts[id].position) > NEAR_M
		if far and WishThing.stands(id) and not WishThing.is_seat(id):
			_done.erase(id)
		if far or _done.has(id) or not _posts[id].has_node("Thing"):
			continue
		_done[id] = true
		var does := String(DOES.get(Wishes.row(id).get("does", ""), ""))
		if does != "":
			call(does, id)


# It is a little off when it comes home, and somebody turns it closer to right every morning.
static func pitch(morning: int) -> float:
	return 1.0 + FIRST_OFF * pow(CLOSER, maxi(morning - 1, 0))


func _turn(delta: float) -> void:
	var still := MotionPrefs.reduced_motion
	_clock += delta
	_whirl *= pow(0.5, delta / WHIRL_HALF_S)
	for id: String in _flashes:
		var thing := _posts[id].get_node("Thing") as Node3D
		if not WishThing.turns(id):
			WishThing.shine(_flashes[id], thing, WishThing.glint(_clock, still))
			continue
		if not still:
			thing.rotate_y((WishThing.breeze(_clock) + _whirl) * delta)
		_light(id, thing, still)


# A star of light on the side of the thing that faces the lens, bright for the moment its polished blade comes round.
func _light(id: String, thing: Node3D, still: bool) -> void:
	var star: MeshInstance3D = _flashes[id]
	var lens := star.get_viewport().get_camera_3d()
	if lens == null:
		return
	var way: Vector3 = _posts[id].global_transform.affine_inverse() * lens.global_position
	WishThing.shine(star, thing, flash(angle_difference(atan2(way.x, way.z), thing.rotation.y), still))


# How large the star is, by how far the polished blade is turned away from the lens.
static func flash(away: float, still: bool) -> float:
	return FlashGuard.info(WishThing.GLEAM if still else pow(maxf(cos(away), 0.0), FLASH_SHARP))


# The seat sinks under them and holds.
func _sit(id: String) -> void:
	if MotionPrefs.reduced_motion or not id in hub.crew_standing():
		return
	_sitting[id] = 0.0
	var audio = hub.game.audio()
	if audio != null:
		audio.play_at("bay_bell", _posts[id].global_position, -6.0, 0.8, "SFX", "guard_creak")


func _weigh(id: String, much: float) -> void:
	var post: Node3D = _posts[id]
	hub.seat_crew(id, Layout.place(post.transform * WishThing.give(post, much if id in hub.crew_standing() else 0.0), post.rotation.y))


func _spin(_id: String) -> void:
	_whirl = WHIRL


# Where a thing lets its steam off: at its own top, which hangs clear of the post.
func mouth(id: String) -> Vector3:
	var post: Node3D = _posts[id]
	var thing := post.get_node_or_null("Thing") as Node3D
	return post.transform * (thing.position if thing != null else Vector3.UP * float(post.get_meta("pole")))


func _whistle(id: String) -> void:
	hub.puff(mouth(id), PUFFS)
	var audio = hub.game.audio()
	if audio != null:
		audio.play_at("bay_bell", _posts[id].global_position, 0.0, pitch(Wishes.mornings(hub.camp_store, id)), "SFX", "steam_whistle_rise")


func _ring_wish(id: String, db: float, rate: float, cue: String, puffs := 0) -> void:
	var post: Node3D = _posts[id]
	var hub_obj: Object = hub
	if puffs > 0:
		hub_obj.call("puff", mouth(id), puffs)
	var game_obj: Object = hub_obj.get("game")
	var audio_obj: Object = game_obj.call("audio") if game_obj != null else null
	if audio_obj != null:
		audio_obj.call("play_at", "bay_bell", post.global_position, db, rate, "SFX", cue)


func _gauge(id: String) -> void:
	_ring_wish(id, -7.0, 1.45, "bay_bell_ring")


func _horn(id: String) -> void:
	_ring_wish(id, -2.0, 0.72, "steam_whistle_rise", 6)


func _bell(id: String) -> void:
	_ring_wish(id, -4.0, 0.92, "bay_bell_ring")


func _peg(id: String) -> void:
	_ring_wish(id, -9.0, 1.25, "guard_creak")
