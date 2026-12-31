extends RefCounted
# The rules of furnishing a room: what each piece costs and where it may stand, what a kind of room cannot open without,
# and what a room so furnished serves and is worth.
#
# A room's furniture is a list of [piece, x, z, turned by], counted in squares from its top left corner. A standard room
# (one click on the deck) keeps no list of its own: it is the recipe in scripts/pieces3d.gd, at the price and with the
# places in DEFS. The prices here add up to exactly that, so designing a standard room yourself costs what buying one does.
# Placing rules use STEP, a tenth of a square, so nothing here depends on the picture.

const Pieces = preload("res://scripts/pieces3d.gd")

const STEP := 0.1
const EDGE := 0.1            # how close to the outside of a room's own squares furniture may come: the wall is the rest
const DOOR_DEEP := 0.25      # kept clear just inside the door
const ELBOW := 0.15          # half the width of somebody standing
const BIGGEST := 8           # squares along a side
const STRETCH := 2           # one steward can look after this many times a standard room's custom
const SLOWER := 0.25         # and takes this much longer over each at the most

# piece -> [name, price, the floor it covers: left, right, back, front], in squares from its middle
const CATALOGUE := {
	"checkin": ["Check-in desk", 540, -0.8, 0.8, -0.23, 0.23], "cases": ["Lost luggage", 20, -0.23, 0.17, -0.11, 0.11],
	"bed": ["Bed", 260, -0.32, 0.32, -0.66, 0.58], "locker": ["Night table", 40, -0.12, 0.12, -0.12, 0.12],
	"diner": ["Table for two", 750, -0.77, 0.77, -0.36, 0.36], "hotplate": ["Hot plate", 240, -1.5, 1.5, -0.31, 0.31],
	"plant": ["Potted palm", 40, -0.26, 0.26, -0.26, 0.26],
	"cubicle": ["Cubicle", 170, -0.45, 0.45, -0.45, 0.5], "basin": ["Basin", 60, -0.2, 0.2, -0.15, 0.15],
	"stool": ["Bar stool", 300, -0.28, 0.28, -0.16, 0.16], "barback": ["Bottle shelves", 200, -1.2, 1.2, -0.16, 0.17], "bartop": ["Bar counter", 280, -1.22, 1.22, -0.22, 0.22],
	"stage": ["Stage", 500, -2.36, 2.36, -0.75, 0.76], "stall": ["Seat", 220, -0.27, 0.27, -0.19, 0.27], "wings": ["Prompt corner", 20, -0.03, 0.27, -0.45, -0.19],
	"shelves": ["Souvenir shelves", 1200, -0.8, 0.8, -0.2, 0.13], "till": ["Till", 200, -0.44, 0.44, -0.21, 0.21],
	"teddies": ["Teddy bears", 120, -0.17, 0.34, -0.11, 0.22], "postcards": ["Postcards", 60, -0.14, 0.14, -0.14, 0.14],
	"pool": ["Swimming pool", 1860, -1.75, 1.82, -1.39, 1.39], "plunge": ["Plunge pool", 800, -0.85, 0.85, -0.85, 0.85],
	"lounger": ["Sun lounger", 90, -0.26, 0.26, -0.62, 0.62], "parasol": ["Parasol", 120, -0.2, 0.2, -0.2, 0.2],
	"messtable": ["Mess table", 780, -0.9, 0.9, -0.55, 0.55], "urn": ["Tea urn", 120, -0.25, 0.25, -0.2, 0.24],
	"tourdesk": ["Tour desk", 900, -0.75, 0.75, -0.21, 0.21], "globe": ["Globe", 60, -0.2, 0.2, -0.19, 0.19],
	"cabinet": ["Glass cabinet", 680, -0.4, 0.4, -0.2, 0.2], "scent": ["Scent table", 120, -0.22, 0.22, -0.22, 0.22],
	"roulette": ["Roulette", 1600, -0.8, 0.8, -0.4, 0.4], "cards": ["Card table", 1820, -0.76, 0.78, -0.52, 0.75], "slot": ["Slot machine", 500, -0.24, 0.24, -0.17, 0.17],
	"sickbed": ["Sick bed", 720, -0.29, 0.29, -0.58, 0.58], "screen": ["Screen", 60, -0.08, 0.08, -0.52, 0.48],
	"nursedesk": ["Nurse's desk", 220, -0.44, 0.44, -0.21, 0.21], "trolley": ["Trolley", 60, -0.2, 0.2, -0.14, 0.14],
	"double": ["Double bed", 2500, -0.61, 0.61, -0.66, 0.58], "ice": ["Champagne", 160, -0.24, 0.24, -0.24, 0.24],
	"armchair": ["Armchair", 240, -0.3, 0.3, -0.27, 0.24], "lamp": ["Lamp", 160, -0.19, 0.19, -0.18, 0.18],
	"couch": ["Couch", 1500, -0.28, 0.28, -0.57, 0.57], "hottub": ["Hot tub", 1800, -0.63, 0.63, -0.63, 0.63],
	"spadesk": ["Spa desk", 640, -0.54, 0.54, -0.2, 0.2], "towels": ["Towels", 100, -0.25, 0.25, -0.2, 0.2], "candles": ["Candles", 120, -0.2, 0.2, -0.2, 0.2],
	"captains": ["The Captain's Table", 7700, -1.4, 1.4, -0.84, 0.84], "captain": ["The Captain", 900, -0.27, 0.27, -0.36, 0.47], "sideboard": ["Sideboard", 800, -0.39, 0.39, -0.2, 0.2],
}
# room -> [a square of its floor and walls, the shortest and longest it may be, what the shelf offers, what it cannot open without (any one of each)]
const PLANS := {
	"checkin": [60, 2, 2, ["checkin", "cases", "plant"], [["checkin"]]],
	"cabins": [70, 2, 2, ["bed", "locker", "plant"], [["bed"]]],
	"buffet": [60, 3, 4, ["hotplate", "diner", "plant"], [["hotplate"], ["diner"]]],
	"toilet": [50, 2, 2, ["cubicle", "basin", "plant"], [["cubicle"], ["basin"]]],
	"bar": [70, 2, 3, ["barback", "bartop", "stool", "plant"], [["barback"], ["bartop"], ["stool"]]],
	"theatre": [70, 3, 5, ["stage", "stall", "wings", "plant"], [["stage"], ["stall"]]],
	"shop": [70, 2, 3, ["shelves", "till", "teddies", "postcards", "plant"], [["shelves"], ["till"]]],
	"pool": [50, 2, 3, ["pool", "plunge", "lounger", "parasol", "plant"], [["pool", "plunge"]]],
	"mess": [50, 2, 2, ["messtable", "urn", "plant"], [["messtable"]]],
	"desk": [60, 2, 2, ["tourdesk", "globe", "plant"], [["tourdesk"]]],
	"boutique": [80, 2, 3, ["cabinet", "till", "scent", "plant"], [["cabinet"], ["till"]]],
	"casino": [90, 2, 3, ["roulette", "cards", "slot", "plant"], [["cards", "roulette", "slot"]]],
	"sickbay": [70, 2, 3, ["sickbed", "nursedesk", "screen", "trolley", "plant"], [["sickbed"], ["nursedesk"]]],
	"suite": [150, 2, 3, ["double", "armchair", "ice", "lamp", "plant"], [["double"], ["armchair"]]],
	"spa": [150, 3, 3, ["couch", "spadesk", "hottub", "towels", "candles", "plant"], [["couch"], ["spadesk"], ["hottub"]]],
	"table": [160, 3, 5, ["captains", "captain", "sideboard", "lamp", "plant"], [["captains"], ["captain"], ["sideboard"]]],
}
const ONE := ["stage", "wings", "double", "captains", "captain", "spadesk", "nursedesk", "barback", "hotplate", "till", "hottub"]      # one to a room
const SERVES := {"roulette": 2, "cards": 3}      # fewer than can crowd round it


