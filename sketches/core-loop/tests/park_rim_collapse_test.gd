extends SceneTree

# The islands' rim collapse on the real stage: its ground drops by the depth its row names and comes back on the
# revert, and nothing is left standing in the air over it. A post, prop or lip inside the dropped ground must carry
# `hide_on` for the collapse, so it goes down with it (ghost solid, #183).

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EventGround := preload("res://src/world/events/event_ground.gd")

const EVENT := "fin_rim_collapse"

var t := T.new("park_rim_collapse_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	game.flow.enter_stage(5, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var rec: Dictionary = game.world.event_families.natural._prepared.get(EVENT, {})
	if not t.check("%s is prepared on the islands stage" % EVENT, not rec.is_empty()):
		quit(t.verdict())
		return
	var park: Dictionary = game.ctx.terrain.map().park
	var row: Dictionary = park.event_rows.filter(func(event): return event.id == EVENT)[0]
	var site: Dictionary = park.park_rows.filter(func(place): return place.id == row.site)[0]
	t.eq("nothing is left hanging over the dropped ground", _hanging(park.park_rows, site), [])
	var post: Dictionary = site.duplicate(true)
	post.merge({"id": "planted_post", "budget": "detail"}, true)
	t.eq("plant: a post on the rim that does not hide is named", _hanging(park.park_rows + [post], site), ["planted_post"])
	post["hide_on"] = EVENT
	t.eq("a post that hides on the collapse may stand there", _hanging(park.park_rows + [post], site), [])

	var at := Vector2(float(site.at[0]), float(site.at[1]))
	var home: float = game.ctx.terrain.height(at.x, at.y)
	EventGround.set_overlay(game.world, row, rec, true)
	var fallen: float = home - game.ctx.terrain.height(at.x, at.y)
	t.near("the rim drops as deep as its row says", fallen, float(row.effect.depth_m), 1.0)
	EventGround.set_overlay(game.world, row, rec, false)
	t.near("the revert brings the rim home", game.ctx.terrain.height(at.x, at.y), home, 0.01)
	quit(t.verdict())


func _hanging(rows: Array, site: Dictionary) -> Array:
	var out := []
	var at := Vector2(float(site.at[0]), float(site.at[1]))
	var along := deg_to_rad(float(site.yaw_deg))
	for row: Dictionary in rows:
		if row.budget == "landform" or String(row.get("hide_on", "")) == EVENT:
			continue
		var off := (Vector2(float(row.at[0]), float(row.at[1])) - at).rotated(along)
		if absf(off.x) <= float(site.size[2]) * 0.5 and absf(off.y) <= float(site.size[0]) * 0.5:
			out.append(row.id)
	return out
