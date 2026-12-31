extends RefCounted

@warning_ignore_start("return_value_discarded")

# What the last run left in a park, kept with the days of the profile. The world asks here, for it never reads the profile
# itself. build/last_part.gd says what the row holds.

const Context := preload("res://src/core/context.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")

const KEY := "left"


# As it was saved, so whoever reads it checks it.
static func row(ctx: Context) -> Variant:
	var profile: Profile = ctx.profile
	return profile.days().get(KEY) if profile != null else null


# An empty row changes nothing: a death with nothing on the ball leaves the older one.
static func put(ctx: Context, left: Dictionary) -> void:
	var profile: Profile = ctx.profile
	if profile == null or left.is_empty():
		return
	var doc := profile.days()
	doc[KEY] = left
	profile.set_days(doc)
	_keep(ctx)


static func take_back(ctx: Context) -> void:
	var profile: Profile = ctx.profile
	if profile == null:
		return
	var doc := profile.days()
	doc.erase(KEY)
	profile.set_days(doc)
	_keep(ctx)


static func _keep(ctx: Context) -> void:
	var progress: Progress = ctx.progress
	if progress != null:
		progress.keep_profile()