# ---------------------------------------------------------------- what a room is worth, and does
static func stock(piece: String) -> String:
	# A piece as the catalogue lists it: the four beds differ only in their quilts.
	return "bed" if piece.begins_with("bed") else piece


static func title(piece: String) -> String:
	return CATALOGUE[stock(piece)][0]


static func price_of(piece: String) -> float:
	return float(CATALOGUE[stock(piece)][1])


static func recipe(type: String) -> Array:
	# The furniture of a standard room, without the sign on the wall, which belongs to the wall.
	return Pieces.ROOMS[type].filter(func(it): return not it[0].begins_with("sign_")).duplicate(true)


static func price(type: String, size: Vector2i, kit: Array) -> float:
	var sum: float = float(PLANS[type][0]) * size.x * size.y
	for it in kit:
		sum += price_of(it[0])
	return sum


static func places(piece: String) -> int:
	return int(SERVES.get(piece, Pieces.SEATS.get(piece, []).size()))


static func seats(kit: Array) -> int:
	var n := 0
	for it in kit:
		n += places(it[0])
	return n


static func serves(type: String, kit: Array, standard: int, staffed: bool) -> int:
	# How many it sees to at a time: a place for each seat, up to what one steward can manage.
	return mini(seats(kit), standard * STRETCH) if staffed else seats(kit)


