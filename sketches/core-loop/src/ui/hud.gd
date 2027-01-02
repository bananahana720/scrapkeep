extends CanvasLayer

const CrowdPace := preload("res://src/core/crowd_pace.gd")
const RunState := preload("res://src/core/run_state.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const ScrapbookStore := preload("res://src/core/scrapbook_store.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Objectives := preload("res://src/core/objectives.gd")
const AimReticle := preload("res://src/ui/aim_reticle.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const Icons := preload("res://src/ui/icons.gd")
const EquipmentMarks := preload("res://src/ui/equipment_marks.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityBar := preload("res://src/ui/ability_bar.gd")
const BallGauge := preload("res://src/ui/ball_gauge.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const KeycapView := preload("res://src/ui/keycap_view.gd")
const RunStatus := preload("res://src/ui/run_status.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const FirstWords := preload("res://src/ui/first_words.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const LaunchCard := preload("res://src/ui/launch_card.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const Achievements := preload("res://src/core/achievements.gd")
const Secrets := preload("res://src/core/secrets.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const StopRing := preload("res://src/ui/stop_ring.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const StopWarning := preload("res://src/presentation/stop_warning.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const Worlds := preload("res://src/core/worlds.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const MetTools := preload("res://src/ui/met_tools.gd")
const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const Flow := preload("res://src/core/flow.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const PartName := preload("res://src/ui/part_name.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const RackName := preload("res://src/ui/rack_name.gd")
const RackWords := preload("res://src/ui/rack_words.gd")
const RadioDial := preload("res://src/ui/radio_dial.gd")
const Radio := preload("res://src/core/radio.gd")
const StrikeRing := preload("res://src/ui/strike_ring.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")
const HurtMark := preload("res://src/ui/hurt_mark.gd")
const WayPicture := preload("res://src/ui/way_picture.gd")
const MissSign := preload("res://src/ui/miss_sign.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const ChainCounter := preload("res://src/ui/chain_counter.gd")
const NixieRail := preload("res://src/ui/nixie_rail.gd")
const Consumables := preload("res://src/build/consumables.gd")
const CarriedNote := preload("res://src/ui/carried_note.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const WorkOrders := preload("res://src/core/work_orders.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DamageNumbers := preload("res://src/presentation/damage_numbers.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const PickupLines := preload("res://src/ui/pickup_lines.gd")
const PanelFx := preload("res://src/presentation/panel_fx.gd")
const Companion := preload("res://src/core/companion.gd")
const HullMark := preload("res://src/world/hull_mark.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const MessageRoom := preload("res://src/ui/message_room.gd")
const ScreenCards := preload("res://src/core/screen_cards.gd")
const InstrumentDisplay := preload("res://src/ui/instruments/instrument_display.gd")
const CogCounter := preload("res://src/ui/instruments/cog_counter.gd")
const DashLook := preload("res://src/ui/instruments/dash_look.gd")

const TOAST_IN := 0.12
const TOAST_OUT := 0.2
const TOAST_HOLD := {3: 2.4, 2: 1.6}
const TOAST_MIN_CONTRAST := 6.5
const TOAST_FONT := {3: UiTokens.LABEL, 2: UiTokens.BODY}
const TOAST_WORDS := 4
const ACH_LAYER := 8
const ACH_TOTAL := 3.0
const ACH_TOP := 14.0
const ACH_FONT := UiTokens.BODY
const ACH_DETAIL_FONT := UiTokens.CAPTION
const RECORD_MARK := {"shape": "wave", "tint": Palette.AMBER, "word": ""}
const TAKE_ICON := "radio_take"
const TAKE_MARKS := {"b-side": {"id": TAKE_ICON, "tint": Palette.SLATE, "word": "B-side"},
	"take": {"id": TAKE_ICON, "tint": Palette.ARC, "word": ""},
	"legend": {"id": TAKE_ICON, "tint": Palette.BRASS, "word": ""}}
const ACHIEVEMENT_MARK := {"shape": "star", "tint": Palette.AMBER, "word": ""}
const LORE_TOTAL := 3.0
const LORE_TOP := 66.0
const CORNER_GAP := float(UiTokens.GAP_S)
const PROMPT_HOLD_S := 0.25
const BALL_SIGN_RELEASE := 16.0
# Over this speed no pickup prompt stands in the middle third of the picture, until a little under it.
const FAST_PROMPT_MPS := 20.0
const FAST_PROMPT_RELEASE_MPS := 18.0
const OFF_BALL := &"off_ball"
const CORNER_SLIDE := 480.0
const OBJECTIVE_WORDS := Objectives.MAX_WORDS
const TOAST_ICON := 26.0
const PRESENTATION_OWNED := ["synergy_discovered"]
const CARD_OWNED := ["run_started", "world_entered", "stage_entered", "stage_cleared", "launched", "boss_arena_entered"]
const NOTABLE := ["scrap_lost"]
const RETIRED_TOASTS := ["part_gained", "reward_chosen", "heft_class_changed", "heft_class_dropped", "scrap_lost", "event_ended", "core_gained"]
const ROW_COLOR := {"park_first": "activity_done", "find_warden": "warden_engaged", "break_guard": "warden_engaged", "smash_core": "warden_engaged",
	"grow_return": "warden_engaged", "break_warden": "warden_engaged", "charge_beacon": "beacon_charge_changed",
	"find_activity": "activity_done", "roll_gate": "reward_offered", "hold_line": "launched", "break_brindle": "boss_arena_entered",
	"break_yard_crew": "pack_arrived",
	"ride_sheet": "warden_engaged", "line_fight": "warden_engaged",
	"knock_caisson": "warden_engaged", "hear_tube": "warden_engaged", "ride_tube": "warden_engaged",
	"slam_skip": "warden_engaged", "clear_skip": "warden_engaged", "ram_warden": "warden_engaged", "knock_prop": "warden_engaged", "cut_rope": "warden_engaged",
	"mind_dodge": "warden_engaged", "mind_strike": "boss_arena_entered", "mind_over": "boss_arena_entered", "mind_side": "boss_arena_entered",
	"mind_weight": "boss_arena_entered", "mind_behind": "boss_arena_entered", "mind_run_up": "boss_arena_entered",
	"shoot_magnets": "boss_arena_entered", "slam_caps": "boss_arena_entered", "bait_charge": "boss_arena_entered",
	"ram_scooter": "boss_arena_entered", "leave_wall": "boss_arena_entered", "bait_twice": "boss_arena_entered"}
const RING_ROWS := ["find_warden", "break_guard", "smash_core", "grow_return", "break_warden", "charge_beacon",
	"ride_sheet", "line_fight", "knock_caisson", "hear_tube", "ride_tube", "slam_skip", "clear_skip", "ram_warden", "knock_prop", "cut_rope"]
const DONE_FACTS := {"yard_won": "yard"}
const NOTE_KEY := "hud:note"
const TOAST_KEY := "hud:toast"
const RADIO_KEY := "hud:radio"
# What a hit did is read off the machine that took it, not off a figure over it.
const DAMAGE_NUMBERS := false
const REST_MPS := 2.0
const REST_LEAVE_MPS := 5.0
const REST_AFTER_S := 0.8
const BAR_BEHIND_A := 0.5
const BAR_RELEASE := 12.0
const HUSH_FADE_S := 0.1
const SCENE_FADE_S := 0.35
const BAR_FADE_S := 0.15
const LAUNCH_KEY := "hud:launch"
const PART_KEY := "hud:part"
const TEACH_KEY := "hud:teach"
const GOAL_KEY := "hud:goal"
const SMASH_FACT := "piece_shattered"
const SMASH_NEAR_M := 60.0
# A message that has waited this long behind a bigger card is old news.
const TOAST_WAIT := 4.0
const OPEN_ROWS := ["shoot_magnets", "slam_caps", "bait_charge"]
const PLATE_TOP := 6.0
const PLATE_GAP := float(UiTokens.GAP_M)
const TOAST_WIDTH := 800.0
const MARGIN := 18.0
const BOTTOM_GAP := float(UiTokens.GAP_L)
const WALLET_GAP := float(UiTokens.GAP_XS)
const LOW_HEALTH := BallGauge.LOW_HEALTH
const FIELD_ARGS := {
	"stage_cleared": "stage",
	"event_announced": "event",
	"event_started": "event",
	"milestone_won": "event",
}

var game
var reticle
var profile
var ability_bar
var _instruments: Control
var key_glyphs
var stop_ring
var stop_warning
var first_steps
var edge_markers
var part_name
# Field tools fitted whose name has not yet stood its whole time at the ball, in the order they were fitted.
var _tools_unsaid: Array[String] = []
# Parts gained whose name has not yet stood its whole time, in the order they were gained.
var _parts_unsaid: Array[String] = []
# Names that waited are not read out in a long row over the driving. A tool's name is never dropped
# for it, the oldest part's is.
const NAMES_WAITING_MAX := 3
# Parts paid for unseen. Whoever paid is told what it was: these wait for a fight, but for no card, and are never dropped
# for the number that wait.
var _bought_unsaid: Array[String] = []
var rack_name: RackName
var danger_mark
var hurt_mark
var way_picture: WayPicture
var miss_sign
var _strike_ring: StrikeRing
var launch_card
var _title_stage := 0
var _cursed := false
var why_callout
var prompt_rects := {}

var _slots := AbilitySlots.new()
var _heading: CenterContainer
var _objective: ObjectiveView
var first_words := FirstWords.new()
# The picture of a starting part chosen before the park has written its name. It waits for that card.
var _start_mark: Texture2D
# The first goal is on the screen and being read.
var _goal_up := false
# There is a first goal to show, due or not.
var _goal_wanted := false
var _status: Control
var _back_tween: Tween
var _scene := false
var _way_on := false
var _toasts: VBoxContainer
var _toast_row: HBoxContainer
var _toast_plate: PanelContainer
var _toast_icon: TextureRect
var _toast_label: Label
var _toast := {}
var _held_toast := {}
var _kit_arriving: Texture2D
var _after_kit: Array[Dictionary] = []
var _ach_panel: PanelContainer
var _ach_name: Label
var _ach_detail: Label
var _held_key_prompt: Label
var _held_key_prompt_left := 0.0
var _cards := {}
var _card_count := 0
var _busy = null
# True while the words are down because something is carrying the player.
var _rode := false
# True while the ball is behind the ability bar, which then lets it show through.
var _fast := false
var _bar_covers := false
var _quiet := false
var _still_s := REST_AFTER_S
var _met := MetTools.new()
var _quiet_hid: Array = []
var _take_tiers := {}
var _ach_word: Label
var _ach_icon: TextureRect
var _ach_entry := {}
var _lore_panel: PanelContainer
var _lore_left := 0.0
var _lore_due := false
var _lore_age := 0.0
var _lore_cap: KeycapView
var _called_shot_row: HBoxContainer
var _called_shot_cap: KeycapView
var _glyph_device := ""
var _glyph_consumable := ""
var _glyph_fire := ""
var _glyph_interact := ""
var _corner_chip: Control
var _lower: Control
var _health: Control
var _plate: Control
var _plate_floor := Vector2.ZERO
var boss_plate: Control
# What the Warden's fight says of the bar, as last seated.
var _plate_claim := ""
# The rogue that was out when the Warden fell. Its bar does not take the place of his while that is being said.
var _passed_rogue = null
var _room := MessageRoom.new()
var boss_spot: Control
var _engaged := false
var _struggle := Objectives.Struggle.new()
# The Warden's guard is as far down as blows get it, and waits for what opens it.
var _guard_waits := false
# The most lines a waiting guard writes in one fight: what to fetch, where to bring it, and the last place.
const GUARD_LINES := 3
var _stuck := Objectives.StuckLine.new()
var _done := Objectives.Done.new()
var _site = null
# Shorter than this on screen, a line that is only said once has not been read.
const ARMOR_PEAK_FLOOR := 100.0
class ConsumableSlot:
	extends Control

	const SLOT_SIZE := Vector2(60.0, 82.0)
	const DUAL_SIZE := Vector2(102.0, 82.0)
	const BOX_H := 58.0
	const NEXT_W := 38.0
	const NEXT_GAP := 4.0
	const BORDER := 2.0
	const ICON_SIZE := 28.0
	const NEXT_ICON := 20.0
	const PIP_RADIUS := 3.0
	const PIP_GAP := float(UiTokens.GAP_M)
	const PIP_Y := 47.0
	const STRIPE_H := 3.5
	const CAP_H := 18.0

	var set_piece := false:
		set(value):
			if set_piece != value:
				set_piece = value
				modulate.a = NixieRail.SET_PIECE_ALPHA if value else 1.0

	var _held: Array[String] = []
	var _capacity := 1
	var _icon: Texture2D = null
	var _next_icon: Texture2D = null
	var _armed_icon: Texture2D
	var _duplicator_left := 0.0
	var _drawn_dup_bucket := -1
	var _overload_armed := false

	func _init() -> void:
		custom_minimum_size = SLOT_SIZE
		size = SLOT_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func set_belt(held: Array, capacity: int) -> void:
		var next_cap := clampi(capacity, 1, 2)
		if held.is_empty() and _held.is_empty() and next_cap == _capacity:
			return
		var next_held: Array[String] = []
		for item in held:
			var cid := String(item)
			if Consumables.is_valid(cid):
				next_held.append(cid)
		if next_held == _held and next_cap == _capacity:
			return
		_held = next_held
		_capacity = next_cap
		_icon = EquipmentMarks.for_id("consumable:" + _held[0]) if not _held.is_empty() else null
		_next_icon = EquipmentMarks.for_id("consumable:" + _held[1]) if _held.size() >= 2 else null
		_sync_size()

	func set_armed(duplicator_left: float, overload_armed: bool) -> void:
		var clamped := maxf(0.0, duplicator_left)
		var bucket := roundi(clampf(clamped / Consumables.DUPLICATOR_WINDOW_S, 0.0, 1.0) * 30.0) if clamped > 0.0 else -1
		if bucket == _drawn_dup_bucket and overload_armed == _overload_armed:
			_duplicator_left = clamped
			return
		if (clamped > 0.0) != (_drawn_dup_bucket >= 0) or overload_armed != _overload_armed:
			_armed_icon = EquipmentMarks.for_id("consumable:duplicator_spool" if clamped > 0.0 else "consumable:overload_fuse")
		_duplicator_left = clamped
		_drawn_dup_bucket = bucket
		_overload_armed = overload_armed
		_sync_size()

	func _sync_size() -> void:
		var want := DUAL_SIZE if _held.size() >= 2 else SLOT_SIZE
		if size != want:
			custom_minimum_size = want
			size = want
		visible = showing()
		queue_redraw()

	func clear() -> void:
		_duplicator_left = 0.0
		_drawn_dup_bucket = -1
		_overload_armed = false
		set_belt([], 1)
		_sync_size()

	func showing() -> bool:
		return not _held.is_empty() or _duplicator_left > 0.0 or _overload_armed

	func held_ids() -> Array[String]:
		return _held.duplicate()

	func slot_capacity() -> int:
		return _capacity

	func armed_state() -> Dictionary:
		return {"duplicator_left": _duplicator_left, "overload_armed": _overload_armed}

	func piece_rect() -> Rect2:
		return Rect2(position, size) if showing() else Rect2()

	func drawn_words() -> PackedStringArray:
		return Keycap.words(Glyphs.consumable()) if showing() else PackedStringArray()

	func word_colors() -> Array[Color]:
		var out: Array[Color] = []
		if showing() and not drawn_words().is_empty():
			out.append(NixieRail.BONE)
		return out

	func drawn_marks() -> bool:
		return showing() and drawn_words().is_empty()

	func place(right_bottom: Vector2) -> void:
		position = Vector2(right_bottom.x - size.x, right_bottom.y - size.y)

	func _draw() -> void:
		if not showing():
			return
		var fleet_fill := UiTokens.hand_fill(UiTokens.Hand.FLEET)
		var brass := UiTokens.hand_edge(UiTokens.Hand.FLEET)
		var bone := NixieRail.BONE
		var main_w := SLOT_SIZE.x
		var main_rect := Rect2(Vector2.ZERO, Vector2(main_w, BOX_H))
		var armed := _duplicator_left > 0.0 or _overload_armed
		var accent: Color = Consumables.color_of(_held[0]) if not _held.is_empty() else (Palette.AMBER if _duplicator_left > 0.0 else Palette.COPPER)
		UiDraw.hand_plate(self, main_rect, UiTokens.Hand.FLEET, 1.0, Palette.AMBER if armed else Color(0.0, 0.0, 0.0, 0.0))
		draw_rect(Rect2(14.0, 10.0, main_w - 28.0, STRIPE_H), accent, true)
		if not _held.is_empty():
			if _icon != null:
				var icon_pos := Vector2((main_w - ICON_SIZE) * 0.5, 15.0)
				UiDraw.icon(self, _icon, Rect2(icon_pos, Vector2(ICON_SIZE, ICON_SIZE)), Color.WHITE)
			else:
				draw_circle(Vector2(main_w * 0.5, 29.0), 10.0, accent)
		elif armed and _armed_icon != null:
			var icon_pos := Vector2((main_w - ICON_SIZE) * 0.5, 15.0)
			UiDraw.icon(self, _armed_icon, Rect2(icon_pos, Vector2(ICON_SIZE, ICON_SIZE)), Color.WHITE)
		if _duplicator_left > 0.0:
			var share := clampf(_duplicator_left / Consumables.DUPLICATOR_WINDOW_S, 0.0, 1.0)
			draw_rect(Rect2(13.0, BOX_H - 9.0, (main_w - 26.0) * share, 3.0), Palette.AMBER, true)
		elif _overload_armed:
			draw_rect(Rect2(13.0, BOX_H - 9.0, main_w - 26.0, 3.0), Palette.COPPER, true)
		var pips := maxi(_capacity, _held.size())
		var span := float(pips - 1) * PIP_GAP
		var start_x := (main_w - span) * 0.5
		for i in pips:
			var center := Vector2(start_x + float(i) * PIP_GAP, PIP_Y)
			draw_circle(center, PIP_RADIUS + 1.2, UiDraw.OUTLINE)
			if i < _held.size():
				var pip_col: Color = bone if i == 0 else Consumables.color_of(_held[i])
				draw_circle(center, PIP_RADIUS, pip_col)
			else:
				draw_circle(center, PIP_RADIUS, fleet_fill.darkened(0.35))
				draw_arc(center, PIP_RADIUS, 0.0, TAU, 16, brass, 1.5)
		var cap_id := Glyphs.consumable()
		Keycap.draw(self, Vector2(main_w * 0.5, BOX_H + 4.0 + Keycap.cap_height(CAP_H) * 0.5), cap_id, bone, CAP_H)
		if _held.size() >= 2:
			var nx := main_w + NEXT_GAP
			var next_rect := Rect2(Vector2(nx, 8.0), Vector2(NEXT_W, BOX_H - 8.0))
			var next_accent: Color = Consumables.color_of(_held[1])
			UiDraw.hand_plate(self, next_rect, UiTokens.Hand.FLEET, 0.88)
			draw_rect(Rect2(nx + 9.0, 15.0, NEXT_W - 18.0, STRIPE_H - 0.5), Color(next_accent, 0.9), true)
			if _next_icon != null:
				var nip := Vector2(nx + (NEXT_W - NEXT_ICON) * 0.5, 22.0)
				UiDraw.icon(self, _next_icon, Rect2(nip, Vector2(NEXT_ICON, NEXT_ICON)), Color(1.0, 1.0, 1.0, 0.88))
			else:
				draw_circle(Vector2(nx + NEXT_W * 0.5, 32.0), 7.5, Color(next_accent, 0.88))


class OutlinedIcon:
	extends TextureRect

	const PAD := 4.0
	var _plate: Panel

	func _init() -> void:
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = Panel.new()
		_plate.name = "IconPlate"
		_plate.show_behind_parent = true
		_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(Palette.CHARCOAL.darkened(0.60), 0.98)
		box.border_color = Color(0.0, 0.0, 0.0, 0.90)
		box.set_border_width_all(1)
		box.set_corner_radius_all(UiTokens.RADIUS)
		box.corner_detail = 1
		_plate.add_theme_stylebox_override("panel", box)
		add_child(_plate)
		resized.connect(_sync_plate)
		_sync_plate()

	func _sync_plate() -> void:
		if _plate != null:
			_plate.position = -Vector2.ONE * PAD
			_plate.size = size + Vector2.ONE * (PAD * 2.0)


var _cogs: CogCounter
var chain_counter: Control
var nixie_rail: Control
var consumable_slot: Control
var carried_note: CarriedNote
var instrument_display: InstrumentDisplay
var damage_numbers: Control
var pickup_lines: Control
var _armor_peak := ARMOR_PEAK_FLOOR
var _companion: TextureRect
var _companion_state := "none"
var _companion_cues: Array[String] = []
var _companion_doc := {}
var _play_pieces: Array[Control] = []
var _quiet_pieces: Array[Control] = []
var _threat := 0
var _laid_out := Vector2.ZERO
var _laid_pieces: Array = []
var _hud_setup := false
var layout_runs := 0


func setup(game_ref, menu_profile = null) -> void:
	game = game_ref
	layer = 1
	Icons.warm_common()
	add_to_group(PlayerFx.KEEP_GROUP)
	add_to_group(ScreenCards.GROUP)
	profile = menu_profile if menu_profile != null else UiProfile.new(game.storage_dir)

	var instruments := Control.new()
	_instruments = instruments
	instruments.name = "Instruments"
	instruments.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(instruments)
	instruments.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	edge_markers = EdgeMarkers.new()
	add_child(edge_markers)
	edge_markers.make_room = _make_room
	edge_markers.setup(game)
	stop_ring = StopRing.new()
	stop_ring.setup(game)
	instruments.add_child(stop_ring)
	stop_warning = StopWarning.new()
	stop_warning.setup(game)
	add_child(stop_warning)
	key_glyphs = KeyGlyphs.new()
	instruments.add_child(key_glyphs)
	key_glyphs.setup(game, profile)
	first_steps = FirstSteps.new()
	instruments.add_child(first_steps)
	first_steps.setup(game, profile)
	_met.setup(profile, game.events, func() -> bool: return game.ctx.profile != null and game.ctx.profile.stat("habit.runs_total") > 0.0)

	_heading = CenterContainer.new()
	_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	instruments.add_child(_heading)
	_objective = ObjectiveView.new()
	# Its place beside a boss's plate is found when it is shown.
	_objective.visibility_changed.connect(func() -> void:
		if _plate != null and _objective.visible:
			layout(_screen_size()))
	_heading.add_child(_objective)
	launch_card = LaunchCard.new()
	_heading.add_child(launch_card)
	launch_card.visibility_changed.connect(_sync_objective)
	_status = RunStatus.new()
	_status.visible = false
	instruments.add_child(_status)

	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_theme_constant_override("separation", 4)
	add_child(_toasts)
	_toast_row = HBoxContainer.new()
	_toast_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_toast_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_row.visible = false
	_toasts.add_child(_toast_row)
	_toast_plate = PanelContainer.new()
	_toast_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_style := UiDraw.instrument_plate(UiTokens.STEEL_FILL)
	toast_style.content_margin_left = UiTokens.GAP_L
	toast_style.content_margin_right = UiTokens.GAP_L
	toast_style.content_margin_top = UiTokens.GAP_S
	toast_style.content_margin_bottom = UiTokens.GAP_S
	_toast_plate.add_theme_stylebox_override("panel", toast_style)
	_toast_row.add_child(_toast_plate)
	var toast_line := HBoxContainer.new()
	toast_line.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_line.add_theme_constant_override("separation", 8)
	_toast_plate.add_child(toast_line)
	_toast_icon = OutlinedIcon.new()
	_toast_icon.custom_minimum_size = Vector2(TOAST_ICON, TOAST_ICON)
	_toast_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toast_line.add_child(_toast_icon)
	_toast_label = _label(TOAST_FONT[3])
	toast_line.add_child(_toast_label)
	_build_called_shot_cue()
	_lower = Control.new()
	_lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lower.custom_minimum_size = Vector2(0.0, 30.0)
	_toasts.add_child(_lower)

	ability_bar = AbilityBar.new()
	instruments.add_child(ability_bar)
	ability_bar.hidden_source = key_glyphs.shown_glyphs
	_health = BallGauge.new()
	instruments.add_child(_health)
	_cogs = CogCounter.new()
	instruments.add_child(_cogs)
	chain_counter = ChainCounter.new()
	instruments.add_child(chain_counter)
	nixie_rail = NixieRail.new()
	instruments.add_child(nixie_rail)
	consumable_slot = ConsumableSlot.new()
	instruments.add_child(consumable_slot)
	carried_note = CarriedNote.new()
	instruments.add_child(carried_note)
	damage_numbers = DamageNumbers.new()
	damage_numbers.project = _project_to_screen
	damage_numbers.keep_off = func() -> Dictionary:
		return {"ring": [reticle.rect(), ball_rect()], "tags": edge_markers.tag_rects()}
	damage_numbers.open_core = open_core_rect
	add_child(damage_numbers)
	pickup_lines = PickupLines.new()
	add_child(pickup_lines)
	var panel_fx = game.presentation.get("panel_fx") if game.get("presentation") != null else null
	if panel_fx != null:
		panel_fx.popped.connect(pickup_lines.show_line)
	if DAMAGE_NUMBERS and game.presentation != null and game.presentation.get("juice") != null:
		game.presentation.juice.number_sink = Callable(damage_numbers, "add")
	_companion = OutlinedIcon.new()
	_companion.custom_minimum_size = Vector2(TOAST_ICON, TOAST_ICON)
	_companion.size = Vector2(TOAST_ICON, TOAST_ICON)
	_companion.visible = false
	instruments.add_child(_companion)

	reticle = AimReticle.new()
	instruments.add_child(reticle)
	reticle.setup(game.player, game.camera.cam)
	game.events.verb_failed.connect(_on_verb_failed)
	var called_shot = game.build.get("called_shot") if game.build != null else null
	if called_shot != null and called_shot.has_signal("changed"):
		called_shot.changed.connect(_on_called_shot_changed)
	game.player.talk_claim = _talk_takes_interact
	why_callout = WhyCallout.new()
	add_child(why_callout)
	why_callout.setup(game, profile)
	why_callout.ball_box = ball_rect
	rack_name = RackName.new()
	rack_name.playing = func() -> bool: return game.flow.in_play() and not _quiet and not (_busy != null and _busy.signs_wait())
	rack_name.ball_box = ball_rect
	add_child(rack_name)
	if game.build != null:
		rack_name.racks = game.build.racks
		game.build.racks.bought.connect(func(row: Dictionary) -> void:
			# In a fight the piece that flies onto the ball says it alone.
			if _busy != null and _busy.fighting():
				return
			part_name.show_bought(RackWords.of(row)))
	part_name = PartName.new()
	part_name.place = _seat_part_name
	add_child(part_name)
	part_name.said.connect(func(id: String): _tools_unsaid.erase(id))
	boss_spot = BossSpot.new()
	boss_spot.find_words = func() -> Array[Rect2]: return game.build.gates.keep_clear_rects()
	edge_markers.find_words = boss_spot.find_words
	boss_spot.place = _place_boss_spot
	add_child(boss_spot)
	danger_mark = DangerMark.new()
	add_child(danger_mark)
	hurt_mark = HurtMark.new()
	add_child(hurt_mark)
	# Danger lies on top of every sign, the edge marks (1) included.
	danger_mark.z_index = 2
	hurt_mark.z_index = 2
	hurt_mark.setup(game)
	stop_ring.beside = [danger_mark, hurt_mark]
	edge_markers.danger_rooms = stop_ring.rooms
	hurt_mark.in_sight = edge_markers.in_sight
	way_picture = WayPicture.new()
	add_child(way_picture)
	way_picture.knows = func(picture: String) -> bool: return profile != null and profile.uses("way:" + picture) > 0
	@warning_ignore("return_value_discarded")
	way_picture.learned.connect(func(picture: String):
		if profile != null and profile.uses("way:" + picture) == 0:
			profile.add_use("way:" + picture))
	SignalLifetime.listen(self, game.events.enemy_killed, func(kind: String, _at: Vector3, _scrap: int) -> void:
		if kind == "warden":
			way_picture.fell())
	miss_sign = MissSign.new()
	add_child(miss_sign)
	_play_pieces.assign([_heading, _toasts, ability_bar, _health, _cogs, reticle, edge_markers, boss_spot, why_callout, damage_numbers, pickup_lines])
	_strike_ring = StrikeRing.new()
	add_child(_strike_ring)
	_quiet_pieces.assign([_toasts, why_callout, damage_numbers, part_name])

	_build_sandbox_pill()
	_build_ach_toast()
	_build_lore_pulse()
	_busy = game.ctx.screen_busy
	pickup_lines.busy = _busy
	_busy.lost.connect(_on_card_lost)
	_busy.add_source(holding_dialogue)
	# Nothing may start between the stage card and the first driving lesson only to be taken down.
	_busy.add_source(func(): return first_steps != null and first_steps.drive_leads())
	_busy.opening_line = _opening_line
	if game.presentation != null and game.presentation.get("flourish") != null:
		game.presentation.flourish.hold_intro = _hold_crew
		game.presentation.flourish.in_the_way = plate_in_the_way
	if game.presentation != null and game.presentation.get("vfx") != null and game.presentation.vfx.get("scrape") != null:
		game.presentation.vfx.scrape.gives_way = hurt_mark.shown
	game.codex.lore_found.connect(func(_id: String): _show_lore())
	game.events.achievement_earned.connect(_raise_unlock)
	# Cards an earlier sitting earned and never showed.
	if game.ctx.profile != null:
		for id in game.ctx.profile.owed_cards():
			_raise_unlock(id)
		for key in game.ctx.profile.owed_word_cards():
			_raise_owed_words(key)
	var progress = game.get("progress")
	if progress != null:
		if progress.has_signal("work_order_changed"):
			progress.work_order_changed.connect(_on_work_order_changed)
		if progress.has_signal("story_chapter_punched"):
			progress.story_chapter_punched.connect(_on_story_chapter_punched)
	game.opening.turned.connect(_on_turned)
	_connect_toasts(game.events)
	# A name still waiting goes with the run, or with the stage a retry starts over.
	game.events.run_started.connect(func(_class_id: String): _drop_waiting_names())
	game.events.stage_entered.connect(func(_stage: int, retry: bool):
		if retry:
			_drop_waiting_names())
	# A message kept for after the gates stays behind with them: past them it would come up over a boss or the next park.
	game.events.reward_chosen.connect(func(_part_id: String): _drop_owed())
	game.events.launched.connect(func(_velocity: Vector3): _drop_owed())
	game.events.boss_arena_entered.connect(_drop_owed)
	game.events.stage_entered.connect(func(_stage: int, _retry: bool): _drop_owed())
	part_name.said.connect(func(id: String): _parts_unsaid.erase(id))
	SignalWire.listen_part_shown(game.events, func(part_id: String, source: String):
		if not source in EventKinds.CHOSEN_SOURCES:
			if Hunts.pair_of(part_id) == "":
				_name_part(part_id, source in EventKinds.BLIND_BUYS)
		elif source == PartGuard.SOURCE:
			_say_won(part_id)
		elif source == StartPicks.SOURCE and launch_card.showing() and launch_card.title == game.ctx.stages.of(game.run.stage).name:
			launch_card.stamp_part(EquipmentMarks.for_id(part_id))
		elif source == StartPicks.SOURCE and first_words.name_left():
			_start_mark = EquipmentMarks.for_id(part_id))
	game.events.field_tool.connect(func(id: String, phase: String, _at: Vector3):
		if phase == "fit":
			if not id in _tools_unsaid:
				_tools_unsaid.append(id)
				_trim_waiting_names()
			part_name.beside_tool = true)
	game.events.warden_engaged.connect(func(_stage: int): _begin_engagement(true))
	game.events.boss_arena_entered.connect(_seat_boss_plate)
	game.events.boss_arena_entered.connect(_stuck.begin)
	game.world.rogue_changed.connect(_on_rogue_changed)
	game.events.beacon_unsealed.connect(func(_stage: int):
		_passed_rogue = game.world.rogue
		_begin_engagement(false))
	game.events.activity_done.connect(func(id: String, _at: Vector3): _note_job(Objectives.done_words(id, game.world.activities.called(id))))
	game.events.trade_taken.connect(func(kind: String, _at: Vector3): _note_job(Objectives.done_words(kind)))
	game.events.event_ended.connect(func(id: String, outcome: String):
		if outcome == "lost":
			_note_job(Objectives.lost_words(id), false))
	game.events.beacon_unsealed.connect(func(_stage: int): _done.note(Objectives.done_words("warden")))
	game.events.world_fact.connect(func(kind: String, _at: Vector3):
		if DONE_FACTS.has(kind):
			_done.note(Objectives.done_words(DONE_FACTS[kind]), true, true))
	game.events.posture_changed.connect(_on_posture)
	game.events.launched.connect(_on_launched)
	game.events.stage_entered.connect(_on_stage_entered)
	game.events.enemy_killed.connect(func(_kind: String, at: Vector3, _scrap: int): _smashed_at(at))
	game.events.world_fact.connect(func(kind: String, at: Vector3):
		if kind == SMASH_FACT:
			_smashed_at(at))
	game.events.threat_rose.connect(func(tier: int): _threat = maxi(_threat, tier))
	game.events.boss_arena_entered.connect(func():
		if game.flow.door_quiet():
			return
		var presentation = game.get("presentation")
		if presentation == null or not presentation.names_boss():
			var row: Dictionary = game.flow.boss_row(game.ctx.stages.world_of(game.run.stage))
			var title := String(row.get("name", EventKinds.hud("boss_arena_entered")))
			var icon := String(row.get("card_icon", "fac_fleet"))
			var tint: Color = EventKinds.color("boss_arena_entered") if bool(row.get("card_event_tint", true)) else Palette.ANCIENT
			launch_card.show_card(icon, title, tint))
	game.events.run_started.connect(func(_class_id: String):
		_cancel_kit()
		_title_stage = 0
		_threat = 0
		_begin_engagement(false)
		_armor_peak = ARMOR_PEAK_FLOOR
		_hud_last_armor_share = -1.0
		_tools_unsaid.clear()
		part_name.clear()
		_health.clear())
	game.run.mended.connect(_on_mended)
	game.events.quiet_scene.connect(_clear_for_scene)
	instrument_display = InstrumentDisplay.new()
	instruments.add_child(instrument_display)
	instrument_display.setup(game, _health, ability_bar)
	_hud_setup = true
	layout(_screen_size())


# A scene that wants the whole picture. The caller's bubble is not the display's and may still speak.
func _clear_for_scene(on: bool) -> void:
	_scene = on
	# A way out that stands open keeps its lamp: the scene asks nothing, but who wants to go sees where.
	@warning_ignore("unsafe_method_access")
	_way_on = on and game.flow.has_method("won_way_out") and game.flow.won_way_out().is_finite()
	for part in get_children():
		if part is CanvasLayer:
			(part as CanvasLayer).visible = not on
	_step_back(SCENE_FADE_S)


# The cards, a ride and a scene each clear a part of the display. It goes and comes back as one, and what two of them
# hide stays away until both have let go.
func _step_back(seconds: float) -> void:
	if _back_tween != null:
		_back_tween.kill()
	_back_tween = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var hushed: Array[CanvasItem] = [_instruments, edge_markers, boss_spot, danger_mark, hurt_mark, way_picture, miss_sign, pickup_lines, _corner_chip]
	var ridden: Array[CanvasItem] = [_heading, key_glyphs, _corner_chip]
	for part: Node in get_children() + [_heading, key_glyphs]:
		if not part is CanvasItem:
			continue
		var own := part.get_parent() == self
		var gone: bool = (_scene and own and not (_way_on and part == edge_markers)) or (_quiet and part in hushed) or (_rode and part in ridden)
		_back_tween.tween_property(part, "modulate:a", 0.0 if gone else 1.0, 0.0 if UiTokens.reduced_motion else seconds)


func _build_ach_toast() -> void:
	var layer_node := CanvasLayer.new()
	layer_node.layer = ACH_LAYER
	add_child(layer_node)
	_ach_panel = PanelContainer.new()
	_ach_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ach_panel.visible = false
	var plate := UiTokens.nine_patch(UiTokens.Hand.KEEPER)
	plate.texture_margin_left = 18.0
	plate.texture_margin_right = 18.0
	plate.texture_margin_top = 6.0
	plate.texture_margin_bottom = 6.0
	plate.content_margin_left = UiTokens.GAP_XXL
	plate.content_margin_right = UiTokens.GAP_XXL
	plate.content_margin_top = UiTokens.GAP_S
	plate.content_margin_bottom = UiTokens.GAP_S
	_ach_panel.add_theme_stylebox_override("panel", plate)
	layer_node.add_child(_ach_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ach_panel.add_child(row)
	var star := OutlinedIcon.new()
	star.texture = Icons.shape("star")
	star.modulate = UiTokens.ACCENT
	star.custom_minimum_size = Vector2(TOAST_ICON, TOAST_ICON)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(star)
	_ach_icon = star
	var word := _label(UiTokens.BODY)
	word.add_theme_color_override("font_color", UiTokens.ACCENT)
	word.visible = false
	row.add_child(word)
	_ach_word = word
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	_ach_name = _label(ACH_FONT)
	_ach_name.add_theme_color_override("font_color", UiTokens.TEXT)
	words.add_child(_ach_name)
	_ach_detail = _label(ACH_DETAIL_FONT)
	_ach_detail.add_theme_color_override("font_color", UiTokens.quiet())
	words.add_child(_ach_detail)


func _build_lore_pulse() -> void:
	var layer_node := CanvasLayer.new()
	layer_node.layer = ACH_LAYER
	add_child(layer_node)
	_lore_panel = PanelContainer.new()
	_lore_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lore_panel.visible = false
	var plate := UiTokens.nine_patch(UiTokens.Hand.KEEPER)
	plate.texture_margin_left = 18.0
	plate.texture_margin_right = 18.0
	plate.texture_margin_top = 8.0
	plate.texture_margin_bottom = 8.0
	plate.content_margin_left = UiTokens.GAP_XL
	plate.content_margin_right = UiTokens.GAP_XL
	plate.content_margin_top = UiTokens.GAP_M
	plate.content_margin_bottom = UiTokens.GAP_M
	_lore_panel.add_theme_stylebox_override("panel", plate)
	layer_node.add_child(_lore_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lore_panel.add_child(row)
	_lore_cap = KeycapView.new(Glyphs.notes(), Palette.SAND, 24.0)
	row.add_child(_lore_cap)
	var caption := _label(UiTokens.BODY)
	caption.text = "Notes"
	row.add_child(caption)


func _show_lore() -> void:
	_lore_due = true
	_step_lore(0.0)


# Unlock notes are never read while rolling: they wait for the title or Camp. Where a run has just ended the notes'
# key opens that run's page, so no note offers it there.
# An unlock card takes no key: it comes between runs, the page at the end of one among them.
func _cards_time() -> bool:
	var flow = game.flow
	if flow != null and game.cards_blocked():
		return false
	return flow == null or not (flow.in_play() or flow.state_name() == "victory") \
		and not (game.screens != null and game.screens.ending_open())


# The field note's pill asks for a key, and the end page answers only its own.
# Everything on the picture now that comes, goes or follows something and tells the player something, but for the marks
# of edge_markers and the chain counter. The fixed instruments and the numbers of a hit are none.
func moving_messages() -> Array[String]:
	var up := {"stop ring": stop_ring.shown(), "danger": danger_mark.visible and danger_mark.rect().has_area(),
		"hurt": hurt_mark.shown(), "needle": _strike_ring.visible, "weak spot": boss_spot.shown(), "way picture": way_picture.shown(), "miss": miss_sign.shown(),
		"message": toast_visible(), "place": launch_card.showing(), "unlock": _ach_panel.is_visible_in_tree(), "note": _lore_panel.is_visible_in_tree(),
		"called shot": _called_shot_row != null and _called_shot_row.is_visible_in_tree(), "pickup": pickup_lines.showing(), "part": part_name.visible,
		"rack": rack_name.rect().has_area(), "lesson": first_steps.is_visible_in_tree() and not first_steps.shown.is_empty(),
		"job done": _done.showing()}
	var shop = game.get_node_or_null("Workshop")
	up["crew"] = shop != null and shop.bubble.showing()
	var stage = game.get("presentation")
	if stage != null:
		up["find"] = stage.banner != null and stage.banner.showing()
		up["flourish"] = stage.flourish != null and stage.flourish.playing
		up["reward"] = stage.ceremony != null and not stage.ceremony.view.card.is_empty()
	var out: Array[String] = []
	out.assign(up.keys().filter(func(message): return up[message]))
	for piece in why_callout.callouts():
		out.append("trick")
	for glyph in key_glyphs.shown_glyphs():
		out.append("key")
	for prompt in prompt_rects:
		if is_instance_valid(prompt) and prompt.visible:
			out.append("sign")
	return out


# The marks there is room for beside them.
func _make_room(marks: Array[Dictionary], delta: float) -> Array[Dictionary]:
	var fight: bool = edge_markers.fighting()
	var named := boss_bar_up() or rogue_bar_up()
	var kind := func(mark: Dictionary) -> String:
		if fight:
			# Warnings stay, and where to hit or roll. A job's mark is neither, nor the head of a machine whose bar is up.
			if mark.get("job", false):
				return MessageRoom.SIDE
			return MessageRoom.ROGUE if named and mark.get("head", EdgeMarkers.BLOW) != EdgeMarkers.BLOW else ""
		return MessageRoom.ROGUE if mark.has("head") else MessageRoom.SIDE if mark.has("box") else ""
	var asking := marks.map(kind).filter(func(who): return who != "")
	var fixed := moving_messages().size() + marks.size() - asking.size()
	if chain_counter.showing():
		asking.append(MessageRoom.CHAIN)
	_room.step(delta, fixed, asking, MessageRoom.FIGHT_ORDER if fight else MessageRoom.ORDER)
	chain_counter.gives_way = not _room.shows(MessageRoom.CHAIN)
	return marks.filter(func(mark): return _room.shows(kind.call(mark)))


func _notes_time() -> bool:
	return _cards_time() and (game.flow == null or game.flow.state_name() != "summary")


func _reading() -> bool:
	var presentation = game.get("presentation")
	return (presentation != null and presentation.reading()) or _moss_speaking()


func _opening_line(starter := false) -> bool:
	# The player just saw this part on the deal. Its notice can wait for
	# both Drive and the crew, including the frame the two trade places.
	if starter:
		return first_steps.drive_leads() or _reading()
	# The crew's row exists while Drive holds it offstage. Only a line
	# actually in progress should defer a discovery and its musical cue.
	var presentation = game.get("presentation")
	var crew = presentation.get("flourish") if presentation != null else null
	return _moss_speaking() or _first_words_next() or (crew != null and crew.playing and crew.id == "cold_open"
		and crew.clock > 0.0 and crew.reading())


# After a fight a pilot's first words go before a find that only waits. A find's wait is the shorter one, so without
# this it would always win.
func _first_words_next() -> bool:
	@warning_ignore("unsafe_cast")
	var lines := (game.ctx as Object).get("lines") as MomentWatch
	return lines != null and lines.first_words_next()


func _moss_speaking() -> bool:
	var shop = game.get_node_or_null("Workshop")
	return shop != null and shop.bubble.greeting()


# A new place is still showing its name, or the first driving lesson has not had its time yet.
func arriving() -> bool:
	return (launch_card != null and launch_card.visible) or (first_steps != null and first_steps.drive_leads())


func _hold_crew() -> bool:
	return holding_dialogue() or (not game.presentation.flourish.short and (launch_card.visible or first_steps.drive_leads()))


# The dial's open card is a card like any other. A turn asks for it. One that comes by itself waits until a park's first
# seconds and words are over, no named fight is on and nothing else is up.
func _open_radio(asked: bool) -> bool:
	if _busy == null:
		return true
	if asked:
		return _busy.claim(RADIO_KEY, ScreenBusy.Rank.STORY)
	return not _busy.view_first and not words_wait() and not _busy.named_fight() and _busy.claim(RADIO_KEY, ScreenBusy.Rank.NOTE)


func _hold_radio() -> bool:
	return _quiet or holding_dialogue() or first_steps.drive_leads() or _busy.showing() != "" or _reading()


func lore_pulse_visible() -> bool:
	return _lore_panel != null and _lore_panel.visible


func _sync_glyphs() -> void:
	var cons_key := Glyphs.consumable()
	var fire_key := Glyphs.of("fire")
	var interact_key := Glyphs.of("interact")
	if Glyphs.device == _glyph_device and cons_key == _glyph_consumable and fire_key == _glyph_fire and interact_key == _glyph_interact:
		return
	_glyph_device = Glyphs.device
	_glyph_consumable = cons_key
	_glyph_fire = fire_key
	_glyph_interact = interact_key
	if _lore_cap != null:
		var note_key := Glyphs.notes()
		if _lore_cap.key != note_key:
			_lore_cap.key = note_key
			_lore_cap.custom_minimum_size = Keycap.size_of(note_key, _lore_cap.height)
			_lore_cap.queue_redraw()
	if _called_shot_cap != null and _called_shot_cap.key != interact_key:
		_called_shot_cap.key = interact_key
		_called_shot_cap.custom_minimum_size = Keycap.size_of(interact_key, _called_shot_cap.height)
		_called_shot_cap.queue_redraw()
	if consumable_slot != null and consumable_slot.visible:
		consumable_slot.queue_redraw()
	if ability_bar != null:
		ability_bar.queue_redraw()


func _step_lore(delta: float) -> void:
	if not _notes_time():
		if _lore_left > 0.0:
			_lore_left = 0.0
			_lore_panel.visible = false
			_lore_due = true
			_free_slot(NOTE_KEY)
		return
	if _lore_due and not _reading() and _busy.may_show(NOTE_KEY, ScreenBusy.SETTLE, ScreenBusy.Rank.NOTE):
		_lore_due = false
		_lore_left = LORE_TOTAL
		_lore_age = 0.0
		_lore_panel.visible = true
	if _lore_left <= 0.0:
		return
	_lore_left -= delta
	_lore_age += delta
	_lore_panel.modulate.a = clampf(minf(_lore_age / TOAST_IN, _lore_left / TOAST_OUT), 0.0, 1.0)
	var want := _corner_under(_ach_panel, _corner_under(_corner_chip, LORE_TOP))
	var y := want if _lore_age <= delta else move_toward(_lore_panel.position.y, want, delta * CORNER_SLIDE)
	_lore_panel.position = Vector2(_screen_size().x - _lore_panel.size.x - MARGIN, y)
	if _lore_left <= 0.0:
		dismiss_lore()


func mount_corner(chip: Control) -> void:
	chip.process_priority = process_priority - 1
	if chip is RadioDial:
		chip.hold_peek = _hold_radio
		chip.may_open = _open_radio
	add_child(chip)
	_corner_chip = chip


func _corner_swollen() -> bool:
	return _corner_chip != null and _corner_chip.visible and _corner_chip.has_method("swollen") and _corner_chip.swollen()


# The chip is at rest: not swollen, and not still easing toward its size.
func _corner_settled() -> bool:
	if _corner_swollen():
		return false
	if _corner_chip == null or not _corner_chip.visible or not _corner_chip.has_method("target_size"):
		return true
	return _corner_chip.size.is_equal_approx(_corner_chip.target_size())


# Whether a card of this height fits under the chip and still ends inside the top band.
func _card_room(height: float) -> bool:
	return _corner_under(_corner_chip, ACH_TOP) + height <= ScreenRegions.rect("top", _screen_size()).end.y


func _corner_under(above: Control, top: float) -> float:
	if above == null or not above.visible:
		return top
	var h := above.size.y
	if above.has_method("target_size"):
		h = maxf(h, float(above.target_size().y))
	return above.position.y + h + CORNER_GAP


func _radio_off() -> bool:
	var deck = game.get("radio_deck") if game != null else null
	return deck != null and deck.get("radio") != null and String(deck.radio.station) == Radio.OFF


func _screens_covers_top() -> bool:
	return game != null and game.get("screens") != null and game.screens.visible and game.get("flow") != null \
		and String(game.flow.state_name()) == "class_select"


func _drop_tune_cards() -> void:
	var dropped: Array[String] = []
	for key in _cards:
		if bool(_cards[key].get("tune", false)):
			dropped.append(key)
	for key in dropped:
		# The radio is off, so the card is not owed any more.
		_unlock_shown(_cards[key]["unlock"])
		_cards.erase(key)
		_free_slot(key)
	if not _ach_entry.is_empty() and bool(_ach_entry.get("tune", false)):
		_free_slot(_ach_entry["key"])
		_ach_entry = {}
		_ach_panel.visible = false


# The gauge, the purse and the friend in the bottom left corner, the pickup names over them and the tools beside them.
func gauge_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [ability_bar.drawn_rect()]
	for piece in [_health, _cogs, _companion]:
		if piece != null and piece.is_visible_in_tree():
			out.append(piece.get_global_rect())
	if pickup_lines.showing():
		out.append(pickup_lines.rect())
	return out


# The boxes a card of the HUD's is drawn in, by name, whether or not it is up this frame.
func card_nodes() -> Dictionary:
	return {"message": _toast_plate, "unlock note": _ach_panel, "note pill": _lore_panel, "radio chip": _corner_chip,
		"job line": _heading, "key prompts": key_glyphs,
		"health": _health, "count": _cogs, "tools": ability_bar, "friend": _companion}


func corner_rects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for piece in [["chip", _corner_chip], ["plate", _ach_panel], ["pill", _lore_panel]]:
		var control: Control = piece[1]
		if control != null and control.visible:
			out.append({"name": piece[0], "rect": Rect2(control.position, control.size)})
	return out


func ach_toasts() -> Array[String]:
	var out: Array[String] = []
	if not _ach_entry.is_empty():
		out.append(_ach_entry["text"])
	return out


func ach_waiting() -> Array[String]:
	return _waiting_texts(false)


func _on_work_order_changed(order_id: String, phase: String, summary: Dictionary) -> void:
	if phase != "completed":
		return
	var row: Dictionary = WorkOrders.order(order_id)
	var title := String(row.get("name", order_id))
	var sub := "Order stamped"
	var new_tiers = summary.get("new_license_tiers", [])
	if new_tiers is Array and not (new_tiers as Array).is_empty():
		sub = WorkOrders.license_tier_name(int((new_tiers as Array)[-1]))
	_raise_card("%s\n%s" % [title, sub], false)


func _on_story_chapter_punched(cast_id: String, num: int, ch_id: String) -> void:
	var title := ""
	for row in PilotStory.CHAPTERS:
		if String(row.get("id", "")) == ch_id:
			title = String(row.get("title", ""))
			break
	if title == "":
		title = "%s chapter %d" % [cast_id.capitalize(), num]
	_raise_card("%s\nChapter %d punched" % [title, num], false)


func tune_found(tune_name: String, credit := "") -> void:
	if _radio_off():
		return
	_raise_card("%s\nOn Moss's jukebox at camp" % tune_name + _credit_tail(credit), true)


func tune_waiting() -> Array[String]:
	return _waiting_texts(true)


func _waiting_texts(tune: bool) -> Array[String]:
	var out: Array[String] = []
	for key in _cards:
		if _cards[key]["tune"] == tune:
			out.append(_cards[key]["text"])
	return out


func _head_card() -> String:
	return "" if _cards.is_empty() else String(_cards.keys()[0])


# A card that is no unlock is written into the save with its words, so closing the game cannot lose it.
func _raise_card(text: String, tune: bool, unlock := "") -> void:
	var saved = game.ctx.profile
	if unlock == "" and saved != null:
		var how := String(_take_tiers.get(text, "tune" if tune else "note"))
		unlock = "%s%s|%s" % [saved.WORDS_CARD, how, text]
		saved.owe_card(unlock)
		if saved.can_save and not saved.save():
			push_warning("hud: card %s owed but not saved: %s" % [text, saved.last_error])
	_card_count += 1
	var key := "hud:%d" % _card_count
	_cards[key] = {"tune": tune, "text": text, "unlock": unlock}


func _raise_unlock(id: String) -> void:
	if Secrets.card_waits(id):
		return
	_raise_card(Achievements.toast_text(id), false, id)


func _raise_owed_words(key: String) -> void:
	var parts := key.trim_prefix(game.ctx.profile.WORDS_CARD).split("|", true, 1)
	if parts.size() < 2:
		return
	if not parts[0] in ["tune", "note"]:
		_take_tiers[parts[1]] = parts[0]
	_raise_card(parts[1], parts[0] != "note", key)


# The card has had its time: it is not owed to the next sitting.
func _unlock_shown(id: String) -> void:
	var saved = game.ctx.profile
	if id == "" or saved == null or not saved.card_shown(id):
		return
	if saved.can_save and not saved.save():
		push_warning("hud: card %s shown but not saved: %s" % [id, saved.last_error])


func _free_slot(key: String) -> void:
	_busy.done(key)


func take_found(take_name: String, station_name: String, tier := "take", credit := "") -> void:
	if _radio_off():
		return
	var text := "%s\nOn the radio at %s" % [take_name, station_name] + _credit_tail(credit)
	_take_tiers[text] = tier
	_raise_card(text, true)


# A card stays two lines: its credit rides on the second, so the card fits under the chip.
static func _credit_tail(credit: String) -> String:
	return "" if credit == "" else ". " + credit


static func card_mark(tune: bool, tier := "") -> Dictionary:
	if not tune:
		return ACHIEVEMENT_MARK
	if tier == "":
		return RECORD_MARK
	return TAKE_MARKS.get(tier, TAKE_MARKS["take"])


func clear_achievement_toasts() -> void:
	for key in _cards:
		_free_slot(key)
	_cards.clear()
	if not _ach_entry.is_empty():
		_free_slot(_ach_entry["key"])
	_ach_entry = {}
	_ach_panel.visible = false
	dismiss_lore()


# The ending has the screen: a card that is up goes back to the head of the line, whole.
func hold_achievement_toasts() -> void:
	if not _ach_entry.is_empty():
		_yield_card()
	dismiss_lore()


func dismiss_lore() -> void:
	_lore_due = false
	_lore_left = 0.0
	_lore_panel.visible = false
	_free_slot(NOTE_KEY)


func clear_toasts() -> void:
	_kit_arriving = null
	_after_kit.clear()
	_toast = {}
	_held_toast = {}
	_toast_row.visible = false
	_sync_called_shot_cue(false)


func _step_ach(delta: float) -> void:
	if not _cards_time():
		if not _ach_entry.is_empty():
			_yield_card()
		return
	if _radio_off():
		_drop_tune_cards()
	if _screens_covers_top():
		if not _ach_entry.is_empty():
			_yield_card()
		return
	var head := _head_card()
	if head != "" and not _ach_entry.is_empty():
		_busy.ready(head)
	if _ach_entry.is_empty() and head != "" and _corner_settled() and not game.opening.waits("plate") and not _reading() \
			and _busy.may_show(head, ScreenBusy.SETTLE, ScreenBusy.Rank.NOTE):
		var card: Dictionary = _cards[head]
		_cards.erase(head)
		var tune: bool = card["tune"]
		_ach_entry = {"text": card["text"], "key": head, "tune": tune, "unlock": card["unlock"], "left": ACH_TOTAL, "age": 0.0}
		var lines := String(_ach_entry["text"]).split("\n", true, 1)
		_ach_name.text = lines[0]
		_ach_detail.text = lines[1] if lines.size() > 1 else ""
		_ach_detail.visible = _ach_detail.text != ""
		var mark := card_mark(tune, String(_take_tiers.get(_ach_entry["text"], "")))
		_ach_word.text = String(mark["word"])
		_ach_word.visible = _ach_word.text != ""
		_ach_icon.texture = Icons.texture(String(mark["id"])) if mark.has("id") else Icons.shape(String(mark["shape"]))
		_ach_icon.modulate = mark["tint"]
		_ach_panel.reset_size()
		_ach_panel.visible = true
	if _ach_entry.is_empty():
		return
	if not _corner_settled() and not _card_room(_ach_panel.size.y):
		_yield_card()
		return
	_ach_entry["left"] -= delta
	_ach_entry["age"] += delta
	_ach_panel.modulate.a = clampf(minf(_ach_entry["age"] / TOAST_IN, _ach_entry["left"] / TOAST_OUT), 0.0, 1.0)
	_ach_panel.position = Vector2(_screen_size().x - _ach_panel.size.x - MARGIN, _corner_under(_corner_chip, ACH_TOP))
	if _ach_entry["left"] <= 0.0:
		_unlock_shown(_ach_entry["unlock"])
		_free_slot(_ach_entry["key"])
		_ach_entry = {}
		_ach_panel.visible = false


# The chip grew under a card that is up (a dial turn swells it): the card steps aside and waits at
# the head of the line, whole, until the chip settles again.
func _yield_card() -> void:
	var key: String = _ach_entry["key"]
	# Back to the head of the line.
	var first := {key: {"tune": _ach_entry["tune"], "text": _ach_entry["text"], "unlock": _ach_entry["unlock"]}}
	first.merge(_cards)
	_cards = first
	_busy.give_back(key)
	_ach_entry = {}
	_ach_panel.visible = false


static func toast_kinds() -> Array[String]:
	var out: Array[String] = []
	for kind in EventKinds.ROWS:
		if EventKinds.row(kind).get("hud", "") == "" or kind in CARD_OWNED or kind in PRESENTATION_OWNED or kind in RETIRED_TOASTS:
			continue
		if EventKinds.priority(kind) > EventKinds.TOAST_PRIORITY or kind in NOTABLE or kind == "event_ended":
			out.append(kind)
	return out


static func toast_text(kind: String, fields := {}) -> String:
	return EventKinds.hud(kind, fields)


func _connect_toasts(events) -> void:
	for kind in toast_kinds():
		if kind in ["boss_phase_changed", "event_ended", "event_announced"]:
			continue
		var argc: int = SignalWire.arg_count(events, kind)
		if FIELD_ARGS.has(kind):
			events.connect(kind, _drop_args(_on_field_fact.bind(kind), argc - 1))
		else:
			events.connect(kind, _drop_args(_on_fact.bind(kind), argc))


static func _drop_args(callable: Callable, count: int) -> Callable:
	return callable.unbind(count) if count > 0 else callable


func _on_field_fact(value, kind: String, hold := -1.0, tint := Color(0, 0, 0, 0)) -> void:
	var shown = value
	if value is String:
		shown = (value as String).replace("_", " ").capitalize()
	toast_kind(kind, {FIELD_ARGS[kind]: shown}, hold, tint)


func _on_fact(kind: String) -> void:
	toast_kind(kind)


# How a side job went. Not in a Warden's fight, and not over the line that says he is beaten.
func _note_job(words: String, good := true) -> void:
	if not _engaged:
		_done.note(words, good, _done.words == Objectives.done_words("warden"))


func _begin_engagement(engaged: bool) -> void:
	_engaged = engaged
	if engaged and _busy != null:
		_busy.only_speech = false
		_busy.view_first = false
	_struggle.begin()
	_stuck.begin()
	_seat_boss_plate()


func _seat_boss_plate() -> void:
	_plate_claim = _warden_claim()
	var claimed := _plate_claim == "warden"
	var warden = game.flow.warden if _engaged or claimed else _brindle_hull()
	var posture: bool = is_instance_valid(warden) and warden.has_method("fight") and warden.fight() == "posture"
	var body = warden if posture else game.world.rogue if game.world.rogue != _passed_rogue else null
	# A rogue gets its plate when it comes down to fight, not while it stands far off.
	if is_instance_valid(body) and _plate_claim != "wait" \
			and (posture or not body.has_method("in_the_fight") or body.in_the_fight()):
		if boss_plate == null:
			boss_plate = BossPlate.new()
		boss_plate.leaves = game.flow.bar_rule() if posture else {}
		boss_plate.bind(body, _arena_phases() if posture and not _engaged and not claimed else null)
		mount_plate(boss_plate)
	elif boss_plate != null:
		if _plate == boss_plate:
			unmount_plate()
		boss_plate.unbind()
		boss_plate.queue_free()
		boss_plate = null


func _warden_claim() -> String:
	var warden = game.flow.warden
	return String(warden.plate_claim()) if is_instance_valid(warden) and warden.has_method("plate_claim") else ""


# A Warden's or a boss's bar stands on the screen.
func boss_bar_up() -> bool:
	return boss_plate != null and not boss_plate.rogue() and boss_plate.active() and boss_plate.in_mind()


func rogue_bar_up() -> bool:
	return boss_plate != null and boss_plate.rogue() and boss_plate.active() and boss_plate.in_mind()


# A rogue met on the way has its bar on the screen, or its head at the edge. It is no goal, so the goal line stays by it.
func rogue_asks() -> bool:
	return rogue_bar_up() or (not edge_markers.fighting() and edge_markers.shown().any(func(mark): return mark.has("head")))


func _on_rogue_changed() -> void:
	if boss_plate == null or boss_plate.rogue():
		_seat_boss_plate()


func _brindle_hull() -> Variant:
	var boss = game.ctx.boss
	if boss == null or not boss.has_method("active") or not boss.active():
		return null
	if is_instance_valid(boss.get("ship")):
		return boss.ship.hull
	var stub_warden = boss.get("warden")
	return stub_warden if is_instance_valid(stub_warden) else null


func _arena_phases() -> FightPhases:
	var boss = game.ctx.boss
	var phases = boss.get("_phases") if boss != null else null
	return phases if phases is FightPhases else null


func _exit_tree() -> void:
	if profile != null and profile.has_method("flush_pending"):
		profile.flush_pending()
	if boss_plate != null and boss_plate.get_parent() == null:
		boss_plate.free()
		boss_plate = null


func _on_posture(enemy: Node3D, posture: float, staggered: bool) -> void:
	if enemy == game.flow.warden:
		_struggle.note_posture(posture, staggered)


func toast_kind(kind: String, fields := {}, hold := -1.0, tint := Color(0, 0, 0, 0)) -> void:
	var shape: String = EventKinds.row(kind).get("shape", "none")
	if tint.a > 0.0:
		toast(toast_text(kind, fields), tint, shape, mini(EventKinds.priority(kind), 3), hold)
		return
	toast(toast_text(kind, fields), EventKinds.color(kind), shape, mini(EventKinds.priority(kind), 3), hold)


func toast(text: String, color := Palette.SAND, shape := "diamond", priority := 3, hold_s := -1.0) -> void:
	_offer_toast(text, color, shape, priority, hold_s)


func begin_kit_confirmation(mark: Texture2D) -> void:
	_kit_arriving = mark
	if ability_bar != null:
		ability_bar.clear_fit()
	# A second checkpoint can open before the last confirmation has faded.
	# Keep secondary finds in order, but only name the kit now flying in.
	if _toast.has("kit"):
		drop_toast(_toast.text)
	elif _toast.has("queued"):
		_after_kit.push_front(_toast)
		_toast = {}
		_toast_row.visible = false
	if _held_toast.has("kit"):
		drop_toast(_held_toast.text)


func confirm_kit(text: String, mark: Texture2D, ink: Color, slot := "") -> void:
	_kit_arriving = null
	if ability_bar != null:
		# A tool the player never had joins the row now, before its place there can light up.
		ability_bar.update_slots(_tools(), ability_bar.tint, ability_bar.motif)
		if ability_bar.confirm_fit(slot):
			_sync_objective()
			return
	# One tool the player just chose needs no receipt. A pair or a deal does.
	if slot != "":
		return
	_offer_toast(text, ink, "diamond", 3, 0.72, mark)


# The tools the row shows: the ones this player has met, and the big one last.
func _tools() -> Array:
	var slots: Array = _slots.slots(game, _kit_arriving)
	if not slots.is_empty():
		slots.append(AbilitySlots.ultimate_slot(game))
	return _met.known(slots)


func tool_sign(slot: String) -> Texture2D:
	return AbilitySlots.sign_in(game, slot)


func kit_confirming() -> bool:
	return _kit_arriving != null or _toast.has("kit") or _held_toast.has("kit") \
		or (ability_bar != null and ability_bar.fitted_slot() != "")


func holding_dialogue() -> bool:
	return kit_confirming() or not _after_kit.is_empty() or _toast.has("queued")


func _sync_objective() -> void:
	var in_flight := _kit_arriving != null or _toast.has("kit") or _held_toast.has("kit")
	_objective.visible = not launch_card.showing() and not in_flight and not first_steps.drive_leads()


func _cancel_kit() -> void:
	_kit_arriving = null
	if ability_bar != null:
		ability_bar.clear_fit()
	_after_kit.clear()
	if _toast.has("kit") or _toast.has("queued"):
		drop_toast(_toast.text)
	if _held_toast.has("kit"):
		drop_toast(_held_toast.text)


func _offer_toast(text: String, color: Color, shape: String, priority: int, hold_s: float, kit_mark: Texture2D = null) -> void:
	if text.strip_edges() == "":
		return
	var hold: float = hold_s if hold_s >= 0.0 else TOAST_HOLD.get(priority, TOAST_HOLD[2])
	if not _toast.is_empty() and _toast["text"] == text:
		_toast["left"] = maxf(_toast["left"], hold + TOAST_OUT)
		return
	if not _held_toast.is_empty() and _held_toast["text"] == text:
		return
	var entry := {"text": text, "color": color, "shape": shape, "priority": priority, "left": TOAST_IN + hold + TOAST_OUT, "age": 0.0}
	if kit_mark != null:
		entry["kit"] = kit_mark
	elif priority < 3 and holding_dialogue():
		if not _after_kit.any(func(waiting: Dictionary): return waiting.text == text):
			entry["queued"] = true
			_after_kit.append(entry)
		return
	if needed_more(_held_toast if launch_card.showing() else _toast, entry):
		return
	if launch_card.showing():
		_held_toast = entry
		return
	_show_toast(entry)


# There is one place for a message. One that nobody has seen yet gives way only to one that is needed as much.
static func needed_more(unseen: Dictionary, newer: Dictionary) -> bool:
	return not unseen.is_empty() and float(unseen["age"]) == 0.0 and int(unseen["priority"]) > int(newer["priority"])


static func toast_color(tint: Color) -> Color:
	var base := Color(tint.r, tint.g, tint.b, 1.0)
	if UiTokens.contrast(base, UiTokens.INK) >= TOAST_MIN_CONTRAST:
		return tint
	var lo := 0.0
	var hi := 1.0
	for _i in 10:
		var mid := (lo + hi) * 0.5
		if UiTokens.contrast(base.lerp(Palette.LEDGER_CREAM, mid), UiTokens.INK) >= TOAST_MIN_CONTRAST:
			hi = mid
		else:
			lo = mid
	var lifted := base.lerp(Palette.LEDGER_CREAM, hi)
	return Color(lifted.r, lifted.g, lifted.b, tint.a)


func _show_toast(entry: Dictionary) -> void:
	_toast = entry
	var shown_color := Palette.LEDGER_CREAM
	_toast_label.text = entry["text"]
	_toast_label.add_theme_color_override("font_color", shown_color)
	_toast_label.add_theme_font_size_override("font_size", TOAST_FONT.get(entry["priority"], TOAST_FONT[2]))
	_toast_icon.visible = entry.has("kit")
	_toast_icon.texture = entry.kit if entry.has("kit") else Icons.shape(entry["shape"])
	_toast_icon.modulate = Color.WHITE
	_toast_icon.self_modulate = Color.WHITE if entry.has("kit") else shown_color
	if _toast_plate != null:
		var plate_style := _toast_plate.get_theme_stylebox("panel") as StyleBoxFlat
		if plate_style != null:
			plate_style.border_color = UiTokens.STEEL_EDGE
	_toast_row.visible = true
	_toast_row.modulate.a = 0.0


static func companion_state_of(doc: Dictionary) -> String:
	if doc.is_empty():
		return "none"
	var model := Companion.new()
	if not model.from_dict(doc) or not model.has_family(Companion.ESCAPE_CORRIDOR):
		return "none"
	return "ready" if model.escape_ready() else "spent"


func companion_cues() -> Array[String]:
	return _companion_cues.duplicate()


func companion_state() -> String:
	return _companion_state


func toast_texts() -> Array[String]:
	var out: Array[String] = []
	var entry := _held_toast if launch_card.showing() and not _held_toast.is_empty() else _toast
	if not entry.is_empty():
		out.append(entry["text"])
	return out


# The stage card and the part name at the ball each hold the one card slot while they are up.
func _step_cards() -> void:
	if _busy == null:
		return
	# The first driving lesson has the screen: crew lines, finds and messages wait for it.
	if first_steps != null and first_steps.drive_leads():
		var mine: bool = _busy.claim(TEACH_KEY, ScreenBusy.Rank.TEACH)
		# The stage's title shares the drop with the driving keys.
		first_steps.hold_back(not mine and _busy.showing() != LAUNCH_KEY)
	else:
		if first_steps != null:
			first_steps.hold_back(false)
		_busy.done(TEACH_KEY)
	if launch_card.visible:
		launch_card.wait(not _busy.claim(LAUNCH_KEY, ScreenBusy.Rank.STAGE))
	else:
		_busy.done(LAUNCH_KEY)
	# A card made to wait stays "visible", so no signal tells the job line it may return.
	_sync_objective()
	if _corner_chip is RadioDial and not (_corner_chip.visible and _corner_chip.swollen()):
		_busy.done(RADIO_KEY)
	if not part_name.bought:
		_name_blind_buy()
	if part_name.visible and part_name.bought:
		_busy.done(PART_KEY)
	elif part_name.visible and (_busy.gives_way(PART_KEY, part_name.rect()) or not _busy.holds(PART_KEY)):
		part_name.clear()
	elif not part_name.visible and not _busy.gives_way(PART_KEY, part_name.last_rect()):
		_name_next()


# The one place that hands a waiting name to the ball: one at a time once the screen is quiet after
# the fight, tools before parts.
func _name_next() -> void:
	if not _tools_unsaid.is_empty() or _parts_unsaid.is_empty():
		_name_next_tool()
	elif kit_confirming() or not game.flow.in_play() or _busy.fighting():
		_busy.done(PART_KEY)
	elif _busy.may_show(PART_KEY, ScreenBusy.SETTLE, ScreenBusy.Rank.EVENT):
		part_name.show_part(_parts_unsaid[0])


# Said the way a piece hit off a rack is, with what it does.
func _name_blind_buy() -> void:
	var busy: ScreenBusy = _busy
	var flow: Flow = game.flow
	if _bought_unsaid.is_empty() or not flow.in_play() or busy.fighting() or busy.held_back():
		return
	var at_ball: PartName = part_name
	at_ball.show_bought(RackWords.of({"id": _bought_unsaid.pop_front()}), PartName.UNREAD_SECONDS)


func _trim_waiting_names() -> void:
	while not _parts_unsaid.is_empty() and _tools_unsaid.size() + _parts_unsaid.size() > NAMES_WAITING_MAX:
		_parts_unsaid.pop_front()


func _drop_waiting_names() -> void:
	_tools_unsaid.clear()
	_parts_unsaid.clear()
	_bought_unsaid.clear()


# A fitted tool's name asks for the card like any other and waits its turn. One taken down early asks again.
# A retry takes back a tool fitted since the stage began, and its name with it.
func _name_next_tool() -> void:
	_tools_unsaid.assign(_tools_unsaid.filter(func(id: String) -> bool: return FieldTools.fitted(game.run, id)))
	if _tools_unsaid.is_empty() or kit_confirming() or not game.flow.in_play():
		_busy.done(PART_KEY)
	elif _busy.may_show(PART_KEY, ScreenBusy.SETTLE, ScreenBusy.Rank.EVENT):
		part_name.show_part(_tools_unsaid[0])
		part_name.beside_tool = true


func _on_card_lost(key: String) -> void:
	match key:
		TEACH_KEY:
			if _busy.showing() != LAUNCH_KEY:
				first_steps.take_down()
		TOAST_KEY:
			_toast_row.visible = false
		LAUNCH_KEY:
			launch_card.wait(true)
		PART_KEY:
			part_name.clear()
		RADIO_KEY:
			_corner_chip.fold()
		GOAL_KEY:
			_goal_up = false
			_objective.set_objective("", "", Palette.SAND)
		PickupLines.SLOT:
			pickup_lines.clear()
		WhyCallout.SLOT:
			why_callout.clear()
		NOTE_KEY:
			_lore_left = 0.0
			_lore_panel.visible = false
			_lore_due = true
		_:
			if not _ach_entry.is_empty() and _ach_entry["key"] == key:
				_yield_card()


func _take_toast_slot() -> bool:
	if _busy == null:
		return true
	# A kit flying in stands where the job line stood, so it waits for no card.
	if _toast.has("kit"):
		_busy.done(TOAST_KEY)
		return true
	# A warning about something incoming takes the card: it is never held behind a story beat.
	if String(_toast.get("event", "")) != "":
		return _busy.claim(TOAST_KEY, ScreenBusy.Rank.BOSS)
	return _busy.claim(TOAST_KEY, ScreenBusy.Rank.FIND if _toast["priority"] >= 3 else ScreenBusy.Rank.EVENT)


func _toast_top() -> float:
	return ScreenRegions.rect("toasts", _screen_size()).position.y + 2.0


# What a guard wore is said on the ball the moment it clicks on, name and effect, as at a rack. In a boss's or a Warden's
# fight, or a mini-boss's, the name waits. Half of a hunted pair shows itself.
func _say_won(part_id: String) -> void:
	if Hunts.pair_of(part_id) != "":
		return
	var busy: ScreenBusy = _busy
	if busy != null and busy.named_fight():
		_name_part(part_id)
		return
	var label: PartName = part_name
	label.show_bought(RackWords.of({"id": part_id}), PartName.UNREAD_SECONDS)


func _name_part(part_id: String, blind_buy := false) -> void:
	var presentation = game.get("presentation")
	# A find's card says its name.
	if presentation != null and presentation.has_find_card(part_id):
		return
	if _busy == null:
		part_name.show_part(part_id)
		return
	if blind_buy:
		_bought_unsaid.append(part_id)
		return
	_parts_unsaid.append(part_id)
	_trim_waiting_names()


func _on_launched(_velocity: Vector3) -> void:
	var next: int = game.run.stage + 1
	var stages = game.ctx.stages
	if next <= stages.last_of(stages.world_of(game.run.stage)):
		_card_for_stage(next)


func _on_stage_entered(stage: int, retry: bool) -> void:
	if profile != null and profile.has_method("flush_pending"):
		profile.flush_pending()
	part_name.clear()
	_threat = 0
	_sync_called_shot_cue(false)
	_begin_engagement(false)
	_done.clear()
	_site = null
	first_words.begin(_quiet_start(stage), retry)
	_start_mark = null
	_goal_up = false
	_goal_wanted = false
	# The same goal as in the stay before is said again.
	if first_words.ruled():
		_objective.forget()
		_objective.set_objective("", "", Palette.SAND)
	if _busy != null:
		_busy.done(GOAL_KEY)
		_busy.only_speech = first_words.still()
		_busy.view_first = first_words.ruled()
	if retry:
		return
	if game.opening.waits("title"):
		_title_stage = stage
		return
	_title_for(stage)


func _on_turned(voice: String) -> void:
	if voice != "title":
		return
	var stage := _title_stage
	_title_stage = 0
	if game.run == null or stage != game.run.stage or not game.flow.in_stage():
		return
	_title_for(stage)


func _title_for(stage: int) -> void:
	# The rooms are drawn on entry, so the card can say more now than it did at launch.
	if launch_card.showing() and launch_card.title == game.ctx.stages.of(stage)["name"] and launch_card.line == _stage_line(stage):
		launch_card.extend()
	else:
		_card_for_stage(stage)


func _step_curse() -> void:
	var now: bool = game.run != null and game.run.cursed()
	# In a park its card comes after the name, unless a fight holds the name back, once nothing else is up.
	if now and not _cursed and _first_words_rule() \
			and (first_words.still() or first_words.name_due() or launch_card.visible or _busy.showing() != ""):
		return
	if now and not _cursed:
		launch_card.show_card("obj_beacon", StageModifier.CURSE.word, EventKinds.color("stage_entered"), StageModifier.CURSE.line)
		if game.player != null:
			StageModifier.announce(game.player.shown_position())
	_cursed = now


# A thing or a machine broken near the ball. What a machine breaks far off is not the player's.
func _smashed_at(at: Vector3) -> void:
	if at.distance_to(game.player.shown_position()) <= SMASH_NEAR_M:
		first_words.smash()


func _quiet_start(stage: int) -> Dictionary:
	return LockRows.quiet_start(String(game.ctx.stages.of(stage).get("map", "")))


# A Warden's fight has its own words.
func _first_words_rule() -> bool:
	return _busy != null and first_words.ruled() and game.flow.in_stage() and not game.flow.engaged()


# Gives a park's first words the card slot one after the other (first_words.gd says what is due).
func _step_first_words(delta: float) -> void:
	var ruled := _first_words_rule()
	if _busy != null:
		_busy.only_speech = ruled and first_words.still()
		_busy.view_first = ruled and (not first_words.view_over() or words_wait())
	if not ruled:
		return
	var busy: ScreenBusy = _busy
	first_words.fighting = busy.fighting()
	if not game.opening.waits("title"):
		first_words.step(delta)
	if _busy.showing() == "moss" or game.presentation.flourish.speaking():
		first_words.voice_given()
	var reading: bool = _objective.words != "" and _objective.saying()
	if _goal_up and not reading:
		_goal_up = false
		first_words.goal_given()
		_busy.done(GOAL_KEY)
	if game.opening.waits("title") or launch_card.visible or _busy.showing() != "":
		return
	if first_words.name_due():
		first_words.name_given()
		launch_card.show_card("obj_beacon", game.ctx.stages.of(game.run.stage).name, EventKinds.color("stage_entered"))
		launch_card.stamp_part(_start_mark)
		_start_mark = null
	elif first_words.note_due() and not reading and not _busy.named_fight():
		first_words.note_given()
		show_stage_note(game.run.stage)


# Whether the job line may show this now. What has just been done is no order and always may. The first goal is a card
# like any other until it has been read: it waits for the others, and they wait for it.
func _order_may_show(reading: Dictionary) -> bool:
	if not _first_words_rule():
		return true
	var done: bool = reading.get("done", "") != ""
	var words := "" if done else _order_name(reading)
	var first: bool = first_words.goal_left() and words != ""
	var free := not first or _goal_may_come()
	var may: bool = first_words.order(words if free else "", int(reading["step"])) and free
	_goal_wanted = first
	if first and may:
		_goal_up = _busy.claim(GOAL_KEY, ScreenBusy.Rank.LINE)
	elif _goal_up:
		_goal_up = false
		_busy.done(GOAL_KEY)
	return may or done


# What to do is being read off the line now.
func order_up() -> bool:
	return _objective != null and _objective.words != "" and _objective.saying() and _objective.is_visible_in_tree()


# In a named fight a new order waits until whoever speaks has done. One that is up already stands, and the talk waits
# for it (moss_bubble.gd _has_room): there is one thing to read. That a job is done is news for a moment only, and never waits.
func foe_talks_over(words: String, done := false) -> bool:
	var busy: ScreenBusy = _busy
	return not done and busy != null and busy.named_fight() and busy.showing() == "moss" and words != _objective.words


# A job's line counts while the ball is at it. Each new number in it is the same order, and the line stands.
static func _order_name(reading: Dictionary) -> String:
	return String(reading["job"]) if reading.get("job", "") != "" and reading["words"] != "" else String(reading["words"])


# Whether a line that is no danger call may begin now, as far as a park's first words go.
func voice_free() -> bool:
	return not _first_words_rule() or first_words.voice_free() and not words_wait()


# The park's name, its first goal or the foreman's note is due and wants the screen. The crew's greeting has no end of its own for a ball
# that lies still, so once read it makes room for them.
func words_wait() -> bool:
	var goal_waits: bool = _goal_wanted and not _goal_up and first_words.goal_due() and not _fight_holds_goal()
	return _first_words_rule() and (goal_waits or first_words.name_due() or first_words.note_due() and not _busy.named_fight())


# Like the big cards, the goal and the note wait for a named fight. Ordinary machines about the ball hold neither.
func _fight_holds_goal() -> bool:
	return _busy.named_fight() and not first_words.goal_overdue()


func _goal_may_come() -> bool:
	return _busy.holds(GOAL_KEY) or first_words.goal_due() and not launch_card.visible and _busy.showing() == "" \
		and not _fight_holds_goal() and _busy.open_to(GOAL_KEY, ScreenBusy.Rank.LINE)


# The foreman's note for a stage, by itself.
func show_stage_note(stage: int) -> void:
	launch_card.show_line(EventKinds.color("stage_entered"), _stage_line(stage))
	if not StageModifier.for_stage(game.run, game.ctx.terrain, stage).is_empty():
		StageModifier.announce(game.player.shown_position())


# The park the ball is in may have its job done already: a fight begun or a job finished before Continue.
func _job_open(stage: int) -> bool:
	var gate = game.flow.gate
	return gate == null or stage != game.run.stage or not gate.job_remaining().is_empty()


func _card_for_stage(stage: int) -> void:
	if not _quiet_start(stage).is_empty():
		return
	var modifier := StageModifier.for_stage(game.run, game.ctx.terrain, stage)
	launch_card.show_stage(game.ctx.stages, stage, EventKinds.color("stage_entered"), _stage_line(stage))
	if not modifier.is_empty() and game.player != null:
		StageModifier.announce(game.player.shown_position())


func _stage_line(stage: int) -> String:
	return StageModifier.card_line(game.run, game.ctx.terrain, stage, game.ctx.profile, ScrapbookStore.new(game.storage_dir).summaries(), _job_open(stage))


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _screen_size() -> Vector2:
	return get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1600.0, 900.0)


func _on_mended(at: Vector3) -> void:
	var from = _project_to_screen(at) if at.is_finite() else null
	_health.gift(Vector2.INF if from == null else (from as Vector2).clamp(Vector2.ZERO, _screen_size()))


func _project_to_screen(at: Vector3) -> Variant:
	var cam: Camera3D = game.camera.cam
	if cam.is_position_behind(at):
		return null
	return cam.unproject_position(at)


func layout(size: Vector2) -> void:
	_laid_out = size
	if damage_numbers != null:
		damage_numbers.size = size
	layout_runs += 1
	var top := ScreenRegions.rect("top", size)
	var toasts := ScreenRegions.rect("toasts", size)
	var bottom := ScreenRegions.rect("bottom", size)

	if _heading != null:
		_seat_heading(size)
	if _plate != null:
		var plate_size := _plate_size()
		_plate.size = plate_size
		_plate.position = Vector2((size.x - plate_size.x) * 0.5, top.position.y + PLATE_TOP)
		if _heading != null and _plate.visible:
			_heading.position.y = _plate.position.y + plate_size.y + PLATE_GAP
			# Beside the plate, not under it: the raised weak point is seen below the phase marks.
			var beside: float = _plate.position.x - _heading.size.x - PLATE_GAP * 2.0
			if _plate == boss_plate and _objective.visible and beside >= MARGIN:
				_heading.position = Vector2(beside, _plate.position.y + (BossPlate.SIZE.y - _heading.size.y) * 0.5)
	if part_name != null:
		part_name.position = Vector2.ZERO
		part_name.size = size
		var ring := AimReticle.meter_radius() + AimReticle.METER_WIDTH
		part_name.avoid = Rect2(size * 0.5 - Vector2.ONE * ring, Vector2.ONE * ring * 2.0)
		if danger_mark != null:
			danger_mark.position = Vector2.ZERO
			danger_mark.size = size
	if _status != null:
		_status.position = Vector2(MARGIN, top.position.y + 12.0)

	if _toasts != null:
		var toast_width := minf(TOAST_WIDTH, size.x - 2.0 * MARGIN)
		_toasts.position = Vector2((size.x - toast_width) * 0.5, toasts.position.y + 2.0)
		_toasts.custom_minimum_size = Vector2(toast_width, 0.0)
		_toasts.size = Vector2(toast_width, 0.0)

	if ability_bar != null:
		var bar_size: Vector2 = ability_bar.bar_size(maxi(ability_bar.slots.size(), AbilityBar.NUMBERED + 2))
		var bar_y := bottom.position.y + (bottom.size.y - bar_size.y) * 0.5
		var beside := MARGIN + BallGauge.EXTENT + float(UiTokens.GAP_L)
		ability_bar.position = Vector2(beside, maxf(minf(bar_y, size.y - MARGIN - bar_size.y), bottom.position.y))
		var slot_mid := bar_y + AbilityBar.SLOT * 0.5
		if _health != null and _companion != null and _cogs != null:
			_health.position = Vector2(MARGIN, size.y - MARGIN - _health.size.y)
			var column: float = _health.position.x + _health.size.x + UiTokens.GAP_S
			# It stands on the pipe the tools hang from.
			_cogs.position = Vector2(column, size.y - DashLook.PIPE_UP - DashLook.PIPE * 0.15 - _cogs.size.y)
			_companion.position = Vector2(column, _cogs.position.y - _companion.size.y - UiTokens.GAP_XS)
		if chain_counter != null:
			chain_counter.position = Vector2(ability_bar.position.x + bar_size.x + BOTTOM_GAP, slot_mid - chain_counter.size.y * 0.5)
	if pickup_lines != null:
		pickup_lines.layout(size, PanelFx.POP_ROWS)
		# Over the gauge and the purse, not across them.
		for piece in [_health, _cogs, _companion]:
			if piece != null and piece.visible:
				pickup_lines.position.y = minf(pickup_lines.position.y, piece.position.y - pickup_lines.size.y)
	if nixie_rail != null:
		nixie_rail.place(Vector2(size.x - MARGIN, bottom.end.y - NixieRail.FLOOR))
		if consumable_slot != null:
			var cons_right: float = (nixie_rail.piece_rect().position.x - BOTTOM_GAP) if nixie_rail.showing() else (size.x - MARGIN)
			consumable_slot.place(Vector2(cons_right, bottom.end.y - NixieRail.FLOOR))
			# It keeps its place when the card goes away under it.
			carried_note.place(cons_right - ConsumableSlot.SLOT_SIZE.x - float(UiTokens.GAP_S),
				bottom.end.y - NixieRail.FLOOR - ConsumableSlot.SLOT_SIZE.y + ConsumableSlot.BOX_H * 0.5)
	_laid_pieces = _piece_sizes()


# In the middle of the top.
func _seat_heading(size: Vector2) -> void:
	_heading.reset_size()
	_heading.position = Vector2((size.x - _heading.size.x) * 0.5, ScreenRegions.rect("top", size).position.y + 12.0)


func _piece_sizes_match() -> bool:
	if not _hud_setup:
		return true
	if _laid_pieces.size() != 10:
		return false
	return _laid_pieces[0] == _heading.get_combined_minimum_size() \
		and _laid_pieces[1] == _health.size \
		and int(_laid_pieces[2]) == maxi(ability_bar.slots.size(), AbilityBar.NUMBERED + 2) \
		and _laid_pieces[3] == _plate_size() \
		and _laid_pieces[4] == _cogs.size \
		and bool(_laid_pieces[5]) == _companion.visible \
		and bool(_laid_pieces[6]) == consumable_slot.showing() \
		and float(_laid_pieces[7]) == consumable_slot.piece_rect().size.x \
		and bool(_laid_pieces[8]) == nixie_rail.showing() \
		and float(_laid_pieces[9]) == nixie_rail.piece_rect().size.x


func _piece_sizes() -> Array:
	if _heading == null or _health == null or ability_bar == null or _cogs == null or _companion == null or consumable_slot == null or nixie_rail == null:
		return []
	return [_heading.get_combined_minimum_size(), _health.size, maxi(ability_bar.slots.size(), AbilityBar.NUMBERED + 2), _plate_size(),
		_cogs.size, _companion.visible, consumable_slot.showing(), consumable_slot.piece_rect().size.x, nixie_rail.showing(), nixie_rail.piece_rect().size.x]


func mount_plate(plate: Control) -> void:
	if plate != _plate:
		unmount_plate()
		_plate = plate
		if plate.get_parent() != null:
			plate.get_parent().remove_child(plate)
		add_child(plate)
	_plate_floor = plate.size
	layout(_screen_size())


func unmount_plate() -> void:
	if _plate == null:
		return
	remove_child(_plate)
	_plate = null
	_plate_floor = Vector2.ZERO
	layout(_screen_size())


func _plate_size() -> Vector2:
	return _plate.get_combined_minimum_size().max(_plate.custom_minimum_size).max(_plate_floor) if _plate != null else Vector2.ZERO


# The panels along the edge, in screen pixels, for marks drawn on another layer.
func piece_rects() -> Dictionary:
	return {
		"top": [_rect_of(_heading)] + ([_rect_of(_plate)] if _plate != null else []),
		"toasts": [_rect_of(_toasts)],
		"bottom": [_rect_of(ability_bar), _rect_of(_health), _rect_of(_cogs), _rect_of(chain_counter)]
			+ ([_rect_of(_companion)] if _companion.visible else [])
			+ ([nixie_rail.piece_rect()] if nixie_rail.showing() else [])
			+ ([consumable_slot.piece_rect()] if consumable_slot.showing() else []),
	}


func buff_rows() -> Array:
	var ctx = game.get("ctx")
	var buffs = ctx.get("buffs") if ctx != null else null
	if buffs == null or not buffs.has_method("active_rows"):
		return []
	var rows: Array = buffs.active_rows(NixieRail.MAX_TUBES).duplicate()
	if buffs.has_method("short_flashes"):
		var seen := {}
		for r in rows:
			if r is Dictionary:
				seen[String(r.get("id", ""))] = true
		for f in buffs.short_flashes():
			if rows.size() >= NixieRail.MAX_TUBES:
				break
			if not (f is Dictionary):
				continue
			var fid := String(f.get("id", ""))
			if fid != "" and not seen.has(fid):
				seen[fid] = true
				var entry := (f as Dictionary).duplicate()
				entry["short_flash"] = true
				if not entry.has("rail_min_s"):
					entry["rail_min_s"] = 0.25
				rows.append(entry)
	if rows.size() < NixieRail.MAX_TUBES:
		var build = game.get("build")
		var rig = build.get("field_rig") if build != null else null
		if rig != null:
			var armed: Dictionary = rig.armed_buff_row()
			if not armed.is_empty():
				rows.append(armed)
	return rows


func wallet_cogs() -> int:
	return _cogs.amount


static func row_color(id: String) -> Color:
	if id == "charge_beacon":
		return EventKinds.state_color("beacon_open")
	if id == "break_yard_crew":
		return Palette.SLATE_INK
	return EventKinds.color(ROW_COLOR[id])


func _step_companion(playing: bool) -> void:
	var doc: Dictionary = game.run.companion
	if doc.is_empty() and _companion_state == "none":
		_companion.visible = false
		return
	var state := _companion_state
	if doc != _companion_doc:
		_companion_doc = doc.duplicate(true)
		state = companion_state_of(doc)
	if state != _companion_state:
		if state != "none" and _companion_state != "none":
			var kind := "companion_" + state
			_companion_cues.append(kind)
			var audio = game.audio()
			if audio != null and audio.has_method("play"):
				audio.play(kind, 0.0, 1.0, "UI")
		_companion_state = state
		if state != "none":
			var row: Dictionary = EventKinds.UI_ROWS["companion_" + state]
			_companion.texture = Icons.shape(String(row["shape"]))
			_companion.modulate = row["color"]
	_companion.visible = playing and state != "none"


static func _rect_of(control: Control) -> Rect2:
	var s := control.get_combined_minimum_size()
	return Rect2(control.position, Vector2(maxf(s.x, control.size.x), maxf(s.y, control.size.y)))


func hull_shown() -> float:
	return _health.fraction


func hull_cap_shown() -> float:
	return _health.cap


func _ball_readouts() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for rect in prompt_rects.values():
		out.append(rect)
	out.append_array(first_steps.word_rects())
	var ball := ball_rect()
	if not ball.has_area():
		return out
	out.append(ball)
	for rect in [part_name.rect(), rack_name.rect(), danger_mark.rect(), hurt_mark.rect()]:
		if rect.has_area():
			out.append(rect)
	return out


func keep_clear_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [reticle.rect(), ball_rect()]
	out.append_array(edge_markers.drawn_rects())
	for rect in prompt_rects.values():
		out.append(rect)
	out.append(part_name.rect())
	out.append(rack_name.rect())
	out.append(danger_mark.rect())
	out.append(hurt_mark.rect())
	out.append(way_picture.rect())
	out.append(miss_sign.rect())
	out.append(open_core_rect())
	return out


func _step_way_picture(delta: float) -> void:
	way_picture.size = _screen_size()
	var warden = game.flow.warden if _engaged and is_instance_valid(game.flow.warden) else null
	way_picture.step(delta, warden, game.camera.cam, ball_rect(), _beside_the_fight)
	# The sign of its drum has to be there with it, or the picture says nothing about this machine.
	edge_markers.point_out = way_picture.shown()
	miss_sign.size = way_picture.size
	var cam: Camera3D = game.camera.cam
	var machine := WayPicture.machine_box(warden, cam) if warden != null and cam != null else Rect2()
	miss_sign.step(delta, warden, machine.intersection(Rect2(Vector2.ZERO, way_picture.size)), ball_rect(), _beside_the_miss,
		func(box: Rect2) -> bool: return way_picture.on_warning(box, cam))


func _beside_the_miss() -> Array[Rect2]:
	var out := _beside_the_fight()
	out.append(way_picture.rect())
	return out


func _beside_the_fight() -> Array[Rect2]:
	var out: Array[Rect2] = card_rects()
	out.append_array(edge_markers.drawn_rects())
	out.append_array(edge_markers.here_rooms())
	out.append_array(_ball_readouts())
	if boss_plate != null and boss_plate.is_visible_in_tree():
		out.append(boss_plate.get_global_rect())
	return out


# While a boss's core is open the middle third is for aiming: numbers go beside it and words stay out.
func open_core_rect() -> Rect2:
	if game == null or game.flow == null:
		return Rect2()
	var warden = game.flow.warden
	var boss = game.ctx.boss
	var open: bool = is_instance_valid(warden) and warden.has_method("weak_points") and not warden.weak_points().is_empty()
	open = open or is_instance_valid(boss) and boss.has_method("weak_open") and not boss.weak_open().is_empty()
	# A last boss with its guard broken lists no weak point, but the job line says smash.
	var hull = _brindle_hull()
	open = open or hull != null and hull.has_method("staggered") and hull.staggered()
	var size := _screen_size()
	return Rect2(size.x / 3.0, 0.0, size.x / 3.0, size.y) if open else Rect2()


# The job line and every card the HUD has up.
func card_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [objective_rect()]
	for control in [_toast_plate, _ach_panel, _lore_panel, _corner_chip, launch_card]:
		if control != null and control.is_visible_in_tree():
			out.append(control.get_global_rect())
	if pickup_lines.showing():
		out.append(pickup_lines.rect())
	if part_name.visible:
		out.append(part_name.rect())
	for piece in why_callout.callouts():
		out.append(piece.get_global_rect())
	return out.filter(func(rect: Rect2): return rect.has_area())


# True while the ball or the thing to hit (a tag, the Warden, a weak point) is behind a plate. One
# that is already waiting asks for room to spare, so it does not blink at the edge.
func plate_in_the_way(plates: Array, waiting: bool) -> bool:
	var play: Array[Rect2] = [ball_rect()]
	play.append_array(edge_markers.tag_rects())
	var warden = game.flow.warden
	var cam: Camera3D = game.camera.cam
	if cam != null and is_instance_valid(warden) and warden.has_method("weak_points"):
		for at in [warden.global_position] + warden.weak_points().map(func(point): return point["at"]):
			if not cam.is_position_behind(at):
				play.append(Rect2(cam.unproject_position(at), Vector2.ONE))
	var room := BALL_SIGN_RELEASE if waiting else 0.0
	return plates.any(func(plate): return play.any(func(thing): return thing.has_area() and plate.grow(room).intersects(thing)))


func _place_boss_spot(delta: float) -> void:
	if game == null or game.flow == null or not game.flow.in_play():
		return
	if boss_plate != null:
		boss_spot.step(delta, boss_plate.body(), game.camera.cam, boss_plate.guard(), boss_plate.open_left(), ball_rect(), game.player.shown_position(), _guard_waits)
	else:
		boss_spot.step(delta, null, null, 0.0, 0.0)


# Where the ball is drawn, in screen pixels; empty when it is behind the camera.
func ball_rect() -> Rect2:
	return ScreenRegions.ball_box(game.camera.cam, game.player.shown_position())


func objective_rect() -> Rect2:
	return _objective.get_global_rect() if _objective.is_visible_in_tree() else Rect2()


func objective_reading() -> Dictionary:
	var flow = game.flow
	var warden = flow.warden if is_instance_valid(flow.warden) else null
	var distance: float = game.player.shown_position().distance_to(warden.global_position) if warden != null else INF
	var gate = flow.gate
	var activities = game.world.activities if game.world != null else null
	var site = _site if is_instance_valid(_site) and not _site.done and not _site.failed else null
	# By the Warden only a race already running keeps its line. Nor does a place by the Warden take it from afar.
	if site != null and not site.surge_live and (edge_markers.near_warden() or edge_markers.lies_by_warden(site.global_position)):
		site = null
	if site != null and game.world.park_lead != null and not game.world.park_lead.may_speak(site):
		site = null
	var lead: Dictionary = game.world.park_lead.leading() if game.world != null and game.world.park_lead != null else {}
	var lamp := String(lead.get("key", ""))
	# Nor does a place whose crew only woke as the ball rolled by: the lamp does not go there either.
	@warning_ignore("unsafe_method_access")
	if site != null and site != lead.get("site") and not activities.is_begun(site):
		site = null
	# One that a shift woke early is up, but there is nothing to break before the ball is as near as in any other shift.
	var fighting: bool = _engaged and not flow.woke_early()
	@warning_ignore("unsafe_method_access")
	var arches: bool = flow.has_method("choice_points") and not flow.choice_points().is_empty()
	var reading := {
		"state": flow.state_name(),
		"sealed": flow.sealed,
		"asleep": game.world != null and game.world.warden_asleep(),
		"engaged": fighting,
		"fight": warden.fight() if warden != null and warden.has_method("fight") else "plating",
		# A fight with words of its own opens the core with its machine, and the machine takes the piece.
		"staggered": warden != null and warden.has_method("staggered") and warden.staggered() and not warden.get("guard_words"),
		"struggling": _struggle.struggling and not (warden != null and warden.get("guard_words")),
		"distance": distance,
		"card": launch_card.showing(),
		"choice": arches,
		"site_at_hand": site != null,
		"lead": not lead.is_empty(),
		"yard_locked": gate != null and gate.lock_active(),
	}
	var driver = warden.get("mount_driver") if warden != null else null
	if driver != null and driver.has_method("plate_reading"):
		reading.merge(driver.plate_reading(warden), true)
	var asked: Array = []
	if driver != null and driver.has_method("plate_targets"):
		asked.append_array(driver.plate_targets(warden))
	var boss = game.ctx.boss
	if is_instance_valid(boss) and boss.has_method("plate_reading"):
		reading.merge(boss.plate_reading(), true)
		asked.append_array(boss.plate_targets())
	var id := Objectives.choose(reading)
	# A fight that sends the ball from place to place asks for nothing while there is no such place.
	if id == "break_guard" and warden != null and warden.has_method("where_now"):
		var to = warden.where_now()
		if to is Vector3 and not to.is_finite():
			id = ""
	if id in ["", Objectives.IN_TUBE]:
		return {"id": id, "lamp": lamp, "icon": "", "words": "", "color": Palette.SAND, "progress": -1.0, "distance": -1, "step": 0}
	var words := Objectives.words(id)
	if id == "break_guard" and warden != null and warden.get("guard_words"):
		words = warden.guard_words
	if id == "hold_line" and flow.riding_exit():
		words = flow.objective_text()
	var icon := Objectives.glyph(id)
	var color := row_color(id)
	# In a fight the lamp and the mark on the machine say it. Words come only for one who is stuck.
	var shown: bool = KeyGlyphs.fight_live(flow) and not flow.woke_early() and not _stuck.saying
	var job_key := ""
	if id in ["park_first", "find_activity"]:
		var kind := String(lead.kind if id == "park_first" else site.id)
		@warning_ignore("unsafe_method_access")
		var another: bool = Objectives.OTHER_WORDS.has(kind) and game.world.stands_open(kind)
		words = Objectives.lead_words(kind, another) if id == "park_first" else Objectives.activity_words(kind, activities.called(kind), another)
		# What is written nowhere in the world: a stake, a count, a surge's state.
		var at_it: bool = site != null and (id == "find_activity" or site == lead.site)
		job_key = "%s:%d" % [site.id, site.get_instance_id()] if at_it else ""
		# A relay keeps what it has while the ball is away, and its line goes on saying so.
		var said: String = "" if not at_it else site.relay.status() if site.relay != null and site.started else site.view.status() if site.view != null else ""
		if said != "":
			words = said
	elif id in OPEN_ROWS and reading.get("open", false):
		icon = Objectives.COCKPIT_GLYPH
	elif id == "break_brindle":
		var boss_row: Dictionary = flow.boss_row(game.ctx.stages.world_of(game.run.stage))
		if boss_row.has("obj_closed"):
			var boss_body = _brindle_hull()
			var boss_open: bool = is_instance_valid(boss_body) and boss_body.has_method("staggered") and boss_body.staggered()
			words = String(boss_row["obj_open"]) if boss_open else String(boss_row["obj_closed"])
			if game.ctx.boss != null and game.ctx.boss.has_method("goal_words"):
				words = game.ctx.boss.goal_words()
			icon = "cat_damage" if boss_open else "obj_warden"
			color = EventKinds.state_color("open") if boss_open else Palette.ANCIENT
	return {"id": id, "lamp": lamp, "icon": icon, "words": "" if shown else words, "job": job_key, "color": color,
		"progress": gate.yard_fraction() if id == "break_yard_crew" and not _engaged \
			else game.beacon.fraction() if id in RING_ROWS else -1.0,
		"distance": int(distance) if id == "find_warden" and distance < INF else -1,
		# The line for a stuck player is read whole.
		"step": -1 if _stuck.saying else Objectives.live_step(id, String(asked[0]["what"]) if not asked.is_empty() else "")}


# The panels a mark at the edge makes way for.
func _signs_up() -> Array[Rect2]:
	var signs: Array[Rect2] = []
	for panel in corner_rects():
		signs.append(panel.rect)
	if not edge_markers.gate_points.is_empty():
		signs.append_array(game.build.gates.keep_clear_rects())
	var flourish = game.presentation.flourish if game.presentation != null else null
	if flourish != null and flourish.playing:
		signs.append_array(flourish.keep_clear_rects())
	if way_picture.shown():
		signs.append(way_picture.rect())
	if miss_sign.shown():
		signs.append(miss_sign.rect())
	var crew = game.get_node_or_null("Workshop")
	if crew != null:
		signs.append_array(crew.bubble.card_rects())
	return signs


# The line for the arches a won fight offers, as after a Warden. It is empty until they stand.
func _say_choice() -> void:
	var goal := objective_reading()
	@warning_ignore("unsafe_method_access")
	_objective.set_objective(goal["icon"], goal["words"], goal["color"], goal["progress"], goal["distance"], "", goal["step"])
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	_objective.stays = edge_markers.arch_unseen()
	# The boss's plate is down, so its place beside the plate is not the line's any more.
	_seat_heading(_screen_size())


func plate_shown(reading := {}) -> Dictionary:
	if reading.is_empty():
		reading = objective_reading()
	if not _done.showing() or reading["id"] == "":
		return reading
	return {"id": reading["id"], "icon": "", "words": _done.words, "color": EventKinds.color("activity_done") if _done.won else toast_color(Palette.RUST),
		"progress": -1.0, "distance": -1, "step": 0, "done": "won" if _done.won else "lost"}


func place_prompts(size: Vector2, playing: bool) -> void:
	var previous := prompt_rects.keys()
	var speed: float = game.player.planar_velocity().length()
	_fast = speed > (FAST_PROMPT_RELEASE_MPS if _fast else FAST_PROMPT_MPS)
	var ahead := Rect2(size.x / 3.0, 0.0, size.x / 3.0, size.y)
	var owner = game.ctx.get("screen_busy")
	var settling: bool = owner != null and owner.settling()
	prompt_rects.clear()
	var cam: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	var near: Array = []
	var fight := boss_bar_up()
	for prompt in get_tree().get_nodes_in_group(ScreenRegions.PROMPT_GROUP):
		if prompt.owner_placed or (_engaged and prompt is WorldPrompt and prompt.route_preview):
			continue
		if not playing or prompt.is_empty() or fight and prompt is WorldPrompt and prompt.sells():
			continue
		var at: Vector3 = prompt.anchor_point()
		if at == Vector3.INF or cam.is_position_behind(at):
			continue
		var d := ball.distance_to(at)
		if d <= prompt.reach + (1.5 if prompt.visible else 0.0):
			near.append([d, prompt, at])
	if near.size() > 1:
		near.sort_custom(func(a, b): return a[0] < b[0])
	var taken: Array[Rect2] = []
	var pickups: Rect2 = pickup_lines.rect()
	if pickups.has_area():
		taken.append(pickups)
	var ball_box := ball_rect()
	# A ball filling the frame is a camera moment, not a spot to route signs around.
	if ball_box.size.x >= size.x * 0.3:
		ball_box = Rect2()
	var band_placed := 0
	var brief_offers: bool = kit_confirming() or first_steps.drive_leads()
	_held_key_prompt_left = maxf(0.0, _held_key_prompt_left - (get_process_delta_time() if is_inside_tree() else 0.0))
	var key_prompt_shown := false
	var chosen_key_prompt: Label = null
	for entry in near:
		var candidate: Label = entry[1]
		if candidate is WorldPrompt and candidate.keycap != "":
			if is_instance_valid(_held_key_prompt) and candidate == _held_key_prompt and _held_key_prompt_left > 0.0:
				chosen_key_prompt = candidate
				break
			if chosen_key_prompt == null:
				chosen_key_prompt = candidate
	if chosen_key_prompt != null and chosen_key_prompt != _held_key_prompt:
		_held_key_prompt = chosen_key_prompt
		_held_key_prompt_left = PROMPT_HOLD_S
	elif chosen_key_prompt == null and _held_key_prompt_left <= 0.0:
		_held_key_prompt = null
	for entry in near:
		if band_placed >= ScreenRegions.MAX_PROMPTS:
			break
		var prompt: Label = entry[1]
		var is_key_prompt: bool = prompt is WorldPrompt and prompt.keycap != ""
		if is_key_prompt:
			if key_prompt_shown or prompt != chosen_key_prompt or key_glyphs.calls_first():
				continue
		prompt.near = entry[0] <= prompt.detail_range + (1.5 if prompt.near and prompt.visible else 0.0)
		if prompt is WorldPrompt and not prompt.limit_offer(brief_offers):
			continue
		var screen_at := cam.unproject_position(entry[2])
		var blocked := taken
		# A price is read on the way in, so it steps beside the ball and out from under a card.
		if prompt is WorldPrompt and prompt.sells():
			blocked = taken.duplicate()
			blocked.append_array(ScreenCards.rects(get_tree()))
			if ball_box.has_area():
				# One already beside the ball waits for more room before it steps back.
				var keep_off := ball_box.grow(BALL_SIGN_RELEASE if prompt.get_meta(OFF_BALL, false) else 0.0)
				prompt.set_meta(OFF_BALL, _wanted(prompt, screen_at, size).intersects(keep_off))
				blocked.append(keep_off)
		var spot := prompt_spot(prompt, screen_at, size, blocked)
		# Thrown or just hit, no new sign comes up; at speed none stands where the ball is heading.
		if spot.size == Vector2.ZERO or settling and prompt not in previous or _fast and spot.intersects(ahead) \
				or prompt is WorldPrompt and prompt.says_nothing():
			continue
		prompt.position = spot.position
		prompt.size = spot.size
		prompt.visible = true
		band_placed += 1
		if is_key_prompt:
			key_prompt_shown = true
		taken.append(spot)
		prompt_rects[prompt] = spot
	for prompt in previous:
		if is_instance_valid(prompt) and not prompt.owner_placed and not prompt_rects.has(prompt):
			prompt.hide()


func key_sign_up() -> bool:
	return prompt_rects.keys().any(func(prompt): return is_instance_valid(prompt) and prompt is WorldPrompt and prompt.keycap != "")


static func prompt_spot(prompt, at: Vector2, size: Vector2, taken: Array[Rect2]) -> Rect2:
	var room := ScreenRegions.rect("prompts", size)
	var spot := free_spot(_wanted(prompt, at, size), taken, room)
	if spot.size == Vector2.ZERO and prompt.near:
		prompt.near = false
		spot = free_spot(_wanted(prompt, at, size), taken, room)
	return spot


static func _wanted(prompt, at: Vector2, size: Vector2) -> Rect2:
	var extent: Vector2 = prompt.shown_extent()
	return Rect2(ScreenRegions.clamp_prompt(at, extent, size), extent)


static func free_spot(want: Rect2, placed: Array[Rect2], band: Rect2) -> Rect2:
	var gap := ScreenRegions.PROMPT_GAP
	var rows: Array[float] = [want.position.y]
	var xs: Array[float] = [want.position.x]
	for other in placed:
		xs.append(other.end.x + gap)
		xs.append(other.position.x - gap - want.size.x)
		rows.append(other.end.y + gap)
	var best := Rect2()
	var best_cost := INF
	for y in rows:
		for x in xs:
			var spot := Rect2(Vector2(x, y), want.size)
			if not band.grow(0.5).encloses(spot) or placed.any(func(r): return r.grow(gap - 0.01).intersects(spot)):
				continue
			var cost: float = absf(x - want.position.x) + 4.0 * absf(y - want.position.y)
			if cost < best_cost:
				best_cost = cost
				best = spot
	return best


var _hud_poll_tick := 0
var _hud_last_state := ""
var _hud_last_arena := false
var _hud_last_cogs := -1
var _hud_last_armor_share := -1.0
var _hud_read_accum := 0.0
var _hud_mid_accum := 0.0
var _hud_slow_accum := 0.0
var _hud_phys_tick := 0
var _hud_done_words := ""
var _hud_last_playing := -1
var _hud_last_quiet := false
var _hud_last_kit := false
var _hud_last_lead := false


const HUD_FAST_WAIT_S := 0.028
const HUD_MAX_WAIT_S := 0.055

var _hud_last_pframe := -1
var _hud_fast_accum := 0.0


# In every picture: the red wedge runs up to the ball as the blow lands, and a held one jumps.
func _step_danger(playing: bool) -> void:
	danger_mark.show_run(game.combat.near_miss.standing_in() if playing else -1.0)
	if playing:
		danger_mark.aim(game.camera.cam, game.player.shown_position(), game.combat.near_miss.escape(), game.player.planar_velocity())
	else:
		danger_mark.aim(null, Vector3.ZERO, {})
	danger_mark.visible = danger_mark.shown() and not stop_ring.shown()


func _process(delta: float) -> void:
	if game == null:
		return
	if not _hud_setup:
		_step_toast(delta)
		return
	var pf := Engine.get_physics_frames()
	var phys_ticks := pf - _hud_last_pframe if _hud_last_pframe >= 0 else 1
	var ran_phys := phys_ticks != 0
	if ran_phys and _warden_claim() != _plate_claim:
		_seat_boss_plate()
	if _passed_rogue != null and not _done.showing():
		_passed_rogue = null
		_seat_boss_plate()
	_hud_last_pframe = pf
	# The same number of machines from which the crowd keeps its calmer pace.
	var about: int = game.combat.spatial_hash.size() if game.combat != null else 0
	var horde_on := about > CrowdPace.FROM
	var flow = game.flow
	var playing: bool = flow != null and flow.in_play()
	var field = game.world.strike_field() if playing else null
	_strike_ring.follow(game.camera, game.player, field)
	_step_ride()
	if playing:
		_step_bar(delta)
	_step_danger(playing)
	_hud_mid_accum += delta
	_hud_slow_accum += delta
	var step_dt := delta
	if horde_on and playing and _hud_poll_tick > 0 and delta > 0.0:
		_hud_fast_accum += delta
		# Short of a horde every other picture or third still brings them along.
		var max_wait := HUD_FAST_WAIT_S if about <= CrowdPace.HORDE_FROM else 0.095 if (phys_ticks >= 2 and AudioServer.get_driver_name() != "Dummy") else HUD_MAX_WAIT_S
		if _hud_fast_accum < max_wait and (ran_phys or _hud_fast_accum < HUD_FAST_WAIT_S):
			return
		step_dt = _hud_fast_accum
		_hud_fast_accum = 0.0
	else:
		_hud_fast_accum = 0.0
	var size := _screen_size()
	if size != _laid_out:
		_hud_poll_tick = 0
		layout(size)
	var flow_state: String = flow.state_name() if playing else ""
	var flow_arena: bool = flow.in_arena
	var state_changed := flow_state != _hud_last_state or flow_arena != _hud_last_arena
	# With few about all that moves moves in every picture. The words and the tools are read as often as in a crowd.
	_hud_read_accum += step_dt / maxf(Engine.time_scale, 0.01)
	var hud_read := not playing or horde_on or delta <= 0.0 or _hud_poll_tick == 0 or state_changed or _hud_read_accum >= HUD_FAST_WAIT_S
	if hud_read:
		_hud_read_accum = 0.0
	_step_toast(step_dt)
	damage_numbers.step(step_dt)
	if reticle != null:
		reticle.horde_active = horde_on
	var mid_delta := _hud_mid_accum
	var hud_mid := not horde_on or _hud_poll_tick == 0 or mid_delta >= (0.088 if flow_arena else 0.104)
	if hud_mid:
		_hud_mid_accum = 0.0
		pickup_lines.step(mid_delta)
		if playing and not holding_dialogue():
			_step_lore(mid_delta)
			_step_ach(mid_delta)
		_step_curse()
		if hud_read:
			_sync_glyphs()

	if hud_mid or not playing:
		_sync_called_shot_cue(playing)
		place_prompts(size, playing and not (_busy != null and _busy.signs_wait()))
	# The gates a won fight offers still wait: the marks that find them stand, the rest of play stays down.
	var choosing: bool = not playing and flow != null and flow.has_method("choice_open") and flow.choice_open()
	@warning_ignore("unsafe_method_access")
	var way_on: bool = not playing and flow != null and edge_markers.won_goal()
	var playing_int := (1 if playing else 0) + (2 if choosing else 0) + (4 if way_on else 0)
	var confirming := kit_confirming()
	var lead: bool = first_steps.drive_leads()
	# At a fresh drop the stage name holds the kit toast offscreen. Show
	# Drive as soon as the player can steer, then defer to the visible kit.
	_drive_prompts(playing, confirming, lead)
	if confirming != _hud_last_kit or playing_int != _hud_last_playing or lead != _hud_last_lead:
		_hud_last_lead = lead
		_hud_last_kit = confirming
		_sync_objective()
		_ach_panel.visible = not _quiet and not confirming and not _ach_entry.is_empty()
		_lore_panel.visible = not _quiet and not confirming and _lore_left > 0.0
	if playing_int != _hud_last_playing:
		_hud_last_playing = playing_int
		for piece in _play_pieces:
			var shown: bool = playing or way_on and piece == edge_markers or choosing and piece == _heading
			if piece.visible != shown:
				piece.visible = shown
		if _plate != null and _plate.visible != playing:
			_plate.visible = playing
			layout(size)
	var want_part_vis: bool = playing and (part_name.bought or not confirming) and part_name.left > 0.0
	if part_name.visible != want_part_vis:
		part_name.visible = want_part_vis
	if _quiet and not _hud_last_quiet:
		_hud_last_quiet = true
		for piece in _quiet_pieces:
			if piece.visible:
				piece.visible = false
	elif not _quiet:
		_hud_last_quiet = false
	way_picture.visible = playing
	miss_sign.visible = playing
	if playing:
		_step_way_picture(step_dt)
	if hud_mid or not playing:
		_step_companion(playing)
	if not playing:
		_hud_poll_tick = 0
		_hud_mid_accum = 0.0
		_hud_slow_accum = 0.0
		_hud_last_state = ""
		_hud_last_armor_share = -1.0
		# The fight is over, whatever its last frame showed. A win can run in slow motion, the mark goes in real time.
		boss_spot.step(delta / maxf(Engine.time_scale, 0.01), null, null, 0.0, 0.0)
		# The marks stop aiming at it too, so the gates a won fight offers are found like any goal.
		edge_markers.engaged = false
		edge_markers.foe = null
		edge_markers.foe_open = false
		pickup_lines.step(delta)
		_step_lore(delta)
		_step_ach(delta)
		chain_counter.step(delta, 0)
		chain_counter.visible = false
		nixie_rail.clear()
		consumable_slot.clear()
		_step_sandbox_hud(size)
		carried_note.clear()
		if choosing:
			_say_choice()
		if way_on:
			edge_markers.sign_rects = _signs_up()
		return
	if _sandbox_pill != null and _sandbox_pill.visible:
		_sandbox_pill.visible = false
	var slow_gap := 0.096 if flow_arena else 0.144
	var hud_slow := hud_read if not horde_on else delta <= 0.0 or _hud_poll_tick == 0 or (not hud_mid and (_hud_slow_accum >= slow_gap or state_changed))
	if hud_slow:
		_hud_slow_accum = 0.0
	_hud_poll_tick += 1
	_hud_last_state = flow_state
	_hud_last_arena = flow_arena
	if hud_mid:
		chain_counter.step(mid_delta, game.player.chain.combo)
		var machine: Node3D = boss_plate.body() if boss_plate != null else null
		if machine != null:
			var home = machine.get("home")
			boss_plate.watch(edge_markers.in_picture(machine, size, boss_plate.rogue()), mid_delta,
				game.player.shown_position().distance_to(home if home is Vector3 else machine.global_position))
	var run = game.run
	carried_note.step(step_dt, run.consumables, game.combat.consumable_uses, game.combat.last_consumable)
	if hud_slow:
		# Read at rest. A rolling ball has no use for a row of tubes.
		var rows := buff_rows() if ability_bar.resting else []
		if not rows.is_empty() or nixie_rail.showing():
			nixie_rail.set_rows(rows)
		consumable_slot.set_belt(run.consumables, run.consumable_capacity())
		consumable_slot.set_armed(Consumables.duplicator_left(run), Consumables.overload_armed(run))

		var goal := objective_reading()
		var reading := plate_shown(goal)
		_objective.remembers = _first_words_rule()
		first_words.lamp_shows(String(goal["lamp"]))
		if _goal_up and first_words.keeps(_order_name(reading), int(reading["step"]), _objective.saying()):
			pass
		elif _order_may_show(reading) and not foe_talks_over(String(reading["words"]), reading.get("done", "") != ""):
			_objective.set_objective(reading["icon"], reading["words"], reading["color"], reading["progress"], reading["distance"], reading.get("done", ""), reading["step"])
		else:
			_objective.set_objective("", "", Palette.SAND)
		_objective.stays = rogue_asks() or edge_markers.arch_unseen()
		# Kit confirmations hide the objective, so align notices when the goal changes.
		if edge_markers.objective_id != goal["id"]:
			_toast_row.alignment = BoxContainer.ALIGNMENT_BEGIN if goal["id"] in OPEN_ROWS else BoxContainer.ALIGNMENT_CENTER
		edge_markers.objective_id = goal["id"]
		edge_markers.objective_icon = goal["icon"]
		edge_markers.engaged = _engaged
		edge_markers.foe = boss_plate.foe() if boss_plate != null else null
		edge_markers.foe_open = boss_spot.open()
		var stages: Object = game.ctx.stages
		edge_markers.foe_signs = Worlds.row(stages.call("world_of", game.run.stage)).get("foe_signs", false)
		edge_markers.foe_stands_open = edge_markers.foe_signs and boss_plate != null and (boss_plate as BossPlate).open_left() > 0.0
		edge_markers.yard_locked = reading["id"] == "break_yard_crew"
		edge_markers.keep_clear = _ball_readouts()
		edge_markers.corner_rects.assign(instrument_display.corners())
		edge_markers.sign_rects = _signs_up()
		var tbl = game.ctx.stages
		var world: int = tbl.world_of(run.stage)
		var world_stages: int = tbl.last_of(world) - tbl.first_of(world) + 1
		var has_boss: bool = game.boss != null and tbl.BOSS != "" and bool(flow.boss_row(world).get("built", false))
		_status.set_status(tbl.local(run.stage), world_stages, has_boss, flow.in_arena, _threat)

	var hurt_run: RunState = run
	_health.set_health(hurt_run.hp, hurt_run.max_hp, HullMark.held(run), hurt_run.wound())
	if run.armor_mode:
		_armor_peak = maxf(_armor_peak, run.mass)
		var armor_share := clampf(run.mass / _armor_peak, 0.0, 1.0)
		if absf(armor_share - _hud_last_armor_share) > 0.004:
			_hud_last_armor_share = armor_share
			_health.set_armour(armor_share)
	else:
		_health.set_armour(-1.0)
	if run.cogs != _hud_last_cogs:
		_hud_last_cogs = run.cogs
		_cogs.set_amount(run.cogs)

	var tint: Color = run.class_def.color if run.class_def != null else Palette.SAND
	var shape: String = run.class_def.shape if run.class_def != null else "ring"
	if hud_mid:
		_step_rest(mid_delta)
		if hud_read:
			ability_bar.update_slots(_tools(), tint, shape)
			ability_bar.asked = AbilitySlots.AbilityState.SMASH if first_steps.asking() else ""
			ability_bar.key_elsewhere = key_sign_up() or not key_glyphs.shown_glyphs().is_empty()
		if hud_slow:
			ability_bar.hide_keys(key_glyphs.shown_glyphs())
		reticle.gauge_color = tint
		var combat = game.get("combat")
		var driver = combat.get("weapon_driver") if combat != null else null
		reticle.cadence = driver.state_snapshot() if driver != null else {}
		reticle.cadence_color = tint
		_step_ultimate(tint)
		nixie_rail.set_piece = ability_bar.set_piece
		consumable_slot.set_piece = ability_bar.set_piece
	if (hud_mid or hud_slow or not playing) and not _piece_sizes_match():
		layout(size)


func _seat_part_name() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		cam = game.camera.cam
	var top: Vector3 = game.player.shown_position() + cam.global_basis.y * Tuning.RADIUS
	if cam.is_position_behind(top):
		return
	var over: Vector2 = cam.unproject_position(top)
	if part_name.beside_tool and part_name.visible:
		# The hardware settles on top of the cage. Keep the other prize beside it.
		var edge := cam.unproject_position(top + cam.global_basis.x * Tuning.RADIUS * 2.25)
		var width: float = part_name.rect().size.x
		over.x = clampf(edge.x + width * 0.5, MARGIN + width * 0.5, _screen_size().x - MARGIN - width * 0.5)
	part_name.follow(over)


static func verb_slot(verb: String, slots: Array) -> String:
	if verb == "active":
		for entry in slots:
			if String(entry.get("id", "")).begins_with("active_"):
				return AbilityBar.slot_name(entry)
		return ""
	if verb == "harpoon":
		var harpoon_key := Glyphs.of("harpoon")
		for entry in slots:
			if String(entry.get("key", "")) == harpoon_key or String(entry.get("id", "")) == "grapple":
				return AbilityBar.slot_name(entry)
		return ""
	return ""


func _step_ultimate(tint: Color) -> void:
	var ult: Dictionary = AbilitySlots.ultimate_of(game)
	var active: bool = ult["state"] == "active"
	reticle.meter_active = active
	reticle.meter = float(ult["left"])
	reticle.meter_color = AimReticle.meter_fill_color(tint)
	ability_bar.set_piece = active
	var combat = game.get("combat")
	ability_bar.line_loaded = combat != null and combat.has_method("line_load") and not (combat.line_load() as Dictionary).is_empty()


func _build_called_shot_cue() -> void:
	_called_shot_row = HBoxContainer.new()
	_called_shot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_called_shot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_called_shot_row.visible = false
	_toasts.add_child(_called_shot_row)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := UiTokens.nine_patch(UiTokens.Hand.FLEET)
	plate.content_margin_left = UiTokens.GAP_XXL
	plate.content_margin_right = UiTokens.GAP_XXL
	plate.content_margin_top = UiTokens.GAP_L
	plate.content_margin_bottom = UiTokens.GAP_L
	badge.add_theme_stylebox_override("panel", plate)
	_called_shot_row.add_child(badge)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", UiTokens.GAP_S)
	badge.add_child(line)
	_called_shot_cap = KeycapView.new(Glyphs.of("interact"), Palette.LEDGER_CREAM, 28.0)
	line.add_child(_called_shot_cap)


func _on_called_shot_changed(state: String, _call: String) -> void:
	if state == "called" and profile != null:
		profile.add_use("called_shot")
	var playing: bool = game != null and game.flow != null and game.flow.in_play()
	_sync_called_shot_cue(playing)


func _sync_called_shot_cue(playing: bool) -> void:
	if _called_shot_row == null:
		return
	var cs = game.build.get("called_shot") if game != null and game.build != null else null
	var active: bool = playing and not _quiet and not launch_card.showing() and cs != null \
		and cs.enabled() and cs.state == "window" and (profile == null or profile.uses("called_shot") == 0)
	_called_shot_row.visible = active


func _on_verb_failed(verb: String, reason: String, _at: Vector3) -> void:
	match verb:
		"interact":
			if reason == "full_hull":
				toast("Full hull", Palette.SAND, "diamond", 2, 1.4)
		"haul", "winch":
			ability_bar.refuse(AbilitySlots.AbilityState.SMASH)
		"boost":
			ability_bar.refuse(AbilitySlots.AbilityState.MOVEMENT)
		"harpoon":
			var harpoon_slot := verb_slot("harpoon", ability_bar.slots)
			if harpoon_slot == "" and ability_bar.slots.any(func(entry): return AbilityBar.slot_name(entry) == AbilitySlots.AbilityState.LINE):
				harpoon_slot = AbilitySlots.AbilityState.LINE
			if harpoon_slot != "":
				ability_bar.refuse(harpoon_slot)
		"active":
			var active_slot := verb_slot("active", ability_bar.slots)
			if active_slot != "":
				ability_bar.refuse(active_slot)
		"fire", "select":
			if game.player != null:
				var pick: int = int(game.player.intent.slot_pick)
				var bar: Array = AbilitySlots.AbilityState.BAR
				var fallback: String = AbilitySlots.AbilityState.WEAPON if verb == "fire" else AbilitySlots.AbilityState.LINE
				ability_bar.refuse(bar[pick] if pick >= 0 and pick < bar.size() else fallback)


func _talk_takes_interact() -> bool:
	var shop = game.get_node_or_null("Workshop")
	var bubble = shop.get("bubble") if shop != null else null
	return bubble != null and bubble.takes_interact()


func _physics_process(delta: float) -> void:
	if game == null or not _hud_setup:
		return
	reticle.gauge = game.player.abilities.charge_fraction()
	if game.world != null and game.world.interact != null:
		reticle.gauge = maxf(reticle.gauge, game.world.interact.hold_fraction())
	if _engaged:
		_struggle.step(delta)
	if game.flow != null:
		var boss = game.ctx.boss
		var in_fight: bool = is_instance_valid(boss) and boss.has_method("plate_reading")
		var read: Dictionary = boss.plate_reading() if in_fight else {}
		var row: Dictionary = game.flow.boss_row(game.ctx.stages.world_of(game.run.stage)) if in_fight else {}
		var marked: bool = Threat.warning_up(get_tree()) if row.get("help_beside_fire", false) else get_tree().get_node_count_in_group(Threat.GROUP) > 0
		_step_guard_waits()
		_stuck.step(delta, KeyGlyphs.fight_live(game.flow) and (_struggle.struggling or _fight_lost()),
			marked, _asked_words() if _guard_waits else str(read.get("line", read.get("phase", ""))), GUARD_LINES if _guard_waits else row.get("help_lines", 1))
	_hud_phys_tick += 1
	# The same number of machines from which the crowd keeps its calmer pace.
	var about: int = game.combat.spatial_hash.size() if game.combat != null else 0
	var horde_on := about > CrowdPace.FROM
	var slow_phys: bool = not horde_on or (_hud_phys_tick % 6) == 0
	if slow_phys:
		var activities = game.world.activities if game.world != null else null
		_site = activities.at_hand(game.player.shown_position(), _site if is_instance_valid(_site) else null) if activities != null and game.flow != null and game.flow.in_play() else null
	if _done.showing() and game.flow != null and game.flow.in_play():
		if slow_phys or _hud_done_words == "":
			_hud_done_words = String(objective_reading()["words"])
		_done.step(delta, _hud_done_words)
	# A name the screen hides keeps its time: one still to be read is not used up unseen.
	if part_name.bought or (part_name.visible and not kit_confirming()):
		part_name.step(delta)
	if (_hud_phys_tick % 3) == 0:
		_step_fight_hint()


# Whether the fight itself says that the player has found nothing to do in it for a while.
func guard_waits() -> bool:
	return _guard_waits


func _step_guard_waits() -> void:
	var warden = game.flow.warden
	_guard_waits = is_instance_valid(warden) and warden.has_method("opened_by_machine") and warden.opened_by_machine() \
		and BossPosture.at_cap(warden.posture(), _guard_waits)


func _asked_words() -> String:
	return str(game.flow.warden.guard_words)


func _fight_lost() -> bool:
	if _guard_waits:
		return true
	var boss = game.ctx.boss
	if is_instance_valid(boss) and boss.has_method("plate_reading") and boss.plate_reading().get("stuck", false):
		return true
	var warden = game.flow.warden
	var driver = warden.get("mount_driver") if is_instance_valid(warden) else null
	return driver != null and driver.has_method("plate_reading") and driver.plate_reading(warden).get("stuck", false)


func _step_fight_hint() -> void:
	var boss = game.get("boss")
	if boss == null or not boss.has_method("take_hint") or game.flow == null or not game.flow.in_play():
		return
	if not _toast.is_empty() or not _held_toast.is_empty():
		return
	var kind := String(boss.take_hint())
	var row: Dictionary = EventKinds.UI_ROWS.get(kind, {})
	if row.is_empty():
		return
	toast(String(row["hud"]), row["color"], row["shape"], mini(int(row["priority"]), 3))
	var audio = game.audio() if game.has_method("audio") else null
	if audio != null and audio.has_method("play"):
		audio.play(kind, 0.0, 1.0, "UI")
	game.events.prompt_shown.emit(kind)


func toast_visible() -> bool:
	return _toast_row.is_visible_in_tree()


func toast_on_screen() -> String:
	if _toast.is_empty() or launch_card.showing():
		return ""
	return _toast["text"]


func drop_toast(text: String) -> void:
	for i in range(_after_kit.size() - 1, -1, -1):
		if _after_kit[i].text == text:
			_after_kit.remove_at(i)
	if not _toast.is_empty() and _toast["text"] == text:
		_toast = {}
		_toast_row.visible = false
	if not _held_toast.is_empty() and _held_toast["text"] == text:
		_held_toast = {}


func _drive_prompts(playing: bool, confirming: bool, lead: bool) -> void:
	key_glyphs.visible = playing and not confirming and not first_steps.asking()
	first_steps.visible = playing and (not confirming or (lead and _held_toast.has("kit")))


func quiet(on: bool) -> void:
	_quiet = on
	var stage = game.get("presentation") if game != null else null
	var banner = stage.get("banner") if stage != null else null
	if banner != null:
		banner.quiet(on)
	# Leave the socket geometry available for a transfer on the very first frame.
	_step_back(HUSH_FADE_S)
	if on:
		for piece in [_toast_row, _toasts, why_callout, damage_numbers, part_name, _ach_panel, _lore_panel]:
			if piece != null and piece.visible:
				piece.visible = false
				_quiet_hid.append(piece)
		return
	for piece in _quiet_hid:
		if is_instance_valid(piece):
			piece.visible = true
	_quiet_hid.clear()


# On a ride only danger speaks: the job line, the key prompts and the radio's take go too.
func _step_ride() -> void:
	var riding: bool = _busy != null and _busy.riding()
	if riding == _rode:
		return
	_rode = riding
	_objective.unseen = riding
	_step_back(HUSH_FADE_S)


# Standing still for a moment is when a player looks down: the tools and their keys come up then.
func _step_rest(delta: float) -> void:
	var speed: float = game.player.planar_velocity().length()
	if speed > REST_LEAVE_MPS:
		_still_s = 0.0
	elif speed < REST_MPS:
		_still_s += delta
	ability_bar.resting = _still_s >= REST_AFTER_S and not _engaged


# Going and coming have their own limits, so a ball at the bar's edge cannot make it flicker.
static func bar_behind(ball: Rect2, bar: Rect2, was: bool) -> bool:
	return ball.has_area() and ball.intersects(bar.grow(BAR_RELEASE if was else 0.0))


# The tools have one place. A ball that rolls behind them shows through.
func _step_bar(delta: float) -> void:
	_bar_covers = bar_behind(ball_rect(), instrument_display.tools_rect(), _bar_covers)
	ability_bar.modulate.a = move_toward(ability_bar.modulate.a, BAR_BEHIND_A if _bar_covers else 1.0, delta / BAR_FADE_S)


func _toast_y() -> float:
	return maxf(_toast_top(), _heading.position.y + _heading.size.y + PLATE_GAP if _heading.visible else 0.0)


# A message waits while the name of a gate or a rack stands in its place. A tool flying in waits for nothing.
func _toast_gives_way() -> bool:
	if _busy == null or _toast.has("kit"):
		return false
	var plate := _toast_plate.get_combined_minimum_size()
	return _busy.gives_way(TOAST_KEY, Rect2(Vector2((_screen_size().x - plate.x) * 0.5, _toast_y()), plate))


func _drop_owed() -> void:
	if _toast.has("owed") and not _toast.has("queued"):
		_toast = {}
	if _held_toast.has("owed") and not _held_toast.has("queued"):
		_held_toast = {}


func _step_toast(delta: float) -> void:
	if launch_card == null or _toast_row == null:
		return
	_step_first_words(delta)
	_step_cards()
	if not launch_card.showing() and not _held_toast.is_empty():
		if not needed_more(_toast, _held_toast):
			_show_toast(_held_toast)
		_held_toast = {}
	if not _after_kit.is_empty() and _toast.is_empty() and not kit_confirming() and not launch_card.showing():
		_show_toast(_after_kit.pop_front())
	_toast_row.visible = not _toast.is_empty() and not launch_card.showing() and not _quiet
	var gives_way := _toast_row.visible and _toast_gives_way()
	if _toast_row.visible and (gives_way or not _take_toast_slot()):
		_toast_row.visible = false
		# One that made way for a gate's name is owed: it does not grow old, not even behind the card that comes first then.
		if gives_way:
			_toast["owed"] = true
		# Behind words that keep the card it does not grow old either: it comes after them.
		if not _toast.has("owed") and not _busy.kept():
			_toast["waited"] = float(_toast.get("waited", 0.0)) + delta
		if float(_toast.get("waited", 0.0)) > TOAST_WAIT and not _toast.has("kit") and not _toast.has("queued"):
			_toast = {}
	if _busy != null and not _toast_row.visible:
		_busy.done(TOAST_KEY)
	if _toast.is_empty():
		return
	if not _toast_row.visible:
		return
	_toasts.position.y = _toast_y()
	# A kit flying in waits for no card, so it stands under one.
	var presentation = game.get("presentation")
	var card: Rect2 = presentation.banner.card_rect() if presentation != null and presentation.get("banner") != null else Rect2()
	if card.has_area():
		_toasts.position.y = maxf(_toasts.position.y, card.end.y + PLATE_GAP)
	_toast["left"] -= delta
	_toast["age"] += delta
	_toast_row.modulate.a = clampf(minf(_toast["age"] / TOAST_IN, _toast["left"] / TOAST_OUT), 0.0, 1.0)
	if _toast["left"] <= 0.0:
		_toast = {}
		_toast_row.visible = false


var _sandbox_pill: PanelContainer
var _sandbox_badge: SandboxBadge
var _sandbox_label: Label
var _sandbox_pilot_label: Label
var _sandbox_hint_label: Label
var _sandbox_last_text := ""
var _sandbox_last_new := -1


func _build_sandbox_pill() -> void:
	_sandbox_pill = PanelContainer.new()
	_sandbox_pill.name = "SandboxWeaponPill"
	_sandbox_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sandbox_pill.visible = false
	var box := UiTokens.plate(Palette.SLATE, 0)
	box.content_margin_left = 14
	box.content_margin_right = 16
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	_sandbox_pill.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UiTokens.GAP_M)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sandbox_pill.add_child(row)
	_sandbox_badge = SandboxBadge.new()
	row.add_child(_sandbox_badge)
	_sandbox_label = UiDraw.label(UiTokens.BODY, Palette.SAND, "")
	_sandbox_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_sandbox_label)
	_sandbox_pilot_label = UiDraw.label(UiTokens.BODY, Palette.SAND, "")
	_sandbox_pilot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_sandbox_pilot_label)
	_sandbox_hint_label = UiDraw.label(UiTokens.BODY, UiTokens.quiet(), "V compare   [ ] pilot")
	_sandbox_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_sandbox_hint_label)
	add_child(_sandbox_pill)


func _step_sandbox_hud(size: Vector2) -> void:
	var host: Node = game
	var sb: Node = host.call("camp_sandbox") if host != null and host.has_method("camp_sandbox") else null
	var sb_live: bool = sb != null and sb.has_method("fighting") and bool(sb.call("fighting"))
	if reticle != null and reticle.visible != sb_live:
		reticle.visible = sb_live
	if _sandbox_pill != null and _sandbox_pill.visible != sb_live:
		_sandbox_pill.visible = sb_live
	if not sb_live:
		return
	var status: Dictionary = sb.call("sandbox_status") if sb.has_method("sandbox_status") else {}
	var is_new := bool(status.get("is_new", true))
	var pilot_name := String(status.get("pilot_name", ""))
	var tint: Color = status.get("pilot_color", Palette.SAND)
	if reticle != null:
		var combat: Object = host.get("combat")
		var driver: Object = combat.get("weapon_driver") if combat != null else null
		reticle.gauge = 0.0
		reticle.meter = 0.0
		reticle.meter_active = false
		reticle.cadence = driver.call("state_snapshot") if driver != null else {}
		reticle.cadence_color = tint
	var mode_words := "New hardware" if is_new else "Old baseline"
	var pilot_words := pilot_name if pilot_name != "" else "Pilot"
	var key := "%s|%s" % [mode_words, pilot_words]
	var new_int := 1 if is_new else 0
	if key != _sandbox_last_text or new_int != _sandbox_last_new:
		_sandbox_last_text = key
		_sandbox_last_new = new_int
		if _sandbox_label != null:
			_sandbox_label.text = mode_words
		if _sandbox_pilot_label != null:
			_sandbox_pilot_label.text = pilot_words
			_sandbox_pilot_label.add_theme_color_override("font_color", tint)
		if _sandbox_badge != null:
			_sandbox_badge.set_mode(is_new)
	if _sandbox_pill != null:
		var want := _sandbox_pill.get_combined_minimum_size()
		_sandbox_pill.size = want
		_sandbox_pill.position = Vector2((size.x - want.x) * 0.5, MARGIN)


class SandboxBadge extends Control:
	var is_new := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(18.0, 18.0)

	func set_mode(new_mode: bool) -> void:
		is_new = new_mode
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		if is_new:
			var r := 7.0
			var pts := PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(0.0, r), c + Vector2(-r, 0.0)])
			draw_colored_polygon(pts, EventKinds.role_color("live"))
		else:
			var h := 5.5
			draw_rect(Rect2(c - Vector2(h, h), Vector2(h * 2.0, h * 2.0)), EventKinds.role_color("slate"), true)
			draw_rect(Rect2(c - Vector2(h, h), Vector2(h * 2.0, h * 2.0)), Palette.SAND, false, 1.5)

