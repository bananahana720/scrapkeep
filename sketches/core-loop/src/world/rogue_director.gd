extends RefCounted


const ParkSchema := preload("res://src/world/park/park_schema.gd")

const SCHEMA := "scrapkeep-sites/1"
const KINDS := {1: "rogue_crane", 2: "rogue_skip", 3: "rogue_tender"}
const TRIGGER_PAD_M := 25.0


static func sites_path(map_id: String) -> String:
	return "res://assets/park/%s/sites.json" % map_id


static func read_sites(map_id: String) -> Dictionary:
	if map_id == "" or not FileAccess.file_exists(sites_path(map_id)):
		return {}
	return ParkSchema.read_file(sites_path(map_id))["data"]


static func plan(seed_value: int, world: int, sites_doc: Dictionary, meeting := 1) -> Dictionary:
	if not KINDS.has(world) or sites_doc.get("schema") != SCHEMA:
		return {}
	var sites: Array = sites_doc.get("rogue_places", sites_doc.get("miniboss_sites", []))
	if sites.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var site: Dictionary = sites[rng.randi_range(0, sites.size() - 1)]
	var radius := float(site.get("radius_m", 20.0))
	return {"kind": KINDS[world], "meeting": meeting, "place": site, "site": String(site.get("id", "")),
		"at": Vector2(float(site.at[0]), float(site.at[1])), "radius_m": radius,
		"trigger_m": float(site.get("wakes_m", radius + TRIGGER_PAD_M))}


# The crew's own mini-bosses that stand in this park from the start: every site that says how near the ball wakes it.
static func standing(sites_doc: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site: Dictionary in sites_doc.get("miniboss_sites", []):
		if site.has("wakes_m"):
			out.append(site)
	return out


# Where it is found: the one of its stands nearest to the ball, or the place itself.
static func stand(plan_row: Dictionary, ball: Vector3) -> Vector2:
	var best: Vector2 = plan_row.at
	var least := INF
	for spot in plan_row.get("place", {}).get("stands", []):
		var at := Vector2(float(spot[0]), float(spot[1]))
		if at.distance_to(Vector2(ball.x, ball.z)) < least:
			least = at.distance_to(Vector2(ball.x, ball.z))
			best = at
	return best


# Whether its place says itself where its ground ends, and the ball is past that.
static func ends(place: Dictionary, ball: Vector3) -> bool:
	return place.has("ends_past_z") and ball.z > float(place.ends_past_z)


# Whether its place says how far it follows, and the ball has rolled on past that.
static func lets_go(place: Dictionary, ball: Vector3) -> bool:
	return place.has("lets_go_m") and Vector2(ball.x, ball.z).distance_to(Vector2(place.at[0], place.at[1])) > float(place.lets_go_m)


static func wakes(plan_row: Dictionary, ball: Vector3) -> bool:
	if plan_row.is_empty():
		return false
	var at: Vector2 = plan_row.at
	return Vector2(ball.x, ball.z).distance_to(at) <= float(plan_row.trigger_m)