static func pace(cap: int, standard: int, staffed: bool) -> float:
	# How much longer each visit takes in a room bigger than the steward's training covered.
	return 1.0 + SLOWER * clampf(float(cap) / standard - 1.0, 0.0, 1.0) if staffed else 1.0


static func upkeep(standard: float, cap: int, places_: int) -> float:
	# Running costs go with the custom, and even a small room has its lamps lit.
	return snappedf(standard * maxf(0.5, float(cap) / places_), 1.0)


static func missing(type: String, kit: Array) -> Array:
	# What it cannot open without, by name.
	var out: Array = []
	for any in PLANS[type][4]:
		if not kit.any(func(it): return any.has(stock(it[0]))):
			out.append(title(any[0]).to_lower() if any.size() == 1 else ("a game to play" if type == "casino" else "water"))
	return out


static func fits_type(type: String, size: Vector2i) -> String:
	# Why a room of this kind cannot be this size, or "".
	var a: int = PLANS[type][1]
	var b: int = PLANS[type][2]
	if mini(size.x, size.y) < a or maxi(size.x, size.y) < b:
		return "At least %d by %d squares" % [maxi(a, b), a]
	if maxi(size.x, size.y) > BIGGEST:
		return "No more than %d squares along a side" % BIGGEST
	return ""


# ---------------------------------------------------------------- where a piece may stand
static func floor_of(it: Array) -> Rect2:
	# The floor a piece covers, turned the way it stands.
	var c: Array = CATALOGUE[stock(it[0])]
	var at := Vector2(it[1], it[2])
	var a: Vector2 = Pieces.turned(at, it[3], Vector2(c[2], c[4]))
	var b: Vector2 = Pieces.turned(at, it[3], Vector2(c[3], c[5]))
	return Rect2(a, Vector2.ZERO).expand(b)


static func standing(it: Array) -> Array:
	# Where people stand to use it or to work it, rather than sit in it.
	var out: Array = []
	for s in Pieces.SEATS.get(it[0], []):
		if s[4] == "stand":
			out.append(Pieces.turned(Vector2(it[1], it[2]), it[3], Vector2(s[0], s[2])))
	if Pieces.POSTS.has(it[0]):
		out.append(Pieces.turned(Vector2(it[1], it[2]), it[3], Vector2(Pieces.POSTS[it[0]][0], Pieces.POSTS[it[0]][1])))
	return out


