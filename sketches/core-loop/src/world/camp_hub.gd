extends Node


const Recipes := preload("res://src/world/park/park_recipes.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const Layout := preload("res://src/world/camp_layout.gd")
const Ground := preload("res://src/world/camp_ground.gd")
const Yard := preload("res://src/world/camp_yard.gd")
const Lamps := preload("res://src/world/camp_lamps.gd")
const Gate := preload("res://src/world/camp_gate.gd")
const Breath := preload("res://src/world/camp_breath.gd")
const Horizon := preload("res://src/world/camp_horizon.gd")
const Fence := preload("res://src/world/camp_fence.gd")
const Stove := preload("res://src/world/camp_stove.gd")
const Fetch := preload("res://src/world/camp_fetch.gd")
const Palette := preload("res://src/core/palette.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Bindings := preload("res://src/core/bindings.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const EndingStage := preload("res://src/presentation/ending_stage.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const CallerTile := preload("res://src/ui/caller_tile.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const WorldFxAnchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const FEATURES: Array = [
	preload("res://src/world/camp_skee.gd"),
	preload("res://src/ui/camp_scrapbook.gd"),
	preload("res://src/world/camp_company.gd"),
	preload("res://src/world/camp_wish.gd"),
]

const GLB_DIR := "res://assets/models/camp/"
const HUB_ORIGIN := Vector3(3000.0, 0.0, 3000.0)
const ZONE_RADIUS := 2.5
const SHOP_ZONES := ["lockers", "spil9", "jukebox", "dispatch", "logbook", "radio"]
const FALL_BELOW := -12.0
# Whoever got over the open rim and rolls on comes back from here, long before the land ends.
const TOO_FAR_M := 500.0
const RESCUE_FADE_S := [0.16, 0.12, 0.4]

const CREW_ZONE_M := 6.0
const CREW_SCALE := 1.6
const CREW_FADE_M := 80.0
const CREW_FADE_MARGIN_M := 10.0
const CREW_LOOK_RADIUS := 18.0
const PET_LOOK_RADIUS := 11.0
const BOOST_REACT_SPEED := 18.0
const REACT_RADIUS_M := 16.0
const FAR_LAND_PART := 0.08
const REACT_COOLDOWN_S := 2.0
const QUIP_HOLD_S := 2.2
const QUIP_PER_WORD_S := 0.28
const QUIP_FADE_S := 0.3
const QUIP_REST_S := 1.4
const QUIP_WIDTH := 330.0
const BIN_AT := Vector3(1.9, 0.0, 0.9)
const BIN_LIFT := 0.55
const BIN_STEP := Vector3(0.0, 0.0, 1.35)
const BIN_SLOTS := 24
const BIN_MAX := 3
const BIN_SIZE := Vector3(0.66, 0.3, 1.2)
const SLEEVE_SIDE := 0.5
const SLEEVE_STEP := 0.045
const SLEEVE_LEAN := 0.16
const SLEEVE_INKS := [Palette.COPPER, Palette.BRASS, Palette.VERDIGRIS, Palette.OLD_VERDIGRIS, Palette.SAND,
	Palette.LEDGER_CREAM, Palette.SLATE, Palette.TURQUOISE, Palette.APRICOT, Palette.SODIUM, Palette.RUST]

signal walk_entered
signal walk_left
signal station_entered(id: String)
signal station_left(id: String)
signal pilot_quipped(speaker: String, row_id: String, words: String)

var game
var ball
var camp_store
# Features from the layers above, as files. Each is attached like those in FEATURES, after them.
var guests: Array[String] = []
var root: Node3D
var built := false
var walking := false
var pet_reactions := 0
var crew_reactions := 0
var lamps := Lamps.new()
var walks := 0

var _pieces := {}
var _zones := {}
var _shop_points: Array[Vector3] = []
var _near_shop := false
var _inside: Array[String] = []
var _prompts: CanvasLayer
var _prompt_box: VBoxContainer
var _prompt_buttons := {}
var _clock: Label
var _pet: Node3D
var _fetch: Fetch
var _look_owner: Node3D
var land: Ground
var yard: Yard
var gate: Gate
var breath: Breath
var fence: Fence
var stove: Stove
var horizon: Horizon
var _to_build: Array[Callable] = []
var _read: Array[Resource] = []
var _pieces_of_it := 0
var _spawn := Vector3.ZERO
var _crew := {}
var _react_cooldowns := {}
var _life_clock := 0.0
var _quipped := {}
var _asks := {}
var _pair_played_this_walk := false
var _quip: Control
var _quip_tile
var _quip_label: Label
var _quip_hold := 0.0
var _quip_rest := 0.0
var _quip_tween: Tween
var _rescue: Tween
var _bins: MultiMeshInstance3D
var _sleeves: MultiMeshInstance3D
var _shelved: Array = []
var _prompt_device := ""
var _prompt_interact := ""
var _prompt_jump := ""


func setup(game_ref) -> void:
	name = "CampHub"
	game = game_ref
	ball = game.player
	process_mode = Node.PROCESS_MODE_PAUSABLE


func piece(id: String) -> Node3D:
	return _pieces.get(id)


var _missing_sockets := {}

func socket(id: String, socket_name: String) -> Transform3D:
	var holder: Node3D = _pieces.get(id)
	if holder == null:
		return Transform3D.IDENTITY
	var marker := holder.get_node_or_null("Sockets/" + socket_name) as Node3D
	if marker == null:
		if not _missing_sockets.has(id + "/" + socket_name):
			_missing_sockets[id + "/" + socket_name] = true
			push_warning("camp_hub: %s has no socket %s; placing at the origin" % [id, socket_name])
		return Transform3D.IDENTITY
	return marker.global_transform


func has_socket(id: String, socket_name: String) -> bool:
	var holder: Node3D = _pieces.get(id)
	return holder != null and holder.get_node_or_null("Sockets/" + socket_name) != null


func add_station(id: String, at: Vector3, label: String, key: String, radius: float, on_press: Callable) -> void:
	var verb := key if Bindings.VERBS.has(key) else ""
	var glyph := _verb_glyph(verb) if verb != "" else key
	_zones[id] = {"label": label, "key": glyph, "verb": verb, "on_press": on_press, "area": _make_zone(id, at, radius), "enter": Callable()}


func _verb_glyph(verb: String) -> String:
	return Glyphs.of(verb)


func _zone_glyph(zone: Dictionary) -> String:
	if zone["label"] == "":
		return ""
	var verb := String(zone.get("verb", ""))
	var key := String(zone.get("key", ""))
	if verb == "" and key == "":
		return ""
	if Glyphs.is_pad():
		return Glyphs.of("interact") if verb == "interact" else "pad_a"
	if verb != "":
		var glyph := _verb_glyph(verb)
		zone["key"] = glyph
		return glyph
	return key


func _zone_keycode(zone: Dictionary) -> int:
	var verb := String(zone.get("verb", ""))
	if verb != "" and Bindings.VERBS.has(verb):
		var actions: Dictionary = Bindings.VERBS[verb]["actions"]
		var action := String(actions.keys()[0])
		if InputMap.has_action(action):
			for event in InputMap.action_get_events(action):
				if event is InputEventKey:
					var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
					if code != KEY_NONE:
						return code
	var key := String(zone.get("key", ""))
	if key == "":
		return KEY_NONE
	return KEY_SPACE if key == "key_space" else OS.find_keycode_from_string(key.trim_prefix("key_").to_upper())


func _zone_matches_key(zone: Dictionary, keycode: int) -> bool:
	if keycode == KEY_NONE:
		return false
	var verb := String(zone.get("verb", ""))
	if verb != "" and Bindings.VERBS.has(verb):
		var actions: Dictionary = Bindings.VERBS[verb]["actions"]
		var action := String(actions.keys()[0])
		if InputMap.has_action(action):
			var saw_key := false
			for event in InputMap.action_get_events(action):
				if event is InputEventKey:
					saw_key = true
					var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
					if code == keycode:
						return true
			if saw_key:
				return false
	return _zone_keycode(zone) == keycode


func set_label(id: String, label: String) -> void:
	if not _zones.has(id) or _zones[id]["label"] == label:
		return
	_zones[id]["label"] = label
	_refresh_prompts()


func add_zone(id: String, at: Vector3, radius: float, on_enter := Callable(), on_exit := Callable()) -> void:
	_zones[id] = {"label": "", "key": "", "verb": "", "on_press": Callable(), "area": _make_zone(id, at, radius), "enter": on_enter, "exit": on_exit}


func zone_ids() -> Array:
	return _zones.keys()


func zone_position(id: String) -> Vector3:
	var area: Area3D = _zones[id]["area"]
	return area.global_position


func inside_ids() -> Array[String]:
	return _inside


func inside(id: String) -> bool:
	return id in _inside


func confirm_key() -> int:
	for id in _inside:
		var zone: Dictionary = _zones[id]
		if _zone_glyph(zone) != "":
			return _zone_keycode(zone)
	return KEY_NONE


func press_key(keycode: int) -> bool:
	for id in _inside:
		var zone: Dictionary = _zones[id]
		if _zone_glyph(zone) != "" and _zone_matches_key(zone, keycode):
			var press: Callable = zone["on_press"]
			if press.is_valid():
				press.call()
			if ball != null:
				trigger_camp_reaction("interact", ball.ball_position())
			return true
	return false


func press_station(id: String) -> bool:
	if not walking or not (id in _inside) or not _zones.has(id) or _zones[id]["label"] == "":
		return false
	var press: Callable = _zones[id]["on_press"]
	if press.is_valid():
		press.call()
		if id == "jukebox":
			game.events.world_fact.emit("bay_jukebox", zone_position(id))
		if ball != null:
			trigger_camp_reaction("interact", ball.ball_position())
		return true
	return false


func _input(event: InputEvent) -> void:
	if not _takes_station_input():
		return
	var id := _station_for(event)
	if id != "" and press_station(id):
		get_viewport().set_input_as_handled()


func _takes_station_input() -> bool:
	if not walking or game == null or game.screens == null or not game.screens.walk_live():
		return false
	var take = game.get("launch_take")
	return take == null or not take.busy()


func _station_for(event: InputEvent) -> String:
	var interact := event.is_action_pressed("cl_interact")
	var pad := event as InputEventJoypadButton
	var pad_launch := pad != null and pad.pressed and (pad.button_index == JOY_BUTTON_A or pad.is_action_pressed("cl_jump"))
	if not interact and not pad_launch:
		return ""
	for id in _inside:
		var zone: Dictionary = _zones[id]
		if _zone_glyph(zone) == "":
			continue
		if interact and String(zone.get("verb", "")) == "interact":
			return id
		if pad_launch and id == "gate":
			return id
	return ""


func prompt_words() -> Array:
	var out := []
	for id in _inside:
		if _zone_glyph(_zones[id]) != "":
			out.append(_zones[id]["label"])
	return out


func prompts_shown() -> bool:
	return _prompts != null and _prompts.visible and _prompt_box.get_child_count() > 0


func set_prompts_visible(shown: bool) -> void:
	if _prompts != null:
		_prompts.visible = shown and walking


func enter_walk() -> void:
	if walking:
		return
	ensure_built()
	walking = true
	_set_zones_monitoring(true)
	var stage = _title_stage()
	if stage != null:
		stage.set_camp_walk(true)
	light_yard()
	_place_ball()
	if game.has_method("gate_label"):
		set_label("gate", game.gate_label())
	gate.open()
	stove.rest()
	fence.mend()
	walks += 1
	_quipped.clear()
	_asks.clear()
	_quip_rest = 0.0
	_pair_played_this_walk = false
	_cached_journal_pages_ready = false
	_stand_crew()
	_shelve_records()
	_shelve_trophies()
	_prompts.visible = true
	walk_entered.emit()


# Shows the yard in its own light, sky and far land, for the walk or for a scene that is set here. The
# rock on the card belongs to one land at a time, so darken_yard() must follow before another is shown.
func light_yard(look := WorldLook.CAMP) -> void:
	ensure_built()
	root.visible = true
	_look_owner = Node3D.new()
	_look_owner.name = "CampLook"
	add_child(_look_owner)
	GraphicsPreset.enter_world(_look_owner, game.ctx.terrain.environment, look, "camp")
	land.shine(look.last_sun)
	game.ctx.terrain.veil(true)
	land.surface.activate()
	_far_land().visible = true
	horizon.light(game.worlds_beaten())


func darken_yard() -> void:
	root.visible = false
	_far_land().visible = false
	GraphicsPreset.clear_lighting(game.ctx.terrain.environment, "camp")
	game.ctx.terrain.veil(false)
	land.surface.release()
	if is_instance_valid(_look_owner):
		_look_owner.queue_free()


func leave_walk() -> void:
	if not walking:
		return
	walking = false
	if _fetch != null:
		_fetch.reset()
		set_label("pet", "Throw ball")
	_inside.clear()
	_refresh_prompts()
	set_clock("")
	_end_quip(true)
	_near_shop = false
	_set_zones_monitoring(false)
	_prompts.visible = false
	darken_yard()
	var player = game.player
	player.set_frozen(true)
	# A park that does not stand would be built on the spot, all of it in one picture.
	var home: int = 1 if game.ctx.terrain.is_ready(1) else game.ctx.terrain.stage
	if game.ctx.terrain.is_ready(home):
		player.reset_to(game.ctx.terrain.spawn_point(home))
	game.camera.snap(game.ctx.terrain.entry_heading(home))
	var stage = _title_stage()
	if stage != null:
		stage.set_camp_walk(false)
	walk_left.emit()


func spawn_position() -> Vector3:
	return _spawn


func _place_ball() -> void:
	var player = game.player
	player.set_frozen(false)
	player.reset_to(_spawn)
	game.camera.snap(Vector3(0.0, 0.0, -1.0))


func _title_stage() -> Variant:
	var presentation = game.get("presentation")
	return presentation.get("title_stage") if presentation != null else null


func _process(delta: float) -> void:
	if not built and root != null and root.visible and not walking:
		root.visible = game.flow.state_name() in ["title", "class_select"]
	if _quip_hold > 0.0:
		_quip_hold -= delta
		if _quip_hold <= 0.0:
			_end_quip(false)
			_quip_rest = QUIP_REST_S
	elif walking:
		_quip_rest -= delta
		if _quip_rest <= 0.0:
			_let_one_speak()
	if walking and not _inside.is_empty():
		var now_interact := Glyphs.of("interact")
		var now_jump := Glyphs.of("jump")
		if Glyphs.device != _prompt_device or now_interact != _prompt_interact or now_jump != _prompt_jump:
			_refresh_prompts()
	if walking:
		_life_clock += delta
		for k in _react_cooldowns.keys():
			_react_cooldowns[k] = maxf(0.0, float(_react_cooldowns[k]) - delta)
		_step_camp_life(delta)


func _motion_enabled() -> bool:
	return not MotionPrefs.reduced_motion


func _step_camp_life(delta: float) -> void:
	var motion_on := _motion_enabled()
	var ball_pos: Vector3 = ball.shown_position() if ball != null else Vector3.INF
	var visitor := to_local_point(ball_pos)
	lamps.flicker(_life_clock, motion_on)
	var ball_speed: float = float(ball.planar_velocity().length()) if ball != null and ball.has_method("planar_velocity") else 0.0
	var boost_now: bool = ball_speed >= BOOST_REACT_SPEED

	if _fetch != null and ball_pos.is_finite():
		var fetching := _fetch.fetching()
		_fetch.step(delta, _life_clock, visitor, motion_on)
		if fetching and not _fetch.fetching():
			set_label("pet", "Throw ball")
		if boost_now and ball_pos.distance_to(_pet.global_position) <= PET_LOOK_RADIUS and float(_react_cooldowns.get("pet", 0.0)) <= 0.0:
			_react_cooldowns["pet"] = REACT_COOLDOWN_S
			_pet_react()

	stove.step(delta, _life_clock, visitor.distance_to(yard.places["stove"].position), motion_on)
	for cid in _crew:
		var figure: Node3D = _crew[cid]
		if not is_instance_valid(figure) or not figure.visible:
			continue
		var flat_d := Vector2(figure.position.x - visitor.x, figure.position.z - visitor.z).length()
		var sitter = figure.get_meta("sitter")
		if sitter != null:
			sitter.look_to(ball_pos + Vector3.UP * 0.6 if flat_d <= CREW_LOOK_RADIUS else null)
			sitter.step(delta, not motion_on)
		if boost_now and flat_d <= CREW_LOOK_RADIUS and float(_react_cooldowns.get(cid, 0.0)) <= 0.0:
			_react_cooldowns[cid] = REACT_COOLDOWN_S
			_crew_perk_up(cid, "boost")


func notify_purchase(at := Vector3.INF) -> int:
	var where: Vector3 = at if at.is_finite() else (ball.ball_position() if ball != null else Vector3.INF)
	return trigger_camp_reaction("purchase", where)


func trigger_camp_reaction(kind: String, at: Vector3) -> int:
	if not walking or not at.is_finite():
		return 0
	var count := 0
	if is_instance_valid(_pet) and Vector2(at.x - _pet.global_position.x, at.z - _pet.global_position.z).length() <= REACT_RADIUS_M:
		if float(_react_cooldowns.get("pet", 0.0)) <= 0.0 or kind == "purchase":
			_react_cooldowns["pet"] = REACT_COOLDOWN_S
			_pet_react()
			count += 1
	for cid in _crew:
		var figure: Node3D = _crew[cid]
		if not is_instance_valid(figure) or not figure.visible:
			continue
		var d := Vector2(at.x - figure.global_position.x, at.z - figure.global_position.z).length()
		if d <= REACT_RADIUS_M:
			if float(_react_cooldowns.get(cid, 0.0)) <= 0.0 or kind == "purchase":
				_react_cooldowns[cid] = REACT_COOLDOWN_S
				_crew_perk_up(cid, kind)
				count += 1
	return count


func _crew_perk_up(class_id: String, _kind: String) -> void:
	var figure: Node3D = _crew.get(class_id)
	if not is_instance_valid(figure) or not figure.visible:
		return
	var sitter = figure.get_meta("sitter")
	if sitter != null:
		sitter.perk()
	crew_reactions += 1


func _physics_process(delta: float) -> void:
	if not walking:
		return
	var at: Vector3 = game.player.shown_position()
	var reach := ZONE_RADIUS + (1.0 if _near_shop else 0.0)
	var near := false
	for point in _shop_points:
		if at.distance_squared_to(point) <= reach * reach:
			near = true
			break
	if near != _near_shop:
		_near_shop = near
		_camp_activity(near, "shop")
	var here := to_local_point(game.player.ball_position())
	var going: Vector3 = game.player.planar_velocity()
	var steered: Vector3 = game.player.held_heading()
	# Nobody leaves in the dark that brings a fallen ball back.
	var ready := _takes_station_input() and _rescue == null
	if gate.step(delta, here, going, ready, _motion_enabled(), steered):
		game.launch_from_gate(true)
	elif ready and Gate.leaves(here, going, steered):
		game.launch_from_gate(false)
	fence.step(delta, here, going)
	var lost := here.y < land.height(here.x, here.z) + FALL_BELOW or maxf(absf(here.x), absf(here.z)) > TOO_FAR_M
	if lost and _rescue == null and not game.launch_take.busy():
		_rescue_ball()


# A ball that fell out of the world comes back to the start, behind a short dark.
func _rescue_ball() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CampRescue"
	layer.layer = 100
	add_child(layer)
	var dark := ColorRect.new()
	dark.color = Palette.CHARCOAL
	dark.modulate.a = 0.0
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dark)
	var audio = game.audio()
	if audio != null:
		audio.play_at("ring_out_fall", ball.ball_position(), 0.0, 1.0, "SFX", "ring_out_fall")
	_rescue = create_tween()
	_rescue.tween_property(dark, "modulate:a", 1.0, RESCUE_FADE_S[0])
	_rescue.tween_callback(func():
		if walking:
			_place_ball())
	_rescue.tween_interval(RESCUE_FADE_S[1])
	_rescue.tween_property(dark, "modulate:a", 0.0, RESCUE_FADE_S[2])
	_rescue.tween_callback(func():
		layer.queue_free()
		_rescue = null)


