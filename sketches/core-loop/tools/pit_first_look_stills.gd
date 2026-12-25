extends "res://tools/pit_warden_stills.gd"

# What a player who comes to the Pit's Warden for the first time has in the picture: the ball in its usual place, the
# game's own camera and everything the HUD shows. Asleep from afar, then awake, turned away, and beside him.
#   godot --path sketches/core-loop --fixed-fps 60 --resolution 1280x720 \
#     --script res://tools/pit_first_look_stills.gd -- --out=<absolute folder>
# `--only=c_40m,g_beside_him` draws those alone, awake, in that order, once his name's card has gone from the side.
# `--cage-first` shows the fight whose first step is a ram on the cage.
# LOOK lines say how far the ball is from the mark, which sign stands in the picture and which at its edge.

const LET_IT_SETTLE := 50
const SIZE := Vector2i(1280, 720)
# The card that names the place comes on entry, hundreds of metres before the hoist is in sight.
const CARD_FRAMES := 1800
const NAME_CARD_FRAMES := 480
# Metres out, metres to the side, and how far the ball is turned from the tower.
const VIEWS := {
	"a_130m": [128.0, 14.0, 0.0], "b_60m": [98.0, 10.0, 0.0], "c_40m": [78.0, 6.0, 0.0], "d_20m": [60.0, 2.0, 0.0],
	"e_awake_60m": [98.0, -10.0, 0.0], "f_turned_away": [98.0, -10.0, PI * 0.75], "g_beside_him": [24.0, 17.0, 0.0],
	"h_beside_turned": [24.0, 24.0, PI], "i_other_side": [-60.0, 20.0, 0.0], "j_after_20s": [98.0, 10.0, 0.0],
}


func _tool_tag() -> String:
	return "pit_first_look_stills"


func _stills() -> void:
	root.size = SIZE
	for i in CARD_FRAMES:
		if not game.hud.launch_card.visible:
			break
		await physics_frame
	print("LOOK place card gone: %s" % (not game.hud.launch_card.visible))
	game.player.body().freeze = false
	pit.lesson.end()
	if "--cage-first" in OS.get_cmdline_user_args():
		pit.begin_with_cage(game.flow.warden, true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			await _place_ball("a_130m", NAME_CARD_FRAMES)
			pit.wake(game.flow.warden)
			for id in arg.trim_prefix("--only=").split(","):
				await _look(id)
			return
	for id: String in VIEWS:
		if id.begins_with("e_"):
			pit.wake(game.flow.warden)
		if id.begins_with("j_"):
			for i in 1500:
				await physics_frame
				if pit.where_sign(game.flow.warden).get("swell", 0.0) >= pit.LOUDER:
					break
		await _look(id)


# The ball at rest in one of the views, on the first ramp's side.
func _place_ball(id: String, frames: int) -> Vector3:
	var view: Array = VIEWS[id]
	var at := _spot(0, view[0], view[1])
	var way := _flat(rig.global_position - at).normalized().rotated(Vector3.UP, view[2])
	game.player.reset_to(at, Vector3.ZERO)
	game.camera.snap(way)
	for i in frames:
		await physics_frame
		game.player.reset_to(at, Vector3.ZERO)
	return at


func _look(id: String) -> void:
	var at := await _place_ball(id, LET_IT_SETTLE)
	await _save(id)
	var signs := []
	for marker in game.hud.edge_markers.markers(Vector2(root.size)):
		if marker.get("head", "") != "":
			signs.append("%s %s" % [marker.head, "in the picture" if marker.has("box") else "at the edge"])
	print("LOOK %s: %.0f m to the mark, %s, tower in picture %s, job %s" % [id, at.distance_to(pit.mark_on.at), signs, rig.tower_in_picture(), pit.job(game.flow.warden)])


func _cost() -> void:
	pass
