extends RefCounted

static var seeded := false      # --seed: roll_mix draws its seed from the global stream
# Cruise Shipulator - passenger types: who books, and what they want once aboard.
# Pure data and static functions: no nodes, no state, no hidden randomness (anything
# random is passed in as an RNG or a float).
# Use it with:  const PaxTypes = preload("res://scripts/passenger_types.gd")
#
# ---------------------------------------------------------------------------------
# MODIFIER KEYS. get_type(id) returns a Dictionary holding EVERY key below.
# "Neutral" is the value that reproduces the game as it was before types existed;
# default_type() ("regular") has every modifier neutral.
#
#   id        String   the type id ("pensioner", "family", ...).
#   name      String   funny full name, for tooltips and the planner.
#   short     String   one-word label for the HUD summary ("Pensioners").
#   crowd     String   lower-case plural used inside sentences ("pensioners").
#   desc      String   one-line description.
#   tag       String   one letter to draw on the placeholder sprite.
#   color     Color    sprite colour (draw it as a ring or body; mood can stay the fill).
#   lines     Array    3-5 type-specific thought-bubble / complaint Strings.
#
#   decay     Dictionary need -> multiplier (keys food, loo, fun, rest, shop). Neutral 1.0.
#             Multiplies game.gd DECAY[k] in step_pax():
#               needs[k] -= DECAY[k] * decay[k] * dt
#   speed     float. Neutral 1.0. Multiplies the walking speed rolled in
#             spawn_passenger(): p.speed = randf_range(52, 72) * speed
#   patience  float. Neutral 1.0. Multiplies PATIENCE in step_queue():
#               elif p.wait > PATIENCE * patience
#             (also sensible on the 15 s check-in grumble threshold).
#   spend     float. Neutral 1.0. Multiplies the venue price paid in leave_room(),
#             after the provisions price_mult: price *= spend. Above 1 = tips and extras.
#   pref      Dictionary room type -> weight (keys buffet, toilet, bar, theatre, shop,
#             pool, cabins). Neutral 1.0. Read it with pref(id, room_type), which gives
#             1.0 for room types this table has never heard of. Two uses:
#               pick_room(): s -= room_bias(id, r.type)      (= (pref - 1) * PREF_WALK
#                            tiles: how much further they will walk for a favourite)
#               leave_room(): joy = JOY[r.type] * pref       (before the provisions bonus)
#   dirt_tolerance  float. Neutral 1.0. Multiplies FILTHY in leave_room():
#               if r.dirt > FILTHY * dirt_tolerance: complain(...)
#             Below 1 = fussy, above 1 = has seen worse.
#   mess      float. Neutral 1.0. Multiplies the dirt they leave in leave_room():
#               r.dirt += DIRT[r.type] * mess
#   shore_go  float. Neutral 1.0. Multiplies the 0.8 chance of going ashore at all in
#             plan_shore_leave(). Use shore_chances(id) for the clamped numbers.
#   shore_paid  float. Neutral 1.0. Multiplies the chance that someone who does go
#             ashore buys a paid excursion (0.55 / 0.8 = 0.6875 today). shore_chances().
#   exc_risk  float -1..1. Neutral 0.0. Taste for risky excursions (+ thrill seekers,
#             - "is there a handrail?"). Used by excursion_score().
#   exc_price float -1..1. Neutral 0.0. Taste for expensive excursions (+ only the
#             best will do, - the free walking tour). Used by excursion_score(), which
#             replaces `float(ex["appeal"]) * randf()` in plan_shore_leave().
#   fare      float. Neutral 1.0. Multiplies the quoted ticket price this passenger
#             pays: in start_voyage() v_tickets = sum(ticket_price * fare), and in
#             leave_ship() the refund is that passenger's own fare.
#   fuss      float. Neutral 1.0. Multiplies the happiness hit of every complaint in
#             complain(): p.happy -= hit * fuss. High = writes to head office.
#   price_sens  float. Neutral 1.0. NOT an onboard modifier: how strongly the ticket
#             price level changes how many of them book (mix_weights multiplies their
#             weight by price_level ^ -price_sens). Negative = dearer is more exclusive.
#
# ---------------------------------------------------------------------------------
# THE MIX. mix_weights(ctx) reads exactly these ctx keys (all optional):
#   regions      Array of region ids ("tropics", "ruins", "fjords"), one entry per port
#                call (repeats count; [] means a cruise to nowhere).
#   days         int    length of the cruise in days (default 3).
#   appeal       float  Ports.itinerary_appeal(stops), 0..100 (default 50).
#   price_level  float  ticket price / the normal quote; 1.0 = normal (default 1.0).
#   reputation   float  0..100 (default 60).
#   rooms        Dictionary room type -> count built (default {}; missing type = 0).
# make_ctx(stops, price_level, reputation, rooms) builds one from an itinerary.

