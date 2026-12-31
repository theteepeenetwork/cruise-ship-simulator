extends RefCounted
# Cruise Shipulator - charters: commissions from people with money and a particular idea
# of a nice time.
#
# From the third career rank a letter comes with the post each time the ship is back in
# port: one commission for the coming cruise, with conditions, a fee for keeping them and
# a forfeit (money and reputation) for not. Take it or leave it. A commission left
# unanswered goes elsewhere when the ship sails.
# Every one of them asks for something a captain sailing for profit would not do: shut
# the Bar, sail half empty, go straight through a storm, sell the tickets cheap.
# The letters are data (CHARTERS below). A condition is [stat, "<=" or ">=", number,
# label, what is wanted, what to say when it was missed]; the stats are the ones the
# career goals are judged on (game.career_stats) and a few more from stats() here.
# The fee is written for the ship and the cruise: a rate for every seat she carries past
# the first few, more for a longer route, times what the commission is "worth" (fee_for()
# below), so a charter is worth about a cruise of profit to a ship of 40 on a three-day
# hop and to a ship of 200 on a week's voyage. The forfeit is a quarter of it.
# A few conditions grow with the ship as well ("scale"): a crowd of 200 is allowed more
# furious than 40 are, and is asked for more excursion tickets. Past BIG seats most of them
# also want a few more points of rating ("big"): a careful ship of 200 has a Spa and staff
# to spare, and kept nearly every letter at the bar that made a ship of 72 work for it.
# Nor is one bar right for every ship of 200, so there it goes by how she has been doing, as the Gazette's Season cards do: "form" points
# over (or under) her form (form() in scripts/season.gd), never less than the bar with "big" on it. The figure is worked out when
# the letter comes, printed in it and kept with it in the save, so she is judged on what the captain read. A letter in a save
# from before this has no figure of its own, and is judged on the bars as they were (the plain number, and "big").
# The game (game.gd) owns the ship and the money. This module rolls the offer on dice of
# its own, so the main seed never notices, and holds the offer, the answer and the tally.
# Off under --autotest unless --charters is given, so old test runs still match.

const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")
const Suites = preload("res://scripts/suites.gd")
const Order = preload("res://scripts/order.gd")

const FROM_RANK := 3          # the third rank of the career ladder, counting the Pedalo Operator as the first
const FEE_PER_SEAT := 160.0   # a commission "worth" 1.0 pays this for every seat the ship carries past FEE_FREE_SEATS
const BIG := 100              # a ship with more seats than this is asked for "big" more points of rating
const FEE_FREE_SEATS := 15    # a small ship earns little per seat once her fixed costs are paid, and the fee follows the profit
const FEE_LEAST_SEATS := 12   # nobody writes to a ship for less than this many seats' worth
const FEE_DAYS := 3           # the cruise the rate is for: a longer one pays more (fee_for())
const FEE_STEP := 200.0       # fees are round figures, and a quarter of one is too
const FORFEIT := 0.25
const MOST := 98              # no letter asks a better rating than this
const RATING := ["rating", ">=", 0, "Rating", "", "rating %d%%"]      # what a letter with no bar of its own says when a big ship is given one ("least")
const NO_CAP := 1 << 30

