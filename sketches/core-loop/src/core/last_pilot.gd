extends RefCounted

# Who was played last. The world asks here, for it never reads the profile itself.

const Context := preload("res://src/core/context.gd")
const Profile := preload("res://src/core/profile.gd")


# "" when nobody was, or when a test runs without a game around it.
static func id(from: RefCounted) -> String:
	var ctx := from as Context
	if ctx == null:
		return ""
	var profile: Profile = ctx.profile
	return profile.last_pilot() if profile != null else ""