static func doorstep(size: Vector2i, door: int, gap: int) -> Rect2:
	# The floor just inside the door.
	var at: float = gap + 0.1
	return [Rect2(at, size.y - DOOR_DEEP, 0.8, DOOR_DEEP), Rect2(0, at, DOOR_DEEP, 0.8), Rect2(at, 0, 0.8, DOOR_DEEP), Rect2(size.x - DOOR_DEEP, at, DOOR_DEEP, 0.8)][door]


static func overlap(a: Rect2, b: Rect2) -> bool:
	return a.grow(-0.011).intersects(b.grow(-0.011))      # touching is not overlapping


static func refusal(type: String, size: Vector2i, door: int, gap: int, kit: Array, it: Array) -> String:
	# Why a piece may not stand there with the others where they are, or "".
	var mine: Rect2 = floor_of(it)
	if not Rect2(Vector2.ONE * EDGE, Vector2(size) - Vector2.ONE * EDGE * 2.0).grow(0.011).encloses(mine):
		return "Too close to the wall"
	if overlap(mine, doorstep(size, door, gap)):
		return "Leave the doorway clear"
	if ONE.has(it[0]) and kit.any(func(other): return other[0] == it[0]):
		return "One is enough"
	var here: Array = standing(it)
	var inside := Rect2(Vector2.ONE * EDGE, Vector2(size) - Vector2.ONE * EDGE * 2.0).grow(-0.08)
	for p in here:
		if not inside.has_point(p):
			return "Nobody could stand at it"
	for other in kit:
		var theirs: Rect2 = floor_of(other)
		if overlap(mine, theirs):
			return "In the way: %s" % title(other[0]).to_lower()
		for p in here:
			if theirs.grow(ELBOW - 0.02).has_point(p):
				return "Nobody could stand at it"
		for p in standing(other):
			for q in here:
				if p.distance_to(q) < ELBOW * 2.0 - 0.01:
					return "Somebody stands there"
			if mine.grow(ELBOW - 0.02).has_point(p):
				return "Somebody stands there"
	if it[0] == "stool" and not kit.any(func(other): return other[0] == "bartop" and at_bar(it, other)):
		return "Stools go along the front of the bar"
	if it[0] == "stall" and kit.any(func(other): return other[0] == "stage" and not at_stage(it, other)):
		return "Seats go in front of the stage"
	var cut: Array = boxed_in(size, door, gap, kit + [it])
	if not cut.is_empty():
		return "Nobody could get to the %s" % title(cut[0]).to_lower().trim_prefix("the ")
	return ""


static func at_bar(stool: Array, bar: Array) -> bool:
	# On the customers' side of it, facing it, and near enough to lean on.
	var to: Vector2 = (Vector2(stool[1], stool[2]) - Vector2(bar[1], bar[2])).rotated(deg_to_rad(bar[3]))
	return is_equal_approx(fposmod(stool[3], 360.0), fposmod(bar[3], 360.0)) and absf(to.x) < 1.25 and to.y > 0.3 and to.y < 0.65


static func at_stage(stall: Array, stage: Array) -> bool:
	# In front of it, and facing it.
	return is_equal_approx(fposmod(stall[3], 360.0), fposmod(stage[3], 360.0)) and (Vector2(stall[1], stall[2]) - Vector2(stage[1], stage[2])).rotated(deg_to_rad(stage[3])).y > 0.9