const DEFAULT_ID := "regular"
const NEEDS := ["food", "loo", "fun", "rest", "shop"]
const PREF_ROOMS := ["buffet", "toilet", "bar", "theatre", "shop", "pool", "cabins"]
const PREF_WALK := 10.0          # tiles of extra walk a pref of 2.0 is worth in pick_room
const BASE_ASHORE := 0.8         # today's chance of leaving the ship on a port day
const BASE_PAID := 0.6875        # today's chance an ashore passenger buys an excursion
const MAX_CHANCE := 0.97
const MIN_SHARE := 0.03          # no type ever falls below this share of the bookings
const MAX_SHARE := 0.60          # nor rises above this
const ORDER := ["pensioner", "family", "party", "roller", "culture", "pincher"]

const TYPES := {
	"regular": {
		"id": "regular", "name": "Perfectly Ordinary Passengers", "short": "Regulars", "crowd": "ordinary passengers",
		"desc": "No strong feelings about anything. The control group.",
		"tag": "R", "color": Color(0.85, 0.85, 0.85),
		"lines": ["This is fine", "Is it lunch yet?", "Nice boat"],
		"decay": {"food": 1.0, "loo": 1.0, "fun": 1.0, "rest": 1.0, "shop": 1.0},
		"speed": 1.0, "patience": 1.0, "spend": 1.0,
		"pref": {"buffet": 1.0, "toilet": 1.0, "bar": 1.0, "theatre": 1.0, "shop": 1.0, "pool": 1.0, "cabins": 1.0},
		"dirt_tolerance": 1.0, "mess": 1.0, "shore_go": 1.0, "shore_paid": 1.0,
		"exc_risk": 0.0, "exc_price": 0.0, "fare": 1.0, "fuss": 1.0, "price_sens": 1.0,
	},
	"pensioner": {
		"id": "pensioner", "name": "The Blue Rinse Brigade", "short": "Pensioners", "crowd": "pensioners",
		"desc": "Slow, patient and loyal to the matinee. Need a loo every forty yards and notice every crumb.",
		"tag": "P", "color": Color(0.72, 0.62, 0.92),
		"lines": ["Is it far to the toilets?", "In my day queues were longer", "Ooh, a matinee!", "This carpet needs a hoover", "Mind my hip, dear"],
		"decay": {"food": 0.9, "loo": 1.15, "fun": 0.7, "rest": 1.4, "shop": 1.0},
		"speed": 0.75, "patience": 1.6, "spend": 0.9,
		"pref": {"buffet": 1.2, "toilet": 1.0, "bar": 0.8, "theatre": 1.6, "shop": 1.1, "pool": 0.6, "cabins": 1.0},
		"dirt_tolerance": 0.6, "mess": 0.6, "shore_go": 0.85, "shore_paid": 1.2,
		"exc_risk": -0.8, "exc_price": 0.0, "fare": 1.1, "fuss": 0.9, "price_sens": 0.6,
	},
	"family": {
		"id": "family", "name": "Sticky-Fingered Families", "short": "Families", "crowd": "families",
		"desc": "Live in the pool, eat like locusts, cannot queue for toffee and leave jam on everything.",
		"tag": "F", "color": Color(1.0, 0.6, 0.2),
		"lines": ["Are we there yet?", "Mum, I need a wee. NOW", "Where's the pool?!", "He started it", "We've lost Kevin again"],
		"decay": {"food": 1.3, "loo": 1.2, "fun": 1.3, "rest": 0.9, "shop": 1.5},
		"speed": 0.9, "patience": 0.7, "spend": 0.95,
		"pref": {"buffet": 1.3, "toilet": 1.0, "bar": 0.5, "theatre": 1.0, "shop": 1.2, "pool": 1.7, "cabins": 1.0},
		"dirt_tolerance": 1.3, "mess": 1.6, "shore_go": 1.1, "shore_paid": 0.9,
		"exc_risk": -0.4, "exc_price": -0.5, "fare": 0.95, "fuss": 1.0, "price_sens": 1.2,
	},
	"party": {
		"id": "party", "name": "The Stag & Hen Stampede", "short": "Party", "crowd": "stag and hen parties",
		"desc": "Matching T-shirts, bottomless thirst. Great for the bar takings, terrible for the carpets.",
		"tag": "S", "color": Color(1.0, 0.3, 0.65),
		"lines": ["WOOOOO!", "Same again, barman", "Has anyone seen Gary?", "What's a theatre?", "Shots! Shots! Shots!"],
		"decay": {"food": 1.0, "loo": 1.3, "fun": 1.6, "rest": 0.6, "shop": 0.6},
		"speed": 1.2, "patience": 0.7, "spend": 1.3,
		"pref": {"buffet": 0.9, "toilet": 1.0, "bar": 1.8, "theatre": 0.5, "shop": 0.6, "pool": 1.4, "cabins": 1.0},
		"dirt_tolerance": 1.8, "mess": 1.6, "shore_go": 0.9, "shore_paid": 1.1,
		"exc_risk": 0.9, "exc_price": 0.2, "fare": 0.9, "fuss": 0.8, "price_sens": 1.0,
	},
	"roller": {
		"id": "roller", "name": "Platinum Poseurs", "short": "High Rollers", "crowd": "high rollers",
		"desc": "Pay double for everything and expect it yesterday. One smudge and they summon a lawyer.",
		"tag": "H", "color": Color(1.0, 0.84, 0.25),
		"lines": ["Do you know who I am?", "I do not queue", "Is this the VIP entrance?", "My other ship is a yacht", "Fetch the manager"],
		"decay": {"food": 1.0, "loo": 1.0, "fun": 1.1, "rest": 1.0, "shop": 1.6},
		"speed": 1.0, "patience": 0.55, "spend": 1.45,
		"pref": {"buffet": 0.7, "toilet": 1.0, "bar": 1.3, "theatre": 1.2, "shop": 1.8, "pool": 0.8, "cabins": 1.0},
		"dirt_tolerance": 0.6, "mess": 0.8, "shore_go": 1.0, "shore_paid": 1.4,
		"exc_risk": 0.2, "exc_price": 0.9, "fare": 1.15, "fuss": 1.4, "price_sens": -1.0,
	},
	"culture": {
		"id": "culture", "name": "Culture Vultures", "short": "Culture", "crowd": "culture vultures",
		"desc": "Here for the ruins and the recital. Spend handsomely ashore, sniff loudly at the pool.",
		"tag": "C", "color": Color(0.2, 0.7, 0.65),
		"lines": ["Is there a lecture programme?", "Actually, it's pronounced...", "How terribly vulgar", "I've read about this", "Where is the string quartet?"],
		"decay": {"food": 0.9, "loo": 1.0, "fun": 1.0, "rest": 1.0, "shop": 1.2},
		"speed": 1.1, "patience": 0.9, "spend": 1.0,
		"pref": {"buffet": 1.0, "toilet": 1.0, "bar": 0.8, "theatre": 1.8, "shop": 1.2, "pool": 0.5, "cabins": 1.0},
		"dirt_tolerance": 0.8, "mess": 0.8, "shore_go": 1.2, "shore_paid": 1.4,
		"exc_risk": -0.2, "exc_price": 0.4, "fare": 1.08, "fuss": 1.3, "price_sens": 0.3,
	},
	"pincher": {
		"id": "pincher", "name": "Bargain Barnacles", "short": "Pinchers", "crowd": "penny-pinchers",
		"desc": "Booked on a voucher, brought their own teabags. Will queue all day and buy nothing.",
		"tag": "B", "color": Color(0.55, 0.65, 0.4),
		"lines": ["HOW much?!", "I've got a coupon for that", "Is the water free?", "I'll just have a look", "We had sandwiches in the cabin"],
		"decay": {"food": 1.3, "loo": 1.0, "fun": 0.8, "rest": 1.0, "shop": 0.4},
		"speed": 1.0, "patience": 1.4, "spend": 0.6,
		"pref": {"buffet": 1.5, "toilet": 1.0, "bar": 0.6, "theatre": 0.7, "shop": 0.5, "pool": 1.3, "cabins": 1.0},
		"dirt_tolerance": 1.5, "mess": 1.0, "shore_go": 1.1, "shore_paid": 0.4,
		"exc_risk": 0.0, "exc_price": -0.9, "fare": 0.85, "fuss": 0.6, "price_sens": 2.5,
	},
	# Not in ORDER: nobody books this type through the mix. They book a Suite (scripts/suites.gd),
	# one for every Suite bed the ship's reputation sells, and with no Suite aboard there are none.
	"swell": {
		"id": "swell", "name": "The Frightfully Grand", "short": "Swells", "crowd": "swells",
		"desc": "Booked the Suite and brought the pearls. Spend double, wait for nothing, and have the ear of everyone who matters.",
		"tag": "G", "color": Color(0.58, 0.3, 0.72),
		"lines": ["One simply does not queue", "Is there a quieter deck?", "Charge it to the Suite", "Where is my steward?", "We usually winter in Antibes"],
		"decay": {"food": 0.9, "loo": 1.0, "fun": 1.0, "rest": 1.1, "shop": 1.6},
		"speed": 0.95, "patience": 0.6, "spend": 2.0,
		"pref": {"buffet": 0.8, "toilet": 1.0, "bar": 1.3, "theatre": 1.4, "shop": 1.8, "pool": 0.8, "cabins": 1.0},
		"dirt_tolerance": 0.5, "mess": 0.6, "shore_go": 1.0, "shore_paid": 1.4,
		"exc_risk": 0.0, "exc_price": 0.9, "fare": 2.5, "fuss": 1.4, "price_sens": -1.0,
	},
}