func puff(at: Vector3, many: int, colour := Breath.STEAM) -> void:
	if _motion_enabled():
		breath.blow(at, many, colour)


func _on_ring(at: Vector3, points: int) -> void:
	FxLibrary.burst(root, "brass_spark", at, 10 + points / 5, Palette.BRASS)
	var audio = game.audio()
	if audio != null:
		audio.play_at("bay_bell", at, 0.0, {30: 0.8, 50: 1.0, 100: 1.35}[points])


func _on_fence_broke(_panel: int, at: Vector3) -> void:
	puff(at, 9, Breath.DUST)
	var audio = game.audio()
	if audio != null:
		audio.play_at("bay_pins", root.position + at)
	trigger_camp_reaction("fence", root.position + at)


func ensure_built() -> void:
	while not build_a_little():
		if _to_build.is_empty():
			_far_land().finish()


# Makes one more piece of Camp, true once all of it stands. The title makes one a frame, so that
# walking in costs no wait; whoever walks in earlier gets the rest at once.
func build_a_little() -> bool:
	if built:
		return true
	if root == null:
		root = Node3D.new()
		root.name = "CampRoot"
		root.position = HUB_ORIGIN
		add_child(root)
		land = Ground.new()
		root.add_child(land)
		yard = Yard.new()
		for path: String in WorldSurface.files(Ground.ID) + Ground.files() + Yard.files():
			_to_build.append(_read_in.bind(path))
		# Early, because it is unpacked on a worker while the rest goes up.
		_to_build.append(_raise_horizon)
		_to_build.append_array(land.pieces(HUB_ORIGIN, WorldLook.CAMP.last_sun, WorldSurface.new()))
		_to_build.append_array(yard.pieces(root, land))
		_to_build.append(_furnish)
		if game.screens.has_method("prepare_camp_page"):
			_to_build.append(game.screens.prepare_camp_page)
		for feature in FEATURES:
			_to_build.append(feature.attach.bind(self))
		for path in guests:
			_to_build.append(func() -> void: load(path).attach(self))
		_pieces_of_it = _to_build.size()
	else:
		# Three kilometres off nobody sees it, but the card prepares to draw whatever is shown.
		root.visible = true
		if not _to_build.is_empty():
			_to_build.pop_front().call()
		# The far land brings Camp's sky along. Without it the first look out of the canyon is a sky of somewhere else.
		if _to_build.is_empty() and not _far_land().is_pending():
			var lane := root.get_node_or_null("CampSkee")
			if lane != null:
				lane.scored.connect(_on_ring)
			_read.clear()
			built = true
			root.visible = walking
	return built


