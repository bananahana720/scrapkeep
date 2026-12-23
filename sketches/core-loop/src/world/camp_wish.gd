extends Node

const Layout := preload("res://src/world/camp_layout.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# The wishes as Camp shows them: a post that stands empty while somebody wishes for what belongs on it, and the
# thing itself once it is home, at what it does every morning.

const NEAR_M := 15.0
const PUFFS := 9
const FIRST_OFF := 0.16
const CLOSER := -0.6
# What a thing can do in Camp, by the name its row gives.
const DOES := {"whistle": "_whistle", "spin": "_spin"}
# A ball sets a thing on a pole whirling each time it rolls by: radians a second at first, and how long until half of it is gone.
const WHIRL := 15.0
const WHIRL_HALF_S := 1.6

var hub
var _posts := {}
var _done := {}
var _whirl := 0.0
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
	_done.clear()
	var profile = hub.camp_store
	if profile == null:
		return
	var there: Array = hub.crew_standing()
	var homes: Array = Wishes.ids().filter(func(id: String): return Wishes.is_home(profile, id))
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
		_posts[id] = WishThing.post(hub.root, Layout.place(Vector3(at.x, hub.land.height(at.x, at.y), at.y), deg_to_rad(yard["yaw"])), id)
	for id: String in homes:
		var thing := WishThing.hang(_posts[id], id)
		if thing != null and not WishThing.stands(id):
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
	var ball: Vector3 = hub.to_local_point(hub.ball.shown_position()) if hub.ball != null else Vector3.INF
	for id: String in _posts:
		var far: bool = ball.distance_to(_posts[id].position) > NEAR_M
		if far and WishThing.stands(id):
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
	if MotionPrefs.reduced_motion:
		return
	_clock += delta
	_whirl *= pow(0.5, delta / WHIRL_HALF_S)
	for id: String in _posts:
		if WishThing.stands(id) and _posts[id].has_node("Thing"):
			(_posts[id].get_node("Thing") as Node3D).rotate_y((WishThing.breeze(_clock) + _whirl) * delta)


func _spin(_id: String) -> void:
	_whirl = WHIRL


func _whistle(id: String) -> void:
	hub.puff(_posts[id].position + Vector3.UP * WishThing.HANG_M, PUFFS)
	var audio = hub.game.audio()
	if audio != null:
		audio.play_at("bay_bell", _posts[id].global_position, 0.0, pitch(Wishes.mornings(hub.camp_store, id)), "SFX", "steam_whistle_rise")