const CHARTERS := [
	{"id": "duchess", "title": "The Duchess's Birthday", "from": "The Dowager Duchess of Dunmoaning",
		"letter": "Her Grace is eighty, again, and will mark it at sea with five friends. They require Suites, a ship one is not embarrassed to mention, and quiet after dinner: anybody who starts to sing is to be seen to bed by a Master-at-Arms. Her Grace has heard singing in a corridor once before. The corridor was sold.",
		"worth": 1.6, "rep": 5.0, "big": 5.0, "form": 0, "needs": {"suite_beds": 6},
		"conds": [["suite_happy", ">=", 6, "Suite guests home happy", "6 or more", "%d Suite guests happy"], ["rating", ">=", 75, "Rating", "75% or better", "rating %d%%"],
			["sang_on", "<=", 0, "Singers left singing", "none: each seen to bed", "%d left singing"]],
		"accept": "The Duchess's party is booked. Somebody hide the karaoke machine, and warn the Master-at-Arms."},
	{"id": "temperance", "title": "The Temperance Outing", "from": "The Greater Portside Temperance Society",
		"letter": "Our members wish to see the ocean with a clear head. The Bar and the Casino are to be padlocked from gangway to gangway, and we shall count the bottles on the way off. We are told people can enjoy themselves regardless. We should like it proved.",
		"worth": 1.0, "rep": 3.0, "big": 5.0, "form": -3, "needs": {"rooms": ["bar", "casino"]}, "shut": ["bar", "casino"],
		"terms": "The Bar and the Casino stay padlocked all cruise.",
		"conds": [["rating", ">=", 70, "Rating, sober", "70% or better", "rating %d%%"]],
		"accept": "The Temperance Society is aboard. The Bar and the Casino are padlocked, and the barman has taken up knitting."},
	{"id": "cartographers", "title": "The Long Way Round", "from": "The Royal Society of Armchair Cartographers",
		"letter": "The Society has drawn the sea for a century and feels it is time somebody looked at it. We ask for a voyage of seven days or longer, and that the members come home speaking to us. We bore easily, and we write letters.",
		"worth": 1.0, "rep": 4.0, "least": 70, "form": 0, "scale": {"furious": 0.125},
		"conds": [["days", ">=", 7, "Length of cruise", "7 days or more", "%d days"], ["furious", "<=", 0, "Furious passengers", "none", "%d furious"]],
		"accept": "The Cartographers are aboard with a great many pencils. Seven days, and they are to come home speaking to us."},
	{"id": "storm", "title": "The Storm Chasers", "from": "The Tempest Appreciation Circle",
		"letter": "We understand a storm is forecast, and that sensible captains go round such things. Do not be sensible. Sail straight through, and bring back a ship whose passengers would still recommend her. We shall be on deck, in the good waterproofs.",
		"worth": 0.9, "rep": 3.0, "form": 1, "small": 3, "needs": {"storm": true},
		"conds": [["storm_through", ">=", 1, "The storm", "sailed straight through", "went round the storm"], ["rating", ">=", 70, "Rating", "70% or better", "rating %d%%"]],
		"accept": "The Storm Chasers are aboard and facing the wrong way on purpose. Straight through it, Captain."},
	{"id": "recluse", "title": "The Exclusive Sailing", "from": "Mr Auberon Pemberton-Hush",
		"letter": "I enjoy travel and dislike people. You will sell no more than six tickets in every ten, mine among them, and those aboard will be so well looked after that none of them feels the need to talk about it. I shall be in my cabin.",
		"worth": 2.0, "rep": 6.0, "big": 10.0, "form": 5, "cap": 0.6,
		"terms": "No more than six in ten of the ship's places are sold.",
		"conds": [["rating", ">=", 80, "Rating", "80% or better", "rating %d%%"]],
		"accept": "Mr Pemberton-Hush has taken the ship, or most of it. Four tickets in ten stay in the drawer."},
	{"id": "inspectors", "title": "The Spotless Voyage", "from": "The Port Health Authority (Social Committee)",
		"letter": "It is our annual outing and we should like, for once, not to be at work. Nobody is to be taken ill and nothing is to break down. We shall have our clipboards with us, but only from habit.",
		"worth": 1.1, "rep": 4.0, "form": 0, "scale": {"ill": 0.01, "breakdowns": 0.01},
		"conds": [["ill", "<=", 0, "Taken ill", "nobody", "%d taken ill"], ["breakdowns", "<=", 0, "Breakdowns", "none", "%d breakdowns"], ["rating", ">=", 70, "Rating", "70% or better", "rating %d%%"]],
		"accept": "The health inspectors are aboard, off duty. Nobody is to cough and nothing is to break."},
	{"id": "thrift", "title": "The Coupon Club", "from": "The Amalgamated Coupon Clippers",
		"letter": "Our members have never paid full price for anything and do not mean to begin at sea. Tickets at Cheap or lower, if you please, and a cruise good enough that nobody feels they got what they paid for.",
		"worth": 1.2, "rep": 3.0, "big": 5.0, "form": 0,
		"conds": [["fare_level", "<=", 1, "Ticket price", "Cheap or lower", "fares were not Cheap"], ["rating", ">=", 70, "Rating", "70% or better", "rating %d%%"]],
		"accept": "The Coupon Club is coming, with its own sandwiches. Set the tickets to Cheap before you sail."},
	{"id": "antiquarians", "title": "The Antiquarians' Outing", "from": "The Society for Looking at Old Stones",
		"letter": "We wish to call at two ports of the Crumbling Coast and to be taken round them properly: a proper number of excursion tickets sold across the cruise, set out below. Members will ask the guide questions. The guide should be warned. We should also like to come home in a tolerable temper.",
		"worth": 1.0, "rep": 4.0, "form": -3, "small": 3, "needs": {"ruins": 2}, "scale": {"tours_sold": 0.3},
		"conds": [["ruins_ports", ">=", 2, "Crumbling Coast ports", "2 or more", "%d Crumbling Coast ports"], ["tours_sold", ">=", 24, "Excursion tickets", "24 or more", "%d excursion tickets"],
			["rating", ">=", 65, "Rating", "65% or better", "rating %d%%"]],      # a ship that sold the tickets and starved the members kept the fee at 2%
		"accept": "The Antiquarians are aboard. Two ports of old stones, and they want to be shown every one."},
]