# What draws each type to a cruise. Used only by mix_weights / mix_reasons.
#   base    share before anything else is known.
#   region  multiplier per region of the port calls (averaged over the calls);
#           "nowhere" is used when there are no port calls at all.
#   days    exponent on (days / 4): positive likes long cruises, negative short ones.
#   appeal  exponent on (appeal / 50): positive wants a dazzling brochure.
#   rep     exponent on (reputation / 60): positive wants a ship with a good name.
#   rooms   room type -> [multiplier if there is none, bonus per room, rooms that count].
# The price exponent is the type's own "price_sens" modifier.
const MIX := {
	"pensioner": {"base": 1.0, "region": {"tropics": 0.7, "ruins": 1.2, "fjords": 2.2, "nowhere": 0.8},
		"days": 0.7, "appeal": 0.2, "rep": 0.5,
		"rooms": {"theatre": [0.6, 0.25, 2]}},
	"family": {"base": 1.0, "region": {"tropics": 1.7, "ruins": 0.7, "fjords": 0.5, "nowhere": 1.0},
		"days": -0.3, "appeal": 0.1, "rep": 0.3,
		"rooms": {"pool": [0.4, 0.35, 2], "buffet": [0.8, 0.1, 2]}},
	"party": {"base": 1.0, "region": {"tropics": 1.6, "ruins": 0.8, "fjords": 0.4, "nowhere": 1.8},
		"days": -0.9, "appeal": -0.2, "rep": -0.3,
		"rooms": {"bar": [0.3, 0.3, 3], "pool": [0.8, 0.15, 2]}},
	"roller": {"base": 0.8, "region": {"tropics": 1.0, "ruins": 1.1, "fjords": 1.3, "nowhere": 0.5},
		"days": 0.3, "appeal": 0.8, "rep": 1.2,
		"rooms": {"shop": [0.5, 0.25, 2], "theatre": [0.75, 0.1, 2], "bar": [0.7, 0.1, 2]}},
	"culture": {"base": 0.9, "region": {"tropics": 0.5, "ruins": 2.4, "fjords": 1.2, "nowhere": 0.3},
		"days": 0.5, "appeal": 0.6, "rep": 0.6,
		"rooms": {"theatre": [0.35, 0.4, 2]}},
	"pincher": {"base": 1.0, "region": {"tropics": 1.2, "ruins": 0.9, "fjords": 0.7, "nowhere": 1.6},
		"days": -0.5, "appeal": -0.5, "rep": -0.8,
		"rooms": {"buffet": [0.7, 0.15, 2]}},
}

