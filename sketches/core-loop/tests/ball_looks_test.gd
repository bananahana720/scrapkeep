extends SceneTree
# guards: src/presentation/hero_assets.gd add_fairlead

const Accretion := preload("res://src/build/accretion.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const PilotGlance := preload("res://src/presentation/pilot_glance.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Crests := preload("res://src/presentation/pilot_crests.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const ClassPreview := preload("res://src/ui/class_preview.gd")
const Palette := preload("res://src/core/palette.gd")
const Gauntlets := preload("res://src/presentation/tarn_gauntlets.gd")
const Signature := preload("res://src/presentation/pilot_signature.gd")
const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")

# The ball looks (ball_looks.gd, --ball-look): the switch is forged by default, and a
# preview's painter draws that default. A painter under "today" or with no tuning swaps no shell
# and dresses nothing. Under a look a painter fits that look for every pilot and dresses it itself. The gyro and the bell
# swap the whole shell. The cutaway keeps each pilot's own shell (kit, weapon ring, hub mounts)
# and plates its rolling part: every heft class has plating inside the collider, the lattice's
# gap panels are hidden, the window is on every surface of the rolling part, class accents
# included, an equipped paint reaches the plating, nothing new blends, and what rides the ball
# (scrap, panel plates) takes the window without touching a mesh another ball shares. What
# hero_assets swaps onto a dressed shell later (Kest's bands and fuse, the ready glow) keeps the
# window and the ink line. A pilot with hand-built fittings keeps the rolling shell and its window under a new
# coat; everything level in it is hand-built, so it is held to its own rules.

const CORE_LIMIT := 0.985
var _pilot_ids := HeroAssets.SHELLS.keys()

var t := T.new("ball_looks_test")


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	var tuning := Tuning.new()
	t.eq("the hand-built ball is the default look", tuning.option(Tuning.BALL_LOOK_KEY), "forged")
	t.eq("cutaway shader is decoupled under assets/shaders", BallLooks.CUTAWAY_SHADER_RES.resource_path, "res://assets/shaders/actor_ball_cutaway.gdshader")
	t.eq("canopy shader is decoupled under assets/shaders", BallLooks.CANOPY_SHADER_RES.resource_path, "res://assets/shaders/actor_ball_canopy.gdshader")
	t.eq("every look is an option of the switch", tuning.options_of(Tuning.BALL_LOOK_KEY), BallLooks.ids())
	t.eq("today swaps no shell", BallLooks.asset_paths(BallLooks.TODAY, _pilot_ids), {})
	t.eq("an unknown look swaps no shell", BallLooks.asset_paths("bogus", _pilot_ids), {})
	var preview := HeroAssets.previewing()
	root.add_child(preview)
	t.eq("a preview's painter draws the default look", preview.ball_look(), tuning.option(Tuning.BALL_LOOK_KEY))
	preview.free()
	_unchanged("no tuning", null)
	_unchanged("today", _tuning(BallLooks.TODAY))
	for look in BallLooks.LOOKS:
		if BallLooks.PLATED.has(look):
			_plated(look)
		else:
			_look(look)
	_stripes()
	for pilot in CraftBall.KITS:
		await _card(pilot)
	for pilot in _pilot_ids:
		_mounted_cockpit(pilot)
	_riders()
	await _moving_window()
	await _scrap()
	_kept()
	_glance()
	await _toggle_looks()
	quit(t.verdict())


func _tuning(look: String) -> Tuning:
	var tuning := Tuning.new()
	tuning.apply_args(PackedStringArray(["--ball-look=" + look]))
	return tuning


func _painter(tuning) -> HeroAssets:
	var painter := HeroAssets.new()
	if tuning != null:
		painter.ctx = {"tuning": tuning}
	root.add_child(painter)
	return painter


# A painter with no look fits the pilot's own shell at the heaviest heft class exactly as a
# painter with no tuning does: the same meshes, the same ones drawing, hero_assets' materials.
func _unchanged(label: String, tuning) -> void:
	var plain := _painter(null)
	var painter := _painter(tuning)
	var ball := Node3D.new()
	root.add_child(ball)
	var want: Dictionary = plain.fit_shell_into(ball, _pilot_ids[0], "", 5, {"class": Color.WHITE})
	var shell: Dictionary = painter.fit_shell_into(ball, _pilot_ids[0], "", 5, {"class": Color.WHITE})
	var swapped: Array = _pilot_ids.filter(func(pilot): return painter.shell_assets.has(pilot))
	t.eq("%s: no pilot's shell is swapped" % label, swapped, [])
	t.eq("%s: every mesh is the pilot's own and draws as it did" % label, _drawn(shell), _drawn(want))
	t.check("%s: no cockpit is added" % label, not (shell.pod as Node).has_node(BallLooks.COCKPIT_NODE))
	var dressed := 0
	for view in _views(shell.core) + _views(shell.pod):
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i) as ShaderMaterial
			if mat != null and (mat.shader.code.contains("uniform float window") or mat.shader.code.contains("glint")):
				dressed += 1
	t.eq("%s: no surface wears a look's material" % label, dressed, 0)
	ball.free()
	painter.free()
	plain.free()


# Every mesh of a fitted shell with the render layers it draws on, in tree order.
# How many of a pilot's surfaces take light through from their far side.
func _backlit(pilot: Node) -> int:
	var count := 0
	for view in _views(pilot):
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i) as BaseMaterial3D
			if mat != null and mat.backlight_enabled:
				count += 1
	return count


func _pilot_surfaces(pilot: Node) -> Array:
	var out: Array = []
	for view in _views(pilot):
		for i in view.mesh.get_surface_count():
			out.append(view.get_active_material(i))
	return out


func _drawn(shell: Dictionary) -> Array:
	var out: Array = []
	for view in _views(shell.core) + _views(shell.pod):
		out.append([view.mesh, view.layers])
	return out


func _look(look: String) -> void:
	var painter := _painter(_tuning(look))
	t.eq("%s: the painter reads the look from the tuning" % look, painter.ball_look(), look)
	for pilot in _pilot_ids:
		var ball := Node3D.new()
		root.add_child(ball)
		var shell: Dictionary = painter.fit_shell_into(ball, pilot, "", 1, {"class": Color.WHITE})
		t.check("%s: fits %s through the game's loader" % [look, pilot], not shell.is_empty())
		t.eq("%s: %s wears the look's shell" % [look, pilot], painter.shell_assets.get(pilot, ""), BallLooks.LOOKS[look])
		if not shell.is_empty() and pilot == _pilot_ids[0]:
			_shape(look, shell)
		ball.free()
	painter.free()