const DECLINED := "Commission declined, with regrets. They will take their peculiarities elsewhere."
const LAPSED := "The letter on your desk went unanswered. The commission has gone to another ship."
const LIVE := ["sang_on", "ill", "breakdowns", "furious", "tours_sold"]      # conditions that can be counted while the cruise is still going

var on := true              # off under --autotest unless --charters is given
var auto := false           # --charters: a captain who takes every commission, whatever the rank, and prints a CHARTER: line each cruise
var forced := ""            # --charter=<id>: that one is offered every time
var quiet := false          # no letter opens by itself: tests and screenshots drive the game with their own hands
var offer := ""             # the commission on the desk, or under way
var taken := false          # accepted
var settled := false        # judged: the report has said how it went
var in_hand := 0            # singers a Master-at-Arms had by the elbow, or had not had time to hear, when the ship docked: not "left singing"
var last := ""              # the one offered before, so the post does not repeat itself
var fare := 2               # the ticket price level when the ship sailed
var size := 0               # the seats the letter was written for: the fee and the conditions that scale follow it
var asked := 0              # the rating written into this letter: 0 for most letters to a ship of BIG seats or fewer, and any from an old save, which go by the table
var every := 1              # --charterevery=N: a letter for cruises N+1, 2N+1 and so on, with ordinary cruises between them, for tuning
var days := 0               # the length of the cruise the fee is for: the route as planned, until she sails
var prepare := false        # --charters --prepare: the test captain gets the ship ready for each commission (scripts/test_ship.gd)
var undo := {}              # what he changed to do it, to be put back when the ship is home
var won := 0
var lost := 0
var earned := 0.0           # fees paid for commissions kept
var result := {}            # how the last one went: {id, kept, miss}, for tests
var rng := RandomNumberGenerator.new()      # the postman's own dice


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest
	quiet = autotest
	rng.randomize()
	for a in args:
		if a == "--charters":
			on = true
			auto = true
		elif a.begins_with("--charter="):
			forced = a.get_slice("=", 1)
		elif a.begins_with("--charterevery="):
			every = maxi(1, int(a.get_slice("=", 1)))
		elif a == "--prepare":
			prepare = true
		elif a.begins_with("--seed="):
			rng.seed = hash("charter %s" % a.get_slice("=", 1))
		elif (a.begins_with("--playtest") and a != "--playtest=lategame") or a.begins_with("--shot"):      # the late-game pilot is there to see a letter open by itself
			quiet = true


