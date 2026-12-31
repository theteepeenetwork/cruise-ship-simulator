extends RefCounted
# Cruise Shipulator - the two late-game rooms: the Spa and the Captain's Table.
#
# The Spa is somewhere to send the people a big ship upsets. Anybody queasy or cross
# fancies a treatment, once a day, and comes out with their sea legs back and in a
# better temper (however furious they went in, they come out merely unimpressed); the better-off (High Rollers and Suite guests) go for the pleasure of
# it and pay accordingly. Nobody needs it, so it is a desire and not a need: a ship
# without one hears no complaints about that.
# The Captain's Table has one sitting, each evening just before the dinner gong, and on a
# ship with more than a hundred aboard a second one after it, with cards of its own. The
# Captain asks as many as it seats: Suite guests first, then the best spenders, the
# crossest first among equals. They are fed, charmed and charged for it, and Suite
# guests are charmed the most, which is what a Duchess notices.
# Both want a steward, wear out, get dirty and are for a captain of some rank.
# The game (game.gd) owns the rooms and the passengers; the numbers, the sums and the
# words live here. With neither room aboard nothing here is consulted and no dice are
# thrown, so a ship without them sails exactly as she did.

const PaxTypes = preload("res://scripts/passenger_types.gd")
const Suites = preload("res://scripts/suites.gd")

const SPA := "spa"
const TABLE := "table"
const TYPES := [SPA, TABLE]
# The rooms as game.gd DEFS wants them.
const DEF_SPA := {"name": "Spa", "size": Vector2i(4, 3), "cost": 9000, "cap": 3,
	"time": 10.0, "need": "spa", "gain": 0.0, "price": 40.0, "upkeep": 70, "color": Color(0.7, 0.62, 0.9)}
const DEF_TABLE := {"name": "Captain's Table", "size": Vector2i(5, 3), "cost": 12000, "cap": 8,
	"time": 14.0, "need": "dine", "gain": 0.0, "price": 60.0, "upkeep": 90, "color": Color(0.22, 0.34, 0.6)}
const RANK := {"spa": 3, "table": 4}      # the career rank that may build each (0 is the Pedalo Operator)

# ---- the Spa
const WELL_OFF := 1.4           # a passenger type that spends this many times the usual goes for pleasure
const CROSS := 50.0             # a mood below this and anybody goes, to be calmed down
const FUN_BELOW := 80.0         # the better-off go when they are this short of amusement
const CALM := 14.0              # mood a cross or queasy passenger gets back
const SERENE := 62.0            # and nobody who came in cross goes out below this
const TREAT := 8.0              # and what anybody else gets out of it
const SPA_FUN := 45.0           # it passes the time
const SPA_REST := 30.0          # lying down
const QUEUE_SEEN := 1           # nobody sets off for a Spa with more than this many to a couch waiting or already on their way
const SPA_AGAIN := 25.0         # seconds before somebody who found it shut or full looks again
const PRESSING := 40.0          # a need this low comes first
const URGENT := 28.0            # and somebody this tired lies down before they dine: it was 20, and they nodded off in the soup
# ---- the Captain's Table
const CALL_AT := 0.40           # share of the day gone when the table starts looking for its steward
const EVENING := 0.48           # when the invitations go out, just ahead of the dinner gong
const LAST_ORDERS := 0.85       # an invitation not taken up by now lapses, and a table not open by now does not sit
const WILL_KEEP := ["food", "fun", "shop"]      # errands a guest drops when the card arrives
const CROWD := 100              # with more than this many aboard the table sits twice an evening; with this many or fewer nothing here changes
const SECOND_GAP := 0.16        # share of a day after the first cards that the second go out: the first eight are on the coffee
const SECOND_ORDERS := 0.92     # and until when a card for the second sitting is good
const MIN_SPEND := 0.9          # the Captain does not ask those who would send the bill back
const DINE := 8.0               # mood for an evening at the table
const DINE_SUITE := 12.0        # and this much more for a Suite guest, who was expecting to be asked
const NO_DINNER := 6.0          # what an empty larder does to a guest of the Captain
const FRESHEN := 60.0           # a guest whose need of the Toilets is below this calls there on the way: dinner is a long sit
const TABLE_FUN := 45.0         # the Captain's anecdotes pass an evening
const TABLE_REST := 25.0        # and it is a sit down
const DRESSING := 40.0          # nobody on their way to the Captain's Table is bored: getting ready is half of it
# ---- the forecast: fitted to what the two rooms took on the test ships of 40, 72 and 200 (README, "What the Spa and the Captain's Table are worth")
const SPA_USE := 0.75           # share of a Spa's couches kept busy through the day when there are people who want it
const SPA_SHARE := 0.10         # treatments a day for each passenger aboard who is not well-off: the cross and the queasy
const SPA_RICH := 0.9           # and for each who is
const TABLE_FILL := 0.95        # share of the seats filled on an evening
const KEPT := 0.9               # of what the two rooms take, the share that is new money: the rest would have been spent at the Buffet and the Bar
const SECOND_KEPT := 0.5        # and of the second sitting's: on a full ship half of it would have gone over the Bar (30 seeds at 200, with and without)