# A plated look: each pilot's own shell at the heaviest heft class, with its rolling part plated.
func _plated(look: String) -> void:
	var plain := _painter(null)
	var painter := _painter(_tuning(look))
	t.eq("%s: the painter reads the look from the tuning" % look, painter.ball_look(), look)
	t.eq("%s: no pilot's whole shell is swapped" % look, BallLooks.asset_paths(look, _pilot_ids), {})
	var paint := Color(0.85, 0.3, 0.55)
	var with_marks: Array[String] = []
	for pilot in _pilot_ids:
		var ball := Node3D.new()
		root.add_child(ball)
		var own: Dictionary = plain.fit_shell_into(ball, pilot, "", 5, {"class": Color.WHITE})
		var shell: Dictionary = painter.fit_shell_into(ball, pilot, "", 5, {"class": Color.WHITE, "paint": paint})
		t.check("%s: fits %s through the game's loader" % [look, pilot], not shell.is_empty())
		if shell.is_empty() or own.is_empty():
			ball.free()
			continue
		if CraftBall.worn(look, pilot):
			_crafted(painter, shell, own, pilot)
			if _shots_start_at_gun(shell.pod, own.pod, pilot):
				with_marks.append(pilot)
			if pilot == "tarn":
				_claws_stay(shell.pod)
			# A ball freed in the frame it was built makes the headless renderer print errors about its materials.
			RenderingServer.force_draw(false)
			ball.free()
			continue
		var core: Node3D = shell.core
		var pod: Node3D = shell.pod
		t.check("%s: %s keeps its hub mounts, so scrap still clamps on" % [look, pilot], core.has_node("Hub_00") == (own.core as Node).has_node("Hub_00"))
		t.eq("%s: %s keeps its weapon ring" % [look, pilot], pod.has_node("WeaponRing"), (own.pod as Node).has_node("WeaponRing"))
		t.check("%s: %s's rolling part stays inside the collider at every heft class" % [look, pilot], _reach(core) <= CORE_LIMIT + 0.001, "reach %.4f" % _reach(core))
		var bare: Array = []
		for n in shell.layers:
			if _views(shell.layers[n].core).is_empty():
				bare.append(n)
		t.eq("%s: every heft class of %s has plating" % [look, pilot], bare, [])
		var floating := 0
		for n in shell.layers:
			for view in _views(shell.layers[n].pod):
				if view.layers != 0 and _far(view.mesh) < BallLooks.INSIDE_RADIUS:
					floating += 1
		t.eq("%s: no gap panel of %s floats inside the ball" % [look, pilot], floating, 0)
		var cut := 0
		var total := 0
		var painted := 0
		var enamelled := 0
		for view in _views(core):
			for i in view.mesh.get_surface_count():
				var mat: Material = view.get_active_material(i)
				total += 1
				if _is_window(mat):
					cut += 1
					if _number(mat, "paint_take") > 0.0:
						painted += 1
					if _number(mat, "enamel_take") > 0.0:
						enamelled += 1
		t.check("%s: the window is on every surface of %s's rolling part" % [look, pilot], total > 0 and cut == total, "%d of %d" % [cut, total])
		t.check("%s: an equipped paint reaches %s's plating" % [look, pilot], painted > 0)
		t.check("%s: %s's plating wears the pilot's own enamel" % [look, pilot], enamelled > 0)
		var kit := 0
		var rings := 0
		var static_panels := 0
		for view in _views(pod):
			for i in view.mesh.get_surface_count():
				var mat: Material = view.get_active_material(i)
				if _is_window(mat):
					kit += 1
					var panel = mat.get_shader_parameter("roll_panel")
					if panel is Color and panel.a > 0.0:
						static_panels += 1
					if view.name in [&"Gyro", &"GyroInner"]:
						rings += 1
						t.check("%s: %s's %s and its outline clear the pilot" % [look, pilot, view.name],
							_clear_ring(mat) and _inked(mat) and mat.next_pass.get_shader_parameter("tube") == BallLooks.PLATING_RADIUS)
					elif _number(mat, "keep_within") < 0.9:
						t.check("%s: %s's cockpit is never cut" % [look, pilot], false, "keep_within %s" % mat.get_shader_parameter("keep_within"))
		t.check("%s: both of %s's gimbal rings take the window" % [look, pilot], rings >= 2, str(rings))
		t.eq("%s: %s's level kit carries no roll markings" % [look, pilot], static_panels, 0)
		t.check("%s: %s's outer kit takes the window" % [look, pilot], kit > 0)
		var seat := 9.0
		for i in (pod as MeshInstance3D).mesh.get_surface_count():
			var mat: Material = (pod as MeshInstance3D).get_active_material(i)
			if _is_window(mat):
				seat = minf(seat, _number(mat, "seat_back_top"))
		t.eq("%s: only a small pilot's seat back is lowered (%s)" % [look, pilot], seat, float(BallLooks.LOW_SEAT_BACK.get(pilot, 9.0)))
		t.eq("%s: no light node rides %s's ball" % [look, pilot], (pod as Node).find_children("*", "Light3D", true, false).size(), 0)
		var cockpits: Array = (pod as Node).find_children(BallLooks.COCKPIT_NODE, "MeshInstance3D", true, false)
		t.eq("%s: %s's level part carries one cockpit" % [look, pilot], cockpits.size(), 1)
		if cockpits.size() == 1:
			var far := 0.0
			for point in (cockpits[0] as MeshInstance3D).mesh.get_faces():
				far = maxf(far, point.length())
			t.check("%s: the cockpit stays inside the plating" % look, far < BallLooks.PLATING_RADIUS, str(far))
			var hidden := 0
			for i in (cockpits[0] as MeshInstance3D).mesh.get_surface_count():
				var mat: Material = (cockpits[0] as MeshInstance3D).get_active_material(i)
				if _is_window(mat) and _number(mat, "keep_within") < 0.9:
					hidden += 1
			t.eq("%s: the cockpit is never cut" % look, hidden, 0)
		var seated: Dictionary = painter.fit_pilot_into(pod, pilot, Color.WHITE)
		if not seated.is_empty():
			t.check("%s: %s's shaded side takes light from their far side" % [look, pilot], _backlit(seated.pilot) > 0)
			var plainly: Dictionary = plain.fit_pilot_into(pod, pilot, Color.WHITE)
			t.eq("%s: today's %s is lit as before" % [look, pilot], _backlit(plainly.pilot), 0)
			plainly.pilot.free()
		var outfits: Array = Cosmetics.ROWS.keys().filter(func(id): return Cosmetics.ROWS[id].get("slot", "") == "outfit" and Cosmetics.ROWS[id].get("pilot", "") == pilot)
		if not seated.is_empty() and not outfits.is_empty():
			t.check("%s: %s's outfit %s mounts on the pilot behind the window" % [look, pilot, outfits[0]], not painter.fit_outfit(seated.pilot, outfits[0], {"class": Color.WHITE}).is_empty())
		if not seated.is_empty():
			var surfaces := _pilot_surfaces(seated.pilot)
			BallLooks.dress(look, shell)
			t.eq("%s: dressing leaves %s and held gear intact" % [look, pilot], _pilot_surfaces(seated.pilot), surfaces)
			painter.repaint_shell(shell, {"class": Color.WHITE, "paint": Color.SEA_GREEN})
			t.eq("%s: repaint preserves %s's backlight and ink" % [look, pilot], _pilot_surfaces(seated.pilot), surfaces)
			t.check("%s: repaint keeps %s's shell window" % [look, pilot], _is_window((core as MeshInstance3D).get_active_material(0)))
		var accents := 0
		for view in _views(core) + _views(pod):
			for i in view.mesh.get_surface_count():
				var mat: Material = view.get_active_material(i)
				if mat != null and mat.resource_name == "class_accent":
					accents += 1
		t.check("%s: the ready glow still lights %s's class accents" % [look, pilot], accents > 0 and painter._glow_rec(shell, true) == accents, "%d accents" % accents)
		t.eq("%s: %s blends nothing its own shell does not" % [look, pilot], _blended(core) + _blended(pod), _blended(own.core) + _blended(own.pod))
		_roll_paint(painter, shell, pilot)
		ball.free()
	if look == CraftBall.LOOK:
		var _marked := t.check("Sable, Rivet and Patch have marks where their shots start",
			["pylon_engineer", "runner_gunner", "line_splicer"].all(func(pilot: String) -> bool: return with_marks.has(pilot)), str(with_marks))
	painter.free()
	plain.free()


