extends SceneTree

const Mecha := preload("res://src/presentation/mecha_motion.gd")
const Game := preload("res://src/game.gd")
const Hero := preload("res://src/presentation/hero_assets.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Liveliness := preload("res://src/presentation/pilot_liveliness.gd")
const T := preload("res://tests/support/t.gd")
const CAST_CONTROLS := {
	"pylon_engineer": {"cast_special": "GaugeLever", "cast_line": "SpoolBrake"},
	"runner_gunner": {"cast_special": "Lever", "cast_line": "WinchLever"},
	"demolitions_caster": {"cast_special": "FusePlunger", "cast_line": "ChargeKey"},
	"tarn": {"cast_special": "ClampLever", "cast_line": "DrumLever"},
	"tally": {"cast_special": "CardTab.1", "cast_line": "CardTab.2"},
	"remembered_cannon": {"cast_special": "PlateCrank", "cast_line": "CableClamp"},
	"line_splicer": {"cast_special": "GaugeLever", "cast_line": "Slot3"},
}

# The quickest of the clips' own hands moves at 8 m/s. One that was pulled over in three pictures made 9.1.
const HAND_MPS := 8.5

var t := T.new("pilot_clip_runtime_lookup_test")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	# The look whose balls draw the levers that a cast's hand has to meet; a hand-built ball draws none of them.
	var switches: Tuning = game.ctx.tuning
	var _set: bool = switches.set_option(Tuning.BALL_LOOK_KEY, "cutaway")
	game.flow.press_start()
	game.flow.choose_class(1)
	await process_frame
	var hero = game.presentation.hero_assets
	var roster := ClassDef.all().map(func(pilot): return pilot.id)
	roster.sort()
	var models := Hero.PILOTS.keys()
	models.sort()
	t.eq("all seven pilots have a fitted cockpit", models.size(), 7)
	t.eq("the playable pilots and cockpit rigs match", models, roster)
	for class_id in models:
		game.player.fit_class(ClassDef.by_id(class_id))
		hero._process(0.0)
		var rec: Dictionary = hero.shell_of(game.player)
		var motion = rec.mecha
		var pod: Node3D = rec.pod
		var core: Node3D = rec.core
		t.eq(class_id + " resolves the fitted Core", motion._node("Core"), core)
		for clip in ["cast_special", "cast_line"]:
			var contact: Dictionary = hero.cast_contact(rec, clip)
			var control := String(contact.get("control", ""))
			t.eq("%s %s moves the right control" % [class_id, clip], control, CAST_CONTROLS[class_id][clip])
			var found: Node3D = motion._node("Control." + control)
			t.check(class_id + " finds " + control, found != null)
			if found != null:
				var animator: AnimationPlayer = rec.animator
				var skeleton: Skeleton3D = rec.pilot.find_children("*", "Skeleton3D", true, false)[0]
				var hand := skeleton.find_bone("hand.R")
				var rest := found.transform
				if clip == "cast_special":
					hero.react(game.player, "slot_cast", ["special"])
				else:
					hero.react(game.player, "line_skill_fired")
				t.eq("%s plays %s" % [class_id, clip], animator.current_animation, clip)
				var live: Liveliness = rec.liveliness
				var was := Vector3.INF
				var fastest := 0.0
				for tick in roundi(contact.seconds * 90.0):
					animator.advance(1.0 / 90.0)
					motion.step(1.0 / 90.0)
					# The hand as it is drawn: the last step takes it from where the clip leaves it to the lever.
					live.step_now()
					var now: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(hand)).origin
					if was.is_finite():
						fastest = maxf(fastest, now.distance_to(was) * 90.0)
					was = now
				var _calm: bool = t.check("%s is not tugged to %s" % [class_id, control], fastest <= HAND_MPS, "%.2f m/s" % fastest)
				t.check("%s waits for contact with %s" % [class_id, control], found.transform.is_equal_approx(rest))
				var tip := (skeleton.global_transform * skeleton.get_bone_global_pose(hand)).origin
				var handle: Node3D = motion.handle(control)
				var gap := tip.distance_to(handle.global_position) if handle != null else INF
				t.check("%s reaches %s on the contact frame" % [class_id, control], gap <= 0.010, "%.3f mm" % (gap * 1000.0))
				var worst := gap
				for frame in 8:
					animator.advance(Mecha.THROW_S / 8.0)
					motion.step(Mecha.THROW_S / 8.0)
					rec.liveliness.step_now()
					tip = (skeleton.global_transform * skeleton.get_bone_global_pose(hand)).origin
					if handle != null:
						worst = maxf(worst, tip.distance_to(handle.global_position))
				t.check("%s follows %s through the throw" % [class_id, control], worst <= 0.010, "%.3f mm" % (worst * 1000.0))
				t.check("%s actuates %s" % [class_id, control], not found.transform.is_equal_approx(rest))
				motion.step(0.4)
				t.check("%s releases %s" % [class_id, control], found.transform.is_equal_approx(rest))
			print("RUNTIME_CONTROL class=%s clip=%s request=Control.%s found=%s" % [class_id, clip, control, found.get_path() if found != null else "ABSENT"])
		print("RUNTIME_SKIPS class=%s searched=%s + %s lines=%s" % [class_id, pod.get_path(), core.get_path(), motion.skip_lines])
		t.check(class_id + " never skips Core", not "SKIP control Core" in motion.skip_lines)
	t.eq("checked the core and both cast controls without skipping for every pilot", t.checks, 2 + 20 * roster.size())
	game.queue_free()
	quit(t.verdict())