var open_all := false           # no rank needed: tests, and --luxury
var rev := -1                   # the deck layout the two counts below were made for
var spas := 0
var tables := 0
var asked := {}                 # table -> the day its invitations last went out
var again := {}                 # table -> the day the cards for its second sitting last went out
var asked_t := {}               # table -> the time of day its first cards went out
var bound := {}                 # Spa -> how many are in it, queueing for it or walking to it, as last counted
var bound_at := -1.0            # and when that was
var said_dinner := false        # the tannoy has announced the Captain's Table this cruise
var said_second := false        # and that there is a second sitting
var said_shut := false          # or that it has nobody to wait at it
var v_spa := 0                  # treatments this cruise
var v_calmed := 0               # of those, the cross and the queasy
var v_spa_take := 0.0
var v_covers := 0               # dinners at the Captain's Table this cruise
var v_suite_covers := 0         # of those, Suite guests
var v_table_take := 0.0


func setup(args: PackedStringArray, autotest: bool) -> void:
	open_all = autotest or args.has("--luxury")


# ---------------------------------------------------------------- what is aboard
func count(g) -> void:
	if rev == g.layout_rev:
		return
	rev = g.layout_rev
	spas = 0
	tables = 0
	for r in g.rooms:
		if r.type == SPA:
			spas += 1
		elif r.type == TABLE:
			tables += 1


func aboard(g) -> bool:
	count(g)
	return spas + tables > 0


# ---------------------------------------------------------------- rank
func may_build(g, type: String) -> bool:
	return not RANK.has(type) or open_all or g.career.rank() >= int(RANK[type])


func lock_tip(g, type: String) -> String:
	return "For a %s. Head office does not sign for a %s until then: see Goals." % [g.career.rank_name_at(int(RANK[type])), str(g.DEFS[type]["name"])]


func refusal(g, type: String) -> String:
	return "Head office will not sign for a %s until you are a %s." % [str(g.DEFS[type]["name"]), g.career.rank_name_at(int(RANK[type]))]


# ---------------------------------------------------------------- the cruise
func sail(_g) -> void:
	asked.clear()
	again.clear()
	asked_t.clear()
	bound.clear()
	bound_at = -1.0
	said_dinner = false
	said_second = false
	said_shut = false
	v_spa = 0
	v_calmed = 0
	v_spa_take = 0.0
	v_covers = 0
	v_suite_covers = 0
	v_table_take = 0.0


static func sittings_for(n: int) -> int:
	# Sittings an evening with n aboard: two for a crowd.
	return 2 if n > CROWD else 1


func sittings(g) -> int:
	# How many this ship has this cruise; in port, how many the coming one is booked for.
	return sittings_for(g.expected_pax() if g.phase == g.PH_PORT else g.v_n)


func orders(g, table) -> float:
	# The share of the day by which a card for this table must be taken up.
	return SECOND_ORDERS if int(again.get(table, -1)) == g.day else LAST_ORDERS