static func boxed_in(size: Vector2i, door: int, gap: int, kit: Array) -> Array:
	# The pieces with places at them that nobody can walk up to from the door.
	var w: int = size.x * 10
	var h: int = size.y * 10
	var full := PackedByteArray()
	full.resize(w * h)
	for x in w:
		full[x] = 1
		full[(h - 1) * w + x] = 1
	for y in h:
		full[y * w] = 1
		full[y * w + w - 1] = 1
	for it in kit:
		var r: Rect2 = floor_of(it).grow(0.0 if it[0] in ["stall", "stool", "slot"] else 0.05)      # people squeeze along a row of seats
		for y in range(maxi(0, ceili(r.position.y * 10 - 0.5)), mini(h, ceili(r.end.y * 10 - 0.5))):
			for x in range(maxi(0, ceili(r.position.x * 10 - 0.5)), mini(w, ceili(r.end.x * 10 - 0.5))):
				full[y * w + x] = 1
	var step: Rect2 = doorstep(size, door, gap)
	var todo := PackedInt32Array()
	for y in range(int(step.position.y * 10), int(step.end.y * 10)):
		for x in range(int(step.position.x * 10), int(step.end.x * 10)):
			if full[y * w + x] == 0:
				full[y * w + x] = 2
				todo.append(y * w + x)
	while not todo.is_empty():
		var c: int = todo[-1]
		todo.remove_at(todo.size() - 1)
		for n in [c + 1, c - 1, c + w, c - w]:
			if full[n] == 0:
				full[n] = 2
				todo.append(n)
	var out: Array = []
	for it in kit:
		if places(it[0]) == 0:
			continue
		var r: Rect2 = floor_of(it).grow(0.2)
		var found := false
		for y in range(maxi(0, int(r.position.y * 10)), mini(h, ceili(r.end.y * 10))):
			for x in range(maxi(0, int(r.position.x * 10)), mini(w, ceili(r.end.x * 10))):
				if full[y * w + x] == 2:
					found = true
					break
			if found:
				break
		if not found:
			out.append(it[0])
	return out


static func snap(size: Vector2i, piece: String, at: Vector2, turned: float) -> Array:
	# The piece on the nearest tenth of a square, pushed back inside the walls if it only just crosses them.
	var it: Array = [piece, snappedf(at.x, STEP), snappedf(at.y, STEP), turned]
	var r: Rect2 = floor_of(it)
	it[1] += maxf(0.0, EDGE - r.position.x) - maxf(0.0, r.end.x - (size.x - EDGE))
	it[2] += maxf(0.0, EDGE - r.position.y) - maxf(0.0, r.end.y - (size.y - EDGE))
	it[1] = snappedf(it[1], 0.01)
	it[2] = snappedf(it[2], 0.01)
	return it


static func settle(type: String, size: Vector2i, door: int, gap: int, kit: Array, piece: String, at: Vector2, turned: float) -> Array:
	# Where the piece in the hand would go: under the pointer, or the nearest place within reach of it where it may stand.
	if piece == "stool" or piece == "stall":      # these turn themselves to the bar, or the stage
		for it in kit:
			if it[0] == ("bartop" if piece == "stool" else "stage"):
				turned = it[3]
	var first: Array = snap(size, piece, at, turned)
	if refusal(type, size, door, gap, kit, first) == "":
		return first
	for ring in range(1, 5):
		var best: Array = []
		var near := INF
		for i in 8:
			var to: Array = snap(size, piece, at + Vector2.from_angle(i * TAU / 8) * ring * STEP, turned)
			var far: float = Vector2(to[1], to[2]).distance_to(at)
			if far < near and refusal(type, size, door, gap, kit, to) == "":
				near = far
				best = to
		if not best.is_empty():
			return best
	return first


# ---------------------------------------------------------------- furnishing it without being asked
static func fill(type: String, size: Vector2i, door: int, gap: int, kit: Array, purse: float = INF, most: int = 0) -> Array:
	# The same furniture with what is missing put in, then as many places as will go, up to `most` and the money in hand.
	var out: Array = kit.duplicate(true)
	var left: float = purse
	for any in PLANS[type][4]:
		if not out.any(func(it): return any.has(stock(it[0]))):
			for p in any:
				var it: Array = first_place(type, size, door, gap, out, p) if price_of(p) <= left else []
				if not it.is_empty():
					it.pop_back()
					out.append(it)
					left -= price_of(p)
					break
	for p in PLANS[type][3]:
		if places(p if p != "bed" else "bed0") == 0 or ONE.has(p):
			continue
		var from := 0      # where there was no room a moment ago there is none now
		while price_of(p) <= left and (most <= 0 or seats(out) < most):
			var it: Array = first_place(type, size, door, gap, out, p, from)
			if it.is_empty():
				break
			from = it.pop_back()
			out.append(it)
			left -= price_of(p)
	return out


