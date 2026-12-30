extends RefCounted
# The one pair of functions between the game's flat 30-pixel deck and the angled picture of it: to_view and from_view.
# The rules, the walking, the crushes and the click distances only ever see flat pixels. Clicks, build ghosts, floating
# money, the tour's pointers and the 3D camera all come through here.
#
# Flat pixels carry their deck with them: deck n is the same grid DECK_OFF rows further down for every deck. `up` is a height above
# that deck in squares, and one square is one metre to the 3D camera.
#
# Seen from the stern quarter: along the ship (x) runs up and to the right, across her (y) down and to the right, so
# the stern is nearest and decks that step back from it never stand in front of the deck below.

const TILE := 30.0
const ORIGIN := Vector2(10, 44)      # the same as game.gd's
const DECK_ROWS := 22                # and as its DECK_OFF
const STOREY := 1.5                  # from one deck to the next, in squares
const ACROSS := 0.70710678           # a true isometric view: 45 degrees round, 35.264 degrees down
const DOWN := 0.40824829
const RISE := 0.81649658
const YAW := -45.0
const PITCH := -35.264389

var zoom := 26.0                     # screen pixels to one square's edge
var origin := Vector2(100, 420)      # where the corner of the lowest deck lands on the screen


static func deck_at(flat: Vector2) -> int:
	return maxi(0, int(floorf((flat.y - ORIGIN.y) / TILE / DECK_ROWS)))


static func place(flat: Vector2, up: float = 0.0) -> Vector3:
	# Flat pixels to where that is in the 3D world.
	var d: int = deck_at(flat)
	return Vector3((flat.x - ORIGIN.x) / TILE, d * STOREY + up, (flat.y - ORIGIN.y) / TILE - d * DECK_ROWS)


func see(at: Vector3) -> Vector2:
	return origin + zoom * Vector2((at.x + at.z) * ACROSS, (at.z - at.x) * DOWN - at.y * RISE)


func to_view(flat: Vector2, up: float = 0.0) -> Vector2:
	return see(place(flat, up))


func from_view(at: Vector2, deck: int = 0, up: float = 0.0) -> Vector2:
	var q: Vector2 = (at - origin) / zoom
	var sum: float = q.x / ACROSS
	var diff: float = (q.y + (deck * STOREY + up) * RISE) / DOWN
	return Vector2(sum - diff, sum + diff) * 0.5 * TILE + ORIGIN + Vector2(0, deck * DECK_ROWS * TILE)


func quad(r: Rect2, up: float = 0.0) -> PackedVector2Array:
	# A flat rectangle as the four corners you see. All of it on one deck.
	var d := Vector3(0, up, 0)
	var a: Vector3 = place(r.position) + d
	var s: Vector2 = r.size / TILE
	return PackedVector2Array([see(a), see(a + Vector3(s.x, 0, 0)), see(a + Vector3(s.x, 0, s.y)), see(a + Vector3(0, 0, s.y))])


func bounds(r: Rect2, up: float = 0.0) -> Rect2:
	var q: PackedVector2Array = quad(r, up)
	var out := Rect2(q[0], Vector2.ZERO)
	for p in q:
		out = out.expand(p)
	return out


func aim(cam: Camera3D, window: Vector2) -> void:
	# Point a 3D camera so that it sees exactly what to_view says.
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = window.y / zoom
	cam.near = 1.0
	cam.far = 220.0
	cam.rotation_degrees = Vector3(PITCH, YAW, 0)
	var mid: Vector2 = (from_view(window * 0.5) - ORIGIN) / TILE
	cam.position = Vector3(mid.x, 0, mid.y) + cam.basis.z * 100.0