const REGION_ADJ := {"tropics": "Tropical", "ruins": "Ruin-hopping", "fjords": "Fjord"}
const ROOM_WORD := {"buffet": "buffet", "bar": "bar", "theatre": "theatre", "shop": "gift shop", "pool": "pool", "toilet": "toilets", "cabins": "cabins"}


# ================================================================ the type table

# The bookable type ids, in a fixed order. default_type() is not among them.
static func ids() -> Array:
	return ORDER.duplicate()


# The all-neutral type id: behaves exactly like a passenger did before types existed.
static func default_type() -> String:
	return DEFAULT_ID


# The full modifier Dictionary for a type (a copy: safe to edit). Unknown ids give
# the default type, so old saves and tests never crash.
static func get_type(id: String) -> Dictionary:
	if TYPES.has(id):
		var t: Dictionary = TYPES[id]
		return t.duplicate(true)
	var d: Dictionary = TYPES[DEFAULT_ID]
	return d.duplicate(true)


static func _raw(id: String) -> Dictionary:
	var t: Dictionary = TYPES[id] if TYPES.has(id) else TYPES[DEFAULT_ID]
	return t


# Preference weight of a type for a room type; 1.0 for rooms the table does not list.
static func pref(id: String, room_type: String) -> float:
	var prefs: Dictionary = _raw(id)["pref"]
	return float(prefs.get(room_type, 1.0))


