extends SceneTree
# guards: src/ui/customize_page.gd open close click_card _select_slot _settle_page
# guards: src/ui/tree_pick.gd _send_to_bar
# guards: src/ui/kit_transfer.gd follow

# What moves on a screen is left in order when a hurried player interrupts it: nothing rests off its
# place, blinks, or flies to where the ball was. The same at 60, 90 and 120 pictures a second.

@warning_ignore_start("return_value_discarded")

const Customize := preload("res://src/ui/customize_page.gd")
const Profile := preload("res://src/core/profile.gd")
const TreePick := preload("res://src/ui/tree_pick.gd")
const KitTransfer := preload("res://src/ui/kit_transfer.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const PX := 2.0


class Rolling extends RefCounted:
	var at := Vector3.ZERO

	func shown_position() -> Vector3:
		return at


class Display extends Node:
	var ability_bar: Control = null

	func quiet(_on: bool) -> void:
		pass


class Events extends RefCounted:
	@warning_ignore("unused_signal")
	signal tree_picked
	@warning_ignore("unused_signal")
	signal run_started


class Host extends Control:
	var game := {}


var _t := T.new("ui_motion_interrupt_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MotionPrefs.reset_for_tests()
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await _customize()
	await _emblem()
	MotionPrefs.reset_for_tests()
	await process_frame
	_t.eq("no node is left behind", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), orphans)
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _press(at: Vector2) -> void:
	for down: bool in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = down
		press.position = at
		press.global_position = at
		root.push_input(press, true)


func _page_moves() -> Array:
	return get_processed_tweens().filter(func(t: Tween) -> bool: return t.is_valid())


# How far the picture of the page is from its place, however the page moves it.
func _aside(page: Control) -> float:
	return page.position.x + page.offset_transform_position.x + page.offset_transform_position_ratio.x * page.size.x


func _customize() -> void:
	var page := Customize.new()
	root.add_child(page)
	var profile := Profile.new("")
	page.open(profile)
	var wide: float = page.size.x
	_t.check("the page comes in from the side", _aside(page) > wide * 0.5, str(_aside(page)))

	# The slide stands at the same place after a tenth of a second, whatever the rate.
	var stands: Array[float] = []
	for hz in RATES:
		page.close()
		page.open(profile)
		for i in roundi(hz * 0.1):
			for move: Tween in _page_moves():
				move.custom_step(1.0 / hz)
		stands.append(_aside(page))
	_t.check("the slide is the same at 60, 90 and 120", stands.max() - stands.min() <= PX and stands.min() > 0.0, str(stands))

	page.close()
	_t.check("a page closed in mid-slide rests in its place with nothing moving", _aside(page) == 0.0 and _page_moves().is_empty(),
		"%.0f px off, %d moving" % [_aside(page), _page_moves().size()])

	page.open(profile)
	await process_frame
	await process_frame
	var sliding := _aside(page)
	var met := [0]
	page.back.button_down.connect(func() -> void: met[0] += 1)
	_press(page.back.position + page.back.size * 0.5)
	_t.check("a press in mid-slide never meets a button that is not seen there", sliding > page.back.size.x and met[0] == 0, "%.0f px to go, met %d" % [sliding, met[0]])
	await _frames(20)
	_press(page.back.position + page.back.size * 0.5)
	_t.check("the same press meets it once the page is there", met[0] == 1, "met %d" % met[0])
	page.close()

	page.open(profile)
	await _frames(20)
	var least := 1.0
	var grid := page.find_children("*", "GridContainer", true, false)[0] as Control
	for i in 12:
		page.focus(["paint", "shell", "trail", "decal"][i % 4])
		for k in 3:
			await process_frame
			least = minf(least, grid.modulate.a)
	_t.check("held tabs never blink the cards away", least >= 0.7, "least %.2f" % least)

	page.focus("paint")
	await process_frame
	await process_frame
	var locked: Button = null
	for card: Button in page.cards:
		if card.get("state") == "locked":
			locked = card
			break
	_t.check("the page has a locked card to press", locked != null)
	if locked != null:
		var home := locked.position
		var swung := 0.0
		for i in 5:
			page.click_card(locked)
			for k in 3:
				await process_frame
				swung = maxf(swung, absf(locked.offset_transform_position.x) + absf(locked.position.x - home.x))
		await _frames(25)
		_t.check("a locked card pressed in a hurry shakes and comes home", swung > 0.5 and locked.position == home and locked.offset_transform_position == Vector2.ZERO,
			"swung %.1f, rests %s off" % [swung, locked.position - home + locked.offset_transform_position])

	# At rest the cards are not drawn again.
	var drawn := [0]
	for card: Button in page.cards:
		card.draw.connect(func() -> void: drawn[0] += 1)
	for i in 20:
		await process_frame
	_t.check("nothing moves and no card is drawn again at rest", _page_moves().is_empty() and drawn[0] == 0, "%d drawn" % drawn[0])

	page.reduced_motion = true
	page.refresh_preview()
	var preview := page.find_child("LivePreview", true, false) as Control
	least = 1.0
	for i in 12:
		var card: Control = page.cards[i % mini(3, page.cards.size())]
		card.mouse_entered.emit()
		for k in 3:
			await process_frame
			least = minf(least, preview.modulate.a)
	_t.check("with less motion the preview never blinks from card to card", least == 1.0, "least %.2f" % least)
	page.free()


func _emblem() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 2.0, 8.0)
	camera.make_current()
	await process_frame
	await process_frame
	var ball := Rolling.new()
	var display := Display.new()
	var host := Host.new()
	host.game = {"events": Events.new(), "player": ball, "hud": display, "tuning": null, "run": null}
	root.add_child(host)
	host.add_child(display)
	var pick := TreePick.new()
	host.add_child(pick)
	var tree := UpgradeTree.new()
	tree.reset("pylon_engineer")
	for calm: bool in [false, true]:
		UiTokens.reduced_motion = calm
		for hz in RATES:
			ball.at = Vector3(-2.0, 0.0, 0.0)
			pick.open("pylon_engineer", 1, tree.offered("pylon_engineer", 1), [], Palette.ARC)
			await process_frame
			await process_frame
			pick.close(0)
			_t.check("calm %s, %d Hz: the posters that leave take no press" % [calm, hz], pick.cards().all(func(c: Button) -> bool: return c.disabled))
			var flight: KitTransfer = pick.get_children().filter(func(c: Node) -> bool: return c is KitTransfer)[0]
			var off := 0.0
			var ticks := 0
			while pick.visible and ticks < hz:
				ticks += 1
				ball.at.x += 14.0 / hz
				for move: Tween in _page_moves():
					move.custom_step(1.0 / hz)
				if flight.visible:
					var falls_to := Vector2.INF
					if "ball" in flight:
						falls_to = flight.get("ball")
					var gap := camera.unproject_position(ball.at) - falls_to
					off = maxf(off, gap.length())
			_t.check("calm %s, %d Hz: the pick ends" % [calm, hz], not pick.visible and not flight.visible, "%d ticks" % ticks)
			if calm:
				continue
			_t.check("%d Hz: the picture falls to where the ball is" % hz, off <= PX, "%.1f px beside it" % off)
			var seen: Variant = flight.get("ball")
			if flight.has_method("follow"):
				flight.call("follow", Vector2.INF)
			_t.check("%d Hz: a ball out of the picture leaves it on its way" % hz, seen != null and flight.get("ball") == seen, str(seen))
	host.free()
	camera.free()
