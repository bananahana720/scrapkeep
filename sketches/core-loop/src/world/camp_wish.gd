extends Node

const Layout := preload("res://src/world/camp_layout.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")

# The wishes as Camp shows them: a post that stands empty while somebody wishes for what belongs on it, and the
# thing itself once it is home, at what it does every morning.

const NEAR_M := 15.0
const PUFFS := 9
const FIRST_OFF := 0.16
const CLOSER := -0.6
# What a thing can do in Camp, by the name its row gives.
const DOES := {"whistle": "_whistle"}

var hub
var _posts := {}
var _done := {}


static func attach(to) -> void:
	var wish := new()
	wish.name = "Wishes"
	wish.hub = to
	to.root.add_child(wish)
	to.walk_entered.connect(wish.settle)


func settle() -> void:
	for id: String in _posts:
		_posts[id].queue_free()
	_posts.clear()
	_done.clear()
	var profile = hub.camp_store
	if profile == null:
		return
	var open := Wishes.open(profile)
	var changed := false
	for id: String in Wishes.ids():
		var home := Wishes.is_home(profile, id)
		if not home and (id != open or not id in hub.crew_standing()):
			continue
		var yard: Dictionary = Wishes.row(id).yard
		var at: Vector2 = yard.at
		_posts[id] = WishThing.post(hub.root, Layout.place(Vector3(at.x, hub.land.height(at.x, at.y), at.y), deg_to_rad(yard.yaw)))
		if not home:
			hub.ask(id, "wish_" + id, String(Wishes.row(id).wish))
			continue
		var thing := WishThing.hang(_posts[id], id)
		if thing != null:
			thing.rotation.y = PI * Wishes.mornings(profile, id)
		Wishes.wake(profile, id)
		if not Wishes.thanked(profile, id) and id in hub.crew_standing():
			hub.ask(id, "thanks_" + id, String(Wishes.row(id).thanks))
			Wishes.thank(profile, id)
		changed = true
	if changed:
		profile.transact(profile.save)


# The ids whose post stands in the yard, and whether their thing hangs on it.
func posts() -> Dictionary:
	var out := {}
	for id: String in _posts:
		out[id] = _posts[id].has_node("Thing")
	return out


func _process(_delta: float) -> void:
	if not hub.walking:
		return
	var ball: Vector3 = hub.to_local_point(hub.ball.shown_position()) if hub.ball != null else Vector3.INF
	for id: String in _posts:
		if _done.has(id) or not _posts[id].has_node("Thing") or ball.distance_to(_posts[id].position) > NEAR_M:
			continue
		_done[id] = true
		var does := String(DOES.get(Wishes.row(id).get("does", ""), ""))
		if does != "":
			call(does, id)


# It is a little off when it comes home, and somebody turns it closer to right every morning.
static func pitch(morning: int) -> float:
	return 1.0 + FIRST_OFF * pow(CLOSER, maxi(morning - 1, 0))


func _whistle(id: String) -> void:
	hub.puff(_posts[id].position + Vector3.UP * WishThing.HANG_M, PUFFS)
	var audio = hub.game.audio()
	if audio != null:
		audio.play_at("bay_bell", _posts[id].global_position, 0.0, pitch(Wishes.mornings(hub.camp_store, id)), "SFX", "steam_whistle_rise")