# Every mark where a flash, a casing or a bolt starts lies on the gun that is drawn, on the side it had on the old shell,
# also once the ring has turned. False when this pilot has none.
func _shots_start_at_gun(pod: Node3D, own_pod: Node3D, pilot: String) -> bool:
	var ring := pod.get_node_or_null("WeaponRing") as Node3D
	if ring == null:
		return false
	ring.rotation.y = 0.8
	var craft: CraftBall = pod.get_node(CraftBall.NODE_NAME)
	craft.settle()
	var gun: MeshInstance3D = craft.find_child("Gun", true, false)
	var tips := ring.global_transform.affine_inverse() * gun.global_transform * gun.mesh.get_faces()
	var off: Dictionary[String, float] = {}
	for mark_name: String in ["Emitter_L", "Emitter_R", "LaserMuzzle_L", "LaserMuzzle_R"]:
		var mark := ring.get_node_or_null(mark_name) as Node3D
		if mark == null:
			continue
		var old: Node3D = own_pod.get_node("WeaponRing/" + mark_name)
		off[mark_name] = INF
		for tip in tips:
			if tip.x * old.position.x > 0.0:
				off[mark_name] = minf(off[mark_name], tip.distance_to(mark.position))
	if off.is_empty():
		return false
	var _there := t.check("%s, hand-built: shots start at the drawn gun" % pilot, off.values().max() <= 0.05, "metres off: %s" % off)
	return true


# His claws are his weapon. The old model's pair, which they stand in for, is not drawn.
func _claws_stay(pod: Node3D) -> void:
	var events := GameEvents.new()
	var rig: Gauntlets = Gauntlets.fit(pod, events, null, null)
	if not t.check("Tarn, hand-built, gets his claw arms", rig != null):
		events.free()
		return
	var craft: CraftBall = pod.get_node(CraftBall.NODE_NAME)
	# Each looks for strange parts once.
	for i in 2:
		craft.settle()
	var bank: Node3D = pod.get_node("CarrierBank")
	var parts := 0
	var out: Array[String] = []
	var old: Array[String] = []
	for side: String in ["_L", "_R"]:
		for part: String in ["Redjaw", "Hydraulic", "Forearm", "ShoulderCap", "ElbowCap"]:
			for view: MeshInstance3D in _views(bank.get_node(part + side)):
				parts += 1
				if view.layers == 0:
					out.append(part + side + "/" + view.name)
		for part: String in ["ClawUpper", "ClawLower"]:
			for view: MeshInstance3D in _views(bank.get_node(part + side)):
				if view.layers != 0 and view.is_visible_in_tree():
					old.append(part + side)
	var _seen := t.check("Tarn, hand-built: his claw arms stay in sight", parts >= 16 and out.is_empty(), "%d parts, put out: %s" % [parts, out])
	var _gone := t.eq("Tarn, hand-built: the old claws stay hidden", old, [] as Array[String])
	events.free()


# The rolling shell stays and wears the new coat. What the level part of the old shell draws goes, while its nodes stay
# where the game looks for them.
func _crafted(painter: HeroAssets, shell: Dictionary, own: Dictionary, pilot: String) -> void:
	var core: Node3D = shell.core
	var pod: Node3D = shell.pod
	t.check("%s's hand-built fittings keep the hub mounts" % pilot, core.has_node("Hub_00") == (own.core as Node).has_node("Hub_00"))
	t.eq("%s's hand-built fittings keep the weapon ring" % pilot, pod.has_node("WeaponRing"), (own.pod as Node).has_node("WeaponRing"))
	t.check("%s's shell stays inside the collider" % pilot, _reach(core) <= CORE_LIMIT + 0.001, "reach %.4f" % _reach(core))
	var fittings := pod.get_node_or_null(CraftBall.NODE_NAME) as Node3D
	if not t.check("%s's shell carries the hand-built fittings" % pilot, fittings != null):
		return
	var seated: Dictionary = painter.fit_pilot_into(pod, pilot, Color.WHITE)
	if not t.check("%s takes the seat" % pilot, not seated.is_empty()):
		return
	_eyes(seated.pilot, pilot)
	if Crests.FITTINGS.has(pilot):
		t.eq("%s, hand-built, wears no crest of the old model" % pilot, Crests.mount(seated.pilot, pilot).size(), 0)
		var before := pod.get_child_count()
		Signature.fit({"class": pilot, "pilot": seated.pilot, "pod": pod, "player": null}, {})
		# Tarn's claws are the weapon, not an ornament of the old model, so they stay.
		var fitting: Dictionary = Crests.FITTINGS[pilot]
		var claws: bool = fitting.get("gauntlets", false)
		t.eq("%s, hand-built, gets no outriggers of the old model" % pilot, pod.get_child_count(), before + int(claws))
		var _claws_only := t.eq("%s, hand-built, keeps a fitting of its own only for claws" % pilot, pod.has_node("PilotSignature"), claws)
	# Godot takes "_loop" off a clip's name unless the model's import file says otherwise, and that file is easy to leave out of a commit.
	var clips: Array = (seated.pilot as Node).find_children("*", "AnimationPlayer", true, false).filter(func(player): return player.has_animation("idle_loop"))
	t.check("%s keeps the clip names of their model (nodes/use_name_suffixes=false, import file committed)" % pilot, not clips.is_empty())
	var worn := _pilot_surfaces(seated.pilot)
	var built := _pilot_surfaces(fittings)
	var paint := _slot(core, "paint")
	var tint := func(): return (core as MeshInstance3D).get_active_material(paint).get_shader_parameter("paint_tint")
	var first = tint.call()
	for when in ["fitted", "repainted"]:
		if when == "repainted":
			painter.repaint_shell(shell, {"class": Color.WHITE, "paint": Color.SEA_GREEN})
			t.check("%s's shell takes the new paint" % pilot, tint.call() != first, str(tint.call()))
		var plain: Array = []
		for view in _views(core):
			for i in view.mesh.get_surface_count():
				var mat := view.get_active_material(i) as ShaderMaterial
				if mat == null or mat.shader != BallLooks.CUTAWAY_SHADER_RES:
					plain.append("%s %d" % [view.name, i])
		t.eq("%s, %s: every surface of the shell keeps the game's rolling paint" % [pilot, when], plain, [])
		_wall(core, pilot, when)
		var old: Array = _views(pod).filter(func(view):
			return view.layers != 0 and not fittings.is_ancestor_of(view) and not (seated.pilot as Node).is_ancestor_of(view))
		t.eq("%s, %s: nothing of the old level part draws" % [pilot, when], old.map(func(view): return view.name), [])
		t.eq("%s, %s: one set of fittings" % [pilot, when], pod.find_children(CraftBall.NODE_NAME + "*", "Node3D", true, false).size(), 1)
		t.eq("%s, %s: the fittings keep their materials" % [pilot, when], _pilot_surfaces(fittings), built)
		t.eq("%s, %s: pilot and held gear keep their materials" % [pilot, when], _pilot_surfaces(seated.pilot), worn)
	t.eq("no light node rides %s's shell" % pilot, pod.find_children("*", "Light3D", true, false).size(), 0)


