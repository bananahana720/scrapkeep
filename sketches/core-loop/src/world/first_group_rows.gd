extends RefCounted

# When the first group after the landing is called, in seconds, for a park where the usual time does not suit its opening
# ride. It lands a second later. On the islands an earlier one stands on the first deck behind the ball, and the tram
# station, where the ball comes down again, is empty.
const ROWS := {
	"park_islands": 8.5,
}


static func seconds(map_id: String, usual: float) -> float:
	return float(ROWS.get(map_id, usual))
