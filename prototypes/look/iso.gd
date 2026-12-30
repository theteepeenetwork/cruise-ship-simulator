extends RefCounted
# The one pair of functions between the game's flat 30-pixel deck and the angled picture of it: to_view and from_view.
# The rules only ever see flat pixels. `up` is a height above the deck in squares.
#
# Seen from the stern quarter: along the ship (x) runs up and to the right, across her (y) down and to the right, so
# the stern is nearest and decks that step back from it never stand in front of the deck below.

const TILE := 30.0
const ACROSS := 0.70710678     # a true isometric view: 45 degrees round, 35.264 degrees down
const DOWN := 0.40824829
const RISE := 0.81649658
const YAW := -45.0
const PITCH := -35.264389

var zoom := 53.0               # screen pixels to one square's edge
var origin := Vector2.ZERO     # where the deck's flat (0, 0) lands on the screen


func to_view(flat: Vector2, up: float = 0.0) -> Vector2:
	var u: Vector2 = flat / TILE
	return origin + zoom * Vector2((u.x + u.y) * ACROSS, (u.y - u.x) * DOWN - up * RISE)


func from_view(at: Vector2, up: float = 0.0) -> Vector2:
	var q: Vector2 = (at - origin) / zoom
	var sum: float = q.x / ACROSS
	var diff: float = (q.y + up * RISE) / DOWN
	return Vector2(sum - diff, sum + diff) * 0.5 * TILE


func aim(cam: Camera3D, window: Vector2) -> void:
	# Point a 3D camera so that it sees exactly what to_view says. One square is one metre.
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = window.y / zoom
	cam.near = 1.0
	cam.far = 160.0
	cam.rotation_degrees = Vector3(PITCH, YAW, 0)
	var mid: Vector2 = from_view(window * 0.5) / TILE
	cam.position = Vector3(mid.x, 0, mid.y) + cam.basis.z * 70.0
