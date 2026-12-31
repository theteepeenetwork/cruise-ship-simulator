extends RefCounted
# Cruise Shipulator - the Gazette's Season: something to sail for once the ship is a good one.
#
# From Commodore of Cocktails or three stars, whichever comes first, the Shipping Gazette puts two cards on the desk and the
# captain picks one. A Season is five cruises under its conditions. Won, it pays PRIZE and a pennant, which flies on the ship
# (scripts/pennants.gd) and hangs in Goals; lost, it costs nothing but the time. A Season that can no longer be won is called
# off there and then, and two more cards come at the next homecoming. A card won does not come round again until all eight are.
#
# The cards are data (CARDS below). A condition is [stat, "<=" or ">=", number, label]: the stat is added up over the
# cruises of the Season (regions are counted once each), and "mean" is the rating the five must average, for
# a ship in good form more than that, because what is a struggle for one is any Tuesday for another. Her form is the mean of
# her last FORM_OVER cruises (best-of-anything is wrong for a ship still growing: she dips each time she does); the card asks
# "form" points on top of it, or under it if the card is a hard one, and never less than "mean". The figure is shown on the card, and fixed when it is picked. On a ship of fewer
# than 100 seats a condition named in "small" asks for proportionately fewer: a count, never a percentage.
# Like the charters (scripts/charters.gd) it deals on dice of its own and is off under --autotest unless --season is given.
# The game (game.gd) owns the ship and the money; the words and the judging are here, the cards on the desk in
# scripts/season_panel.gd.

const Engineering = preload("res://scripts/engineering.gd")
const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")
const Seats = preload("res://scripts/seats.gd")

const CRUISES := 5
const PRIZE := 15000.0
const FROM_RANK := 4            # Commodore of Cocktails, counting the Pedalo Operator as none
const FROM_STARS := 3
const FULL_SIZE := 100          # seats: from here a card asks for the whole count
const FORM_OVER := 3            # cruises: her form is the mean of these
const KEPT := 8                 # and this many are kept
const BEST := 5
const SLIP := 6.0
const SKELETON_FROM := 100      # seats: on a small ship so few hands is no steward to speak of, an empty Buffet and, in two cruises, an empty ship
const MOST := 96                # no card asks a better mean than this
const HANDS := 4                # Skeleton Crew: one hand for every so many aboard
const CHEAP := 1                # The People's Ship: the fare level that is Cheap

const CARDS := [
	{"id": "tour", "title": "The Grand Tour", "mean": 70, "form": -3, "conds": [["regions", ">=", 3, "Regions called at"]],
		"ask": "Call in the tropics, the ruins and the fjords in the one Season, in any order.",
		"blurb": "Three seas, one brochure, and a photograph of the same buffet in front of each.",
		"won": "She has seen the world, or three car parks of it."},
	{"id": "cold", "title": "Cold Comfort", "mean": 70, "form": -2, "small": ["fjords"], "conds": [["fjords", ">=", 4, "Calls in the fjords"]],
		"ask": "Four calls in the fjords.",
		"blurb": "Our readers wish to know whether anybody has ever enjoyed a fjord twice.",
		"won": "They have been cold, and they would go again. We have asked them to lie down."},
	{"id": "dry", "title": "Dry Land Optional", "mean": 72, "form": 0, "small": ["dry"], "conds": [["dry", ">=", 3, "Cruises with no port"]],
		"ask": "Three cruises that never call anywhere at all.",
		"blurb": "A ship is supposed to be the point. Prove it.",
		"won": "Nobody asked where they were. Nobody was anywhere."},
	{"id": "skeleton", "title": "Skeleton Crew", "mean": 60, "form": 0, "conds": [["over", "<=", 0, "Cruises with too many crew"]],
		"ask": "Never more than one hand for every four aboard.",
		"blurb": "Economy is a virtue. So is sleep, but you cannot have both.",
		"won": "It was done with a handful of people and a great deal of running."},
	{"id": "people", "title": "The People's Ship", "mean": 70, "form": -1, "conds": [["dear", "<=", 0, "Cruises above Cheap"]],
		"ask": "Tickets at Cheap or lower on every cruise.",
		"blurb": "The sea belongs to everybody. The sun loungers, by half past six, do not.",
		"won": "First class, at prices that made the accountant sit down."},
	{"id": "quiet", "title": "Quiet Please", "mean": 70, "form": -1, "small": ["sang"], "conds": [["sang", "<=", 5, "Left singing"]],
		"ask": "No more than five passengers left singing in the whole Season: the rest seen to bed.",
		"blurb": "Our Quiet Correspondent has taken a cabin, and is already holding a finger to her lips.",
		"won": "You could hear a pin drop. Somebody did, and was asked not to."},
	{"id": "shipshape", "title": "Shipshape", "mean": 70, "form": 0, "conds": [["broken", "<=", 0, "Out of order at the gangway"]],
		"ask": "Nothing out of order when the gangway goes down, five times running.",
		"blurb": "We shall try every tap. We have brought our own washers.",
		"won": "Everything worked. Our correspondent is still looking for the catch."},
	{"id": "net", "title": "Without a Net", "mean": 70, "form": 0, "conds": [["dodged", "<=", 0, "Storms gone round"]],
		"ask": "Sail straight through whatever weather comes.",
		"blurb": "Anybody can go round a storm. It takes a certain sort to serve soup in one.",
		"won": "Straight through the lot, and hardly any of the soup was lost."},
]

