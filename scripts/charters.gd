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
# The game (game.gd) owns the ship and the money. This module rolls the offer on dice of
# its own, so the main seed never notices, and holds the offer, the answer and the tally.
# Off under --autotest unless --charters is given, so old test runs still match.

const Ports = preload("res://scripts/ports.gd")
const Suites = preload("res://scripts/suites.gd")

const FROM_RANK := 3          # the third rank of the career ladder, counting the Pedalo Operator as the first
const NO_CAP := 1 << 30

const CHARTERS := [
	{"id": "duchess", "title": "The Duchess's Birthday", "from": "The Dowager Duchess of Dunmoaning",
		"letter": "Her Grace is eighty, again, and will mark it at sea with five friends. They require Suites, a ship one is not embarrassed to mention, and absolute quiet after dinner. Her Grace has heard singing in a corridor once before. The corridor was sold.",
		"fee": 16000.0, "forfeit": 4000.0, "rep": 5.0, "needs": {"suite_beds": 6},
		"conds": [["suite_happy", ">=", 6, "Suite guests home happy", "6 or more", "%d Suite guests happy"], ["rating", ">=", 85, "Rating", "85% or better", "rating %d%%"],
			["rowdy", "<=", 0, "Singing in corridors", "none", "%d singing"]],
		"accept": "The Duchess's party is booked. Somebody hide the karaoke machine."},
	{"id": "temperance", "title": "The Temperance Outing", "from": "The Greater Portside Temperance Society",
		"letter": "Our members wish to see the ocean with a clear head. The Bar and the Casino are to be padlocked from gangway to gangway, and we shall count the bottles on the way off. We are told people can enjoy themselves regardless. We should like it proved.",
		"fee": 9000.0, "forfeit": 2250.0, "rep": 3.0, "needs": {"rooms": ["bar", "casino"]}, "shut": ["bar", "casino"],
		"terms": "The Bar and the Casino stay padlocked all cruise.",
		"conds": [["rating", ">=", 70, "Rating, sober", "70% or better", "rating %d%%"]],
		"accept": "The Temperance Society is aboard. The Bar and the Casino are padlocked, and the barman has taken up knitting."},
	{"id": "cartographers", "title": "The Long Way Round", "from": "The Royal Society of Armchair Cartographers",
		"letter": "The Society has drawn the sea for a century and feels it is time somebody looked at it. We ask for a voyage of seven days or longer, and that every member comes home speaking to us. We bore easily, and we write letters.",
		"fee": 12000.0, "forfeit": 3000.0, "rep": 4.0,
		"conds": [["days", ">=", 7, "Length of cruise", "7 days or more", "%d days"], ["furious", "<=", 0, "Furious passengers", "none", "%d furious"]],
		"accept": "The Cartographers are aboard with a great many pencils. Seven days, and nobody is to be furious."},
	{"id": "storm", "title": "The Storm Chasers", "from": "The Tempest Appreciation Circle",
		"letter": "We understand a storm is forecast, and that sensible captains go round such things. Do not be sensible. Sail straight through, and bring back a ship whose passengers would still recommend her. We shall be on deck, in the good waterproofs.",
		"fee": 8000.0, "forfeit": 2000.0, "rep": 3.0, "needs": {"storm": true},
		"conds": [["storm_through", ">=", 1, "The storm", "sailed straight through", "went round the storm"], ["rating", ">=", 65, "Rating", "65% or better", "rating %d%%"]],
		"accept": "The Storm Chasers are aboard and facing the wrong way on purpose. Straight through it, Captain."},
	{"id": "recluse", "title": "The Exclusive Sailing", "from": "Mr Auberon Pemberton-Hush",
		"letter": "I enjoy travel and dislike people. You will sell no more than six tickets in every ten, mine among them, and those aboard will be so well looked after that none of them feels the need to talk about it. I shall be in my cabin.",
		"fee": 20000.0, "forfeit": 5000.0, "rep": 6.0, "cap": 0.6,
		"terms": "No more than six in ten of the ship's places are sold.",
		"conds": [["rating", ">=", 85, "Rating", "85% or better", "rating %d%%"]],
		"accept": "Mr Pemberton-Hush has taken the ship, or most of it. Four tickets in ten stay in the drawer."},
	{"id": "inspectors", "title": "The Spotless Voyage", "from": "The Port Health Authority (Social Committee)",
		"letter": "It is our annual outing and we should like, for once, not to be at work. Nobody is to be taken ill and nothing is to break down. We shall have our clipboards with us, but only from habit.",
		"fee": 10000.0, "forfeit": 2500.0, "rep": 4.0,
		"conds": [["ill", "<=", 0, "Taken ill", "nobody", "%d taken ill"], ["breakdowns", "<=", 0, "Breakdowns", "none", "%d breakdowns"], ["rating", ">=", 75, "Rating", "75% or better", "rating %d%%"]],
		"accept": "The health inspectors are aboard, off duty. Nobody is to cough and nothing is to break."},
	{"id": "thrift", "title": "The Coupon Club", "from": "The Amalgamated Coupon Clippers",
		"letter": "Our members have never paid full price for anything and do not mean to begin at sea. Tickets at Cheap or lower, if you please, and a cruise good enough that nobody feels they got what they paid for.",
		"fee": 7000.0, "forfeit": 1750.0, "rep": 3.0,
		"conds": [["fare_level", "<=", 1, "Ticket price", "Cheap or lower", "fares were not Cheap"], ["rating", ">=", 75, "Rating", "75% or better", "rating %d%%"]],
		"accept": "The Coupon Club is coming, with its own sandwiches. Set the tickets to Cheap before you sail."},
	{"id": "antiquarians", "title": "The Antiquarians' Outing", "from": "The Society for Looking at Old Stones",
		"letter": "We wish to call at two ports of the Crumbling Coast and to be taken round them properly: twenty-four excursion tickets sold across the cruise, at least. Members will ask the guide questions. The guide should be warned.",
		"fee": 11000.0, "forfeit": 2750.0, "rep": 4.0, "needs": {"ruins": 2},
		"conds": [["ruins_ports", ">=", 2, "Crumbling Coast ports", "2 or more", "%d Crumbling Coast ports"], ["tours_sold", ">=", 24, "Excursion tickets", "24 or more", "%d excursion tickets"]],
		"accept": "The Antiquarians are aboard. Two ports of old stones, and they want to be shown every one."},
]

