extends "res://tools/look_walk.gd"

# Stills of Camp through the game's own chase camera, and from a free one. `node scripts/look-walk.mjs <folder>
# --camp --stay=600` starts it; its orders are those of look_walk.gd, with x and z in Camp's own metres, and:
#
# walk [seconds] [x] [y]     rolls the ball with the stick held there and draws ten pictures a second
# home <n>                   brings that many of the lost pilots home and opens Camp again
# tune <node> <property> <value>    sets a property on every node of that name

const VIEWS := [["start", Vector3(5.5, 180.0, 35.0)], ["table", Vector3(-3.5, 215.0, 12.0)], ["gate", Vector3(0.0, 180.0, -42.0)]]


class CampGround:
	var hub

	func height(x: float, z: float) -> float:
		return hub.land.height(x - hub.HUB_ORIGIN.x, z - hub.HUB_ORIGIN.z)


var home := -1


func _run() -> void:
	seed(1)
	game = Game.new()
	root.add_child(game)
	for i in WAIT_TICKS:
		await process_frame
		if game.flow != null and game.gameplay_ready():
			break
	game.run_menu_modules()
	game.player.source = Intent.Scripted.new()
	var started := Time.get_ticks_msec()
	game.screens.toggle_camp()
	print("look_walk: Camp opened in %d ms" % (Time.get_ticks_msec() - started))
	var hub = game.camp_hub
	if not hub.walking:
		_fail("Camp never opened")
		return
	var ground := CampGround.new()
	ground.hub = hub
	for i in WAIT_TICKS:
		var far: Node = hub.root.get_node_or_null("FarLand")
		if far == null or far.is_ready():
			break
		await process_frame
	await _frames(60)
	turns = PackedFloat32Array([0.0])
	for row: Array in VIEWS:
		await _stop(row[1] + hub.HUB_ORIGIN, ground)
	for line in _word("tour").split(";", false):
		print("look_walk: %s: %s" % [line.strip_edges(), await _obey(line.strip_edges().split(" ", false), ground)])
	print("look_walk: %d stops, %s" % [stops.size(), out])
	if stay > 0.0:
		await _serve(ground)
	game.queue_free()
	await _frames(4)
	quit()


func _word(key: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--%s=" % key):
			return word.trim_prefix("--%s=" % key)
	return ""


func _obey(order: PackedStringArray, ground) -> String:
	if order.is_empty():
		return ""
	var hub = game.camp_hub
	match order[0]:
		"at":
			order[1] = str(order[1].to_float() + hub.HUB_ORIGIN.x)
			order[2] = str(order[2].to_float() + hub.HUB_ORIGIN.z)
		"view":
			order[1] = str(order[1].to_float() + hub.HUB_ORIGIN.x)
			order[3] = str(order[3].to_float() + hub.HUB_ORIGIN.z)
		"tune":
			var found := root.find_children(order[1], "", true, false)
			for node in found:
				node.set(order[2], str_to_var(order[3]))
			return "set %s on %d" % [order[2], found.size()]
		"look":
			var paints := 0
			for view: GeometryInstance3D in hub.land.find_children("*", "GeometryInstance3D", true, false):
				var paint := view.material_override as ShaderMaterial
				if paint != null and paint.get_shader_parameter(order[1]) != null:
					paint.set_shader_parameter(order[1], str_to_var(order[2]))
					paints += 1
			return "set %s on %d" % [order[1], paints]
		"home":
			var many := order[1].to_int()
			for def in game.flow.classes:
				if many > 0 and not def.starter:
					game.ctx.profile.unlock_pilot(def.id)
					many -= 1
			game.screens.toggle_camp()
			await _frames(4)
			game.screens.toggle_camp()
			await _frames(30)
			return "at the table: %s" % [hub.crew_standing()]
		"beat":
			game.ctx.profile.settle("ledger.found.%s" % order[1])
			hub.horizon.light([1, 2, 3].filter(func(world: int) -> bool: return game.ctx.profile.is_settled("ledger.found.%d" % world)))
			return "world %s beaten" % order[1]
		"air":
			game.ctx.terrain.environment.set(order[1], str_to_var(order[2]))
			return "set %s" % order[1]
	return await super(order, ground)