var on := true
var auto := ""                  # --season=<card>: that card, every Season, and a SEASON line for each cruise. "any" picks the first on the desk, "all" takes them in turn
var career := false             # --career as well: the cards come when they would, and not from the first cruise
var prepare := false            # --season=<card> --prepare: the test captain sails for it (scripts/season_captain.gd)
var per := HANDS                # and --hands=<n>, the same for Skeleton Crew
var bar := -1                   # --mean=<per cent>, for tuning: asked in place of the card's own; 0 lets every Season run its five cruises
var quiet := false              # nothing opens by itself: tests and pictures
var begun := false              # the Gazette has written once, and will go on doing so whatever becomes of the stars
var offers: Array = []          # the cards on the desk
var card := ""                  # the one being sailed for
var log: Array = []             # its cruises so far, each {r, regions, fjords, dry, over, dear, sang, broken, dodged}
var size := 0                   # the seats she had when it was picked: the counts are written for her
var asked := 0                  # and the mean, for the form she was in
var past: Array = []            # her ratings, the last FORM_OVER of them
var last := ""
var pennants: Array = []        # cards won, in the order they were won
var sailed := 0                 # Seasons finished, won or lost
var hands := 0                  # the most crew she has had aboard this cruise
var fare := 2                   # the ticket level she sailed at
var just := ""                  # the pennant won on the last cruise, for the sheet and the panel to make a fuss of
var rng := RandomNumberGenerator.new()


func setup(args: PackedStringArray, autotest: bool) -> void:
	on = not autotest
	quiet = autotest
	rng.randomize()
	for a in args:
		if a.begins_with("--season="):
			on = true
			auto = a.get_slice("=", 1)
		elif a.begins_with("--hands="):
			per = int(a.get_slice("=", 1))
		elif a.begins_with("--mean="):
			bar = int(a.get_slice("=", 1))
		elif a == "--career":
			career = true
		elif a == "--prepare":
			prepare = true
		elif a.begins_with("--seed="):
			rng.seed = hash("season %s" % a.get_slice("=", 1))
		elif a.begins_with("--pennants="):      # for pictures: --pennants=5, or --pennants=cold,net
			var what: String = a.get_slice("=", 1)
			pennants = CARDS.slice(0, clampi(int(what), 0, CARDS.size())).map(func(c): return str(c["id"])) if what.is_valid_int() else Array(what.split(",")).filter(func(id): return not find(id).is_empty())
		elif (a.begins_with("--playtest") and a != "--playtest=season") or a.begins_with("--shot"):
			quiet = true


static func find(id: String) -> Dictionary:
	for c in CARDS:
		if str(c["id"]) == id:
			return c
	return {}


func current() -> Dictionary:
	return written(find(card), asked) if on and card != "" else {}


func written(c: Dictionary, mean_asked: int) -> Dictionary:
	# The card with the mean on it that this ship is asked for.
	return c.merged({"mean": mean_asked if bar < 0 else bar}, true)


static func form(ratings: Array) -> float:
	# How she has been doing: the mean of her last three cruises. 0 before there are three.
	# Three poor ones do not make the next card a gift: her form is never more than SLIP points under the best BEST of her last eight.
	# A growing ship dips by about that each time she grows, and is let off it; a captain who coasts for a cheap card is not.
	if ratings.size() < FORM_OVER:
		return 0.0
	var kept: Array = ratings.slice(-KEPT)
	kept.sort()
	return maxf(mean_of(ratings.slice(-FORM_OVER)), mean_of(kept.slice(-BEST)) - SLIP)