# The country beyond the canyon surrounds every lens there is, so it hides until somebody walks here.
func _raise_horizon() -> void:
	horizon = Horizon.new()
	FarLand.stand(root, Ground.ID, game.ctx.terrain.environment, horizon.views(HUB_ORIGIN))
	_far_land().visible = false


func _far_land() -> Node3D:
	return root.get_node(FarLand.NAME)


# One file off the disk in a frame of its own, and kept until what is made of it stands.
func _read_in(path: String) -> void:
	_read.append(load(path))


# How much of Camp stands, 0 to 1. The last part is the far land, which a worker unpacks.
func how_built() -> float:
	return 1.0 if built else (1.0 - FAR_LAND_PART) * (1.0 - float(_to_build.size()) / maxf(_pieces_of_it, 1.0))


# Every piece is up and only the worker is not done: asking again in the same frame brings nothing.
func only_waits() -> bool:
	return root != null and not built and _to_build.is_empty()


func _furnish() -> void:
	_place_layout()
	gate = Gate.new()
	root.add_child(gate)
	gate.setup(yard)
	breath = Breath.new()
	root.add_child(breath)
	gate.leaked.connect(puff)
	stove = Stove.new()
	root.add_child(stove)
	stove.setup(yard.stove_door, yard.stove_glows)
	stove.swung.connect(func(at: Vector3): WorldFxAnchor.sound_once("camp_stove", root, at))
	fence = Fence.new()
	root.add_child(fence)
	fence.setup(Layout.pose("fence", land.height(Layout.spot("fence").x, Layout.spot("fence").y)), land, camp_store)
	fence.broke.connect(_on_fence_broke)
	_spawn = to_global_spawn()
	lamps.hang(yard.places)
	_build_stations()
	for id in SHOP_ZONES:
		if _zones.has(id):
			_shop_points.append(zone_position(id))
	_build_prompts()
	_build_quip()
	_build_records()