# The wall behind every pilot is dark, and the skin carries marks that show the roll. A misspelt value would leave the wall pale and say nothing.
func _wall(core: Node3D, pilot: String, when: String) -> void:
	var stripe: Color = CraftBall.STRIPES.get(CraftBall.KITS[pilot], Color.TRANSPARENT)
	var row: Dictionary = CraftBall.wall_of(CraftBall.KITS[pilot]).merged({"marked": 1.0, "stripe": stripe, "round_at": CraftBall.ROUND_AT})
	var known := (BallLooks.CUTAWAY_SHADER_RES.get_shader_uniform_list() + RollGlass.GLASS.get_shader_uniform_list()).map(func(one): return String(one.name))
	for key: String in row:
		t.check("the shell has a %s for %s to set" % [key, pilot], key in known)
	for key: String in row:
		var worn := {}
		for view in _views(core):
			for i in view.mesh.get_surface_count():
				worn[(view.get_active_material(i) as ShaderMaterial).get_shader_parameter(key)] = true
		t.eq("%s, %s: the whole shell wears their %s" % [pilot, when, key], worn.keys(), [row[key]])
	var inked := _views(core).filter(func(view): return range(view.mesh.get_surface_count()).any(func(i): return _inked(view.get_active_material(i))))
	t.eq("%s, %s: no line follows the corners of the plating" % [pilot, when], inked.map(func(view): return view.name), [])
	var paint := (core as MeshInstance3D).mesh.surface_get_arrays(_slot(core, "paint"))
	var points: PackedVector3Array = paint[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = paint[Mesh.ARRAY_INDEX]
	var nearest := INF
	for i in range(0, corners.size(), 3):
		for k in 3:
			nearest = minf(nearest, ((points[corners[i + k]] + points[corners[i + (k + 1) % 3]]) * 0.5).length())
	t.check("%s, %s: the round cut lies inside every flat side of the plating" % [pilot, when], CraftBall.ROUND_AT <= nearest and CraftBall.ROUND_AT > nearest - 0.02, "%.4f, nearest %.4f" % [CraftBall.ROUND_AT, nearest])


# On the ground red and orange mean danger, and amber is the lamp over the goal.
func _stripes() -> void:
	var taken := [Palette.HAZARD, Palette.AMBER]
	for stem: String in CraftBall.STRIPES:
		var own: Color = CraftBall.STRIPES[stem]
		t.check("%s is a pilot with a ball of their own" % stem, stem in CraftBall.KITS.values())
		for other: Color in taken:
			t.check("%s's stripe is no signal colour" % stem, absf(angle_difference(own.h * TAU, other.h * TAU)) > deg_to_rad(60.0), "hue %.2f against %.2f" % [own.h, other.h])
		taken.append(own)


# On the choice card the marks behind a pilot step back into the wall, and nowhere else.
func _card(pilot: String) -> void:
	var stem: String = CraftBall.KITS[pilot]
	var card := ClassPreview.new(ClassDef.by_id(pilot), Vector2(320, 230), false, true)
	card._painter = HeroAssets.previewing()
	card._painter.ctx.tuning.set_option(Tuning.BALL_LOOK_KEY, CraftBall.LOOK)
	root.add_child(card)
	for i in 400:
		if card.prepared():
			break
		card.prepare_next()
		await process_frame
	var wall := CraftBall.wall_of(stem)
	var want: Color = wall.wall_mark.lerp(wall.lining, CraftBall.CARD_HUSH.get(stem, 0.0))
	var worn := {}
	for view in _views(card).filter(func(one): return one.layers != 0):  # the seat that gave way is on no layer
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i) as ShaderMaterial
			if mat != null and mat.shader == BallLooks.CUTAWAY_SHADER_RES:
				worn[mat.get_shader_parameter("wall_mark")] = true
	t.eq("%s's card sets how far the wall steps back" % pilot, worn.keys(), [want])
	card.queue_free()
	await process_frame


# A misspelt value in a pilot's row would leave the eye as it was and say nothing.
func _eyes(seated: Node, pilot: String) -> void:
	var known := CraftBall.Surface.EYE.get_shader_uniform_list().map(func(row): return String(row.name))
	var row: Dictionary = CraftBall.EYES.get(CraftBall.KITS[pilot], {})
	var eyes := 0
	for mat in _pilot_surfaces(seated):
		if not mat is ShaderMaterial or mat.shader != CraftBall.Surface.EYE:
			continue
		eyes += 1
		for key: String in row:
			t.check("the eye has a %s for %s to set" % [key, pilot], key in known, str(known))
			t.eq("%s's eye wears their own %s" % [pilot, key], mat.get_shader_parameter(key), row[key])
	t.check("%s has eyes of their own" % pilot, eyes > 0)


func _roll_paint(painter: HeroAssets, shell: Dictionary, pilot: String) -> void:
	var core := shell.core as MeshInstance3D
	var slot := _slot(core, "paint")
	if not t.check("%s has a rolling paint surface" % pilot, slot >= 0):
		return
	for id in ["paint_any_night", "paint_any_salt"]:
		var tint: Color = Cosmetics.ROWS[id].tint
		painter.repaint_shell(shell, {"class": Color.WHITE, "paint": tint})
		var mat := core.get_active_material(slot) as ShaderMaterial
		var panel = mat.get_shader_parameter("roll_panel")
		t.check("%s's rotating panels stand out against %s" % [pilot, Cosmetics.ROWS[id].name],
			panel is Color and panel.a > 0.0 and absf(panel.srgb_to_linear().get_luminance() - tint.srgb_to_linear().get_luminance()) > 0.5, str(panel))
		var window := _number(mat, "window")
		var opening := sqrt(1.0 - window * window)
		t.check("%s's painted shoulder leaves three quarters of the diameter for the pilot" % pilot,
			window > BallLooks.WINDOW and opening > 0.75 and _number(mat, "fringe") < BallLooks.WINDOW_FRINGE)
		t.check("%s's paint and ink leave the same opening" % pilot, _inked(mat) and _number(mat.next_pass, "window") == window)


func _mounted_cockpit(pilot: String) -> void:
	var tuning := _tuning("cutaway")
	var player := PlayerBall.new()
	root.add_child(player)
	var events := GameEvents.new()
	player.add_child(events)
	player.setup(tuning, events, Vector3.ZERO)
	player.fit_class(ClassDef.by_id(pilot))
	var painter := _painter(tuning)
	painter.attach_player(player)
	var rec := painter.shell_of(player)
	var rig := player.pod_mount().get_node_or_null("HeroPod/CraftCockpitRig")
	if t.check("%s seats a live pilot with cockpit controls" % pilot, rig != null and rec.get("liveliness") != null):
		var bound := 0
		for key in HeroAssets.COCKPIT_CONTROLS:
			var control := rig.get_node_or_null(HeroAssets.COCKPIT_CONTROLS[key]) as MeshInstance3D
			if control != null and control.mesh != null and control.mesh.get_surface_count() > 0 and rec.liveliness.cockpit_control(key) == control:
				bound += 1
		t.eq("%s binds all five control meshes" % pilot, bound, 5)
		var controls := _pilot_surfaces(rig)
		var worn := _pilot_surfaces(rec.pilot)
		t.check("%s starts with opaque cockpit hardware" % pilot, not controls.is_empty() and controls.all(func(mat): return mat is BaseMaterial3D))
		var core := rec.core as MeshInstance3D
		var paint := _slot(core, "paint")
		var stock := core.get_active_material(paint) as ShaderMaterial if paint >= 0 else null
		var panel = stock.get_shader_parameter("roll_panel") if stock != null else null
		t.check("%s's stock panels ride the rolling body" % pilot,
			core.get_parent() == player.roll_node().get_parent() and panel is Color and panel.a > 0.0)
		painter.repaint_shell(rec.shell, {"class": player.class_color(), "paint": Color.SEA_GREEN})
		t.eq("%s repaint preserves the five controls' materials" % pilot, _pilot_surfaces(rig), controls)
		t.eq("%s repaint preserves the live pilot and wearables" % pilot, _pilot_surfaces(rec.pilot), worn)
		var mat := core.get_active_material(paint) if paint >= 0 else null
		t.check("%s repaint changes the plating behind the window" % pilot,
			_is_window(mat) and BallLooks.unwindowed(mat) == painter.material("paint", Color.SEA_GREEN))
		BallLooks.dress("cutaway", rec.shell)
		t.eq("%s re-dress preserves the five controls' materials" % pilot, _pilot_surfaces(rig), controls)
		t.eq("%s re-dress preserves the live pilot and wearables" % pilot, _pilot_surfaces(rec.pilot), worn)
		t.check("%s can ink the pilot directly" % pilot, InkOutline.apply(rec.pilot, "pilot") > 0)
		t.check("%s can ink the rig directly" % pilot, InkOutline.apply(rig, "pilot") > 0)
	painter.free()
	player.free()


