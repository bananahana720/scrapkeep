# smoke: timeout=1500s (six parks, each continued twice, and one Continue for every way to end in between)
extends SceneTree
# guards: src/game.gd _end_going_on

# Continue behind the moving cover does its work a piece a picture. In every park it must end in the very state that
# the same Continue in one go ends in, and it must really be divided. A game that ends between two pieces loses nothing.
# When the cover has gone the mouse turns the view, as on a new run.

const Continued := preload("res://tests/support/continued_run.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")
const PIECES_MIN := 40


# A test has no window, so this keeps the answer game.gd gives capture_mouse, as loading_screen_input_test does.
class PointerGame extends "res://src/game.gd":
	var captured := false

	func capture_mouse(capture: bool) -> void:
		captured = capture

	func mouse_captured() -> bool:
		return captured


var _t := T.new("continue_in_pieces_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "continue_in_pieces_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	if T.plays("parks"):
		for stage in range(1, 7):
			await _park(stage)
		await _same_evening()
	for moment in ["park", "boss", "arena", "spent"]:
		if T.plays(moment):
			await _ends_in_between(moment)
	if T.plays("damaged") or T.plant_active("--plant-no-copy"):
		await _comes_back_from_damage()
	if T.plays("piece"):
		await _pays_once()
	if T.plays("mouse"):
		await _mouse_turns_the_view()
	_c.close()
	quit(_t.verdict())


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	game.run.add_scrap(20 + stage, game.player.ball_position())
	game.run.add_cogs(100 + stage)
	for id in ["hot_rivets", "long_barrel"]:
		game.run.add_part(id, "test")
	game.run.hp = game.run.max_hp * 0.61
	var opened := _open_some()
	await _c.ticks(3)
	_t.check("%d: something was opened" % stage, opened > 0, "%d" % opened)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_t.check("%d: Continue in one go goes on" % stage, await _c.again())
	var whole: Dictionary = await _state()
	_t.eq("%d: and keeps the run" % stage, _c.difference(before, whole.held), "")
	var seen: Dictionary = await _continue_covered()
	_t.check("%d: Continue under the cover goes on" % stage, seen.rolls, str(seen))
	_t.check("%d: it is divided, and moves on while pictures are drawn" % stage, seen.pieces >= PIECES_MIN and seen.pictures >= 4, str(seen))
	_t.check("%d: what was prepared for the park stands until its last piece" % stage, seen.prepared != 0 and seen.kept, str(seen))
	_t.check("%d: the world stands still until everything is in its place" % stage, seen.held_still, str(seen))
	var divided: Dictionary = await _state()
	_t.check("%d: and is let go then" % stage, not _stands(seen.prepared))
	if T.plant_active("--plant-difference"):
		divided.at = Vector3.ZERO
	for key in whole:
		if key == "held":
			_t.eq("%d: the run is the same both ways" % stage, _c.difference(whole.held, divided.held), "")
		else:
			_t.eq("%d: %s the same both ways" % [stage, key], divided[key], whole[key])


func _open_some() -> int:
	var game = _c.game
	var opened := 0
	for s in game.world.activities.sites:
		if s.wall != null and not s.done and opened < 2:
			game.world.activities.carve_near(s.global_position, 0.5)
			opened += 1
	for cage in game.world.rescue.cages.slice(0, 1):
		game.world.rescue.complete(cage.quest)
		opened += 1
	return opened


# From the press on Continue up to the picture in which the ball is free.
func _continue_covered() -> Dictionary:
	_c.close()
	_c.boot()
	await _c.frames(2)
	return await _press_continue()


# On a computer whose driver knows every picture the cover never stops to wait for it, and nothing else gives the mouse back.
func _mouse_turns_the_view() -> void:
	_c.game_script = PointerGame
	await _c.anew()
	_t.check("mouse: a new run has it", _c.game.flow.in_play() and _c.game.captured)
	_c.game.flow.keep_now()
	_c.close()
	_c.boot()
	await _c.frames(2)
	_t.check("mouse: the title leaves it free", not _c.game.captured)
	var take = _c.game.launch_take
	var waits := []
	take.settling_changed.connect(func(): waits.append(take.settling))
	var seen: Dictionary = await _press_continue()
	while take.busy():
		await process_frame
	_t.check("mouse: (premise) Continue goes on, and the cover did not wait for the driver", seen.rolls and not waits.has(true), "%s %s" % [seen, waits])
	_t.check("mouse: after Continue it turns the view", _c.game.captured and not paused)
	_c.game_script = Continued.Game


# Out to the title and on again without closing the game.
func _same_evening() -> void:
	# No key counts until the cover has opened.
	while _c.game.launch_take.busy():
		await process_frame
	_c.game.flow.show_title()
	await _c.frames(2)
	var here: int = _c.game.flow.waiting_stage()
	var seen: Dictionary = await _press_continue()
	_t.check("back at the title Continue goes on", seen.rolls and _c.game.run.stage == here, str(seen))


# After every single piece the game may crash or be closed. What is on the disk then goes on as the saved run did.
func _ends_in_between(moment: String) -> void:
	await _c.anew(2 if moment in ["park", "spent"] else _c.game.ctx.stages.last_of(1))
	var game = _c.game
	game.run.add_scrap(33, game.player.ball_position())
	game.run.add_cogs(107)
	game.run.add_part("hot_rivets", "test")
	var here: int = game.run.stage
	if moment == "park":
		_t.check("ends: something was opened", _open_some() > 0)
		await _c.ticks(3)
		game.flow.unseal()
		await _c.ticks(3)
	elif moment == "spent":
		await _spend_the_second_life()
	elif moment == "arena":
		await _ride_into_the_arena()
	else:
		await _win_against_boss()
	var saved: Dictionary = _c.files_after_quit()
	_t.check("%s: Continue goes on" % moment, await _c.again_from(saved))
	var whole: Dictionary = _c.saved_now()
	var run = _c.game.run
	var as_left := false
	match moment:
		"park":
			as_left = _c.game.ctx.given.taken(_c.game.flow.WARDEN_BEATEN)
		"boss":
			as_left = run.stage == here + 1
		"arena":
			as_left = run.stage == here and _c.game.flow.in_arena
		"spent":
			as_left = run.stage == here and run.death_save_spent
	_t.check("%s: with what was won and earned" % moment, run.cogs >= 107 and run.parts.has("hot_rivets") and as_left,
		"park %d, %s, %d cogs" % [run.stage, whole.state, run.cogs])
	var endings := {}
	var pieces: int = await _piece_by_piece(moment, saved, func(piece: int) -> bool:
		var ends: Dictionary = _c.ends_here()
		for way in ends:
			var told: String = _c.told_apart(ends[way])
			if not endings.has(told):
				endings[told] = {"files": ends[way], "when": "%s after piece %d in %s" % [way, piece, _c.game.flow.state_name()]}
		return true)
	_t.check("%s: every piece was looked at" % moment, pieces >= PIECES_MIN, "%d" % pieces)
	# A boss hall is not saved inside: what is earned there comes with the win.
	if moment != "arena":
		await _disk_follows(moment)
	# Nothing lets the player out to the title on the way. Should anything ever do it, that loses nothing either.
	await _piece_by_piece(moment, saved, func(piece: int) -> bool:
		if not _c.game.flow.in_play():
			return true
		_c.game.flow.show_title()
		var left: Dictionary = _c.ends_here().crash
		endings[_c.told_apart(left)] = {"files": left, "when": "title after piece %d" % piece}
		return false)
	InPieces.drop()
	for told in endings:
		var row: Dictionary = endings[told]
		_t.check("%s, %s: Continue goes on" % [moment, row.when], await _c.again_from(row.files))
		_t.eq("%s, %s: with the whole save" % [moment, row.when], "; ".join(_lost(whole, _c.saved_now())).left(1500), "")


# The park's one companion piece is in the player's own save at once and in the park's file up to two seconds later. A game
# killed in between learns of it on the way back in, and must then write it down, however often it is killed there too.
func _pays_once() -> void:
	await _c.anew()
	_c.game.flow.keep_now()
	_t.check("piece: a job is finished and pays one", _finish_a_job() and _owned() == 1, "%d" % _owned())
	var saved: Dictionary = _c.ends_here().crash
	var endings := {}
	await _piece_by_piece("piece", saved, func(piece: int) -> bool:
		var ends: Dictionary = _c.ends_here()
		for way in ends:
			endings[_c.told_apart(ends[way])] = {"files": ends[way], "when": "%s after piece %d" % [way, piece]}
		return true)
	# Once more without looking: ends_here() puts the files back as they were.
	await _piece_by_piece("piece", saved, func(_piece: int) -> bool: return true)
	endings["done"] = {"files": _c.ends_here().crash, "when": "crash after the last piece"}
	var park: Dictionary = JSON.parse_string(endings.done.files[_c.path + ".park"].get_string_from_utf8())
	_t.check("piece: the park's file knows it as soon as the run has everything back", park.given.taken.has(ParkGiven.COMPANION_PIECE), str(park.given.taken))
	for told in endings:
		var row: Dictionary = endings[told]
		_t.check("piece, %s: Continue goes on" % row.when, await _c.again_from(row.files))
		await _c.built()
		_t.eq("piece, %s: it is still there" % row.when, _owned(), 1)
		_finish_a_job()
		_t.eq("piece, %s: and the park pays no second one" % row.when, _owned(), 1)


func _owned() -> int:
	return _c.game.run.companion.get("owned", []).size()


# A slam at the front of a walled-in cache breaks it open.
func _finish_a_job() -> bool:
	var site = _c.site("cracked_cache")
	if site == null:
		return false
	_c.game.events.slammed.emit(site.to_global(Vector3(0.0, 0.0, 2.0)), 1.0, 1.0)
	return site.done


# All that is not the same in the run's two files, and all that the player's own save no longer has. That one also gains
# by the clock in the meantime: a card on the title had its seconds, the radio woke up, an award was given at another hour.
func _lost(whole: Dictionary, now: Dictionary) -> PackedStringArray:
	var a := whole.duplicate(true)
	var b := now.duplicate(true)
	for doc: Dictionary in [a["profile.json"], b["profile.json"]]:
		doc.achievements = doc.get("achievements", {}).keys()
	b["profile.json"] = _still_there(a["profile.json"], b["profile.json"])
	return _c.fields_apart(a, b)


func _still_there(before: Variant, after: Variant) -> Variant:
	if before is Array and after is Array:
		return before.filter(func(item) -> bool: return item in after)
	if not (before is Dictionary and after is Dictionary):
		return after
	var out := {}
	for key in before:
		if after.has(key):
			out[key] = _still_there(before[key], after[key])
	return out


# The world's boss has just fallen and the ride into the next world is still to come.
func _win_against_boss() -> void:
	var flow = _c.game.flow
	flow.enter_boss(Vector3(18.0, 0.0, 0.0))
	await _c.ticks(2)
	_c.game.events.boss_defeated.emit()
	await _c.ticks(3)
	_t.eq("boss: the win is being told", flow.state_name(), "victory")


# The park before the boss is done and the ball has been thrown into the arena.
func _ride_into_the_arena() -> void:
	var thrown := Vector3(18.0, 0.0, 0.0)
	_c.game.flow.save_cleared(thrown)
	_c.game.flow.enter_boss(thrown)
	await _c.ticks(3)
	_t.check("arena: the ball is in there", _c.game.flow.in_arena, _c.game.flow.state_name())


# The part that saves the player once has just done so. The next death ends the run, whatever happens in between.
func _spend_the_second_life() -> void:
	_c.game.run.add_part("spare_frame", "test")
	_c.game.flow.keep_now()
	_c.game.run.damage(9999.0, "test")
	await _c.ticks(3)
	_t.check("spent: the run goes on", _c.game.run.alive() and _c.game.run.death_save_spent, _c.game.flow.state_name())


# PLANT --plant-no-copy -> [damaged: the title offers Continue]
# A power cut left half of the saved run. Continue goes on from the copy beside it as if nothing had happened.
func _comes_back_from_damage() -> void:
	await _c.anew(2)
	var game = _c.game
	game.run.add_cogs(107)
	game.run.add_part("hot_rivets", "test")
	_open_some()
	await _c.ticks(3)
	game.flow.keep_now()
	var before: Dictionary = _c.held()
	_c.close()
	var whole := FileAccess.get_file_as_bytes(_c.path)
	@warning_ignore("integer_division")
	_c.put_file(_c.path, whole.slice(0, whole.size() / 2))
	if T.plant_active("--plant-no-copy"):
		DirAccess.remove_absolute(_c.path + ".bak")
	_c.boot()
	await _c.frames(2)
	_t.check("damaged: the title offers Continue", _c.game.flow.continue_ready, _c.game.flow.saved_run_why)
	_t.check("damaged: it goes on", _c.game.flow.resume_run())
	_t.eq("damaged: with the whole run", _c.difference(before, _c.held()), "")


# Presses Continue over these files and does the pieces one at a time. `look` says after each whether to go on.
func _piece_by_piece(moment: String, files: Dictionary, look: Callable) -> int:
	_c.lay(files)
	_c.boot()
	await _c.frames(2)
	var game = _c.game
	game.launch_take.force_live = true
	game.continue_run()
	for i in 6000:
		if InPieces.is_open():
			break
		await process_frame
	var pieces := 0
	var let_out := PackedStringArray()
	while InPieces.step(0):
		pieces += 1
		var was: String = game.flow.state_name()
		Push.key(root, KEY_ESCAPE)
		if game.flow.state_name() != was or game.get_node("PauseMenu").is_open():
			let_out.append("%d in %s" % [pieces, was])
		if not look.call(pieces):
			break
	_t.eq("%s: no key leads out on the way" % moment, ", ".join(let_out), "")
	return pieces


# What was held back is not forgotten: soon after the last piece the disk has what is earned from then on.
func _disk_follows(moment: String) -> void:
	var game = _c.game
	for i in 6000:
		if game.flow.in_play() and not game.launch_take.busy() and not paused:
			break
		await process_frame
	Push.key(root, KEY_ESCAPE)
	_t.check("%s: and once the ball is free a key opens the pause again" % moment, game.get_node("PauseMenu").is_open())
	game.get_node("PauseMenu").close()
	game.run.add_cogs(9)
	var cogs: int = game.run.cogs
	await _c.ticks(ceili((game.flow.KEEP_EVERY_S + 1.0) * Engine.physics_ticks_per_second))
	while game.flow.keeping():
		await process_frame
	# The park may have paid more in the meantime.
	var by_now: int = game.run.cogs
	_t.check("%s: after the last piece the run is saved again by itself" % moment, await _c.again()
		and _c.game.run.cogs >= cogs and _c.game.run.cogs <= by_now, "%d of %d to %d" % [_c.game.run.cogs, cogs, by_now])


func _stands(id: int) -> bool:
	return is_instance_id_valid(id) and not instance_from_id(id).is_queued_for_deletion()


func _press_continue() -> Dictionary:
	var game = _c.game
	game.launch_take.force_live = not T.plant_active("--plant-one-go")
	game.continue_run()
	var seen := {"rolls": false, "pieces": InPieces.done if InPieces.is_open() else 0, "pictures": 0, "held_still": true, "prepared": 0, "kept": true}
	for i in 6000:
		if not InPieces.is_open() and game.flow.in_play():
			break
		await process_frame
		if InPieces.is_open():
			seen.pictures += 1
			seen.held_still = seen.held_still and paused
			if seen.prepared == 0 and game.has_node("ParkAhead"):
				seen.prepared = game.get_node("ParkAhead").get_instance_id()
			if T.plant_active("--plant-drop-early") and seen.pictures == 6 and _stands(seen.prepared):
				instance_from_id(seen.prepared).free()
			seen.kept = seen.kept and _stands(seen.prepared)
		if seen.pictures > 0:
			seen.pieces = InPieces.done
	seen.rolls = game.flow.in_play() and not InPieces.is_open()
	return seen


func _state() -> Dictionary:
	var game = _c.game
	var ctx = game.ctx
	var out := {
		"held": _c.held(),
		"stage": game.run.stage,
		"flow": game.flow.state_name(),
		"at": game.player.ball_position().snappedf(0.01),
		"yaw": snappedf(game.camera.yaw, 0.001),
		"hp": snappedf(game.run.hp, 0.01),
		"chance": ctx.rng.state,
		"companion": game.flow.profile_companion(),
	}
	# What the park goes on building in play, both ways.
	await _c.built()
	var pieces = ctx.destructibles
	out.merge({
		"jobs": game.world.activities.sites.map(func(s): return [s.given_id, s.done, s.global_position.snappedf(0.01)]),
		"cages": game.world.rescue.cages.map(func(c): return [c.quest, c.spent]),
		"devices": game.world.interact.devices.map(func(d): return [d.id, d.global_position.snappedf(0.01)]),
		"machines": game.world.contraptions.keys(),
		"breakables": pieces.ids().map(func(id): return [id, pieces.state_of(id), pieces.hp_of(id)]) if pieces != null else [],
		"beacon": game.beacon.global_position.snappedf(0.01),
	})
	return out