static func mean_of(ratings: Array) -> float:
	return ratings.reduce(func(sum, r): return sum + float(r), 0.0) / maxi(1, ratings.size())


static func ask_for(c: Dictionary, her_form: float) -> int:
	return clampi(roundi(her_form) + int(c["form"]), int(c["mean"]), MOST)


func her_form(g) -> float:
	# The same for the ship in hand. The charters go by it too (scripts/charters.gd).
	var known_by: Array = past
	if past.size() < FORM_OVER and g.gazette.on:      # a save from before there were Seasons: the Gazette has her last few on file
		known_by = g.gazette.history.map(func(h): return float(h["r"]))
	return form(known_by)


func ask_now(g, c: Dictionary) -> int:
	return ask_for(c, her_form(g))


# ---------------------------------------------------------------- the rules
static func need_of(c: Dictionary, cond: Array, seats: int) -> int:
	var n: int = int(cond[2])
	if seats <= 0 or seats >= FULL_SIZE or not (c.get("small", []) as Array).has(cond[0]):
		return n
	return maxi(1, floori(n * seats / float(FULL_SIZE) + 0.5))


static func total(stat: String, entries: Array) -> int:
	if stat == "regions":
		var seen := {}
		for e in entries:
			for r in e["regions"]:
				seen[r] = true
		return seen.size()
	var n := 0
	for e in entries:
		n += int(e.get(stat, 0))
	return n


static func mean(entries: Array) -> float:
	var sum := 0.0
	for e in entries:
		sum += float(e["r"])
	return sum / maxi(1, entries.size())


static func wanted_now(c: Dictionary, entries: Array) -> float:
	# What each cruise still to come must average for the five to make the mean.
	return (float(c["mean"]) * CRUISES - mean(entries) * entries.size()) / maxi(1, CRUISES - entries.size())


static func judge(c: Dictionary, entries: Array, seats: int) -> String:
	# "" while it can still be won (and, after the fifth cruise, when it has been); otherwise what lost it.
	var left: int = CRUISES - entries.size()
	for cond in c["conds"]:
		var need: int = need_of(c, cond, seats)
		var have: int = total(str(cond[0]), entries)
		if str(cond[1]) == "<=" and have > need:
			return lost_words(str(cond[0]), have, need)
		if str(cond[1]) == ">=" and (have < need and left == 0 or str(cond[0]) == "dry" and have + left < need):
			return lost_words(str(cond[0]), have, need)
	if int(c["mean"]) > 0 and (mean(entries) < float(c["mean"]) if left == 0 else wanted_now(c, entries) > 100.0):
		return "a mean of %d%%, and %d%% wanted" % [int(mean(entries)), int(c["mean"])]
	return ""


static func lost_words(stat: String, have: int, need: int) -> String:
	match stat:
		"regions":
			return "%d of the three regions" % have
		"fjords":
			return "%d of %d calls in the fjords" % [have, need]
		"dry":
			return "%d of %d cruises with no port" % [have, need]
		"over":
			return "more than one hand for every four aboard"
		"dear":
			return "tickets above Cheap"
		"sang":
			return "%d left singing, and %d allowed" % [have, need]
		"broken":
			return "one room out of order at the gangway" if have == 1 else "%d rooms out of order at the gangway" % have
	return "went round the weather"


func hands_allowed(n: int) -> int:
	return int(n / float(per))


func entry(g, at_end: bool) -> Dictionary:
	# This cruise, as the cards see it: finished, or as it stands at sea.
	var regions: Array = []
	var fjords := 0
	var ports := 0
	for i in g.schedule.size():
		if str(g.schedule[i]["type"]) != "port":
			continue
		ports += 1      # planned, for a cruise with no port; called at, for the rest
		if not at_end and i + 1 > g.day:
			continue
		var region: String = str(Ports.get_port(str(g.schedule[i]["port"])).get("region", ""))
		if not regions.has(region):
			regions.append(region)
		if region == "fjords":
			fjords += 1
	return {"r": g.rating if at_end else 0.0, "regions": regions, "fjords": fjords, "dry": 1 if ports == 0 else 0, "over": 1 if hands > hands_allowed(g.v_n) else 0, "dear": 1 if fare > CHEAP else 0,
		"sang": maxi(0, g.v_rowdy - g.v_escorted - (g.charters.in_hand if at_end else 0)), "broken": Engineering.count_broken(g.rooms) if g.wear_on else 0, "dodged": 1 if g.weather.v_cost > 0.0 else 0}