# What rides the rolling ball takes the window under a plated look, and only then.
func _riders() -> void:
	var roll := Node3D.new()
	root.add_child(roll)
	roll.position = Vector3(3.0, 1.0, -2.0)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.4, 0.4, 0.45)
	var chunk := MeshInstance3D.new()
	chunk.mesh = BoxMesh.new()
	chunk.material_override = steel
	roll.add_child(chunk)
	var shared := ArrayMesh.new()
	shared.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	var face := StandardMaterial3D.new()
	face.vertex_color_use_as_albedo = true
	shared.surface_set_material(0, face)
	var plates := MultiMeshInstance3D.new()
	plates.multimesh = MultiMesh.new()
	plates.multimesh.mesh = shared
	roll.add_child(plates)
	var halo := MeshInstance3D.new()
	halo.mesh = BoxMesh.new()
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.material_override = flat
	roll.add_child(halo)
	var ghost := MeshInstance3D.new()
	ghost.mesh = BoxMesh.new()
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.material_override = clear
	roll.add_child(ghost)
	var lamp := MeshInstance3D.new()
	lamp.mesh = BoxMesh.new()
	var lit := StandardMaterial3D.new()
	lit.emission_enabled = true
	lit.emission = Color(0.5, 0.5, 0.5)
	lit.emission_energy_multiplier = 3.0
	lamp.material_override = lit
	roll.add_child(lamp)
	BallLooks.ride(BallLooks.TODAY, roll)
	t.check("today: a rider keeps its material", chunk.material_override == steel and plates.multimesh.mesh == shared)
	BallLooks.ride("cutaway", roll)
	var cut := chunk.material_override as ShaderMaterial
	t.check("cutaway: a rider takes the window", _is_window(cut))
	t.check("cutaway: a rider's window is held at the ball's centre", cut != null and cut.get_shader_parameter("held") == true and cut.get_shader_parameter("centre_at") == roll.global_position)
	t.check("cutaway: panel plates take the window on a mesh of their own", plates.multimesh.mesh != shared and _is_window(plates.multimesh.mesh.surface_get_material(0)))
	t.check("cutaway: the mesh other balls share is untouched", shared.surface_get_material(0) == face)
	t.check("cutaway: an unshaded or see-through rider keeps its material", halo.material_override == flat and ghost.material_override == clear)
	var glow = (lamp.material_override as ShaderMaterial).get_shader_parameter("glow")
	t.check("cutaway: a rider's glow is its linear colour times its energy", glow is Vector3 and absf(glow.x - Color(0.5, 0.5, 0.5).srgb_to_linear().r * 3.0) < 0.001, str(glow))
	var twin := MeshInstance3D.new()
	twin.mesh = BoxMesh.new()
	var steel_again := StandardMaterial3D.new()
	steel_again.albedo_color = steel.albedo_color
	twin.material_override = steel_again
	var holder := Node3D.new()
	roll.add_child(holder)
	BallLooks.ride("cutaway", roll)
	holder.add_child(twin)
	roll.position = Vector3(5.0, 1.0, 0.0)
	BallLooks.ride("cutaway", roll)
	t.check("cutaway: a rider added later under a child is cut and shares the material", twin.material_override == cut)
	t.eq("cutaway: the window follows the ball", cut.get_shader_parameter("centre_at"), roll.global_position)
	t.eq("cutaway: riders add one material per look", (roll.get_meta(BallLooks.RIDER_META).cuts as Dictionary).size(), 3)
	var part := Node3D.new()
	part.name = "Part_hot_rivets"
	var fitting := MeshInstance3D.new()
	fitting.mesh = shared
	fitting.material_override = steel
	part.add_child(fitting)
	var foot := Node3D.new()
	foot.name = "Foot_diamond"
	part.add_child(foot)
	var plate := MeshInstance3D.new()
	plate.mesh = BoxMesh.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color.GOLD
	plate.set_surface_override_material(0, brass)
	foot.add_child(plate)
	holder.add_child(part)
	BallLooks.ride("cutaway", roll)
	t.check("a new fitting on the rolling shell shares the window", fitting.material_override == cut)
	var fixed := plate.get_active_material(0) as ShaderMaterial
	t.check("a fitting's base clears the pilot even when equipped while stationary",
		_is_window(fixed) and fixed.get_shader_parameter("centre_at") == roll.global_position)
	InkOutline.apply(fitting, "pilot")
	roll.position = Vector3(12.0, 3.0, 9.0)
	BallLooks.ride("cutaway", roll)
	t.check("the fitting's outline follows the moving window", _inked(cut) and cut.next_pass.get_shader_parameter("centre_at") == roll.global_position)
	var unlined := InkOutline.strip(cut) as ShaderMaterial
	roll.position += Vector3(6.0, 0.0, 1.0)
	BallLooks.ride("cutaway", roll)
	t.check("a fitting stripped for a horde still follows the window",
		_is_window(unlined) and not _inked(unlined) and _inked(cut) and unlined.get_shader_parameter("centre_at") == roll.global_position)
	var unused_base: WeakRef = weakref(fixed)
	fixed = null
	roll.free()
	t.check("keeping a fitting after its ball is gone releases the rest of the build",
		is_instance_valid(cut) and unused_base.get_ref() == null)


class Crowd extends Node:
	var spatial_hash := range(100)


func _moving_window() -> void:
	var previous_hz := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var tuning := _tuning("cutaway")
		# Run the painter before the visual root catches up, with pod steering throttled.
		var painter := _painter(tuning)
		var crowd := Crowd.new()
		painter.add_child(crowd)
		painter.ctx.spawner = crowd
		var player := PlayerBall.new()
		root.add_child(player)
		var events := GameEvents.new()
		player.add_child(events)
		player.setup(tuning, events, Vector3.ZERO)
		player.fit_class(ClassDef.by_id("pylon_engineer"))
		painter.attach_player(player)
		var plate := MeshInstance3D.new()
		plate.mesh = BoxMesh.new()
		plate.material_override = StandardMaterial3D.new()
		player.roll_node().add_child(plate)
		player.reset_to(Vector3.UP * 5.0, Vector3.RIGHT * 36.0)
		await process_frame
		var start := player.shown_position()
		var synced := true
		for frame in range(8):
			await physics_frame
			await process_frame
			var shown := player.shown_position()
			await process_frame
			var cut := BallLooks.rider_window(plate)
			synced = synced and cut != null and cut.get_shader_parameter("centre_at") == shown
		t.check("%d Hz: the ball moved through the horde" % hz, start.distance_to(player.shown_position()) > 0.25)
		t.check("%d Hz: every fitting follows the displayed ball between steering updates" % hz, synced)
		painter.free()
		player.free()
	Engine.physics_ticks_per_second = previous_hz


