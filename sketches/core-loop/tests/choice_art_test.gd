extends SceneTree

const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const PartCard := preload("res://src/ui/part_card.gd")
const Parts := preload("res://src/build/parts.gd")
const RewardView := preload("res://src/ui/reward_view.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const TreeCard := preload("res://src/ui/tree_card.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const WorldOneCards := preload("res://src/core/trees/world_one_cards.gd")
const T := preload("res://tests/support/t.gd")


var _t := T.new("choice_art_test")
var _sheets := {}
var _masks := {}


func _initialize() -> void:
	_kits()
	_turns()
	_parts()
	_equip()
	quit(_t.verdict())


# Compare silhouettes at socket size. Read the sheet back once, even when a
# picture is used more than once across different pilots' trees.
func _mask(texture: Texture2D) -> PackedByteArray:
	var sheet := texture
	var region := Rect2i(Vector2i.ZERO, texture.get_size())
	if texture is AtlasTexture:
		sheet = texture.atlas
		region = Rect2i(texture.region)
	if not _sheets.has(sheet):
		_sheets[sheet] = sheet.get_image()
		_masks[sheet] = {}
	if _masks[sheet].has(region):
		return _masks[sheet][region]
	var tile: Image = _sheets[sheet].get_region(region)
	tile.resize(24, 24, Image.INTERPOLATE_BILINEAR)
	var mask := PackedByteArray()
	for y in 24:
		for x in 24:
			var pixel := tile.get_pixel(x, y)
			mask.append(int(pixel.a * pixel.get_luminance() > 0.55))
	_masks[sheet][region] = mask
	return mask


func _distinct(a: Texture2D, b: Texture2D) -> bool:
	if a == null or b == null:
		return false
	var one := _mask(a)
	var two := _mask(b)
	var apart := 0
	for i in one.size():
		if one[i] != two[i]:
			apart += 1
	return apart > 50 and one.has(1) and two.has(1)


func _fits(font: Font, words: String, width: float, start: int) -> bool:
	var px := KitArt.fit(font, words, width, start)
	return px >= UiTokens.CAPTION and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width


func _fits_strip(row: Array, width: float) -> bool:
	if row.size() == 3:
		return UiFonts.width(row[0], 20) <= 124.0 and UiFonts.width(row[2], UiTokens.LABEL) <= 200.0
	if row.size() == 2:
		if not _fits(UiFonts.face(UiTokens.Hand.KEEPER), row.front(), 91.0, 32):
			return false
		width -= 100.0
	return not row.is_empty() and not row.back().is_empty() and _fits(UiFonts.bold(), row.back(), width - 24.0, UiTokens.LABEL)


func _kits() -> void:
	var failed := PackedStringArray()
	var checked := 0
	var keeper := UiFonts.face(UiTokens.Hand.KEEPER)
	for pilot in UpgradeTree.TREES:
		for early in [false, true]:
			var nodes := UpgradeTree.nodes(pilot, early)
			var last := {}
			for i in nodes.size():
				var node: Dictionary = nodes[i]
				var art := KitArt.for_node(node.id)
				var card := TreeCard.new(node, "key_1", Color.WHITE, UpgradeTree.depth_of(i), early, false,
					WorldOneCards.SET_PIECE_LINES, pilot)
				var mark := card.emblem()
				if i % 2 == 1:
					if not _distinct(last.get("picture"), mark.get("picture")) or not _distinct(last.texture, mark.texture):
						failed.append("%s / %s look alike" % [nodes[i - 1].name, node.name])
					checked += 1
				last = mark
				if art.is_empty() or not _fits(keeper, node.name, 300.0, UiTokens.HEADING):
					failed.append("missing illustration or clipped name on " + node.name)
				else:
					for shell in [false, true]:
						var rows := KitArt.comparisons(node, art, early, shell, card.set_piece_text())
						if rows.size() != 2 or not rows.all(func(row): return _fits_strip(row, 392.0)):
							failed.append("%s cannot show both effects %s" % [node.name, rows])
						elif not shell and not card.drawn_words().has(rows[1].back()):
							failed.append("%s hides its second effect" % node.name)
				card.free()
	_t.check("every pair has different art and marks, with two readable strips per choice", checked > 0 and failed.is_empty(),
		"%d pairs %s" % [checked, failed])
	var same: Texture2D = KitArt.for_node("s_face_runner").mark
	_t.check("a duplicate socket silhouette is rejected", not _distinct(same, same))


func _turns() -> void:
	var alike := PackedStringArray()
	for pilot in CraftTurns.ROWS:
		for row in CraftTurns.rows(pilot):
			var a := KitArt.for_node(row["pair"][0]["id"])
			var b := KitArt.for_node(row["pair"][1]["id"])
			if not _distinct(a.picture, b.picture) or not _distinct(a.mark, b.mark):
				alike.append("%s / %s" % [row["pair"][0]["name"], row["pair"][1]["name"]])
	_t.check("the two sides of a craft turn differ without colour", alike.is_empty(), str(alike))


func _parts() -> void:
	var seen := {}
	var failed := PackedStringArray()
	var notice := RewardView.new()
	var dealt := StartPicks.LISTS.keys().map(func(pilot): return StartPicks.list_for(pilot))
	# Halves of a hunted pair are never dealt, but they are found and worn with the same art.
	dealt.append(["hot_rivets", "double_feed"].map(func(id): return {"do": "part", "id": id, "part": id,
		"name": Parts.display_name(id), "icon": Parts.icon_of(id), "effect": Parts.row(id).verb}))
	for items in dealt:
		for item in items:
			if seen.has(item.id):
				continue
			var art := PartCard.face(item)
			if item.has("part"):
				notice.card = {"find": {"source": StartPicks.SOURCE}, "part": item.part}
				var mark := notice.starter_mark() as AtlasTexture
				if mark == null or mark.atlas != art.mark.atlas or mark.region != art.mark.region:
					failed.append("%s changes its mark after the deal" % item.name)
			for id in seen:
				if not _distinct(art.picture, seen[id].picture) or not _distinct(art.mark, seen[id].mark):
					failed.append("%s looks like %s" % [item.name, id])
			if not _fits_strip(art.effect, 306.0) or not _fits(UiFonts.face(UiTokens.Hand.KEEPER), item.name, 232.0, 26):
				failed.append("%s does not fit" % item.name)
			seen[item.id] = art
	for state in [{"find": {"source": "shop"}}, {"find": {"source": StartPicks.SOURCE}, "ceremony": true}, {}]:
		notice.card = {"find": {"source": StartPicks.SOURCE}, "part": "chain_arc"}
		notice.card = state
		_t.check("a different source, a ceremony and a reset each clear the starter mark", notice.starter_mark() == null, str(state))
	for screen in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]:
		var panel := Rect2(notice.card_rest(screen), notice.CARD)
		_t.check("equipment stays left of the ball at %s" % screen, panel.end.x < screen.x * 0.35, str(panel))
	notice.free()
	_t.check("all starter parts have their own picture and mark with a readable effect", seen.size() >= 13 and failed.is_empty(), str(failed))
	_t.eq("range has a quantity and a benefit", seen.long_barrel.effect, ["+12%", "shot range"])
	_t.eq("Hot Rivets keeps its second stat", seen.hot_rivets.extra, "+4 punch")
	_t.eq("the split pattern counts shots", seen.cross_split.effect, ["4", "shots on impact"])
	_t.check("the split pattern also shows its cost", seen.cross_split.extra.begins_with("-") and seen.cross_split.extra.ends_with("% damage"), seen.cross_split.extra)