func reachable(g, region: String) -> bool:
	# Is there a port of this region she could call at: the berthing rights bought if need be, and the biggest Tenders fitted?
	for p in Ports.PORTS:
		if str(p["region"]) == region and str(p["id"]) != Ports.HOME and Ports.access(str(p["id"]), g.ship_size(), int(g.refit.value_at("tenders", g.refit.max_level("tenders")))) != "":
			return true
	return false


func fits(g, c: Dictionary) -> bool:
	match str(c["id"]):
		"tour":
			return reachable(g, "tropics") and reachable(g, "ruins") and reachable(g, "fjords")
		"cold":
			return reachable(g, "fjords")
		"skeleton":
			return g.ship_size() >= SKELETON_FROM
		"quiet":
			return g.rowdy_on
		"shipshape":
			return g.wear_on
		"net":
			return g.weather.on and not Hulls.sea_legs(g)      # no net is wanted by a ship that does not notice weather, and it would be a pennant for nothing
	return true


func open_for(g) -> bool:
	return on and ((auto != "" and not career) or begun or g.career.rank() >= FROM_RANK or (g.gazette.on and g.gazette.stars >= FROM_STARS))


func deal(g) -> void:
	# Two different cards, neither of them won already nor the one just sailed for, if there are two such left.
	offers = []
	var can: Array = []
	for c in CARDS:
		if fits(g, c):
			can.append(str(c["id"]))
	var fresh: Array = can.filter(func(id): return not pennants.has(id))
	if fresh.is_empty():
		fresh = can.duplicate()      # all won, or all that a ship like her could try for: round again
	if fresh.size() > 2:
		fresh.erase(last)
	for i in 2:
		var n: int = rng.randi()
		if not fresh.is_empty():
			offers.append(fresh.pop_at(n % fresh.size()))


# ---------------------------------------------------------------- the Season
func home(g) -> void:
	# Back in port. With no Season under way the Gazette has two cards to show.
	just = ""
	if not open_for(g) or card != "":
		return
	if offers.is_empty():
		begun = true
		deal(g)
		if auto == "" and not quiet and g.season_panel != null and not offers.is_empty():
			g.season_panel.pending = true      # it opens when whatever else came with the post has been put down
	if auto != "":
		var turn: int = sailed + int(rng.seed & 0xff) if auto == "all" else 0      # --season=all: each card in turn, from a different one for each seed
		while auto == "all" and not fits(g, CARDS[turn % CARDS.size()]):      # not one she would be dealt
			turn += 1
		pick(g, auto if not find(auto).is_empty() else (str(CARDS[turn % CARDS.size()]["id"]) if auto == "all" else str(offers[0])))


func pick(g, id: String) -> void:
	if card != "" or g.phase != g.PH_PORT or find(id).is_empty():
		return
	card = id
	offers = []
	log = []
	size = g.ship_size()
	asked = ask_now(g, find(id))
	if auto == "":
		g.announce_text("The Season is on: %s. Five cruises, Captain, and the Gazette is counting." % str(find(id)["title"]))


func give_up(g) -> void:
	if card == "" or g.phase != g.PH_PORT:
		return
	last = card
	card = ""
	log = []
	g.announce_text("The Season is off, and the Gazette has been very nice about it. More cards when you are next home.")


func sail(g) -> void:
	just = ""
	if on and auto != "" and card == "" and not career:
		home(g)      # the test captain's first
	hands = g.crew.size()
	fare = int(g.prices.level("fare"))


func day_begins(g) -> void:
	hands = maxi(hands, g.crew.size())


func settle(g) -> String:
	past = (past + [snappedf(g.rating, 0.1)]).slice(-KEPT)
	return score(g)