func _scrap() -> void:
	var roll := Node3D.new()
	root.add_child(roll)
	var acc := Accretion.new()
	acc.setup()
	roll.add_child(acc)
	var had_horde := root.has_meta("horde_active")
	var previous = root.get_meta("horde_active", false)
	for horde in [false, true, false]:
		root.set_meta("horde_active", horde)
		await physics_frame
		acc.show_build(4.0, [], [], 1)
		BallLooks.ride("cutaway", roll)
		if not horde:
			InkOutline.apply(acc, "pilot")
		acc.show_build(4.0, [], [], 1)
		roll.position += Vector3(3.0, 0.5, -1.0)
		BallLooks.ride("cutaway", roll)
		var clear := 0
		for piece in acc.get_children():
			if piece is MeshInstance3D:
				var mat = piece.material_override
				if _is_window(mat) and _inked(mat) != horde and mat.get_shader_parameter("centre_at") == roll.global_position:
					clear += 1
		t.eq("scrap keeps the moving window when the build refreshes (horde %s)" % horde, clear, Accretion.chunks_for(4.0))
		var flight := Node3D.new()
		root.add_child(flight)
		acc.fling(1, Vector3(0.0, 1.0, 6.0), flight)
		var away := flight.get_child(0) as MeshInstance3D
		t.check("loose scrap is solid on the camera side of the ball (horde %s)" % horde,
			not _is_window(away.get_active_material(0)) and _inked(away.get_active_material(0)) != horde)
		flight.free()
	await process_frame
	await process_frame
	t.eq("clearing the flight effect releases detached scrap", acc.flung_count(), 0)
	var painter := _painter(_tuning("cutaway"))
	for chunk in acc.get_children():
		if chunk is MeshInstance3D:
			painter.dress_chunk(chunk)
	BallLooks.ride("cutaway", roll)
	var loose := Node3D.new()
	root.add_child(loose)
	acc.fling(1, Vector3(0.0, 1.0, 6.0), loose)
	var stolen := loose.get_child(0) as MeshInstance3D
	t.check("a dressed chunk leaves the cockpit window behind when the crane takes it",
		stolen.has_node("HeroChunk") and stolen.layers != 0 and not _is_window(stolen.get_active_material(0)))
	loose.free()
	painter.free()
	if had_horde:
		root.set_meta("horde_active", previous)
	else:
		root.remove_meta("horde_active")
	roll.free()


# A swap hero_assets makes after the fit keeps the surface's window and ink line: Kest's satchel
# bands on the weapon ring (gated as the bands gate their satchels), Kest's mortar fuse, and the
# ready glow on and off on Cannon's barrel seams. Under today's look the swaps are as they were.
func _kept() -> void:
	var painter := _painter(_tuning("cutaway"))
	var paint := Color(0.85, 0.3, 0.55)
	var ball := Node3D.new()
	root.add_child(ball)
	var kest: Dictionary = painter.fit_shell_into(ball, "demolitions_caster", "", 1, {"class": Color.WHITE, "paint": paint})
	var ring := (kest.pod as Node).get_node_or_null("WeaponRing") as MeshInstance3D
	var mortar := (kest.pod as Node).get_node_or_null("WeaponRing/Mortar") as MeshInstance3D
	if not t.check("kept: Kest's shell has a weapon ring and mortar", ring != null and mortar != null):
		ball.free()
		painter.free()
		return
	var band := _slot(ring, "paint")
	var fuse := _slot(mortar, "class_accent")
	var fitted := ring.get_active_material(band) as ShaderMaterial
	t.check("kept: the fitted ring's paint wears the window and the pilot's line", _is_window(fitted) and _inked(fitted))
	t.check("kept: the mortar's class accent takes the window at the fit", _is_window(mortar.get_active_material(fuse)))
	var state := {"lit_count": 2, "heft_class": 1, "mortar_recoil": 0.0, "mortar_pitch": 0.0, "fuse_boost": false,
		"fuse_glow": 0.6, "fuse_blink": false}
	painter.apply_kest_state(kest.pod, state, paint)
	var bands := ring.get_active_material(band) as ShaderMaterial
	t.check("kept: after Kest's state the ring's bands are behind the window", _is_window(bands) and bands.shader.code.contains("lit_count"))
	t.check("kept: the bands are the equipped paint's", BallLooks.unwindowed(bands) == painter.kest_band_material(paint)
		and bands.get_shader_parameter("paint_tint") == painter.kest_band_material(paint).get_shader_parameter("paint_tint"))
	var same := true
	for key in ["window", "centre_local", "keep_within", "tube", "back_is_kit", "seat_back_top"]:
		same = same and bands.get_shader_parameter(key) == fitted.get_shader_parameter(key)
	t.check("kept: the bands cut the window the fit cut", same)
	var line := bands.next_pass as ShaderMaterial
	t.check("kept: the bands keep the pilot's cutaway line, gated as the bands gate their satchels", _inked(bands)
		and line.get_shader_parameter("centre_local") == fitted.next_pass.get_shader_parameter("centre_local")
		and line.shader.code.contains("uniform float window") and line.shader.code.contains("heft_class"))
	var lit := mortar.get_active_material(fuse) as ShaderMaterial
	t.check("kept: the fuse is behind the window", _is_window(lit) and BallLooks.unwindowed(lit) == painter.kest_fuse_material(false)
		and lit.shader.code.contains("fuse_glow"))
	painter.apply_kest_state(kest.pod, state, paint)
	t.check("kept: Kest's state each frame makes nothing new", ring.get_active_material(band) == bands and mortar.get_active_material(fuse) == lit)
	painter._glow_rec(kest, true)
	t.check("kept: the ready glow brightens the fuse behind the window", _is_window(mortar.get_active_material(fuse))
		and BallLooks.unwindowed(mortar.get_active_material(fuse)) == painter.kest_fuse_material(true))
	painter._glow_rec(kest, false)
	t.check("kept: and the fuse dims back to the same material", mortar.get_active_material(fuse) == lit)
	var cannon: Dictionary = painter.fit_shell_into(ball, "remembered_cannon", "", 1, {"class": Color.WHITE})
	var seams: Array = []
	for view in _views(cannon.core) + _views(cannon.pod):
		for i in view.mesh.get_surface_count():
			if HeroAssets.slot_of(view.mesh, i) == "class_accent":
				seams.append([view, i, view.get_active_material(i)])
	var calm := painter.material("class_accent", Color.WHITE)
	var ready := painter.ready_material(Color.WHITE)
	var cut := not seams.is_empty()
	for seam in seams:
		cut = cut and _is_window(seam[2]) and BallLooks.unwindowed(seam[2]) == calm
	t.check("kept: Cannon's barrel seams take the window at the fit", cut, "%d seams" % seams.size())
	t.eq("kept: the ready glow lights every seam", painter._glow_rec(cannon, true), seams.size())
	var glowing := true
	for seam in seams:
		var mat: Material = seam[0].get_active_material(seam[1])
		glowing = glowing and (_is_window(mat) and BallLooks.unwindowed(mat) == ready
			and mat.get_shader_parameter("centre_local") == seam[2].get_shader_parameter("centre_local"))
	t.check("kept: lit seams stay behind the window", glowing)
	t.eq("kept: the glow goes out on every seam", painter._glow_rec(cannon, false), seams.size())
	var back := true
	for seam in seams:
		back = back and seam[0].get_active_material(seam[1]) == seam[2]
	t.check("kept: each seam is back on the material the fit gave it", back)
	var cannon_ring := (cannon.pod as Node).get_node("WeaponRing") as MeshInstance3D
	t.check("kept: the glow leaves the shell's line", _inked(cannon_ring.get_active_material(_slot(cannon_ring, "paint"))))
	var plain := _painter(_tuning(BallLooks.TODAY))
	var today: Dictionary = plain.fit_shell_into(ball, "demolitions_caster", "", 1, {"class": Color.WHITE, "paint": paint})
	var today_ring := (today.pod as Node).get_node("WeaponRing") as MeshInstance3D
	plain.apply_kest_state(today.pod, state, paint)
	t.check("kept: today's Kest wears the bands themselves", today_ring.get_active_material(_slot(today_ring, "paint")) == plain.kest_band_material(paint))
	ball.free()
	plain.free()
	painter.free()