# Decay multiplier of a type for a need; 1.0 for needs the table does not list.
static func decay(id: String, need: String) -> float:
	var d: Dictionary = _raw(id)["decay"]
	return float(d.get(need, 1.0))


# Tiles to subtract from a room's score in pick_room (lower score wins there).
static func room_bias(id: String, room_type: String) -> float:
	return (pref(id, room_type) - 1.0) * PREF_WALK


# {"ashore": chance of leaving the ship on a port day, "paid": chance that someone
# going ashore buys an excursion}. In plan_shore_leave():
#   if randf() >= ashore: stay aboard;  elif randf() < paid: pick an excursion.
# The default type gives 0.8 and 0.6875, which is today's 20% / 25% / 55% split.
static func shore_chances(id: String) -> Dictionary:
	var t: Dictionary = _raw(id)
	var go: float = t["shore_go"]
	var paid: float = t["shore_paid"]
	return {"ashore": clampf(BASE_ASHORE * go, 0.0, MAX_CHANCE), "paid": clampf(BASE_PAID * paid, 0.0, MAX_CHANCE)}


# Score of one excursion for this type; the highest score is the one they book.
# `ex` is an excursion Dictionary from ports.gd (appeal, risk, price); `roll` is a
# random float 0..1. For the default type this is exactly appeal * roll, as today.
static func excursion_score(id: String, ex: Dictionary, roll: float) -> float:
	var t: Dictionary = _raw(id)
	var risk_taste: float = t["exc_risk"]
	var price_taste: float = t["exc_price"]
	var risk: float = float(ex.get("risk", 0.12))
	var price: float = float(ex.get("price", 50.0))
	var a: float = float(ex.get("appeal", 5))
	var m_risk: float = clampf(1.0 + risk_taste * (risk - 0.12) * 5.0, 0.15, 2.5)
	var m_price: float = clampf(1.0 + price_taste * (price - 50.0) / 50.0, 0.15, 2.5)
	return a * roll * m_risk * m_price