func score(g) -> String:
	# The cruise is over: one more for the log, and at the fifth (or as soon as it is past saving) the verdict. The report's line.
	var c: Dictionary = current()
	if c.is_empty():
		return ""
	day_begins(g)
	log.append(entry(g, true))
	var miss: String = judge(c, log, size)
	var text := ""
	var title: String = str(c["title"])
	if miss != "":
		text = "Season lost: %s (%s). It has cost you nothing but the time." % [title, miss]
	elif log.size() >= CRUISES:
		text = "Season won: %s. %s A pennant, and %s." % [title, str(c["won"]), g.charters.cash(PRIZE)]
		g.money += PRIZE
		g.sfx("charter_won")
		just = card
		if not pennants.has(card):
			pennants.append(card)
	else:
		text = "Season: %s, cruise %d of %d. %s" % [title, log.size(), CRUISES, progress(c, log)]
	if auto != "" and g.autotest:
		print("SEASON: cruise %d %s %d of %d, %d asked, form %.1f, rating %d%%, %s. %s" % [g.voyage, card, log.size(), CRUISES, asked, form(past.slice(0, past.size() - log.size())), int(g.rating), JSON.stringify(log[-1]), "going" if miss == "" and log.size() < CRUISES else ("WON" if miss == "" else "LOST (%s)" % miss)])
	if miss != "" or log.size() >= CRUISES:
		last = card
		sailed += 1
		card = ""
		log = []
	return text + "\n"


# ---------------------------------------------------------------- words
func progress(c: Dictionary, entries: Array) -> String:
	var bits: Array = []
	for cond in c["conds"]:
		var need: int = need_of(c, cond, size)
		bits.append("%s: %d%s" % [str(cond[3]), total(str(cond[0]), entries), (" of %d" % need) if str(cond[1]) == ">=" else (", %d allowed" % need if need > 0 else ", none allowed")])
	if int(c["mean"]) > 0:
		bits.append("Mean %d%%, %d%% wanted" % [int(mean(entries)), int(c["mean"])])
	return ". ".join(PackedStringArray(bits)) + "."


func asks(c: Dictionary, seats: int) -> Array:
	# The conditions in full, for a card: written for the ship she is.
	var out: Array = []
	for cond in c["conds"]:
		var need: int = need_of(c, cond, seats)
		var words: String = str(c["ask"])
		if need != int(cond[2]):
			match str(cond[0]):
				"fjords":
					words = "One call in the fjords." if need == 1 else "%d calls in the fjords." % need
				"dry":
					words = "%s never calls anywhere at all." % "A cruise that" if need == 1 else "%d cruises that never call anywhere at all." % need
				"sang":
					words = "No more than %d left singing in the whole Season: the rest seen to bed." % need
		out.append(words)
	if int(c["mean"]) > 0:
		out.append("A mean rating of %d%% or better over the five." % int(c["mean"]))
	return out


func rows(g) -> Array:
	# For the forecast panel, in port and at sea: [label, value, gone wrong]. At sea this cruise is counted as it goes.
	var c: Dictionary = current()
	if c.is_empty():
		return [["Season", "Two cards on the desk", false]] if on and not offers.is_empty() and g.phase == g.PH_PORT else []
	if g.phase == g.PH_REPORT:
		return []
	var at_sea: bool = g.phase != g.PH_PORT
	var out: Array = [["Season", "%s, %d of %d" % [str(c["title"]), log.size() + 1, CRUISES], false]]
	var now: Array = log + ([entry(g, false)] if at_sea else [])
	for cond in c["conds"]:
		var need: int = need_of(c, cond, size)
		var stat: String = str(cond[0])
		var have: int = total(stat, now)
		var bad: bool = str(cond[1]) == "<=" and have > need
		if stat == "over":      # the number that can be acted on
			var n: int = g.v_n if at_sea else g.bookings()
			out.append(["Crew", "%d aboard, %d allowed" % [g.crew.size(), hands_allowed(n)], bad or g.crew.size() > hands_allowed(n)])
		elif stat == "dear":
			var dear: bool = (fare if at_sea else int(g.prices.level("fare"))) > CHEAP
			out.append(["Tickets", "too dear for the Season" if dear else "Cheap or lower", bad or dear])
		elif stat == "broken" and at_sea:
			out.append(["Out of order", "%d just now, none allowed at the gangway" % have if have > 0 else "nothing, so far", bad])
		elif stat == "dodged":
			var dodge: bool = bad or (not at_sea and g.weather.ahead(g) != g.weather.outlook(g))
			out.append(["Course", "round the weather: that loses it" if dodge else "straight through", dodge])
		else:
			out.append([str(cond[3]), ("%d of %d" % [have, need]) if str(cond[1]) == ">=" else ("%d, %s allowed" % [have, str(need) if need > 0 else "none"]), bad])
	if int(c["mean"]) > 0:
		if log.is_empty():
			out.append(["Mean rating", "%d%% wanted over the five" % int(c["mean"]), false])
		else:
			var ask: float = wanted_now(c, log)
			out.append(["Mean rating", "%d%% so far, wants %d%% from here" % [int(mean(log)), maxi(0, ceili(ask))], ask > 90.0])
	return out