func tick(g) -> void:
	# Once a step at sea: the evening sitting at each Captain's Table, or the two of them.
	count(g)
	if tables == 0:
		return
	var f: float = g.day_t / g.DAY_LEN
	if f < CALL_AT or f >= LAST_ORDERS:
		return
	var shut := 0
	var two: bool = sittings(g) > 1
	for r in g.rooms:
		if r.type != TABLE:
			continue
		if int(asked.get(r, -1)) == g.day:
			if two and int(again.get(r, -1)) != g.day and f >= float(asked_t.get(r, 1.0)) + SECOND_GAP:
				if g.room_open(r):
					again[r] = g.day
					invite(g, r, true)
				else:
					r.wanted = 12.0      # the steward has wandered off between the cheese and the second soup
			continue
		if not g.room_open(r):
			r.wanted = 12.0      # tells the stewards where they are needed
			shut += 1
			continue
		if f >= EVENING:
			asked[r] = g.day
			asked_t[r] = f
			invite(g, r)
	if shut > 0 and f >= LAST_ORDERS - 0.02 and not said_shut and g.count_crew("steward") > 0:
		said_shut = true
		g.announce_text("The Captain's Table has nobody to wait at it, or is out of order. Dinner is at the Buffet, with everybody else.")


static func free_to_dine(g, p) -> bool:
	return p.checked_in and p.state != g.ST_GONE and p.state != g.ST_ASHORE and not p.ill and not p.rowdy and not g.hungover(p) \
		and p.dine == null and p.dined_day != g.day and float(p.T["spend"]) >= MIN_SPEND and p.need != "sleepoff" and p.need != "sickbed"


static func before(a, b) -> bool:
	# Suite guests first, then whoever spends most, and the crossest first among equals.
	var sa: bool = Suites.is_guest(a.type)
	var sb: bool = Suites.is_guest(b.type)
	if sa != sb:
		return sa
	if float(a.T["spend"]) != float(b.T["spend"]):
		return float(a.T["spend"]) > float(b.T["spend"])
	return a.happy < b.happy


func invite(g, table, second: bool = false) -> void:
	var list: Array = []
	for p in g.pax:
		if p.dine == table and not second:
			p.dine = null      # yesterday's card, never taken up (at the second sitting it is this evening's, and still good)
		if free_to_dine(g, p):
			list.append(p)
	list.sort_custom(before)
	var n: int = mini(list.size(), int(g.DEFS[TABLE]["cap"]))
	for i in n:
		var p = list[i]
		p.dine = table
		# Whoever is only strolling, or on the way to eat, drink or shop, turns round at once. Anybody on the way anywhere else
		# finishes that first: the Captain can wait for a guest who is looking for the Toilets, and had much better.
		if p.state == g.ST_IDLE:
			p.timer = 0.0
		elif p.state == g.ST_WALK and not p.riding and not g.in_hand(p) and (p.goal == "wander" or (p.goal == "room" and WILL_KEEP.has(p.need))):
			p.state = g.ST_IDLE
			p.timer = 0.0
			p.room = null
			p.need = ""
	if n > 0 and second and not said_second:
		said_second = true
		g.announce_text("Second sitting at the Captain's Table for %s. The Captain will be telling the walrus story again." % ("one passenger" if n == 1 else "%d passengers" % n))
	if n > 0 and not second and not said_dinner:
		said_dinner = true
		g.sfx("dinner", 1.0 if g.seen(table.rect.position) else 0.6)
		g.announce_text("The Captain requests the pleasure of %s at dinner. Everybody else is requested at the Buffet." % ("one passenger" if n == 1 else "%d passengers" % n))


