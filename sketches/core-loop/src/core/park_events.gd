extends RefCounted

# Which rows of a park's layout run, keyed by the park. These are kept out of the layout file and
# park_defs.gd on purpose: an edit to either makes a park's baked maps stale.

# Events and weather that neither the clock nor a Warden's phase starts. trigger_event() still does.
const OFF := {
	"park_pit": ["tailings_slump", "bench3_drill_barge", "sump_flood", "hoist_boiler", "dust_devils"],
}
