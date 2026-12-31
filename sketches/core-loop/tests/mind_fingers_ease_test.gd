# smoke: fixed-fps=60
# guards: src/presentation/hero_assets.gd _ease_fingers _hold_mind
extends SceneTree
# PLANT --plant-jumps -> [twelve finger bones were followed at 60 frames a second, through take-off and landing]

# The drawn hand on the true Warden as it leaves its post, flies and lands: from one frame to the next no finger bone
# turns far, though the clips begin with the fingers elsewhere than the last one left them.

const T := preload("res://tests/support/t.gd")
const PerchTest := preload("res://tests/perch_phrase_test.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Mind := preload("res://src/combat/warden_mind.gd")

const HZ := 60
const TURNS_MOST := 25.0


# The drawn body also asks where the ball is.
class Ball extends "res://tests/perch_relay_test.gd".Roller:
	func ball_position() -> Vector3:
		return at


# Planted fault: the fingers are not eased, so each clip shows its own at once.
class Jumping extends "res://src/presentation/hero_assets.gd":
	func dress(hand: Node3D) -> void:
		_dress_warden(hand)
	func _ease_fingers(rec: Dictionary, clip: String, moving: Dictionary) -> void:
		if T.plant_active("--plant-jumps"):
			rec.eased = {}
			return
		super(rec, clip, moving)


var t: T


func _initialize() -> void:
	t = T.new("mind_fingers_ease_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var warden_spec: Dictionary = park["landmark"]["warden"]
	var spec := warden_spec.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	var yard := PerchTest.Yard.new(spec, 4)
	var hand := yard.hand
	var ball := Ball.new()
	yard.arena.add_child(ball)
	ball.at = yard.roller.at
	hand.target = ball
	var mind: Mind = hand.mount_driver
	var hero := Jumping.new()
	root.add_child(hero)
	hero.dress(hand)
	var bodies := hand.find_children("HeroWarden", "Node3D", false, false)
	if not t.check("the hand wears its true body", bodies.size() == 1):
		quit(t.verdict())
		return
	var skel: Skeleton3D = bodies[0].find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = bodies[0].find_children("*", "AnimationPlayer", true, false)[0]
	var fingers: Array[int] = []
	for bone in skel.get_bone_count():
		if skel.get_bone_name(bone).begins_with("Finger"):
			fingers.append(bone)
	var clock := 0.0
	var cycle: float = hand.ADAPT_CYCLE
	var _offset := mind.mount_offset(hand, clock)
	# A hand of the relay sits until its relay starts it.
	mind.start_relay(hand, Vector3(0.0, 128.0, 470.0), Vector3(0.0, hand.home.y, 461.0))
	# The first hop comes after one second on the post.
	mind.perch_clock = cycle - 1.0
	var was := {}
	var most := {"leaves": 0.0, "lands": 0.0}
	var at := {"leaves": "", "lands": ""}
	var clips := {}
	var landed_at := -1
	var frames_off := 0
	for i: int in 7 * HZ:
		await process_frame
		frames_off += int(absf(root.get_process_delta_time() - 1.0 / HZ) > 0.0001)
		clock += 1.0 / HZ
		hand.global_position = hand.home + mind.mount_offset(hand, clock)
		# The pose the frame before this one left.
		var part := "lands" if clips.has("land") or clips.has("glide") and mind.phase == "perched" else "leaves"
		var clip := String(player.current_animation)
		clips[clip] = true
		for bone: int in fingers:
			var now := skel.get_bone_pose_rotation(bone)
			if was.has(bone):
				var before: Quaternion = was[bone]
				var turned := rad_to_deg(before.angle_to(now))
				if turned > float(most[part]):
					most[part] = turned
					at[part] = "%s in %s at %.3f s" % [skel.get_bone_name(bone), clip, clock]
			was[bone] = now
		if clips.has("land") and landed_at < 0:
			landed_at = i
		if landed_at >= 0 and i - landed_at > 2 * HZ:
			break
	var _a := t.check("twelve finger bones were followed at 60 frames a second, through take-off and landing",
		fingers.size() >= 12 and frames_off == 0 and clips.has("takeoff") and clips.has("glide") and clips.has("land")
		and mind.phase == "perched", "%d bones, %d frames off, clips %s" % [fingers.size(), frames_off, clips.keys()])
	for part: String in ["leaves", "lands"]:
		var _b := t.check("as it %s its post no finger bone turns far in a frame" % ("leaves" if part == "leaves" else "comes back to"),
			float(most[part]) <= TURNS_MOST, "%.1f deg %s" % [most[part], at[part]])
	hero.queue_free()
	yard.close()
	await process_frame
	quit(t.verdict())
