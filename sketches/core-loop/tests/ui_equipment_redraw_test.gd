extends SceneTree

const AbilityBar := preload("res://src/ui/ability_bar.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const T := preload("res://tests/support/t.gd")


# What the lesson asks of the screen: where the other keys stand.
class OtherKeys:
	func last_rects() -> Array[Rect2]:
		return []


class Display:
	var key_glyphs := OtherKeys.new()
	var prompt_rects := {}

	func gauge_rects() -> Array[Rect2]:
		return []


var _t := T.new("ui_equipment_redraw_test")
var _drive_draws := 0
var _rack_draws := 0


func _initialize() -> void:
	_check.call_deferred()


func _settle() -> void:
	for i in 10:
		await physics_frame
	await process_frame


func _check() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var drive := FirstSteps.new()
	drive.game = {"camera": {"cam": cam}, "hud": Display.new()}
	root.add_child(drive)
	drive.set_physics_process(false)
	drive.draw.connect(func(): _drive_draws += 1)
	var button := {"key": "key_w", "down": false, "at": Vector2(18, 0)}
	var label := {"word": "DRIVE", "cluster": Vector2(36, 36)}
	drive.shown = [{"id": "roll", "align": "end", "world": Vector3(0, 0, -10), "offset": Vector2.ZERO, "parts": [button, label]}]
	var bar := AbilityBar.new()
	root.add_child(bar)
	bar.draw.connect(func(): _rack_draws += 1)
	var rack := {"id": "active_test", "icon": "cat_damage", "state": "cooling", "key": "key_f",
		"group": "chip", "charges": 0, "max_charges": 2, "refill": "contact", "charge_frac": 0.25, "cooldown_frac": 0.75}
	bar.update_slots([rack], Color.WHITE)
	await _settle()
	var before := drive.word_rects()[0]
	_t.check("both cues have drawn", _drive_draws > 0 and _rack_draws > 0)
	_drive_draws = 0
	_rack_draws = 0
	cam.position.x += 1.0
	rack.charge_frac += 0.0001
	rack.cooldown_frac -= 0.0001
	bar.update_slots([rack], Color.WHITE)
	await _settle()
	var after := drive.word_rects()[0]
	_t.check("Drive moves with the camera without repainting the keys",
		before != after and drive.position.x == after.position.x and _drive_draws == 0, "%s to %s, %d draws" % [before, after, _drive_draws])
	_t.check("a fraction of a pixel preserves the charge without repainting the rack",
		_rack_draws == 0 and is_equal_approx(bar.charge_sections(bar.slots[0])[0], 0.2501), str(_rack_draws))
	drive.shown = drive.shown.duplicate(true)
	drive.shown[0].parts[0].down = true
	rack.charge_frac = 0.5
	rack.cooldown_frac = 0.5
	bar.update_slots([rack], Color.WHITE)
	await _settle()
	_t.check("steering paints the pressed key and visible progress paints the rail", _drive_draws > 0 and _rack_draws > 0)
	_drive_draws = 0
	_rack_draws = 0
	drive.shown = []
	rack.state = "ready"
	rack.charges = 1
	bar.update_slots([rack], Color.WHITE)
	await _settle()
	_t.check("the retired cue clears and a full use lights the rack", _drive_draws > 0
		and drive.position == Vector2.ZERO and drive.word_rects().is_empty() and _rack_draws > 0)
	drive.free()
	cam.free()
	bar.free()
	quit(_t.verdict())