func wants(g, p) -> bool:
	# From the game's decide(): true if this passenger has just set off for the Captain's Table or the Spa.
	if p.need == "dine" or p.need == SPA:
		p.need = ""      # left over from a room that was pulled down round them
	if g.phase != g.PH_SEA or not aboard(g):
		return false
	if p.dine != null:
		var t = p.dine
		if t.dead or p.dined_day == g.day or int(asked.get(t, -1)) != g.day or g.day_t / g.DAY_LEN >= orders(g, t) or not g.room_open(t):
			p.dine = null      # too late, or the table has gone
		elif float(p.needs["loo"]) < PRESSING or float(p.needs["rest"]) < URGENT:
			return false      # not just yet: the card is still good when they come out
		elif float(p.needs["loo"]) < FRESHEN and freshen(g, p):
			return true      # by way of the Toilets: nobody sits through four courses and the Captain's stories on a full bladder
		elif g.start_walk(p, t.entry, "room", t):
			p.need = "dine"
			p.needs["fun"] = maxf(float(p.needs["fun"]), DRESSING)
			return true
		else:
			p.dine = null
	if spas == 0 or p.spa_day == g.day or float(p.cooldown.get("spa", 0.0)) > 0.0 or g.off_colour(p) or g.hungover(p):
		return false
	var soothe: bool = p.queasy or p.happy < CROSS
	if not soothe and not (float(p.T["spend"]) >= WELL_OFF and float(p.needs["fun"]) < FUN_BELOW):
		return false
	for k in ["food", "loo", "rest"]:
		if float(p.needs[k]) < PRESSING:
			return false      # first things first
	var r = g.pick_room(p, "spa")
	var full: int = (1 + QUEUE_SEEN) * (r.cap if r != null else int(g.DEFS[SPA]["cap"]))
	if r != null and spas > 1 and expected(g, r) >= full:
		# The nearest is booked up, and there is another: whichever open one has the fewest bound for it.
		for other in g.rooms:
			if other.type == SPA and g.room_open(other) and expected(g, other) < expected(g, r) and g.walk_dist(g.tile_of(p.pos), other.entry) < INF:
				r = other
	if r == null or expected(g, r) >= full:
		p.cooldown["spa"] = SPA_AGAIN      # shut, or booked up: a whole deck of cross people does not descend on three couches at once
		if r == null:
			for other in g.rooms:
				if other.type == SPA and other.wear < 100.0:
					other.wanted = minf(other.wanted + 1.0, 12.0)
		return false
	if g.start_walk(p, r.entry, "room", r):
		p.need = "spa"
		bound[r] = int(bound.get(r, 0)) + 1
		return true
	p.cooldown["spa"] = SPA_AGAIN
	return false


func freshen(g, p) -> bool:
	# A dinner guest sets off for the Toilets first. False if there are none to be had, and then they go straight in to dinner.
	var loo = g.pick_room(p, "loo")
	if loo == null or not g.start_walk(p, loo.entry, "room", loo):
		return false
	p.need = "loo"
	return true


func expected(g, spa_room) -> int:
	# How many are in this Spa, queueing for it or on their way to it. Counted afresh every half second of the day.
	var now: float = g.day * 1000.0 + floorf(g.day_t * 2.0)
	if now != bound_at:
		bound_at = now
		bound.clear()
		for q in g.pax:
			if q.need == "spa" and q.room != null and q.state != g.ST_GONE:
				bound[q.room] = int(bound.get(q.room, 0)) + 1
	return int(bound.get(spa_room, 0))


func leave(g, p, r) -> void:
	# From the game's leave_room(): somebody has finished at the Spa or the Captain's Table.
	p.need = ""
	r.served += 1
	var price: float = float(g.DEFS[r.type]["price"]) * float(p.T["spend"])
	var joy := 0.0
	if r.type == SPA:
		var soothed: bool = p.queasy or p.happy < CROSS
		joy = maxf(CALM, SERENE - p.happy) if soothed else TREAT
		p.queasy = false      # sea legs, restored with cucumber
		p.spa_day = g.day
		bound[r] = maxi(0, int(bound.get(r, 0)) - 1)
		p.needs["fun"] = minf(100.0, float(p.needs["fun"]) + SPA_FUN)
		p.needs["rest"] = minf(100.0, float(p.needs["rest"]) + SPA_REST)
		v_spa += 1
		v_calmed += 1 if soothed else 0
		v_spa_take += price
		if g.seen(g.tile_of(p.pos)):
			g.sfx("spa", 0.6)
	else:
		p.dine = null
		# Coffee after midnight at the second sitting is still last night's dinner.
		p.dined_day = g.day - (1 if sittings(g) > 1 and g.day_t / g.DAY_LEN < CALL_AT else 0)
		var res: Dictionary = g.prov.consume("food")
		if res["ok"]:
			joy = DINE + (DINE_SUITE if Suites.is_guest(p.type) else 0.0) + float(res["happy"])
			price *= float(res["price_mult"])
			p.needs["food"] = 100.0
			p.needs["fun"] = minf(100.0, float(p.needs["fun"]) + TABLE_FUN)
			p.needs["rest"] = minf(100.0, float(p.needs["rest"]) + TABLE_REST)
		else:
			price = 0.0
			p.needs["food"] = minf(100.0, float(p.needs["food"]) + 30.0)
			g.complain(p, "The Captain's Table served an apology", NO_DINNER)
		v_covers += 1
		v_suite_covers += 1 if Suites.is_guest(p.type) else 0
		v_table_take += price
	p.happy = clampf(p.happy + joy, 0.0, 100.0)
	if g.ledger_on:
		g.led("joy from the " + str(g.DEFS[r.type]["name"]), joy)
	if price > 0.0:
		g.money += price
		g.v_spend += price
		r.income += price
		if Suites.is_guest(p.type):
			g.v_suite_spend += price