# ---------------------------------------------------------------- the letters
static func find(id: String) -> Dictionary:
	for c in CHARTERS:
		if str(c["id"]) == id:
			return c
	return {}


static func ask_for(c: Dictionary, seats: int, form: float) -> int:
	# The rating a letter to this ship asks for: her form and the letter's "form" on top, but never under the bar in the table.
	# `form` is 0 until she has three cruises behind her.
	# On a ship of BIG seats or fewer the table's own bars do, except for the letters with a "small": those were kept too often by anybody with a storm to hand.
	var points: int = int(c.get("form", 0) if seats > BIG else c.get("small", 0))
	if not c.has("form") or (seats <= BIG and (not c.has("small") or form <= 0.0)):
		return 0
	var floor_at: int = int(c.get("least", 0))
	for cond in c["conds"]:
		if str(cond[0]) == "rating":
			floor_at = int(need_of(c, cond, seats))
	return floor_at if form <= 0.0 else clampi(roundi(form) + points, floor_at, MOST)


static func written(c: Dictionary, bar: int) -> Dictionary:
	# The letter with that rating in it.
	if c.is_empty() or bar <= 0:
		return c
	var line: Array = RATING.duplicate()
	line[2] = bar
	var conds: Array = c["conds"].filter(func(cond): return str(cond[0]) != "rating")
	conds.append(line)
	return c.merged({"conds": conds, "big": 0.0}, true)


static func fee_for(c: Dictionary, seats: int, cruise_days: int = FEE_DAYS) -> float:
	# What a commission pays a ship carrying this many on a cruise this long: so much a seat past the first few,
	# times what it is worth, and more for a longer route in the way a longer route earns more (measured: a week
	# earns about one and two thirds of what three days do, at 40 beds and at 200).
	var length: float = float(clampi(cruise_days, 1, Ports.MAX_DAYS) + FEE_DAYS) / float(FEE_DAYS * 2)
	return snappedf(float(c.get("worth", 1.0)) * FEE_PER_SEAT * float(maxi(seats - FEE_FREE_SEATS, FEE_LEAST_SEATS)) * length, FEE_STEP)


static func forfeit_for(c: Dictionary, seats: int, cruise_days: int = FEE_DAYS) -> float:
	return fee_for(c, seats, cruise_days) * FORFEIT


static func need_of(c: Dictionary, cond: Array, seats: int) -> float:
	# The number a condition asks of a ship this size. Most ask the same of everybody; a few grow with the ship:
	# a limit ("<=") is eased by so much a seat, and a target (">=") is raised to so much a seat if that is more.
	var base: float = float(cond[2])
	if str(cond[0]) == "rating" and seats > BIG:
		base += float(c.get("big", 0.0))
	var k: float = float((c.get("scale", {}) as Dictionary).get(str(cond[0]), 0.0))
	if k <= 0.0 or seats <= 0:
		return base
	return base + floor(k * seats) if str(cond[1]) == "<=" else maxf(base, ceil(k * seats))


static func want_text(c: Dictionary, cond: Array, seats: int) -> String:
	# What is wanted, in words: the letter's own, or the number when it follows the ship.
	if str(cond[0]) == "rating":
		return "%d%% or better" % int(need_of(c, cond, seats))
	if not (c.get("scale", {}) as Dictionary).has(str(cond[0])):
		return str(cond[4])
	var n: int = int(need_of(c, cond, seats))
	if str(cond[1]) == ">=":
		return "%d or more" % n
	return str(cond[4]) if n <= int(cond[2]) else "%d or fewer" % n


func fee() -> float:
	# The fee of the commission on the desk or under way.
	var c: Dictionary = current()
	return fee_for(c, size, days if days > 0 else FEE_DAYS) if not c.is_empty() else 0.0