func _slot(view: MeshInstance3D, slot: String) -> int:
	for i in view.mesh.get_surface_count():
		if HeroAssets.slot_of(view.mesh, i) == slot:
			return i
	return -1


func _inked(mat: Material) -> bool:
	return mat != null and mat.next_pass != null and mat.next_pass.get_meta("ink_role", "") == "pilot"


# Stands in for the player where the game's own pilot fitting asks for the class colour.
class _Rider:
	func class_color() -> Color:
		return Color.WHITE


func _observe(glance: PilotGlance, still: bool, eye: Vector3, seconds: float) -> void:
	var hz := Engine.physics_ticks_per_second
	for i in roundi(seconds * hz):
		glance.observe(still, eye, 1.0 / hz)


# The pilot's glance back at the camera (pilot_glance.gd): only at rest, only toward a camera
# behind, over the shoulder on the camera's side, and gone the moment the ball moves.
func _glance() -> void:
	var painter := _painter(_tuning("cutaway"))
	var ball := Node3D.new()
	root.add_child(ball)
	var shell: Dictionary = painter.fit_shell_into(ball, _pilot_ids[0], "", 1, {"class": Color.WHITE})
	var seated: Dictionary = painter.fit_pilot_into(shell.pod, _pilot_ids[0], Color.WHITE)
	var glance = PilotGlance.seat(seated.pilot)
	t.check("glance: seats on the pilot's skeleton", glance != null and glance.get_parent() is Skeleton3D)
	if glance == null:
		return
	var skeleton: Skeleton3D = glance.get_parent()
	var behind_right := skeleton.global_transform * Vector3(2.0, 1.0, 6.0)
	var behind_left := skeleton.global_transform * Vector3(-2.0, 1.0, 6.0)
	var ahead := skeleton.global_transform * Vector3(0.5, 1.0, -6.0)
	_observe(glance, false, behind_right, 2.0)
	t.eq("glance: a moving ball's pilot looks ahead", glance.turn, 0.0)
	_observe(glance, true, behind_right, PilotGlance.FIRST_AFTER - 0.1)
	t.eq("glance: nothing before the ball has sat still a moment", glance.turn, 0.0)
	_observe(glance, true, behind_right, 2.0 / 3.0)
	t.check("glance: then over the right shoulder to a camera behind on the right", glance.turn > 0.8, str(glance.turn))
	var head := skeleton.find_bone("head")
	var rests := {}
	for bone_name in PilotGlance.SHARES:
		rests[bone_name] = skeleton.get_bone_pose_rotation(skeleton.find_bone(bone_name))
	# The way the face points, in the head bone's own axes; the pilot faces -Z at rest.
	var face: Vector3 = skeleton.get_bone_global_pose(head).basis.orthonormalized().inverse() * Vector3.FORWARD
	glance._process_modification()
	var faces: Vector3 = skeleton.get_bone_global_pose(head).basis.orthonormalized() * face
	t.check("glance: the face turns to the camera's side and past the shoulder", faces.x > 0.5 and faces.z > 0.0, str(faces))
	for bone_name in rests:
		skeleton.set_bone_pose_rotation(skeleton.find_bone(bone_name), rests[bone_name])
	_observe(glance, false, behind_right, 0.5)
	t.check("glance: gone within half a second of the ball moving", absf(glance.turn) < 0.02, str(glance.turn))
	_observe(glance, true, behind_left, PilotGlance.FIRST_AFTER + 0.6)
	t.check("glance: over the left shoulder to a camera on the left", glance.turn < -0.8, str(glance.turn))
	_observe(glance, true, behind_left, PilotGlance.HOLD + 1.0)
	t.check("glance: the look is held, then the pilot turns back", absf(glance.turn) < 0.02, str(glance.turn))
	_observe(glance, false, ahead, 1.0)
	_observe(glance, true, ahead, PilotGlance.FIRST_AFTER + 0.6)
	t.eq("glance: no glance at a camera in front", glance.turn, 0.0)
	var plain := _painter(null)
	for case in [[painter, true], [plain, false]]:
		var rec: Dictionary = case[0].fit_shell_into(ball, _pilot_ids[0], "", 1, {"class": Color.WHITE})
		rec["class"] = _pilot_ids[0]
		rec["player"] = _Rider.new()
		case[0]._fit_pilot(rec)
		t.eq("glance: the game seats one under %s: %s" % [case[0].ball_look(), case[1]], rec.get("glance") != null, case[1])
		if rec.get("pilot") != null:
			t.eq("glance: one modifier at most on that pilot", rec.pilot.find_children("PilotGlance", "", true, false).size(), 1 if case[1] else 0)
	t.check("glance: a still ball is at rest", painter._at_rest({"reaction": ""}, 0.1))
	t.check("glance: a moving ball is not", not painter._at_rest({"reaction": ""}, 2.0))
	t.check("glance: a reaction clip ends the rest", not painter._at_rest({"reaction": "hit"}, 0.1))
	ball.free()
	painter.free()
	plain.free()


func _clear_ring(mat: ShaderMaterial) -> bool:
	return mat.get_shader_parameter("keep_within") == 0.0 and mat.get_shader_parameter("tube") == BallLooks.PLATING_RADIUS


func _is_window(mat: Material) -> bool:
	return mat is ShaderMaterial and mat.shader != null and mat.shader.code.contains("uniform float window")


func _number(mat: ShaderMaterial, key: String) -> float:
	var value = mat.get_shader_parameter(key)
	return float(value) if value != null else 0.0


func _far(mesh: Mesh) -> float:
	var far := 0.0
	for point in mesh.get_faces():
		far = maxf(far, point.length())
	return far