# One of the type's thought-bubble lines; `roll` is a random float 0..1.
static func line(id: String, roll: float) -> String:
	var lines: Array = _raw(id)["lines"]
	var i: int = clampi(int(roll * lines.size()), 0, lines.size() - 1)
	return str(lines[i])


# ================================================================ the mix

# Build a ctx for mix_weights from an itinerary (Array of port ids, home excluded).
static func make_ctx(stops: Array, price_level: float, reputation: float, rooms: Dictionary) -> Dictionary:
	var ports = load("res://scripts/ports.gd")
	var regions: Array = []
	for s in stops:
		var p: Dictionary = ports.get_port(str(s))
		if not p.is_empty():
			regions.append(p["region"])
	var plan: Array = ports.plan_days(stops)
	var appeal: float = ports.itinerary_appeal(stops)
	return {"regions": regions, "days": plan.size(), "appeal": appeal,
		"price_level": price_level, "reputation": reputation, "rooms": rooms}


static func _plural(word: String, n: int) -> String:
	return word if n == 1 else word + "s"


# Every factor that applies: [{id, kind, f, text}], f being the multiplier on that
# type's weight and text the reason to show if it turns out to matter.
static func _factors(ctx: Dictionary) -> Array:
	var regions: Array = ctx.get("regions", [])
	var days: int = int(ctx.get("days", 3))
	var appeal: float = float(ctx.get("appeal", 50.0))
	var price: float = clampf(float(ctx.get("price_level", 1.0)), 0.4, 2.5)
	var rep: float = float(ctx.get("reputation", 60.0))
	var rooms: Dictionary = ctx.get("rooms", {})
	var out: Array = []
	for id in ORDER:
		var m: Dictionary = MIX[id]
		var crowd: String = _raw(id)["crowd"]
		# ---- where it goes
		var aff: Dictionary = m["region"]
		var f_region := 1.0
		var r_text := ""
		if regions.is_empty():
			f_region = float(aff["nowhere"])
			r_text = "Cruises to nowhere %s %s" % ["attract" if f_region >= 1.0 else "bore", crowd]
		else:
			var total := 0.0
			var share := {}
			for r in regions:
				var rid: String = str(r)
				total += float(aff.get(rid, 1.0))
				share[rid] = float(share.get(rid, 0.0)) + 1.0
			f_region = total / float(regions.size())
			# Name the region doing most of the pushing in the direction of the result.
			var best_r := ""
			var best_v := 0.0
			for rid in share:
				var push: float = log(float(aff.get(rid, 1.0))) * float(share[rid])
				if f_region < 1.0:
					push = -push
				if best_r == "" or push > best_v:
					best_v = push
					best_r = rid
			var adj: String = REGION_ADJ.get(best_r, best_r.capitalize())
			r_text = "%s cruises %s %s" % [adj, "attract" if f_region >= 1.0 else "put off", crowd]
		out.append({"id": id, "kind": "region", "f": f_region, "text": r_text})
		# ---- how long
		var f_days: float = clampf(pow(maxf(1.0, float(days)) / 4.0, float(m["days"])), 0.5, 2.0)
		var d_text := "%s cruises (%d days) %s %s" % ["Long" if days > 4 else "Short", days, "attract" if f_days >= 1.0 else "put off", crowd]
		out.append({"id": id, "kind": "days", "f": f_days, "text": d_text})
		# ---- how good the brochure looks
		var f_app: float = clampf(pow(clampf(appeal, 5.0, 100.0) / 50.0, float(m["appeal"])), 0.5, 2.0)
		var a_text := "%s itinerary %s %s" % ["A dazzling" if appeal > 50.0 else "A dull", "attracts" if f_app >= 1.0 else "puts off", crowd]
		out.append({"id": id, "kind": "appeal", "f": f_app, "text": a_text})
		# ---- what it costs
		var sens: float = _raw(id)["price_sens"]
		var f_price: float = clampf(pow(price, -sens), 0.3, 3.0)
		var p_text := "%s tickets %s %s" % ["Pricey" if price > 1.0 else "Cheap", "attract" if f_price >= 1.0 else "put off", crowd]
		out.append({"id": id, "kind": "price", "f": f_price, "text": p_text})
		# ---- what people say about us
		var f_rep: float = clampf(pow(clampf(rep, 10.0, 100.0) / 60.0, float(m["rep"])), 0.4, 2.2)
		var rep_text := "Your %s reputation %s %s" % ["glowing" if rep > 60.0 else "grubby", "attracts" if f_rep >= 1.0 else "puts off", crowd]
		out.append({"id": id, "kind": "rep", "f": f_rep, "text": rep_text})
		# ---- what is built
		var want: Dictionary = m["rooms"]
		for room_type in want:
			var rule: Array = want[room_type]
			var n: int = int(rooms.get(room_type, 0))
			var word: String = ROOM_WORD.get(room_type, room_type)
			var f_room := 1.0
			var room_text := ""
			if n <= 0:
				f_room = float(rule[0])
				room_text = "No %s: %s are booking elsewhere" % [word, crowd]
			else:
				f_room = 1.0 + float(rule[1]) * float(mini(n, int(rule[2])))
				if n == 1:
					room_text = "The %s attracts %s" % [word, crowd]
				else:
					room_text = "%d %s attract %s" % [n, _plural(word, n), crowd]
			out.append({"id": id, "kind": "room_" + str(room_type), "f": f_room, "text": room_text})
	return out