func note(g) -> String:
	return "The Gazette's Season: two cards are on the desk. Pick one, and it is five cruises." if on and card == "" and not offers.is_empty() and g.phase == g.PH_PORT else ""


func clash(g, letter: String) -> String:
	# Does this commission get in the way of the card under way? What to say about it on the letter, or "".
	var c: Dictionary = current()
	if c.is_empty():
		return ""
	var title: String = str(c["title"])
	match card:
		"dry":
			var need: int = need_of(c, c["conds"][0], size)
			if (letter == "antiquarians" or letter == "cartographers") and total("dry", log) + CRUISES - log.size() - 1 < need:
				return "%s needs every cruise you have left to stay at sea, and this one calls at ports. Keep the letter and the Season is lost." % title
		"skeleton":
			if letter == "recluse":
				return "%s allows a hand for every four aboard, and this letter sends some of them home: %d crew at most, and you have %d." % [title, hands_allowed(int(floor(g.ship_size() * 0.6))), g.crew.size()]
	return ""


func shelf_sub() -> String:
	if card != "":
		return "Cruise %d of %d" % [mini(log.size() + 1, CRUISES), CRUISES]
	if not offers.is_empty():
		return "Pick a card"
	return "%d of %d pennants" % [pennants.size(), CARDS.size()] if not pennants.is_empty() else "Five cruises"


func shelf_lock(g) -> String:
	# Why the Season button is shut, or "".
	if not on or (card == "" and offers.is_empty() and pennants.is_empty() and not open_for(g)):
		return "The Gazette writes to ships with three stars, or a %s." % g.career.rank_name_at(FROM_RANK)
	return ""


func shot(g) -> void:
	# --shot=season: the desk with two cards on it; --season=<card> has one under way, two cruises in.
	on = true
	begun = true
	if find(auto).is_empty():
		offers = ["cold", "quiet"]
	else:
		card = auto
		size = g.ship_size()
		asked = ask_now(g, find(auto))
		log = [{"r": 78.0, "regions": ["ruins"], "fjords": 1, "dry": 1, "over": 0, "dear": 0, "sang": 1, "broken": 0, "dodged": 0}, {"r": 81.0, "regions": ["fjords"], "fjords": 1, "dry": 0, "over": 0, "dear": 0, "sang": 1, "broken": 0, "dodged": 0}]


# ---------------------------------------------------------------- save and load
func save_state() -> Dictionary:
	return {"begun": begun, "offers": offers, "card": card, "log": log, "size": size, "asked": asked, "past": past, "last": last, "pennants": pennants, "sailed": sailed}


func load_state(d: Dictionary) -> void:
	# A save from before there were Seasons has none of this: no card, no pennants, and the first offer at the next homecoming.
	begun = d.get("begun") is bool and bool(d.get("begun"))
	offers = known(d.get("offers")).slice(0, 2)
	pennants = known(d.get("pennants"))
	var c = d.get("card")
	card = str(c) if c is String and not find(str(c)).is_empty() else ""
	var l = d.get("last")
	last = str(l) if l is String else ""
	size = clampi(int(num(d.get("size"))), 0, 9999)
	past = (d["past"] as Array).filter(func(r): return r is float or r is int).slice(-KEPT) if d.get("past") is Array else []
	asked = clampi(int(num(d.get("asked"))), 0, MOST)
	if card != "":
		asked = maxi(asked, int(find(card)["mean"]))
	sailed = maxi(0, int(num(d.get("sailed"))))
	just = ""
	log = []
	if card != "":
		offers = []
		var es = d.get("log")
		for e in (es if es is Array else []):
			if e is Dictionary and log.size() < CRUISES - 1:
				var row := {"r": clampf(num(e.get("r")), 0.0, 100.0), "regions": (e["regions"] as Array).filter(func(r): return r is String) if e.get("regions") is Array else []}
				for k in ["fjords", "dry", "over", "dear", "sang", "broken", "dodged"]:
					row[k] = maxi(0, int(num(e.get(k))))
				log.append(row)


static func known(v) -> Array:
	var out: Array = []
	for id in (v if v is Array else []):
		if id is String and not find(id).is_empty() and not out.has(id):
			out.append(id)
	return out


static func num(v) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else 0.0