const DECLINED := "Commission declined, with regrets. They will take their peculiarities elsewhere."
const LAPSED := "The letter on your desk went unanswered. The commission has gone to another ship."
const LIVE := ["rowdy", "ill", "breakdowns", "furious", "tours_sold"]      # conditions that can be counted while the cruise is still going

var on := true              # off under --autotest unless --charters is given
var auto := false           # --charters: a captain who takes every commission, whatever the rank, and prints a CHARTER: line each cruise
var forced := ""            # --charter=<id>: that one is offered every time
var quiet := false          # no letter opens by itself: tests and screenshots drive the game with their own hands
var offer := ""             # the commission on the desk, or under way
var taken := false          # accepted
var settled := false        # judged: the report has said how it went
var last := ""              # the one offered before, so the post does not repeat itself
var fare := 2               # the ticket price level when the ship sailed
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
		elif a.begins_with("--seed="):
			rng.seed = hash("charter %s" % a.get_slice("=", 1))
		elif a.begins_with("--playtest") or a.begins_with("--shot"):
			quiet = true


# ---------------------------------------------------------------- the letters
static func find(id: String) -> Dictionary:
	for c in CHARTERS:
		if str(c["id"]) == id:
			return c
	return {}


static func cash(v: float) -> String:
	var s := str(absi(int(round(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return "$" + s + out


func current() -> Dictionary:
	# The commission on the desk or under way, or {}.
	return find(offer) if on else {}


func open_for(g) -> bool:
	# Whether the post brings commissions yet.
	return on and (auto or g.career.rank() >= FROM_RANK - 1)


func fits(g, c: Dictionary) -> bool:
	# Whether this commission makes sense for this ship this week.
	var needs: Dictionary = c.get("needs", {})
	if needs.has("suite_beds") and g.count_rooms("suite") * Suites.BEDS < int(needs["suite_beds"]):
		return false
	if needs.has("storm") and not (g.weather.on and g.weather.outlook(g) == g.weather.STORM):
		return false
	if needs.has("ruins"):
		var n := 0
		for id in g.unlocked:
			if str(Ports.get_port(str(id)).get("region", "")) == "ruins":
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
	var next: String = pick(g)
	if not open_for(g):
		return
	offer = next
	if offer == "":
		return
	last = offer
	if not quiet and g.charter_panel != null:
		g.sfx("charter")
		g.charter_panel.show_offer()


func accept(g) -> void:
	var c: Dictionary = current()
	if c.is_empty() or taken or g.phase != g.PH_PORT:
		return
	taken = true
	g.announce_text(str(c["accept"]))


func decline(g) -> void:
	if offer == "" or taken or g.phase != g.PH_PORT:
		return
	offer = ""
	g.announce_text(DECLINED)


func sail(g) -> void:
	# The ship is leaving. A commission is taken or it is gone.
	if not on:
		return
	if auto:
		if offer == "":      # the first cruise of a test run: no homecoming has brought the post yet
			offer = pick(g)
			last = offer
		taken = offer != ""
	elif offer != "" and not taken:
		offer = ""
		if not quiet:
			g.announce_text(LAPSED)
	settled = false
	fare = int(g.prices.level("fare"))
	lock_up(g)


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


func pax_cap(g) -> int:
	# The most tickets a commission lets the ship sell: the game's bookings stop here.
	if not on or not taken or settled or not current().has("cap"):
		return NO_CAP
	return maxi(1, int(floor(g.ship_size() * float(current()["cap"]))))


func stats(g) -> Dictionary:
	# What the conditions are judged on that the career goals never asked about. Nothing at all with charters off.
	if not on:
		return {}
	var ruins: Array = []
	for d in g.schedule:
		if str(d["type"]) == "port" and not ruins.has(str(d["port"])) and str(Ports.get_port(str(d["port"])).get("region", "")) == "ruins":
			ruins.append(str(d["port"]))
	return {"rowdy": g.v_rowdy, "ill": g.v_ill, "breakdowns": g.v_breaks, "fare_level": fare, "ruins_ports": ruins.size(),
		"storm_through": 1 if (g.weather.sailing == g.weather.STORM and g.weather.v_rough >= 1) else 0,
		"charters_won": won, "charters_lost": lost, "charters_fees": earned}


static func met(cond: Array, s: Dictionary) -> bool:
	var v: float = float(s.get(str(cond[0]), 0.0))
	return v >= float(cond[2]) if str(cond[1]) == ">=" else v <= float(cond[2])


static func judge(c: Dictionary, s: Dictionary) -> String:
	# "" if every condition was kept, or a few words about the first that was not.
	for cond in c["conds"]:
		if not met(cond, s):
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
	var miss: String = judge(c, s)
	result = {"id": offer, "kept": miss == "", "miss": miss}
	var text := ""
	if miss == "":
		won += 1
		earned += float(c["fee"])
		g.money += float(c["fee"])
		g.sfx("charter_won")
		text = "Charter kept: %s. Fee of %s paid." % [str(c["title"]), cash(c["fee"])]
	else:
		lost += 1
		g.money -= float(c["forfeit"])
		g.reputation = clampf(g.reputation - float(c["rep"]), 0.0, 100.0)
		g.demand = clampf(0.2 + g.reputation / 100.0, 0.2, 1.0)
		g.ticket_price = g.quote_ticket()
		text = "Charter lost: %s (%s). Forfeit %s and %d reputation." % [str(c["title"]), miss, cash(c["forfeit"]), int(c["rep"])]
	if auto and g.autotest:
		print("CHARTER: cruise %d %s %s%s, %s, money now $%d, reputation %d, tally %d kept %d lost" % [g.voyage, offer, "KEPT" if miss == "" else "LOST", "" if miss == "" else " (%s)" % miss,
			("fee %s" % cash(c["fee"])) if miss == "" else ("forfeit %s and %d reputation" % [cash(c["forfeit"]), int(c["rep"])]), int(g.money), int(g.reputation), won, lost])
	return text + "\n"


# ---------------------------------------------------------------- words for the panels
func now(g, key: String) -> int:
	match key:
		"rowdy":
			return g.v_rowdy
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
	if not taken:
		return [["Charter offered", "%s, %s" % [str(c["title"]), cash(c["fee"])], false]]
	var out: Array = [["Charter", "%s, %s" % [str(c["title"]), cash(c["fee"])], false]]
	var at_sea: bool = g.phase != g.PH_PORT
	for cond in c["conds"]:
		var value: String = str(cond[4])
		var bad := false
		if at_sea and LIVE.has(str(cond[0])):
			var n: int = now(g, str(cond[0]))
			bad = str(cond[1]) == "<=" and n > int(cond[2])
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
	return "A charter is on offer: %s, for %s. It goes elsewhere when you sail." % [str(c["title"]), cash(c["fee"])]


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
	taken = auto
	settled = false
	if taken:
		lock_up(g)


func shot(g) -> void:
	# --shot=charter: a letter on the desk, whatever the rank. --charter=<id> picks which.
	on = true
	offer = forced if not find(forced).is_empty() else "duchess"
	taken = false
	settled = false
	g.charter_panel.show_offer()


# ---------------------------------------------------------------- save and load
func save_state() -> Dictionary:
	return {"offer": offer, "taken": taken, "last": last, "won": won, "lost": lost, "earned": earned, "fare": fare}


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
	settled = false
	result = {}


static func _count(v) -> int:
	return maxi(0, int(v)) if (v is float or v is int) else 0