func _camp_activity(active: bool, id: String) -> void:
	var audio = game.audio()
	if audio != null:
		audio.camp_activity(id, active)


func to_global_spawn() -> Vector3:
	return HUB_ORIGIN + _on_land(Layout.START, 1.1)


func _on_land(at: Vector2, lift := 0.0) -> Vector3:
	return Vector3(at.x, land.height(at.x, at.y) + lift, at.y)


func place_piece(stem: String, xf: Transform3D) -> Node3D:
	var path := ModelVariants.path(GLB_DIR + stem + ".glb")
	var scenes := Recipes._load(path)
	if scenes.is_empty():
		push_warning("camp_hub: %s is missing, it stays out" % path)
		return null
	var scene: Node = scenes[0]
	var holder := Node3D.new()
	holder.name = stem
	root.add_child(holder)
	holder.transform = xf
	var body := Recipes._body(holder)
	Recipes._views(scene, holder, body, Transform3D.IDENTITY)
	var markers := Node3D.new()
	markers.name = "Sockets"
	holder.add_child(markers)
	for node: Node3D in scene.find_children("*", "Node3D", true, false):
		if node is MeshInstance3D or node is CollisionShape3D or node is StaticBody3D:
			continue
		if String(node.name).ends_with(Recipes.COL_SUFFIX):
			continue
		var marker := Marker3D.new()
		marker.name = node.name
		markers.add_child(marker)
		marker.transform = RecipeProps.relative_transform(node, scene)
	scene.free()
	if not _pieces.has(stem):
		_pieces[stem] = holder
	return holder