func _equip() -> void:
	var pilot := "pylon_engineer"
	var tree := UpgradeTree.new()
	tree.reset(pilot)
	tree.world_one = true
	var abilities := AbilityState.new()
	var def := ClassDef.by_id(pilot)
	abilities.fit(def)
	var game := {"run": {"class_def": def}, "player": {"tree": tree, "abilities": abilities}}
	var slots := AbilitySlots.new()
	for id in ["s_static_flutter", "s_face_runner"]:
		tree.open_checkpoint()
		_t.check("take " + id, tree.pick(id))
	var kick := KitArt.for_node("s_face_runner")
	var incoming := slots.slots(game, kick.mark).filter(func(row): return row.has("kit_mark"))
	_t.check("the earlier mark stays equipped during the second flight", incoming.size() == 1 and incoming[0].slot == AbilityState.WEAPON)
	var landed := slots.slots(game).filter(func(row): return row.has("kit_mark"))
	var slot: String = UpgradeTree.node(pilot, "s_face_runner", true).key
	_t.check("the second choice lands in its own socket", landed.size() == 2 and landed.any(
		func(row): return row.slot == slot and _mask(row.kit_mark) == _mask(kick.mark)))
	tree.reset(pilot)
	_t.check("a fresh run clears both marks", slots.slots(game).all(func(row): return not row.has("kit_mark")))