# ---------------------------------------------------------------- the forecast
func takings_guess(g, n: int, days: int, swells: int) -> Dictionary:
	# What the two rooms should add to a cruise of n passengers: {spa, table, total}. Nothing without them.
	var out := {"spa": 0.0, "table": 0.0, "total": 0.0}
	if n <= 0 or not aboard(g):
		return out
	var staffed := 0
	for r in g.rooms:
		if g.STAFFED.has(r.type):
			staffed += 1
	var manned: float = clampf(float(g.count_crew("steward")) / maxf(1.0, staffed), 0.0, 1.0)
	var w: Dictionary = PaxTypes.mix_weights(g.mix_ctx())
	var rich := 0.0
	var stingy := 0.0
	for id in w:
		var sp: float = float(PaxTypes.get_type(str(id))["spend"])
		if sp >= WELL_OFF:
			rich += float(w[id])
		elif sp < MIN_SPEND:
			stingy += float(w[id])
	var cabins: float = float(n - swells)
	if spas > 0:
		var d: Dictionary = g.DEFS[SPA]
		var room_for: float = g.rooms_worth(SPA) * float(d["cap"]) * g.DAY_LEN / float(d["time"]) * SPA_USE
		var keen: float = (cabins * rich + swells) * SPA_RICH
		var sore: float = cabins * (1.0 - rich) * SPA_SHARE
		var visits: float = minf(room_for, keen + sore)
		var per: float = float(d["price"]) * ((keen * (Suites.spend_mult() * swells + float(PaxTypes.get_type("roller")["spend"]) * cabins * rich) / maxf(1.0, swells + cabins * rich) + sore) / maxf(1.0, keen + sore))
		out["spa"] = visits * per * days * manned * KEPT
	if tables > 0:
		var sat: int = sittings_for(n)
		var seats: float = tables * float(g.DEFS[TABLE]["cap"]) * TABLE_FILL * sat
		var kept: float = KEPT if sat == 1 else (KEPT + SECOND_KEPT) / 2.0
		var grand: float = minf(seats, float(swells))
		var smart: float = minf(seats - grand, cabins * rich)
		var plain: float = minf(seats - grand - smart, cabins * (1.0 - rich - stingy))
		out["table"] = float(g.DEFS[TABLE]["price"]) * (grand * Suites.spend_mult() + smart * float(PaxTypes.get_type("roller")["spend"]) + plain * 1.1) * days * manned * kept
	out["total"] = float(out["spa"]) + float(out["table"])
	return out


# ---------------------------------------------------------------- words
static func tip(type: String) -> String:
	if type == SPA:
		return "Calms the queasy and the cross, once a day each. High Rollers and Suite guests go for pleasure, and pay for it."
	return "Suite guests are asked first, then the best spenders. One sitting an evening, or two with over %d aboard." % CROWD


static func card_text(type: String) -> String:
	if type == SPA:
		return "Calms the queasy and the cross, once a day each. High Rollers and Suite guests come for the pleasure of it."
	return "Suite guests are asked first, then the best spenders. Dinner lifts the mood, a Suite guest's most."