func _place_layout() -> void:
	for row: Array in [["camp_launch_gate", "gate"], ["camp_lockers", "lockers"], ["camp_moss_stall", "moss"], ["camp_tarp", "moss"],
			["camp_shift_board", "board"], ["camp_pet_pen", "pen"], ["camp_fire_pit", "fire"], ["camp_table", "table"],
			["camp_skee_lane", "lane"], ["moss_jukebox", "music"], ["camp_book", "book"], ["camp_radio", "radio"], ["camp_trophies", "trophies"]]:
		_pieces[row[0]] = yard.places[row[1]]
	_pieces["spil9"] = yard.places["pen"]
	var pen: Node3D = yard.places["pen"]
	var home: Vector3 = to_local_point(socket("camp_pet_pen", "pet_home").origin)
	_pet = place_piece("camp_pet", Layout.place(home, pen.rotation.y + Fetch.REST_YAW))
	if _pet != null:
		_pet.get_node("Collider").free()
		var toy := place_piece("camp_toy_ball", Layout.place(home + _pet.basis.z * 1.2, 0.0))
		if toy != null:
			toy.get_node("Collider").free()
			_seat(toy)
			if has_socket("camp_pet", "mouth"):
				_fetch = Fetch.new(pen.transform, _pet, toy)
	for row: Array in [["camp", "CampFireFx", "fire", "fire"], ["camp_generator", "CampGeneratorFx", "generator", "smoke"]]:
		var fx := WorldFxAnchor.make(row[0])
		fx.name = row[1]
		root.add_child(fx)
		fx.position = yard.point(row[2], row[3])
	_place_bench_seat()


func _place_bench_seat() -> void:
	var tent: Node3D = _pieces.get("camp_moss_stall")
	if tent == null or root.has_node("MossBenchSeat"):
		return
	var holder := Node3D.new()
	holder.name = "MossBenchSeat"
	var seat_local := to_local_point(socket("camp_moss_stall", "seat").origin)
	holder.transform = Layout.place(Vector3(seat_local.x, plaza_top(Vector2(seat_local.x, seat_local.z)), seat_local.z), tent.rotation.y)
	root.add_child(holder)
	for spec: Array in [
		["res://assets/models/camp/people/low_stool.glb", Vector3.ZERO, 1.5],
		["res://assets/models/camp/story/story_cup.glb", Vector3(0.45, 1.58, 1.42), 1.35],
	]:
		var path := String(spec[0])
		if not ResourceLoader.exists(path):
			continue
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var part := scene.instantiate() as Node3D
		if part == null:
			continue
		for extra: Node in part.find_children("*", "CollisionObject3D", true, false) + part.find_children("*", "Light3D", true, false):
			extra.free()
		part.position = spec[1]
		part.scale = Vector3.ONE * float(spec[2])
		Kit.dress(part)
		holder.add_child(part)


func _seat(holder: Node3D) -> void:
	if holder == null:
		return
	var foot := INF
	for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null:
			foot = minf(foot, (holder.transform * view.transform * view.mesh.get_aabb()).position.y)
	var top := plaza_top(Vector2(holder.position.x, holder.position.z))
	if foot < INF and top > -INF:
		holder.position.y += top - foot


# The height of the ground there, in Camp's own metres.
func plaza_top(at: Vector2) -> float:
	return land.height(at.x, at.y)


func to_local_point(global_point: Vector3) -> Vector3:
	return global_point - HUB_ORIGIN


func _build_stations() -> void:
	var screens = game.screens
	var lift := Vector3(0.0, 0.0, 0.0)
	_station("gate", "camp_launch_gate", "launch_trigger", "Launch", "key_space", 3.0, lift, func(): game.launch_from_gate(true))
	_station("lockers", "camp_lockers", "interact", "Customize", "key_c", ZONE_RADIUS, lift, func(): screens.walk_customize())
	add_station("spil9", socket("camp_pet_pen", "bench").origin, "SPIL-9 bench", "key_m", ZONE_RADIUS, screens.walk_companion)
	var cabinet: Node3D = _pieces.get("moss_jukebox")
	if cabinet != null:
		add_station("jukebox", cabinet.global_position + Vector3(0.0, 1.0, 0.0), "Jukebox", "key_j", 3.0, func(): screens.toggle_jukebox())
	add_station("logbook", socket("camp_moss_stall", "interact").origin, "Logbook", "key_l", 3.0, func(): screens.toggle_logbook())
	add_zone("moss_bench", socket("camp_moss_stall", "interact").origin, 5.5, _moss_bench_greet)
	add_station("achieve", socket("camp_trophies", "interact").origin, "Trophy wall", "interact", ZONE_RADIUS, func(): screens.toggle_achievements())
	add_station("radio", socket("camp_radio", "interact").origin, "Radio", "key_r", ZONE_RADIUS, func(): screens.toggle_radio())
	add_station("dispatch", socket("camp_shift_board", "interact").origin, "Work orders", "interact", 3.5, screens.toggle_work_orders)
	if _fetch != null:
		add_station("pet", socket("camp_pet_pen", "interact").origin, "Throw ball", "interact", 6.0, _throw_ball)
		_zones["pet"]["enter"] = _pet_react


func _station(id: String, stem: String, socket_name: String, label: String, key: String, radius: float, offset: Vector3, on_press: Callable) -> void:
	if not has_socket(stem, socket_name):
		push_warning("camp_hub: %s has no %s socket, so the %s station stays out" % [stem, socket_name, label])
		return
	add_station(id, socket(stem, socket_name).origin + offset, label, key, radius, on_press)


func _make_zone(id: String, at: Vector3, radius: float) -> Area3D:
	var area := Area3D.new()
	area.name = "Zone_" + id
	area.collision_layer = 0
	area.collision_mask = 0
	area.set_collision_mask_value(Recipes.BALL_LAYER, true)
	area.monitorable = false
	area.monitoring = walking
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	area.add_child(shape)
	root.add_child(area)
	area.global_position = at
	area.body_entered.connect(_on_enter.bind(id))
	area.body_exited.connect(_on_exit.bind(id))
	return area