static func most_useful(standard: int, staffed: bool) -> int:
	# The most places worth paying for: past this the steward cannot keep up. 0 is no limit.
	return standard * STRETCH if staffed else 0


static func quilted(piece: String, kit: Array) -> String:
	# The next bed along has another quilt.
	return "bed%d" % (kit.filter(func(it): return stock(it[0]) == "bed").size() % 4) if piece == "bed" else piece


static func first_place(type: String, size: Vector2i, door: int, gap: int, kit: Array, stocked: String, from: int = 0) -> Array:
	# The first place it will go, looking along the back wall and then nearer: facing us, then sideways, then away. The try it was
	# found at comes last in the list, to carry on from.
	var piece: String = quilted(stocked, kit)
	var across: int = size.x * 5 - 1
	var tries: int = across * (size.y * 5 - 1)
	for n in range(from, tries * 4):
		var i: int = n % tries
		var it: Array = snap(size, piece, Vector2(i % across + 1, int(float(i) / across) + 1) * 0.2, [0.0, 90.0, 270.0, 180.0][int(float(n) / tries)])
		if refusal(type, size, door, gap, kit, it) == "":
			return it + [n]
	return []


# ---------------------------------------------------------------- saves
static func clean(type: String, size: Vector2i, door: int, gap: int, raw) -> Array:
	# Furniture from a save: every piece the catalogue knows, where the rules allow it. Anything else is left out.
	var out: Array = []
	if not (raw is Array):
		return out
	var bars: Array = raw.filter(func(it): return it is Array and not it.is_empty() and it[0] is String and it[0] == "bartop")
	for it in bars + raw.filter(func(it): return not bars.has(it)):      # the bar before its stools
		if not (it is Array) or it.size() < 4 or not (it[0] is String) or not CATALOGUE.has(stock(it[0])) or not PLANS[type][3].has(stock(it[0])) or out.size() >= 200:
			continue
		if stock(it[0]) == "bed" and not Pieces.SEATS.has(it[0]):
			continue
		var ok := true
		for i in 3:
			ok = ok and (it[i + 1] is float or it[i + 1] is int) and is_finite(float(it[i + 1]))
		if not ok:
			continue
		var piece: Array = [it[0], snappedf(clampf(float(it[1]), 0.0, size.x), 0.01), snappedf(clampf(float(it[2]), 0.0, size.y), 0.01), float(posmod(roundi(float(it[3]) / 90.0), 4) * 90)]
		var usual: Array = standard_place(type, size, piece)
		if not usual.is_empty():
			out.append(usual)
		elif refusal(type, size, door, gap, out, piece) == "":
			out.append(piece)
	return out


static func standard_place(type: String, size: Vector2i, it: Array) -> Array:
	# A piece still where the standard room has it needs no leave to stand there. The recipe's own line for it, or [].
	for s in Pieces.ROOMS[type]:
		if s[0] == it[0] and is_equal_approx(s[1], it[1]) and is_equal_approx(s[2], it[2]) and Rect2(Vector2.ZERO, size).grow(EDGE).encloses(floor_of(s)):
			return s.duplicate()
	return []


static func fault(type: String, size: Vector2i, door: int, gap: int, kit: Array) -> String:
	# What is wrong with a finished plan: something in the doorway since the door moved, or stools with no bar to stand at.
	for i in kit.size():
		if overlap(floor_of(kit[i]), doorstep(size, door, gap)):
			return "In the doorway: %s" % title(kit[i][0]).to_lower()
		if standard_place(type, size, kit[i]).is_empty():
			var why: String = refusal(type, size, door, gap, kit.filter(func(it): return it != kit[i]), kit[i])
			if why != "":
				return why
	return ""