func _shape(look: String, shell: Dictionary) -> void:
	var core: Node3D = shell.core
	var pod: Node3D = shell.pod
	t.check("%s: the rolling part stays inside the collider" % look, _reach(core) <= CORE_LIMIT + 0.001, "reach %.4f" % _reach(core))
	for mount in ["Dome", "Control_Grip_L", "Control_Grip_R", "Control_LapBar", "Control_Pedal_L", "Control_Pedal_R"]:
		t.check("%s: the cockpit keeps %s" % [look, mount], pod.find_child(mount, true, false) != null)
	var core_blend := _blended(core)
	var pod_blend := _blended(pod)
	if look == "bell":
		t.eq("bell: the glass is the one blended surface", [core_blend, pod_blend], [0, 1])
		var canopies := 0
		for view in _views(pod):
			for i in view.mesh.get_surface_count():
				var mat := view.get_active_material(i) as ShaderMaterial
				if mat != null and mat.shader.code.contains("glint"):
					canopies += 1
		t.eq("bell: the glass wears the canopy", canopies, 1)
	else:
		t.eq("%s: nothing blends" % look, core_blend + pod_blend, 0)


func _views(node: Node) -> Array:
	var views: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		views.append(node)
	return views


func _reach(core: Node3D) -> float:
	var far := 0.0
	for view in _views(core):
		for i in view.mesh.get_surface_count():
			for v in view.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				far = maxf(far, (core.transform.affine_inverse() * _to_root(view) * v).length())
	return far


func _to_root(node: Node3D) -> Transform3D:
	var core := node
	var out := Transform3D.IDENTITY
	while core != null and String(core.name) != "HeroCore":
		out = core.transform * out
		core = core.get_parent() as Node3D
	return (core.transform if core != null else Transform3D.IDENTITY) * out


func _blended(node: Node) -> int:
	var count := 0
	for view in _views(node):
		for i in view.mesh.get_surface_count():
			var mat: Material = view.get_active_material(i)
			if mat is BaseMaterial3D and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				count += 1
			elif mat is ShaderMaterial and mat.shader != null and mat.shader.code.contains("ALPHA ="):
				count += 1
	return count


func _toggle_looks() -> void:
	var part_ids := ["sunforged_core", "gatling_heart", "horizon_optic"]
	for seq: Array in [["cutaway", "today"], ["today"]]:
		var game := Game.new()
		game.test_mode = true
		game.table = "park"
		root.add_child(game)
		game.ctx.calm = true
		var flow: Flow = game.flow
		var run: RunState = game.run
		var ball: PlayerBall = game.player
		var switches: Tuning = game.ctx.tuning
		var _said: bool = switches.set_option(Tuning.BALL_LOOK_KEY, "forged")
		flow.press_start()
		flow.choose_class(0)
		run.add_scrap(120, Vector3.ZERO)
		for part_id: String in part_ids:
			run.add_part(part_id, "shop")
		ball.set_velocity_now(Vector3(0.0, 0.0, -20.0))
		for _i in 6:
			await physics_frame
			await process_frame
		var acc: Accretion = game.ctx.build.accretion
		var roll: Node3D = ball.roll_node()
		var rolling := roll.get_parent()
		var glass := rolling.get_node_or_null("RollGlass") as RollGlass
		_said = t.check("toggle(%s): starts on forged ring" % [seq], acc.on_ring() and acc.piece_count() == part_ids.size() and acc.chunk_count() > 0)
		_said = t.check("toggle(%s): forged sets RollGlass coat overrides" % [seq], glass != null and glass.shows_between == CraftBall.COAT_SHOWS)
		for next_look: String in seq:
			_said = switches.set_option(Tuning.BALL_LOOK_KEY, next_look)
			ball.set_velocity_now(Vector3(0.0, 0.0, -20.0))
			for _i in 4:
				await physics_frame
				await process_frame
			_said = t.check("toggle->%s(%s): leaves CraftBall ring" % [next_look, seq], not acc.on_ring())
			var pieces := acc.pieces()
			_said = t.eq("toggle->%s(%s): keeps rebuilt piece count" % [next_look, seq], pieces.size(), part_ids.size())
			var stranded := 0
			var bad_scale := 0
			var missing_foot := 0
			var forged_mat := 0
			for piece in pieces:
				if piece.position.length() > 1.01:
					stranded += 1
				var has_foot := false
				for child in piece.get_children():
					if String(child.name).begins_with(CraftBall.RARITY_PLATE):
						has_foot = true
					elif child is Node3D and child.has_meta(CraftBall.FITTED):
						bad_scale += 1
				if not has_foot:
					missing_foot += 1
				for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
					for i in view.get_surface_override_material_count():
						var ov := view.get_surface_override_material(i)
						if ov != null and ov.has_meta(CraftBall.FITTED):
							forged_mat += 1
			_said = t.eq("toggle->%s(%s): zero stranded pieces, CraftBall scales, missing Foot_ marks, or forged overrides" % [next_look, seq],
				[stranded, bad_scale, missing_foot, forged_mat], [0, 0, 0, 0])
			if next_look == "cutaway":
				var rw: BallLooks.RiderWindow = roll.get_meta(BallLooks.RIDER_META, null)
				_said = t.check("toggle->cutaway: RiderWindow clean reset to false", rw != null and not rw.clean)
				var uninked := 0
				var window_count := 0
				if rw != null:
					for mat: ShaderMaterial in rw.materials:
						if _is_window(mat) and mat.shader.code.contains("ink_width"):
							window_count += 1
							if not is_equal_approx(_number(mat, "ink_width"), BallLooks.WINDOW_INK):
								uninked += 1
				_said = t.check("toggle->cutaway: rider window ink_width restored", window_count > 0 and uninked == 0, "windows=%d uninked=%d" % [window_count, uninked])
				_said = t.check("toggle->cutaway: RollGlass overrides reset", glass != null and glass.shows_between == RollGlass.DEFAULT_SHOWS_BETWEEN
					and is_equal_approx(_number(glass.coat, "far_paint"), 1.0)
					and is_equal_approx(_number(glass.coat, "marked"), 0.0)
					and glass.coat.get_shader_parameter("stripe") == Color(0.0, 0.0, 0.0, 0.0))
			elif next_look == BallLooks.TODAY:
				_said = t.check("toggle->today(%s): ball_window meta cleared from roll" % [seq], not roll.has_meta(BallLooks.RIDER_META))
				var window_mats := 0
				var window_metas := 0
				for node in roll.find_children("*", "GeometryInstance3D", true, false):
					var gi := node as GeometryInstance3D
					if gi == null:
						continue
					if gi.has_meta(BallLooks.RIDER_META):
						window_metas += 1
					if _is_window(gi.material_override):
						window_mats += 1
					var many := gi as MultiMeshInstance3D
					if many != null and many.multimesh != null and many.multimesh.mesh != null:
						for s: int in many.multimesh.mesh.get_surface_count():
							if _is_window(many.multimesh.mesh.surface_get_material(s)):
								window_mats += 1
					var solid := gi as MeshInstance3D
					if solid != null and solid.mesh != null:
						for s: int in solid.mesh.get_surface_count():
							if _is_window(solid.get_active_material(s)):
								window_mats += 1
				_said = t.eq("toggle->today(%s): zero cutaway shaders or ball_window metas remain on roll" % [seq],
					[window_mats, window_metas], [0, 0])
				_said = t.check("toggle->today(%s): RollGlass hidden and coat reset" % [seq],
					glass == null or (not glass.visible and glass.shows_between == RollGlass.DEFAULT_SHOWS_BETWEEN
						and is_equal_approx(_number(glass.coat, "far_paint"), 1.0)
						and is_equal_approx(_number(glass.coat, "marked"), 0.0)
						and glass.coat.get_shader_parameter("stripe") == Color(0.0, 0.0, 0.0, 0.0)))
		game.free()
		await process_frame
