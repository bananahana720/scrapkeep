extends Node

const Layout := preload("res://src/world/camp_layout.gd")
const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const SalvageMesh := preload("res://src/world/camp_salvage_mesh.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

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
# Once in a turn its bright side throws the light back, so that it is found from anywhere in the yard.
const FLASH := Color("ffc58a")
const FLASH_M := 1.5
const FLASH_SHARP := 26.0
# What is left of it when nothing moves: a still gleam.
const GLEAM := 0.3

var hub
var _posts := {}
var _done := {}
var _whirl := 0.0
var _flashes := {}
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
		var foot := Layout.place(Vector3(at.x, hub.land.height(at.x, at.y), at.y), deg_to_rad(yard["yaw"]))
		_posts[id] = WishThing.post(hub.root, foot.scaled_local(Vector3.ONE * float(yard.get("tall", 1.0))), id, float(yard.get("pole", WishThing.POST_M)))
	for id: String in homes:
		var thing := WishThing.hang(_posts[id], id, true)
		if thing != null and WishThing.stands(id):
			_flashes[id] = _add_flash(_posts[id], thing)
		elif thing != null:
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
	var still := MotionPrefs.reduced_motion
	_clock += delta
	_whirl *= pow(0.5, delta / WHIRL_HALF_S)
	for id: String in _flashes:
		var thing := _posts[id].get_node("Thing") as Node3D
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
	way.y = 0.0
	way = way.normalized()
	star.position = thing.position - Vector3.UP * float(thing.get_meta("high")) * 0.42 + way * 0.75
	var bright := flash(angle_difference(atan2(way.x, way.z), thing.rotation.y), still)
	star.visible = bright > 0.02
	star.scale = Vector3.ONE * maxf(bright, 0.02)


# How large the star is, by how far the polished blade is turned away from the lens.
static func flash(away: float, still: bool) -> float:
	return FlashGuard.info(GLEAM if still else pow(maxf(cos(away), 0.0), FLASH_SHARP))


# Four thin points, full in the middle and gone at their ends.
func _add_flash(post: Node3D, thing: Node3D) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var tip := Vector3(cos(k * PI / 4.0), sin(k * PI / 4.0), 0.0) * (FLASH_M if k % 2 == 0 else FLASH_M * 0.16)
		var next := Vector3(cos((k + 1) * PI / 4.0), sin((k + 1) * PI / 4.0), 0.0) * (FLASH_M if k % 2 == 1 else FLASH_M * 0.16)
		for corner: Array in [[Vector3.ZERO, 1.0], [next, 0.0], [tip, 0.0]]:
			tool.set_color(Color(FLASH, corner[1]))
			tool.add_vertex(corner[0])
	var look := SalvageMesh.paint(true)
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.disable_fog = true
	var star := MeshInstance3D.new()
	star.name = "Flash"
	star.mesh = tool.commit()
	star.material_override = look
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star.visible = false
	post.add_child(star)
	return star


func _spin(_id: String) -> void:
	_whirl = WHIRL


func _whistle(id: String) -> void:
	hub.puff(_posts[id].position + Vector3.UP * WishThing.HANG_M, PUFFS)
	var audio = hub.game.audio()
	if audio != null:
		audio.play_at("bay_bell", _posts[id].global_position, 0.0, pitch(Wishes.mornings(hub.camp_store, id)), "SFX", "steam_whistle_rise")
