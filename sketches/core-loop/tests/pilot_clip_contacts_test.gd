extends SceneTree

const Hero := preload("res://src/presentation/hero_assets.gd")
const T := preload("res://tests/support/t.gd")
class CapturedHero extends Hero:
	var lines: Array = []
	func _warn_once(key: String, text: String) -> void:
		lines.append(text)
		super._warn_once(key, text)

var t := T.new("pilot_clip_contacts_test")

func _initialize() -> void:
	var hero := CapturedHero.new()
	var animator := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	for clip in ["cast_special", "cast_line"]:
		var animation := Animation.new()
		animation.length = 0.5
		library.add_animation(clip, animation)
	animator.add_animation_library("", library)
	for pilot_class in Hero.PILOTS:
		var pilot := String(Hero.PILOTS[pilot_class]).get_file().trim_prefix("pilot_").trim_suffix("_anim.glb")
		var table: Dictionary = hero._pilot_table(pilot_class)
		for clip in ["cast_special", "cast_line"]:
			var contact: Dictionary = table.get("clips", {}).get(clip, {}).get("contact", {})
			var got: Dictionary = hero.cast_contact({"class": pilot_class, "animator": animator}, clip)
			t.check("%s %s has a control and frame" % [pilot, clip], contact.has("frame") and contact.has("control"))
			t.near("%s %s authored contact" % [pilot, clip], got.get("seconds", -1.0), (float(contact.get("frame", 0)) - 1.0) / 30.0)
			t.eq("%s %s control" % [pilot, clip], got.get("control", ""), contact.get("control", null))
	var rivet := hero.cast_contact({"class": "runner_gunner", "animator": animator}, "cast_line")
	t.near("Rivet frame 6 rather than fallback frame 7", rivet.seconds * 30.0 + 1.0, 6.0)
	t.check("Rivet cast_line never warned", not hero._warned.has("contact:runner_gunner:cast_line"))
	# A malformed contact also takes the bounded fallback, and reports pilot, clip and table.
	hero._pilot_tables["runner_gunner"] = {"clips": {"cast_line": {"contact": {"control": "WinchLever"}}}}
	var fallback := hero.cast_contact({"class": "runner_gunner", "animator": animator}, "cast_line")
	t.eq("a missing frame keeps the named control", fallback, {"control": "WinchLever", "seconds": 0.2})
	var warning: String = hero.lines.back()
	t.check("fallback warning names pilot", "pilot rivet" in warning)
	t.check("fallback warning names clip", "cast_line" in warning)
	t.check("fallback warning names table", "src/presentation/clips/rivet.json" in warning)
	t.check("fallback warning states time", "0.200" in warning)
	hero._pilot_tables["runner_gunner"] = {"clips": {"cast_line": {"contact": {"frame": 6}}}}
	t.check("no phantom control for a malformed pose", hero.cast_contact({"class": "runner_gunner", "animator": animator}, "cast_line").is_empty())
	t.eq("both casts on seven pilots plus the fallback checks", t.checks, 7 * 2 * 3 + 8)
	hero.free()
	animator.free()
	quit(t.verdict())