# Share of the bookings each type takes on this cruise: {type id: share}, one entry
# per ids(), summing to 1.0, each between MIN_SHARE and MAX_SHARE.
static func mix_weights(ctx: Dictionary) -> Dictionary:
	var raw := {}
	for id in ORDER:
		var m: Dictionary = MIX[id]
		raw[id] = float(m["base"])
	for e in _factors(ctx):
		var entry: Dictionary = e
		var id: String = entry["id"]
		raw[id] = float(raw[id]) * float(entry["f"])
	return _bounded_shares(raw)


# Normalise to shares, holding every share inside MIN_SHARE..MAX_SHARE.
static func _bounded_shares(raw: Dictionary) -> Dictionary:
	var fixed := {}
	var out := {}
	for pass_i in ORDER.size() + 1:
		var fixed_sum := 0.0
		var free_sum := 0.0
		for id in ORDER:
			if fixed.has(id):
				fixed_sum += float(fixed[id])
			else:
				free_sum += maxf(0.0, float(raw[id]))
		var changed := false
		for id in ORDER:
			if fixed.has(id):
				out[id] = float(fixed[id])
				continue
			var s: float = (1.0 - fixed_sum) * maxf(0.0, float(raw[id])) / free_sum if free_sum > 0.0 else MIN_SHARE
			out[id] = s
		# Pin the worst offender on each side, then share out what is left again.
		var worst := ""
		var worst_by := 0.0
		for id in ORDER:
			if fixed.has(id):
				continue
			var s2: float = out[id]
			var by: float = maxf(s2 - MAX_SHARE, MIN_SHARE - s2)
			if by > worst_by + 0.0000001:
				worst_by = by
				worst = id
		if worst != "":
			var sw: float = out[worst]
			fixed[worst] = MAX_SHARE if sw > MAX_SHARE else MIN_SHARE
			changed = true
		if not changed:
			break
	return out


