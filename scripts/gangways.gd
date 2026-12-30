extends RefCounted
# Cruise Shipulator - the gangways: how many there are, where they stand on the ship's side, how fast they let people
# aboard, and how long the whole business takes. Dry Dock (scripts/refit.gd) sells a second, a third and a fourth.
#
# With one gangway a passenger steps aboard every 1.2 seconds, whoever is waiting and however many Check-ins there are,
# and on a ship of 200 that alone is three days alongside: the Check-ins were never the hold-up (README, "Boarding a big
# ship"). So each further gangway shortens that gap, and brings a desk clerk who hurries the Check-ins along to match
# (`board_gap_mult`, which is what the Second Gangway always did). Forty or fewer never fill one gangway, so for them the
# gap stays as it was; it closes up between 40 and 80 aboard.
#
# A crowd that is aboard sooner has spent less at the Bar before she sails, so each further gangway also brings in a
# little Speedy Boarding (`fee`): without it a fourth gangway cost a ship of 200 more than it was worth.
#
# Everybody comes and goes by a gangway of their own: the one they were sent to when they boarded.

const EACH := [1.2, 0.9, 0.7, 0.5]        # seconds between passengers stepping aboard, with one to four gangways, on a ship with a crowd to board
const SMALL := 40.0                       # up to this many aboard, one gangway is plenty
const SPAN := 40.0                        # and by this many more, every gangway is busy
const FIRST := 5.0                        # the crew's head start (start_voyage() in game.gd)
const LAST := 14.0                        # and the last few finding a Check-in and getting through it
const ROWS := [8, 12, 6, 14, 7, 13, 5, 15, 4, 16, 3, 17, 9, 11, 2]      # where the others go, best first: spread along the side, clear of the first
const SPEEDY := 10.0                      # what each gangway past the first brings in a head, in Speedy Boarding: about what the Bar loses by not having them all day
const NAMES := ["a Second Gangway", "a Third Gangway", "a Fourth Gangway"]

var spots: Array = []                     # the squares of deck the gangways meet, the first always g.GANGWAY
var rev := ""


static func count(g) -> int:
	return clampi(1 + int(g.refit.level("gangway")), 1, EACH.size())


static func crowd(n: int) -> float:
	return clampf((n - SMALL) / SPAN, 0.0, 1.0)


static func gap(g, n: int) -> float:
	# Seconds between one passenger stepping aboard and the next, with n to board.
	return lerpf(EACH[0], EACH[count(g) - 1], crowd(n))


static func seconds_saved(g, n: int) -> float:
	# Seconds of boarding the extra gangways save, against one: nothing on a ship with one, or with 40 or fewer aboard.
	return n * (EACH[0] - gap(g, n))


static func board_days(g, n: int, more: int = 0) -> float:
	# Roughly how long n take to come aboard, in days, with the gangways she has (or `more` than that): what the Purser goes by.
	var each: float = lerpf(EACH[0], EACH[clampi(count(g) + more, 1, EACH.size()) - 1], crowd(n))
	return (FIRST + LAST + n * each) / g.DAY_LEN


static func fee(g, n: int) -> float:
	# Speedy Boarding: what a passenger pays, on average, to be one of the first up one of several gangways. Nobody
	# pays to skip a queue that is not there, so with 40 or fewer aboard it is nothing, whatever the ship has bolted on.
	return SPEEDY * (count(g) - 1) * crowd(n)


static func next_name(g) -> String:
	return NAMES[clampi(int(g.refit.level("gangway")), 0, NAMES.size() - 1)]


# ---------------------------------------------------------------- where they stand
func gates(g) -> Array:
	# A square of open deck on the ship's side for each gangway, from which the first can be walked to. The others stand
	# aside for anything built where they were; when the whole side is built up there are fewer squares than gangways, and they share.
	var key := "%d|%d" % [g.layout_rev, count(g)]
	if key == rev:
		return spots
	rev = key
	spots = [g.GANGWAY]
	for pick in 2:      # first the squares nobody queues on, then any
		for y in ROWS:
			if spots.size() >= count(g):
				return spots
			var c := Vector2i(g.GANGWAY.x, y)
			if spots.has(c) or not g.walkable(c) or (pick == 0 and g.entries.has(c)) or g.find_path(c, g.GANGWAY).is_empty():
				continue
			spots.append(c)
	return spots


func gate(g, p) -> Vector2i:
	# The gangway this passenger comes and goes by.
	if count(g) == 1:
		return g.GANGWAY
	var all: Array = gates(g)
	return all[p.gate % all.size()]


# ---------------------------------------------------------------- the drawing, on the main deck
func draw(ci: CanvasItem, g, view) -> void:
	var all: Array = gates(g)
	for k in all.size():
		var r: Rect2 = g.tile_rect(all[k])
		ci.draw_rect(Rect2(r.position - Vector2(14, 0), Vector2(r.size.x + 14, r.size.y)), Color(0.24, 0.26, 0.3))
		for i in 4:
			ci.draw_rect(Rect2(r.position + Vector2(-10 + i * 10, 2), Vector2(5, r.size.y - 4)), Color(0.95, 0.78, 0.25))
		for y in [0.0, r.size.y - 2.0]:
			ci.draw_rect(Rect2(r.position + Vector2(-14, y), Vector2(r.size.x + 14, 2)), view.BRASS)
	for k in all.size():      # the names last, so that no gangway is laid over its neighbour's
		view.label(ci, g.tile_rect(all[k]).position + Vector2(2, -3), "GANGWAY" if k == 0 else "No. %d" % (k + 1), 9)