func _set_zones_monitoring(on: bool) -> void:
	for id in _zones:
		(_zones[id]["area"] as Area3D).set_deferred("monitoring", on)


func _is_ball(body: Node) -> bool:
	return body == ball.body()


func _on_enter(body: Node3D, id: String) -> void:
	if not walking or not _is_ball(body) or id in _inside:
		return
	_inside.append(id)
	var entered: Callable = _zones[id].get("enter", Callable())
	if entered.is_valid():
		entered.call()
	_refresh_prompts()
	station_entered.emit(id)


func _on_exit(body: Node3D, id: String) -> void:
	if not _is_ball(body) or not id in _inside:
		return
	_inside.erase(id)
	var left: Callable = _zones[id].get("exit", Callable())
	if left.is_valid():
		left.call()
	_refresh_prompts()
	station_left.emit(id)


func _build_prompts() -> void:
	_prompts = CanvasLayer.new()
	_prompts.name = "CampPrompts"
	_prompts.layer = 6
	_prompts.visible = false
	add_child(_prompts)
	_prompt_box = VBoxContainer.new()
	_prompt_box.name = "Cards"
	_prompt_box.alignment = BoxContainer.ALIGNMENT_END
	_prompt_box.add_theme_constant_override("separation", 8)
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_box.anchor_left = 0.5
	_prompt_box.anchor_right = 0.5
	_prompt_box.anchor_top = 1.0
	_prompt_box.anchor_bottom = 1.0
	_prompt_box.offset_left = -160.0
	_prompt_box.offset_right = 160.0
	_prompt_box.offset_top = -190.0
	_prompt_box.offset_bottom = -110.0
	_prompts.add_child(_prompt_box)
	_clock = Label.new()
	_clock.name = "Clock"
	_clock.visible = false
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.anchor_left = 0.5
	_clock.anchor_right = 0.5
	_clock.offset_left = -140.0
	_clock.offset_right = 140.0
	_clock.offset_top = 18.0
	_clock.add_theme_font_override("font", UiFonts.mono())
	_clock.add_theme_font_size_override("font_size", 24)
	_clock.add_theme_color_override("font_color", Palette.SAND)
	_clock.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_clock.add_theme_constant_override("outline_size", 6)
	_prompts.add_child(_clock)


func set_clock(text: String) -> void:
	if _clock == null:
		return
	_clock.text = text
	_clock.visible = text != ""


func clock_text() -> String:
	return _clock.text if _clock != null and _clock.visible else ""


func _refresh_prompts() -> void:
	if _prompt_box == null:
		return
	_prompt_device = Glyphs.device
	_prompt_interact = Glyphs.of("interact")
	_prompt_jump = Glyphs.of("jump")
	for child in _prompt_box.get_children():
		_prompt_box.remove_child(child)
		child.queue_free()
	_prompt_buttons.clear()
	for id in _inside:
		var zone: Dictionary = _zones[id]
		var glyph := _zone_glyph(zone)
		if glyph == "":
			continue
		var card := ChoiceButton.new("station_" + id, glyph, zone["label"])
		card.name = "Card_" + id
		card.focus_mode = Control.FOCUS_NONE
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if String(zone.get("verb", "")) != "":
			card.pressed.connect(press_station.bind(id))
		else:
			card.pressed.connect(game.screens._press.bind(glyph))
		_prompt_box.add_child(card)
		_prompt_buttons[id] = card


func card_for(id: String) -> Button:
	return _prompt_buttons.get(id)


func _throw_ball() -> void:
	_fetch.throw_ball(to_local_point(ball.shown_position()))
	set_label("pet", "")


func _pet_react() -> void:
	if _pet == null or not is_instance_valid(_pet):
		return
	pet_reactions += 1
	if is_instance_valid(root) and _motion_enabled():
		FxLibrary.burst(root, "brass_spark", _pet.global_position + Vector3.UP * 0.8, 8, Palette.BRASS)
		puff(root.to_local(_pet.global_position) + Vector3.UP * 0.2, 4, Breath.DUST)
	var audio = game.audio()
	if audio != null:
		audio.chirp("primer_set")


func _stand_crew() -> void:
	var flying = game.gate_pilot() if game.has_method("gate_pilot") else null
	var classes: Array = game.flow.classes if game.flow != null else []
	for i in mini(classes.size(), Layout.SEATS.size()):
		var def = classes[i]
		var stands: bool = def != flying and game.pilot_unlocked(def) and not LoreRows.camp_quip(String(def.id)).is_empty()
		var figure: Node3D = _crew.get(String(def.id))
		if stands and figure == null:
			figure = _build_figure(def, i)
		if figure != null:
			figure.visible = stands
			_zones["crew_" + String(def.id)]["area"].set_deferred("monitoring", stands)
		# Whoever is not home yet has a cup waiting on their empty seat.
		var home: bool = game.pilot_unlocked(def)
		yard.cups[i].position = to_local_in("camp_table", ("cup_%d" if home else "seat_%d") % i)


func to_local_in(id: String, socket_name: String) -> Vector3:
	return _pieces[id].global_transform.affine_inverse() * socket(id, socket_name).origin


func crew_standing() -> Array:
	return _crew.keys().filter(func(id): return (_crew[id] as Node3D).visible)


func crew_figures() -> Array:
	return _crew.values()


func crew_figure(class_id: String) -> Node3D:
	return _crew.get(class_id)


# Gives one of them a seat elsewhere in the yard, or without one their own at the table again.
func seat_crew(class_id: String, at = null) -> void:
	var figure: Node3D = _crew.get(class_id)
	if figure == null:
		return
	figure.transform = at if at != null else yard.seat(class_id, int(figure.get_meta("crew_index")))
	(_zones["crew_" + class_id]["area"] as Area3D).global_position = figure.global_position