# 2 to 4 short reasons for the current mix, strongest first, for the voyage planner's
# forecast line. At most two about any one type and no factor mentioned twice.
static func mix_reasons(ctx: Dictionary) -> Array:
	var all: Array = _factors(ctx)
	all.sort_custom(func(a, b): return absf(log(float(a["f"]))) > absf(log(float(b["f"]))))
	var out: Array = []
	var per_type := {}
	var per_kind := {}
	var has_draw := false
	for e in all:
		var entry: Dictionary = e
		var strength: float = absf(log(float(entry["f"])))
		if out.size() >= 4 or strength < 0.02:
			break
		if out.size() >= 2 and strength < 0.25:
			break
		var id: String = entry["id"]
		var kind: String = entry["kind"]
		if int(per_type.get(id, 0)) >= 2 or int(per_kind.get(kind, 0)) >= 2:
			continue
		per_type[id] = int(per_type.get(id, 0)) + 1
		per_kind[kind] = int(per_kind.get(kind, 0)) + 1
		out.append(str(entry["text"]))
		if float(entry["f"]) > 1.0:
			has_draw = true
	# A forecast that is all bad news is no help: make sure the strongest thing
	# pulling people in gets a mention if there is one worth mentioning.
	if not has_draw and out.size() >= 2:
		for e in all:
			var entry: Dictionary = e
			if float(entry["f"]) > 1.0 and log(float(entry["f"])) >= 0.25:
				out[out.size() - 1] = str(entry["text"])
				break
	if out.is_empty():
		out.append("A middling sort of cruise: a bit of everyone")
	return out


# Turn shares into a concrete passenger list: exactly `count` type ids, in a shuffled
# order. Every type first gets the whole passengers its share is owed, the odd seats
# left over are drawn at random by the leftover fractions, so the list always matches
# the forecast to within a passenger or so. Same weights + same RNG seed = same list.
# Unknown keys in `weights` are ignored; no usable weights gives all default_type().
static func roll_mix(weights: Dictionary, count: int, rng: RandomNumberGenerator = null) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	if rng == null:
		rng = RandomNumberGenerator.new()
		if seeded:
			rng.seed = randi()
		else:
			rng.randomize()
	var total := 0.0
	for id in ORDER:
		total += maxf(0.0, float(weights.get(id, 0.0)))
	if total <= 0.0:
		for i in count:
			out.append(DEFAULT_ID)
		return out
	var left := {}
	var left_sum := 0.0
	for id in ORDER:
		var exact: float = maxf(0.0, float(weights.get(id, 0.0))) / total * float(count)
		var whole: int = int(floor(exact + 0.000001))
		for i in whole:
			out.append(id)
		left[id] = maxf(0.0, exact - float(whole))
		left_sum += float(left[id])
	while out.size() < count:
		var pick: String = ORDER[0]
		if left_sum > 0.000001:
			var x: float = rng.randf() * left_sum
			for id in ORDER:
				pick = id
				x -= float(left[id])
				if x < 0.0:
					break
			left_sum -= float(left[pick])
			left[pick] = 0.0
		else:
			pick = ORDER[rng.randi_range(0, ORDER.size() - 1)]
		out.append(pick)
	# Fisher-Yates with the caller's RNG, so boarding order is mixed but repeatable.
	for i in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


# ================================================================ summaries

# {type id: how many} for a list of type ids.
static func counts(type_ids: Array) -> Dictionary:
	var c := {}
	for t in type_ids:
		var id: String = str(t)
		c[id] = int(c.get(id, 0)) + 1
	return c


# Short HUD string, biggest group first: "Pensioners 12  Families 8  Party 6".
# max_types > 0 keeps only that many groups and lumps the rest as "+N".
static func summary(type_ids: Array, max_types: int = 0) -> String:
	if type_ids.is_empty():
		return "Nobody aboard"
	var c: Dictionary = counts(type_ids)
	var keys: Array = []
	for id in ORDER:
		if c.has(id):
			keys.append(id)
	for id in c:
		if not keys.has(id):
			keys.append(id)
	# Insertion sort by count, descending, keeping table order for ties.
	for i in range(1, keys.size()):
		var j := i
		while j > 0 and int(c[keys[j]]) > int(c[keys[j - 1]]):
			var tmp = keys[j]
			keys[j] = keys[j - 1]
			keys[j - 1] = tmp
			j -= 1
	var parts: Array = []
	var rest := 0
	for i in keys.size():
		var id: String = keys[i]
		if max_types > 0 and i >= max_types:
			rest += int(c[id])
			continue
		var label: String = str(_raw(id)["short"]) if TYPES.has(id) else id
		parts.append("%s %d" % [label, int(c[id])])
	if rest > 0:
		parts.append("+%d" % rest)
	return "  ".join(PackedStringArray(parts))