func forfeit() -> float:
	return fee() * FORFEIT


func measure(g) -> void:
	# A letter is written for the ship as she is when it arrives. A save from before fees followed the ship has no size: she is measured now.
	# The length of the cruise is whatever route is planned, for as long as she is in port: once she sails it is settled.
	if size <= 0:
		size = g.ship_size()
	if g.phase == g.PH_PORT or days <= 0:
		days = Ports.plan_days(g.stops).size()


static func cash(v: float) -> String:
	var s := str(absi(int(round(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return "$" + s + out


func current() -> Dictionary:
	# The commission on the desk or under way, or {}.
	return written(find(offer), asked) if on else {}


func open_for(g) -> bool:
	# Whether the post brings commissions yet.
	return on and (auto or g.career.rank() >= FROM_RANK - 1)


func fits(g, c: Dictionary) -> bool:
	# Whether this commission makes sense for this ship this week.
	var needs: Dictionary = c.get("needs", {})
	if needs.has("suite_beds") and g.count_rooms("suite") * Suites.BEDS < int(needs["suite_beds"]):
		return false
	if needs.has("storm") and (not (g.weather.on and g.weather.outlook(g) == g.weather.STORM) or Hulls.sea_legs(g)):      # they come for the drama, and an icebreaker has none
		return false
	if needs.has("ruins"):
		var n := 0
		for id in g.unlocked:
			if str(Ports.get_port(str(id)).get("region", "")) == "ruins" and Ports.access(str(id), g.ship_size(), int(g.refit.value("tender_beds"))) != "":      # one she can get into
				n += 1
		if n < int(needs["ruins"]):
			return false
	if needs.has("rooms"):
		var any := false
		for t in needs["rooms"]:
			any = any or g.count_rooms(str(t)) > 0
		if not any:
			return false
	return true


func pick(g) -> String:
	# One throw of the postman's dice whoever is eligible, so the same seed gets the same post.
	var n: int = rng.randi()
	if not find(forced).is_empty():
		return forced
	var can: Array = []
	for c in CHARTERS:
		if fits(g, c) and str(c["id"]) != last:
			can.append(str(c["id"]))
	return str(can[n % can.size()]) if not can.is_empty() else ""


# ---------------------------------------------------------------- the cruise
func home(g) -> void:
	# Back in port. Whatever was under way is over, and the post has come.
	offer = ""
	taken = false
	settled = false
	size = 0
	asked = 0
	larder(g)
	var next: String = pick(g)
	if not open_for(g) or (auto and not due(g)):
		return
	offer = next
	size = g.ship_size()
	asked = ask_for(find(offer), size, g.season.her_form(g))
	if offer == "":
		return
	last = offer
	if not quiet and g.charter_panel != null:
		g.sfx("charter")
		g.charter_panel.show_offer()


func due(g) -> bool:
	return every == 1 or (g.voyage >= every and g.voyage % every == 0)


func larder(g) -> void:
	# A commission that padlocks the Bar wants no drink bought: the Provisions list is told so, from the letter being
	# accepted (or, for the test captain who prepares, read) until the ship is home again.
	g.prov.dry = on and offer != "" and (taken or (auto and prepare)) and not settled and (current().get("shut", []) as Array).has("bar")


func accept(g) -> void:
	var c: Dictionary = current()
	if c.is_empty() or taken or g.phase != g.PH_PORT:
		return
	taken = true
	larder(g)
	g.announce_text(str(c["accept"]))


func decline(g) -> void:
	if offer == "" or taken or g.phase != g.PH_PORT:
		return
	offer = ""
	g.announce_text(DECLINED)


func sail(g) -> void:
	# The ship is leaving. A commission is taken or it is gone.
	in_hand = 0
	if not on:
		return
	if auto:
		first_post(g)
		taken = offer != ""
	elif offer != "" and not taken:
		offer = ""
		if not quiet:
			g.announce_text(LAPSED)
	settled = false
	if taken:
		measure(g)
		size = mini(size, g.ship_size())      # the fee is for the ship that sails: one cut down since the letter came is paid as the smaller ship she now is
	fare = int(g.prices.level("fare"))
	lock_up(g)
	larder(g)


func first_post(g) -> void:
	# The test captain's first cruise: no homecoming has brought the post yet, so it comes to the gangway.
	if on and auto and offer == "" and every == 1:
		offer = pick(g)
		last = offer
		size = g.ship_size()
		asked = ask_for(find(offer), size, g.season.her_form(g))


func day_begins(g) -> void:
	lock_up(g)


func lock_up(g) -> void:
	# Rooms a commission wants shut stay shut, a day at a time, until the ship is home.
	if not on or not taken or settled:
		return
	for t in current().get("shut", []):
		g.closed_until[str(t)] = maxf(float(g.closed_until.get(str(t), 0.0)), g.DAY_LEN * 2.0)


func shuts(type: String) -> bool:
	return on and taken and not settled and current().get("shut", []).has(type)


# What a room of each kind takes in a cruise, beside a Buffet: the middle of what the test ships of 40, 72 and 200 took
# over 150 cruises (a Bar 0.7 to 1.1 Buffets, a Theatre 1.6 to 3.7, a Casino 3.9 to 5.6).
const TAKINGS := {"buffet": 1.0, "bar": 1.0, "theatre": 2.5, "shop": 1.3, "boutique": 1.2, "pool": 0.25, "casino": 4.5, "desk": 0.4}
# Shut a room and about half of what it took is spent somewhere else aboard instead: with the Bars and Casinos of the
# ship of 200 padlocked (a third of her takings by the table above) she took 17% less, and the ship of 40, with one
# Bar, took much what she always does.
const SPENT_ELSEWHERE := 0.5


func spend_share(g) -> float:
	# The share of the usual onboard spend the ship still takes with a commission's rooms padlocked: 1.0 without one.
	# In port it counts from the moment the letter is accepted, so the forecast shows what saying yes costs.
	var c: Dictionary = current()
	if not on or c.is_empty() or not taken or settled or not c.has("shut"):
		return 1.0
	var all := 0.0
	var shut := 0.0
	for r in g.rooms:
		var w: float = float(TAKINGS.get(r.type, 0.0))
		all += w
		if (c["shut"] as Array).has(r.type):
			shut += w
	return 1.0 if all <= 0.0 else 1.0 - (1.0 - SPENT_ELSEWHERE) * shut / all


func pax_cap(g) -> int:
	# The most tickets a commission lets the ship sell: the game's bookings stop here.
	if not on or not taken or settled or not current().has("cap"):
		return NO_CAP
	return maxi(1, int(floor(g.ship_size() * float(current()["cap"]))))


func docked(g) -> void:
	# The gangway is down, and the Masters-at-Arms let go of whoever they had. A singer who was being walked to bed, or
	# had one on the way, or had only just started, was seen to as far as anybody could: the Duchess lost her birthday
	# to those seven cruises in eleven, with three Masters-at-Arms aboard and every one of them busy.
	in_hand = 0
	if not on:
		return
	for p in g.pax:
		if p.rowdy and p.state != g.ST_GONE and not g.asleep_it_off(p) and (p.escort != null or p.rowdy_t < Order.NOTICE):
			in_hand += 1


func stats(g) -> Dictionary:
	# What the conditions are judged on that the career goals never asked about. Nothing at all with charters off.
	if not on:
		return {}
	var ruins: Array = []
	for d in g.schedule:
		if str(d["type"]) == "port" and not ruins.has(str(d["port"])) and str(Ports.get_port(str(d["port"])).get("region", "")) == "ruins":
			ruins.append(str(d["port"]))
	return {"rowdy": g.v_rowdy, "sang_on": maxi(0, g.v_rowdy - g.v_escorted - in_hand), "ill": g.v_ill, "breakdowns": g.v_breaks, "fare_level": fare, "ruins_ports": ruins.size(),
		"storm_through": 1 if (g.weather.sailing == g.weather.STORM and g.weather.v_rough >= 1) else 0,
		"charters_won": won, "charters_lost": lost, "charters_fees": earned}


static func met(cond: Array, s: Dictionary, need: float = INF) -> bool:
	var v: float = float(s.get(str(cond[0]), 0.0))
	var n: float = float(cond[2]) if need == INF else need
	return v >= n if str(cond[1]) == ">=" else v <= n


static func judge(c: Dictionary, s: Dictionary, seats: int = 0) -> String:
	# "" if every condition was kept, or a few words about the first that was not. `seats` is the ship the letter was written for.
	for cond in c["conds"]:
		if not met(cond, s, need_of(c, cond, seats)):
			var words: String = str(cond[5])
			return (words % int(float(s.get(str(cond[0]), 0.0)))) if words.contains("%d") else words
	return ""


func settle(g) -> String:
	# The cruise is over: pay the fee or take the forfeit. Returns the line for the report ("" with no commission).
	var c: Dictionary = current()
	if not on or c.is_empty() or not taken or settled:
		if on and auto and g.autotest:
			print("CHARTER: cruise %d none" % g.voyage)
		return ""
	settled = true
	var s: Dictionary = g.career_stats(true)
	measure(g)
	var miss: String = judge(c, s, size)
	result = {"id": offer, "kept": miss == "", "miss": miss}
	var text := ""
	if miss == "":
		won += 1
		earned += fee()
		g.money += fee()
		g.sfx("charter_won")
		text = "Charter kept: %s. Fee of %s paid." % [str(c["title"]), cash(fee())]
	else:
		lost += 1
		g.money -= forfeit()
		g.reputation = clampf(g.reputation - float(c["rep"]), 0.0, 100.0)
		g.demand = clampf(0.2 + g.reputation / 100.0, 0.2, 1.0)
		g.ticket_price = g.quote_ticket()
		text = "Charter lost: %s (%s). Forfeit %s and %d reputation." % [str(c["title"]), miss, cash(forfeit()), int(c["rep"])]
	if auto and g.autotest:
		print("CHARTER: cruise %d %s %s%s, %s, a ship of %d on %d days, %d aboard, rating %d%%, %d%% asked, form %.1f, profit before it $%d, money now $%d, reputation %d, tally %d kept %d lost" % [g.voyage, offer, "KEPT" if miss == "" else "LOST", "" if miss == "" else " (%s)" % miss,
			("fee %s" % cash(fee())) if miss == "" else ("forfeit %s and %d reputation" % [cash(forfeit()), int(c["rep"])]), size, days, g.v_n, int(g.rating), asked, g.season.her_form(g), int(g.v_profit), int(g.money), int(g.reputation), won, lost])
	return text + "\n"


# ---------------------------------------------------------------- words for the panels
func now(g, key: String) -> int:
	match key:
		"rowdy":
			return g.v_rowdy
		"sang_on":
			return maxi(0, g.v_rowdy - g.v_escorted)
		"ill":
			return g.v_ill
		"breakdowns":
			return g.v_breaks
		"furious":
			return g.v_furious
		"tours_sold":
			var n := 0
			for k in g.exc_sold.keys():
				n += int(g.exc_sold[k])
			return n
	return 0


func rows(g) -> Array:
	# For the forecast panel, in port and at sea: [label, value, gone wrong] for the commission and each condition.
	var c: Dictionary = current()
	if c.is_empty() or settled:
		return []
	measure(g)
	if not taken:
		return [["Charter offered", "%s, %s" % [str(c["title"]), cash(fee())], false]]
	var out: Array = [["Charter", "%s, %s" % [str(c["title"]), cash(fee())], false]]
	var at_sea: bool = g.phase != g.PH_PORT
	for cond in c["conds"]:
		var value: String = want_text(c, cond, size)
		var bad := false
		if at_sea and LIVE.has(str(cond[0])):
			var n: int = now(g, str(cond[0]))
			bad = str(cond[1]) == "<=" and n > int(need_of(c, cond, size))
			if n > 0 or str(cond[1]) == ">=":
				value += ": %d so far" % n
		out.append([str(cond[3]), value, bad])
	return out


func act(g) -> String:
	# The forecast panel's button, when a letter is waiting for an answer.
	return "Read the letter" if (not current().is_empty() and not taken and g.phase == g.PH_PORT) else ""


func note(g) -> String:
	# For the Cruise button: a letter is waiting.
	var c: Dictionary = current()
	if c.is_empty() or taken or g.phase != g.PH_PORT:
		return ""
	measure(g)
	return "A charter is on offer: %s, for %s. It goes elsewhere when you sail." % [str(c["title"]), cash(fee())]


func shelf_sub() -> String:
	var c: Dictionary = current()
	if c.is_empty() or settled:
		return "Commissions"
	return str(c["title"]).trim_prefix("The ") if taken else "A letter is waiting"


func shelf_tip(g) -> String:
	if not current().is_empty():
		return ""
	if not open_for(g):
		return "No commissions yet. They come by post once you are a %s." % g.career.rank_name_at(FROM_RANK - 1)
	return "Nothing on the desk. The post comes each time you are back in port."


func summary() -> String:
	var c: Dictionary = current()
	return "charters %s, offer %s%s, kept %d, lost %d, fees $%d" % ["on" if on else "off", offer if offer != "" else "none", " (taken)" if (taken and not c.is_empty()) else "", won, lost, int(earned)]


func stage(g) -> void:
	# For any other picture: --charter=<id> puts that letter on the desk, and --charters has it accepted already.
	if find(forced).is_empty():
		return
	on = true
	offer = forced
	size = g.ship_size()
	asked = ask_for(find(offer), size, g.season.her_form(g))
	taken = auto
	settled = false
	if taken:
		lock_up(g)


func shot(g) -> void:
	# --shot=charter: a letter on the desk, whatever the rank. --charter=<id> picks which.
	on = true
	offer = forced if not find(forced).is_empty() else "duchess"
	size = g.ship_size()
	asked = ask_for(find(offer), size, g.season.her_form(g))
	taken = false
	settled = false
	g.charter_panel.show_offer()


# ---------------------------------------------------------------- save and load
func save_state() -> Dictionary:
	return {"offer": offer, "taken": taken, "last": last, "won": won, "lost": lost, "earned": earned, "fare": fare, "size": size, "asked": asked}


func load_state(d: Dictionary) -> void:
	# A save from before there were commissions has none of this: nothing on the desk, nothing in the tally.
	var o = d.get("offer")
	offer = str(o) if (o is String and not find(str(o)).is_empty()) else ""
	taken = offer != "" and d.get("taken") is bool and bool(d.get("taken"))
	var l = d.get("last")
	last = str(l) if l is String else ""
	won = _count(d.get("won"))
	lost = _count(d.get("lost"))
	var e = d.get("earned")
	earned = maxf(0.0, float(e)) if (e is float or e is int) else 0.0
	var f = d.get("fare")
	fare = clampi(int(f), 0, 4) if (f is float or f is int) else 2
	var sz = d.get("size")      # a save from before fees followed the ship has none: measure() takes it from the ship once she is loaded
	size = clampi(int(sz), 0, 9999) if (sz is float or sz is int) else 0
	var bar = d.get("asked")      # nor has one from before the bar followed her form: that letter is held to the figure it had then
	asked = clampi(int(bar), 0, MOST) if offer != "" and size > 0 and (bar is float or bar is int) else 0
	settled = false
	result = {}


static func _count(v) -> int:
	return maxi(0, int(v)) if (v is float or v is int) else 0