func _build_figure(def, index: int) -> Node3D:
	var id := String(def.id)
	var holder := Node3D.new()
	holder.name = "Crew_" + id
	root.add_child(holder)
	holder.transform = yard.seat(id, index)
	var pod := Node3D.new()
	pod.name = "Pod"
	pod.scale = Vector3.ONE * CREW_SCALE
	pod.position.y = EndingStage.SIT_DEPTH * CREW_SCALE
	holder.add_child(pod)
	var painter := HeroAssets.new()
	var fitted: Dictionary = painter.fit_pilot_into(pod, id, def.color)
	painter.free()
	if fitted.is_empty():
		holder.queue_free()
		return null
	var animator := fitted.animator as AnimationPlayer
	if animator != null:
		animator.stop()
		for skeleton: Skeleton3D in fitted.pilot.find_children("*", "Skeleton3D", true, false):
			skeleton.reset_bone_poses()
	for view: GeometryInstance3D in holder.find_children("*", "GeometryInstance3D", true, false):
		view.visibility_range_end = CREW_FADE_M
		view.visibility_range_end_margin = CREW_FADE_MARGIN_M
		view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	holder.set_meta("animator", animator)
	holder.set_meta("sitter", HeroAssets.sit(fitted.pilot, id, index))
	holder.set_meta("crew_index", index)
	_crew[id] = holder
	add_zone("crew_" + id, holder.global_position, CREW_ZONE_M)
	return holder


# At one table everybody hears the ball come: the nearest who has not spoken yet does, and the others wait their turn.
func _let_one_speak() -> void:
	var here := to_local_point(ball.shown_position())
	var nearest := ""
	for id: String in _crew:
		if not _quipped.has(id) and inside("crew_" + id) and (nearest == "" or
				here.distance_squared_to(_crew[id].position) < here.distance_squared_to(_crew[nearest].position)):
			nearest = id
	if nearest != "":
		_quip_from(nearest)


# What somebody of the crew has to say on this walk instead of anything else. Without words they keep silent.
func ask(class_id: String, row_id: String, words: String) -> void:
	_asks[class_id] = [row_id, words]


func _quip_from(class_id: String) -> void:
	var figure: Node3D = _crew.get(class_id)
	if not walking or figure == null or not figure.visible or _quipped.has(class_id):
		return
	if _asks.has(class_id):
		_quipped[class_id] = true
		if _asks[class_id][1] != "":
			_speak(String(LoreRows.camp_quip(class_id)["speaker"]), _asks[class_id][0], _asks[class_id][1])
		return
	var flying_def = game.gate_pilot() if game != null and game.has_method("gate_pilot") else null
	var flying_id := String(flying_def.id) if flying_def != null else ""
	var codex = game.get("codex") if game != null else null
	var pair_blocked: bool = _pair_played_this_walk or (game != null and game.get("bot_driven") == true)
	var pages := _journal_pages()
	var beat := PilotStory.pick_camp_beat(flying_id, class_id, crew_standing(), camp_store, codex, pages, walks, pair_blocked)
	_quipped[class_id] = true
	if beat.is_empty():
		return
	if bool(beat.get("consumes_pair_budget", false)):
		_pair_played_this_walk = true
		var cid := String(beat.get("codex_id", ""))
		if cid != "" and codex != null and codex.has_method("mark_known"):
			codex.mark_known(cid)
		var skey := String(beat.get("settle_key", ""))
		if skey != "" and camp_store != null and camp_store.has_method("settle"):
			camp_store.settle(skey)
	var lines: Array = beat.get("lines", [])
	var speaker := String(beat.get("speaker", lines[0]["speaker"] if not lines.is_empty() else ""))
	var words := String(beat.get("text", lines[0]["text"] if not lines.is_empty() else ""))
	if lines.size() > 1:
		var second: Dictionary = lines[1]
		var reply_who := String(LoreRows.SPEAKERS.get(String(second["speaker"]), String(second["speaker"])))
		words = "%s\n%s: %s" % [String(lines[0]["text"]), reply_who, String(second["text"])]
	_speak(speaker, String(beat["id"]), words)


const MOSS_BENCH_LINES: Array[String] = [
	"Kettle's on. Logbook's open if you want to check what stayed standing.",
	"Counted the bolts twice. You're still ahead on hardware, barely.",
	"Bench is clear, tea is hot, and the Foreman's memos are still in the stove.",
	"Crew's settling in. Even the stove stopped rattling at odd hours.",
]


func _moss_bench_greet() -> void:
	if not walking or _quipped.has("moss") or _quip_hold > 0.0:
		return
	var game_obj: Object = game
	if game_obj != null and bool(game_obj.get("bot_driven")):
		return
	_quipped["moss"] = true
	# The last line speaks of the crew, so somebody has to be home for it.
	var home := crew_standing().size()
	var idx := posmod(walks + home, MOSS_BENCH_LINES.size() - (1 if home == 0 else 0))
	_speak("moss", "camp.quip.moss", MOSS_BENCH_LINES[idx])


func _speak(speaker: String, row_id: String, words: String) -> void:
	var audio = game.audio() if game != null and game.has_method("audio") else null
	var voice_s: float = audio.call_in("camp_quip", speaker, words) if audio != null else 0.0
	_show_quip(speaker, words, voice_s)
	pilot_quipped.emit(speaker, row_id, words)


var _cached_journal_pages: Array = []
var _cached_journal_pages_ready := false


func _journal_pages() -> Array:
	if _cached_journal_pages_ready:
		return _cached_journal_pages
	_cached_journal_pages_ready = true
	var dir: String = game.storage_dir if game != null and game.get("storage_dir") != null else ""
	if dir == "":
		_cached_journal_pages = []
	else:
		_cached_journal_pages = ScrapbookStore.new(dir).summaries()
	return _cached_journal_pages


func _build_quip() -> void:
	_quip = Control.new()
	_quip.name = "Quip"
	_quip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quip.visible = false
	_quip.position = Vector2(28.0, 150.0)
	_prompts.add_child(_quip)
	var panel := PanelContainer.new()
	panel.name = "Line"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(CallerTile.SIDE - 10.0, 12.0)
	_quip.add_child(panel)
	_quip_label = Label.new()
	_quip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quip_label.custom_minimum_size = Vector2(QUIP_WIDTH, 0.0)
	_quip_label.add_theme_font_override("font", UiFonts.bold())
	_quip_label.add_theme_font_size_override("font_size", UiTokens.BODY)
	_quip_label.add_theme_color_override("font_color", Palette.SAND)
	_quip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_quip_label)
	_quip_tile = CallerTile.new()
	_quip_tile.name = "Caller"
	_quip.add_child(_quip_tile)