func stats(at_end: bool) -> Dictionary:
	return {"spa_visits": v_spa if at_end else 0, "covers": v_covers if at_end else 0}


func report_line(g) -> String:
	# One line for the cruise report, or "" on a ship with neither room.
	if not aboard(g):
		return ""
	var bits: Array = []
	if spas > 0:
		bits.append("Spa: %d treatments, %d of them to calm somebody down, $%d." % [v_spa, v_calmed, int(v_spa_take)])
	if tables > 0:
		bits.append("Captain's Table: %d dinners%s, $%d." % [v_covers, " in two sittings an evening" if sittings(g) > 1 else "", int(v_table_take)])
	return " ".join(PackedStringArray(bits)) + "\n"


func summary() -> String:
	return "LUXURY: %d Spa, %d treatments (%d to calm), took $%d; %d Captain's Table, %d dinners (%d to Suite guests), took $%d" % [spas, v_spa, v_calmed, int(v_spa_take), tables, v_covers, v_suite_covers, int(v_table_take)]


# ---------------------------------------------------------------- the details panel
func card_rows(panel, g, type: String) -> void:
	# The build card: who it is for, and the rank it wants if the captain has not got there.
	if type == SPA:
		panel.row("Guests pay", "%s, the well-off more" % panel.money(float(g.DEFS[type]["price"])))
	else:
		panel.row("Guests pay", "%s, Suite guests %s" % [panel.money(float(g.DEFS[type]["price"])), panel.money(float(g.DEFS[type]["price"]) * Suites.spend_mult())])
		if may_build(g, type):      # a locked card has the rank to show instead, and no room for both
			panel.row("Sittings", sittings_words(g))
	if not may_build(g, type):
		panel.row("Rank", "For a %s" % g.career.rank_name_at(int(RANK[type])), panel.LOSS, -1.0, true)


func sittings_words(g) -> String:
	var seats: int = int(g.DEFS[TABLE]["cap"])
	if sittings(g) > 1:
		return "Two an evening, %d covers" % (seats * 2)
	return "One. Two over %d aboard" % CROWD


func room_rows(panel, g, r) -> void:
	# A Spa or a Captain's Table on the deck: what it has done this cruise.
	if r.type == TABLE:
		panel.row("Sittings", sittings_words(g))
	if g.phase == g.PH_PORT:
		return
	if r.type == SPA:
		var sore := 0
		for p in g.pax:
			if p.state != g.ST_GONE and p.checked_in and (p.queasy or p.happy < CROSS) and p.spa_day != g.day:
				sore += 1
		panel.row("Calmed", "%d this cruise, of %d treatments" % [v_calmed, v_spa], panel.MINT if v_calmed > 0 else panel.CREAM)
		panel.row("Could use it", "Nobody just now" if sore == 0 else ("One queasy or cross passenger" if sore == 1 else "%d queasy or cross passengers" % sore), panel.LOSS if sore > 3 * spas * int(g.DEFS[SPA]["cap"]) else panel.CREAM)
	else:
		var coming := 0
		for p in g.pax:
			if p.dine == r and p.state != g.ST_GONE:
				coming += 1
		var f: float = g.day_t / g.DAY_LEN
		var word := "Invitations go out this evening"
		if int(asked.get(r, -1)) == g.day:
			var two: bool = sittings(g) > 1
			var second: bool = int(again.get(r, -1)) == g.day
			if coming > 0 or not r.inside.is_empty():
				word = "%s: %d at table, %d on the way" % [("Second sitting" if second else "First sitting") if two else "Sitting now", r.inside.size(), maxi(0, coming - r.inside.size())]
			elif two and not second and f < LAST_ORDERS:
				word = "Second sitting to come"
			else:
				word = "Both sittings are over" if second else "Dinner is over"
		elif f >= LAST_ORDERS:
			word = "No dinner today: nobody to serve it"
		panel.row("This evening", word, panel.LOSS if word.begins_with("No dinner") else panel.CREAM)
		if v_covers > 0:
			panel.row("Dinners", "%d this cruise, %d to Suite guests" % [v_covers, v_suite_covers], panel.MINT)