func _show_quip(speaker: String, words: String, voice_s := 0.0) -> void:
	if _quip == null:
		return
	_quip_tile.pilots = game.flow.classes if game.flow != null else []
	if not _quip_tile.present(speaker, String(LoreRows.SPEAKERS.get(speaker, speaker)), voice_s):
		return
	var panel := _quip.get_node("Line") as PanelContainer
	var style := UiTokens.plate(_quip_tile.tint())
	style.content_margin_left = 24.0
	panel.add_theme_stylebox_override("panel", style)
	_quip_label.text = words
	_quip_hold = QUIP_HOLD_S + QUIP_PER_WORD_S * words.split(" ", false).size()
	if _quip_tween != null and _quip_tween.is_valid():
		_quip_tween.kill()
	_quip.modulate.a = 1.0
	_quip.visible = true


func _end_quip(now: bool) -> void:
	_quip_hold = 0.0
	if _quip == null or not _quip.visible:
		return
	if _quip_tween != null and _quip_tween.is_valid():
		_quip_tween.kill()
	if now:
		_quip.visible = false
		_quip_tile.clear()
		return
	_quip_tween = _quip.create_tween()
	_quip_tween.tween_property(_quip, "modulate:a", 0.0, QUIP_FADE_S)
	_quip_tween.tween_callback(func():
		_quip.visible = false
		_quip_tile.clear())


func quip_words() -> String:
	return _quip_label.text if _quip != null and _quip.visible else ""


func quip_caller() -> String:
	return String(_quip_tile.speaker) if _quip != null and _quip.visible else ""


func _build_records() -> void:
	var cabinet: Node3D = _pieces.get("moss_jukebox")
	if cabinet == null:
		return
	var shelf := Node3D.new()
	shelf.name = "Records"
	cabinet.add_child(shelf)
	_bins = _multi("Bins", bin_mesh(), _record_material("record_bin", false), shelf)
	_sleeves = _multi("Sleeves", sleeve_mesh(), _record_material("record_sleeve", true), shelf)
	_sleeves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _multi(node_name: String, mesh: Mesh, material: Material, parent: Node3D) -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.name = node_name
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	view.multimesh = multi
	view.material_override = material
	parent.add_child(view)
	return view


func found_b_sides() -> Array:
	var ids: Array = camp_store.tune_ids() if camp_store != null and camp_store.has_method("tune_ids") else []
	return ids.filter(func(id): return String(RadioTakes.track(String(id)).get("tier", "")) == "b-side")


func shelved_records() -> Array:
	return _shelved.duplicate()


# The shelves fill with the share of all deeds that are done, the first one at once.
func _shelve_trophies() -> void:
	var shown := ceili(game.deeds_share() * yard.trophies.size())
	for k in yard.trophies.size():
		yard.trophies[k].visible = k < shown


func _shelve_records() -> void:
	if _sleeves == null:
		return
	_shelved = found_b_sides().slice(0, BIN_SLOTS * BIN_MAX)
	var bins := clampi(ceili(float(_shelved.size()) / BIN_SLOTS), 1, BIN_MAX)
	_bins.multimesh.instance_count = bins
	for b in bins:
		_bins.multimesh.set_instance_transform(b, Transform3D(Basis.IDENTITY, BIN_AT + BIN_STEP * b))
		_bins.multimesh.set_instance_color(b, Color.WHITE)
	_sleeves.multimesh.instance_count = _shelved.size()
	var lean := Basis(Vector3.RIGHT, -SLEEVE_LEAN)
	for i in _shelved.size():
		var slot := i % BIN_SLOTS
		var bin_at := BIN_AT + BIN_STEP * floori(float(i) / BIN_SLOTS)
		var z := -BIN_SIZE.z * 0.5 + 0.08 + SLEEVE_STEP * slot
		var at := bin_at + Vector3(0.0, BIN_LIFT + 0.05, z)
		_sleeves.multimesh.set_instance_transform(i, Transform3D(lean, at))
		_sleeves.multimesh.set_instance_color(i, sleeve_ink(String(_shelved[i])))


static func sleeve_ink(id: String) -> Color:
	return SLEEVE_INKS[absi(hash(id)) % SLEEVE_INKS.size()]


static func bin_mesh() -> ArrayMesh:
	return RecipeProps.piece("camp_record_bin", func(st: SurfaceTool):
		var h := BIN_SIZE * 0.5
		var wall := 0.04
		var y0 := BIN_LIFT
		var tone := Color(0.82, 0.82, 0.82)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var leg := Vector3(sx * (h.x - 0.05), 0.0, sz * (h.z - 0.05))
				RecipeProps.add_hull(st, RecipeProps.bevel_box(leg - Vector3(0.035, 0.0, 0.035), leg + Vector3(0.035, y0, 0.035), 0.008), tone)
		RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-h.x, y0, -h.z), Vector3(h.x, y0 + 0.05, h.z), 0.01), tone)
		for sx: float in [-1.0, 1.0]:
			var x0 := sx * h.x - wall * 0.5 - sx * wall * 0.5
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(x0, y0, -h.z), Vector3(x0 + wall, y0 + BIN_SIZE.y, h.z), 0.012))
		for sz: float in [-1.0, 1.0]:
			var z0 := sz * h.z - wall * 0.5 - sz * wall * 0.5
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-h.x, y0, z0), Vector3(h.x, y0 + BIN_SIZE.y * (0.6 if sz > 0.0 else 1.0), z0 + wall), 0.012)))


static func sleeve_mesh() -> ArrayMesh:
	return RecipeProps.piece("camp_record_sleeve", func(st: SurfaceTool):
		var s := SLEEVE_SIDE
		var t := 0.016
		RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-s * 0.5, 0.0, -t * 0.5), Vector3(s * 0.5, s, t * 0.5), 0.004))
		for face in [1.0, -1.0]:
			RecipeProps.add_hull(st, RecipeProps.bevel_box(Vector3(-s * 0.5 + 0.002, s * 0.58, face * t * 0.5 - 0.001), Vector3(s * 0.5 - 0.002, s * 0.7, face * t * 0.5 + 0.001), 0.0), Color(0.55, 0.55, 0.55))
		var disc := RecipeProps.prism(Vector3.ZERO, 16, s * 0.46, s * 0.46, -0.004, 0.004)
		RecipeProps.add_hull(st, disc, Color(0.07, 0.07, 0.08), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, s * 0.6, 0.0))))


static func _record_material(material_name: String, sleeve: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = material_name
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE if sleeve else Palette.COPPER.darkened(0.35)
	mat.roughness = 0.55 if sleeve else 0.85
	Palette.apply_look_pbr(mat, "workshop-enamel-painted" if sleeve else "rusted-salvaged-plate", 0.6, 0.42, true)
	return mat
