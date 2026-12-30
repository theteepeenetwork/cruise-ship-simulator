extends RefCounted
# Cruise Shipulator - the self-test for the Shipping Gazette's stars and the follies.
#
# Run with the others by `--autotest --savetest` (scripts/selftests.gd calls run()). It works on
# the real test ship: nothing at all while both are switched off, the stars a ship earns and what
# they do to the fare, each folly bought through the Dry Dock's page and doing what it says, the
# fireworks, the career's three goals, the top bar, and the save file with one from before either.
# One line, ending in PASS or FAIL. What needs no ship is in tests/test_stars.gd.

const Engineering = preload("res://scripts/engineering.gd")
const Follies = preload("res://scripts/follies.gd")
const PaxScript = preload("res://scripts/passenger.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const Suites = preload("res://scripts/suites.gd")

var g
var why := ""


func note(ok: bool, what: String) -> bool:
	if not ok:
		why += " [" + what + "]"
	return ok


func room_of(type: String):
	for r in g.rooms:
		if r.type == type and not r.dead:
			return r
	return null


func guest(type: String):
	var p = PaxScript.new()
	p.type = type
	p.T = PaxTypes.get_type(type)
	p.checked_in = true
	p.happy = 70.0
	p.pos = g.centre(g.GANGWAY + Vector2i(1, 0))
	for k in p.needs:
		p.needs[k] = 100.0
	p.cabin = room_of("cabins")
	return p


func dirt_from_a_visit(r) -> float:
	var p = guest(PaxTypes.default_type())
	r.dirt = 0.0
	p.room = r
	p.need = "loo"
	p.state = g.ST_INSIDE
	r.inside.append(p)
	g.leave_room(p)
	var got: float = r.dirt
	r.dirt = 0.0
	return got


func cruise(rating: float, n: int, furious: int) -> void:
	# A cruise ends as far as the Gazette is concerned.
	g.rating = rating
	g.v_n = n
	g.v_furious = furious
	g.gazette.record(g)


func run(game) -> void:
	g = game
	var gz = g.gazette
	var fo = g.follies
	var was := [g.phase, g.autotest, g.money, g.day, g.day_t, g.career, g.rating, g.v_n, g.v_furious, g.wear_on, gz.on, fo.on, g.v_upkeep, g.schedule.duplicate(), g.reputation]
	g.career = load("res://scripts/career.gd").new()
	for goal in g.career.GOALS:      # nothing left to win: head office sends no bonuses while the sums below are checked
		g.career.done[goal["id"]] = true
	g.autotest = false
	g.phase = g.PH_PORT
	g.pax.clear()
	for r in g.rooms:
		r.wear = 0.0
		r.inside.clear()
		r.queue.clear()

	# ---- both off (as under --autotest): no stars are printed, no fare moves, nothing can be bought, and no dice are thrown
	gz.on = false
	fo.on = false
	gz.load_state({})
	fo.load_state({})
	g.money = 500000.0
	var fare0: float = g.quote_ticket()
	seed(4242)
	var next_roll: float = randf()
	seed(4242)
	cruise(95.0, 100, 0)
	fo.sail(g)
	fo.tick(g)
	var off_ok: bool = note(gz.stars == 1 and gz.history.is_empty() and gz.fare_mult() == 1.0 and gz.report_line(g) == "" and gz.header_stars(4) == 4 and gz.stats() == {"stars": 0}, "gazette off")
	off_ok = note(not fo.buy(g, "taps") and fo.count() == 0 and g.money == 500000.0 and fo.dirt("toilet") == 1.0 and fo.theatre_time() == 1.0 and fo.daily() == 0.0 and fo.cruise_cost() == 0.0
		and fo.callout_fee() == Engineering.CALLOUT_FEE and fo.cost_note() == "" and fo.stats() == {"follies": 0} and fo.rows(g).is_empty(), "follies off") and off_ok
	off_ok = note(g.quote_ticket() == fare0 and randf() == next_roll, "the fare or the dice moved") and off_ok

	# ---- the stars: a ship with neither luxury room stops at three, whatever her passengers say
	gz.on = true
	fo.on = true
	g.wear_on = true
	var bare: bool = g.count_rooms("spa") == 0 and g.count_rooms("table") == 0
	var first: String = gz.next_wants(g)
	var star_ok: bool = note(gz.stars == 1 and first == "Next star wants: a cruise rated 60% or better.", "a new ship: " + first)
	cruise(59.0, 40, 0)
	star_ok = note(gz.stars == 1 and gz.moved == 0 and gz.next_wants(g).contains("60% or better over her last cruise (now 59%)"), "59: " + gz.next_wants(g)) and star_ok
	cruise(64.0, 40, 0)
	star_ok = note(gz.stars == 2 and gz.moved == 1 and gz.report_line(g) == "Shipping Gazette: two stars, the second new. Next star wants: 75% or better over her last two cruises (now 61%).\n", "two stars: " + gz.report_line(g)) and star_ok
	cruise(95.0, 40, 0)
	cruise(95.0, 40, 0)
	cruise(95.0, 40, 0)
	star_ok = note(bare and gz.history.size() == 3 and gz.stars == 3 and gz.next_wants(g) == "Next star wants: a Spa or a Captain's Table.", "95 with no luxury: %d, %s" % [gz.stars, gz.next_wants(g)]) and star_ok
	var fare3: float = g.quote_ticket()
	star_ok = note(gz.fare_mult() == 1.0 and is_equal_approx(fare3, fare0), "three stars move no fare") and star_ok
	# a Spa, and four: the fare goes up 3%. Then a bad cruise, and one is taken away.
	var spa = g.place_room("spa", Vector2i(27, 3), 0, true)
	var table = g.place_room("table", Vector2i(31, 12), 2, true)
	var suite = g.place_room("suite", Vector2i(25, 0), 0, true)
	var built: bool = note(spa != null and table != null and suite != null, "no room on the test ship for a Spa, a Captain's Table and a Suite")
	var top_ok := built
	var fare_ok := built
	if built:
		table.dead = true      # as if she had only the Spa: count_rooms() does not count the dead
		var only_spa: bool = g.count_rooms("table") == 0
		if not only_spa:
			g.demolish(table)
			table = null
		star_ok = note(gz.rate(g) == 4 and gz.stars == 3, "a room built in port changes nothing until a cruise ends (%d, %d)" % [gz.rate(g), gz.stars]) and star_ok
		cruise(95.0, 40, 2)
		star_ok = note(gz.stars == 4 and gz.moved == 1 and gz.report_line(g).begins_with("Shipping Gazette: four stars, the fourth new; fares up 3%. Next star wants: ") and gz.tip(g).contains("Fares are up 3%"), "four stars: " + gz.report_line(g)) and star_ok
		fare_ok = note(is_equal_approx(g.quote_ticket(), fare3 * 1.03), "fare at four stars %.2f against %.2f" % [g.quote_ticket(), fare3]) and fare_ok
		star_ok = note(gz.next_wants(g) == "Next star wants: a Captain's Table.", "towards five: " + gz.next_wants(g)) and star_ok
		cruise(95.0, 40, 7)      # 9 furious in 120: more than 5 in 100
		star_ok = note(gz.stars == 3 and gz.moved == -1 and gz.report_line(g).begins_with("Shipping Gazette: three stars, one fewer than before. Next star wants: ") and gz.next_wants(g).contains("no more than 5 in 100 furious (now 8)"), "furious: %d, %s" % [gz.stars, gz.report_line(g)]) and star_ok
		# ---- five: both rooms, a Suite, 88%, and nothing out of order when she ties up
		if table == null:
			table = g.place_room("table", Vector2i(31, 12), 2, true)
		else:
			table.dead = false
		gz.history.clear()
		var bar = room_of("bar")
		bar.wear = Engineering.BROKEN
		cruise(90.0, 100, 0)
		top_ok = note(gz.stars == 4 and gz.next_wants(g) == "Next star wants: nothing out of order at the gangway.", "a broken Bar: %d, %s" % [gz.stars, gz.next_wants(g)]) and top_ok
		bar.wear = 0.0
		cruise(84.0, 100, 0)
		top_ok = note(gz.stars == 4 and gz.next_wants(g).contains("(now 87%)"), "87 over two") and top_ok
		cruise(90.0, 100, 0)
		top_ok = note(gz.stars == 5 and gz.moved == 1 and gz.next_wants(g).begins_with("Next star wants: nothing.") and gz.header_stars(3) == 5, "five: %d, %s" % [gz.stars, gz.next_wants(g)]) and top_ok
		fare_ok = note(is_equal_approx(g.quote_ticket(), fare3 * 1.06) and gz.fare_words().contains("6%"), "fare at five stars") and fare_ok
		cruise(87.0, 100, 0)
		top_ok = note(gz.stars == 4 and gz.next_wants(g).contains("88% or better over her last three cruises (now 87%)"), "87 is not 88: %d" % gz.stars) and top_ok

	# ---- the follies: the gates, the money, and what each one does
	gz.grant(3)
	g.money = 25000.0
	var buy_ok: bool = note(fo.block_reason(g, "taps") == "Can't afford" and fo.block_reason(g, "helipad") == "Needs four stars" and fo.block_reason(g, "funnel") == "Needs five stars" and fo.block_reason(g, "barge") == "", "reasons")
	g.phase = g.PH_SEA
	buy_ok = note(not fo.buy(g, "barge") and g.money == 25000.0, "bought at sea") and buy_ok
	g.phase = g.PH_PORT
	buy_ok = note(fo.buy(g, "barge") and g.money == 5000.0 and fo.has("barge") and fo.lit and not fo.buy(g, "barge") and fo.block_reason(g, "barge") == "Fitted" and g.lbl_tannoy.text.contains("Fireworks Barge"), "the barge") and buy_ok
	g.money = 500000.0
	buy_ok = note(not fo.buy(g, "helipad") and not fo.buy(g, "funnel") and g.money == 500000.0, "bought without the stars") and buy_ok
	# Gold Taps: a visit to the Toilets leaves three quarters of the mess, and nowhere else is any cleaner.
	var loo = room_of("toilet")
	var plain_dirt: float = dirt_from_a_visit(loo)
	var taps_ok: bool = note(fo.buy(g, "taps") and g.money == 470000.0, "taps bought")
	var gold_dirt: float = dirt_from_a_visit(loo)
	taps_ok = note(fo.joy("toilet") == Follies.TAPS_JOY and fo.joy("buffet") == 0.0 and Follies.new().joy("toilet") == 0.0, "the joy of gold") and taps_ok
	taps_ok = note(plain_dirt > 0.0 and is_equal_approx(gold_dirt, plain_dirt * 0.75) and fo.dirt("buffet") == 1.0, "dirt %.3f then %.3f" % [plain_dirt, gold_dirt]) and taps_ok
	# The orchestra: $150 a day, in the forecast too, and a Theatre's seats turn over a fifth quicker.
	var fc_before: Dictionary = g.forecast()
	var orch_ok: bool = note(fo.buy(g, "orchestra") and g.money == 445000.0 and fo.daily() == 150.0 and is_equal_approx(fo.theatre_time(), 1.0 / 1.2) and fo.amuse("theatre") == 1.2 and fo.amuse("pool") == 1.0, "orchestra bought")
	orch_ok = note(fo.theatre_pull() == Follies.ORCHESTRA_PULL and fo.theatre_near() == Follies.ORCHESTRA_NEAR and Follies.new().theatre_pull() == 0.0 and Follies.new().theatre_near() == 0.0, "the overture") and orch_ok
	var fc_after: Dictionary = g.forecast()
	var days: int = roundi((float(fc_after["costs"]) - float(fc_before["costs"])) / 150.0)      # a day's wages for each day of the cruise planned
	orch_ok = note(is_equal_approx(float(fc_after["costs"]) - float(fc_before["costs"]), 150.0 * days) and days >= 1 and days <= 14, "forecast costs moved by %.0f over %d days" % [float(fc_after["costs"]) - float(fc_before["costs"]), days]) and orch_ok
	# The Helipad and the Funnel want stars.
	gz.grant(4)
	var heli_ok: bool = note(fo.buy(g, "helipad") and g.money == 405000.0 and not fo.buy(g, "funnel"), "helipad at four stars")
	heli_ok = note(fo.callout_fee() == 150.0, "call-out fee") and heli_ok
	g.phase = g.PH_SEA
	var bar2 = room_of("bar")
	bar2.wear = Engineering.BROKEN
	var purse: float = g.money
	heli_ok = note(g.call_out(bar2) and is_equal_approx(purse - g.money, 150.0) and bar2.wear == 0.0, "the fitter flew for $%d" % int(purse - g.money)) and heli_ok
	g.money = 149.0
	bar2.wear = Engineering.BROKEN
	heli_ok = note(not g.call_out(bar2) and g.money == 149.0 and g.lbl_tannoy.text.contains("$150"), "no credit: " + g.lbl_tannoy.text) and heli_ok
	bar2.wear = 0.0
	g.money = purse - 150.0
	if built:
		# A Suite guest lands at their own door, checked in; an ordinary passenger does not. Going home, the same.
		var swell = guest(Suites.GUEST)
		swell.checked_in = false
		swell.cabin = suite
		swell.pos = g.centre(g.GANGWAY)
		var pleb = guest(PaxTypes.default_type())
		pleb.checked_in = false
		pleb.pos = g.centre(g.GANGWAY)
		fo.fly_in(g, swell)
		fo.fly_in(g, pleb)
		heli_ok = note(swell.checked_in and swell.pos.distance_to(g.centre(suite.entry)) < 12.0 and not pleb.checked_in and pleb.pos == g.centre(g.GANGWAY), "flown in") and heli_ok
		g.pax.append(swell)
		g.pax.append(pleb)
		var left: int = g.v_left
		var sums := [g.v_happy_sum, g.v_suite_left, g.v_suite_mood]
		fo.fly_out(g)
		heli_ok = note(swell.state == g.ST_GONE and pleb.state != g.ST_GONE and g.v_left == left + 1, "flown out") and heli_ok
		g.v_left = left
		g.v_happy_sum = sums[0]
		g.v_suite_left = sums[1]
		g.v_suite_mood = sums[2]
		g.pax.clear()
	gz.grant(5)
	g.phase = g.PH_PORT
	g.money = 405000.0
	buy_ok = note(fo.buy(g, "funnel") and g.money == 305000.0 and fo.count() == 5 and fo.spent() == 215000.0 and fo.dirt("toilet") == 0.75 and g.lbl_tannoy.text.contains("It is gold"), "the funnel") and buy_ok
	g.career = load("res://scripts/career.gd").new()
	var none_yet: bool = not g.career.done.has("four_star")
	g.career_check()
	var career_ok: bool = note(none_yet and g.career.done.has("four_star") and g.career.done.has("five_star") and g.career.done.has("because_we_could"), "the three goals: " + str(g.career.done.keys()))
	var st: Dictionary = g.career.stats_of(g, false)
	career_ok = note(int(st["stars"]) == 5 and int(st["follies"]) == 5, "career stats") and career_ok

	# ---- the fireworks: on the last evening, once, paid for as they go up; not at all with the switch off
	g.phase = g.PH_SEA
	g.schedule = [{}, {}, {}] if g.schedule.is_empty() else g.schedule
	var last: int = g.schedule.size()
	var crowd: Array = []
	for i in 6:
		var p = guest(PaxTypes.default_type())
		p.happy = 50.0 if i < 5 else 97.0
		crowd.append(p)
		g.pax.append(p)
	fo.sail(g)
	g.money = 10000.0
	g.v_upkeep = 0.0
	g.day = last - 1 if last > 1 else 0
	g.day_t = 0.9 * g.DAY_LEN
	fo.tick(g)
	g.day = last
	g.day_t = 0.69 * g.DAY_LEN
	fo.tick(g)
	var fire_ok: bool = note(not fo.fired and g.money == 10000.0 and fo.cruise_cost() == 1200.0 and fo.rows(g).size() == 1 and not fo.showing(), "early")
	fo.toggle(g)
	g.day_t = 0.75 * g.DAY_LEN
	fo.tick(g)
	fire_ok = note(not fo.lit and not fo.fired and g.money == 10000.0 and fo.cruise_cost() == 0.0 and fo.shelf_sub() != "", "switched off") and fire_ok
	fo.toggle(g)
	fo.tick(g)
	fire_ok = note(fo.fired and fo.showing() and g.money == 8800.0 and g.v_upkeep == 1200.0 and crowd[0].happy == 56.0 and crowd[5].happy == 100.0 and g.lbl_tannoy.text.contains("Fireworks"), "lit: $%d, mood %.0f" % [int(g.money), crowd[0].happy]) and fire_ok
	fo.tick(g)
	fo.toggle(g)
	fire_ok = note(g.money == 8800.0 and crowd[0].happy == 56.0 and fo.lit and fo.cost_note() == "  (fireworks $1,200)" and fo.cruise_cost() == 0.0, "twice") and fire_ok
	fo.sail(g)
	fire_ok = note(not fo.fired and not fo.showing() and fo.lit and fo.cost_note() == "", "next cruise") and fire_ok
	g.pax.clear()
	g.phase = g.PH_PORT

	# ---- the awkward corners
	# A report on which a great deal happened: the sheet opens out into two columns, and nothing on it is under 12 pt (scripts/report_view.gd).
	var long_report := "CRUISE 9 REPORT\n\nPassengers: 44      Rating: ** (10%)\nTicket sales:   $23857\nOnboard spend:  $12108\nExcursions:     $1193\nEvents:         -$3640\nProvisions:    -$1900\nShow fees:     -$270\nPort fees:     -$800\nRunning costs: -$11147  (fireworks $1,200)\nCrew wages:    -$5533\nRefunds:       -$9862  (37 furious)\nProfit:         $4006\n" \
		+ "Shipping Gazette: two stars, one fewer than before. Next star wants: 75% or better over her last three cruises (now 61%).\nShelves: 2 customers found them empty, 50 units of food went off\nBreakdowns: 9. 4 still out of order: the shipyard will charge $800 to mend them.\nRowdy passengers: 2. Escorted to bed: 2.\nSuites: 4 guests, 1 went home happy, 1 went home cross. Word gets round: reputation -2.\nWeather: sailed through a storm. 6 rough days, 96 queasy.\n" \
		+ "Spa: 55 treatments, 45 of them to calm somebody down, $2794. Captain's Table: 24 dinners, $2376.\nCharter lost: The Long Way Round (37 furious). Forfeit $1,950 and 4 reputation.\nTheatre: 5 shows, fees $270. 93 tickets, $1,496.\n  Hit: Quartet, 28 tickets, $706 for a $180 fee\n  Flop: Bingo, 21 tickets, $309 for a $90 fee\n  Bingo died on stage.\nExcursions: 29 sold, $1193 profit. Best seller: Chariot Ride, Mostly Controlled (11).\n11 passengers came back late on broken-down coaches. Worst: Chariot Ride, Mostly Controlled (11).\n\n" \
		+ "Top complaints:\n  685x  Desperate for toilets\n  236x  The Toilets are out of order!\n  218x  The Pool is closed!\n  207x  The Gift Shop is out of order!\n\nLongest queue: Bar (31 people, 72 gave up)\n\nGoals met: Two Score and Seasick, Not a Fluke, Coach Party. Bonus $3250.\n\nReputation 42%. Next cruise: 56% full at $249 a ticket"
	var rv = g.report_panel
	rv.show_report(long_report, 4006.0)
	var long_px: int = rv.font_px
	var long_h: int = maxi(rv.body.get_content_height(), rv.side.get_content_height())
	var long_ok: bool = rv.wide and rv.fits() and rv.size.x > 900.0 and rv.position.x >= 0.0 and rv.position.x + rv.size.x <= 1280.0 and rv.drawn_text().contains("Captain's Table: 24 dinners") and rv.drawn_text().contains("Profit")
	rv.show_report("CRUISE 1 REPORT\n\nPassengers: 30      Rating: **** (80%)\nTicket sales:   $5000\nProfit:         $2000\nShipping Gazette: two stars.\n\nReputation 60%. Next cruise: 80% full at $200 a ticket", 2000.0)
	var sheet_ok: bool = note(long_ok and long_px >= 12 and rv.SMALLEST >= 12 and long_h <= int(rv.body.size.y) and rv.font_px == 13 and not rv.wide and rv.fits() and rv.size.x == 600.0,
		"the longest report: two columns, %d px of %d at %d pt, and a short one in one column at %d pt" % [long_h, int(rv.body.size.y), long_px, rv.font_px])
	# Home again after a display: the switch is free for the next cruise and the forecast counts the next box. In a storm the tannoy says so.
	g.phase = g.PH_SEA
	g.day = last
	g.day_t = 0.75 * g.DAY_LEN
	g.money = 10000.0
	var sky_was: int = g.weather.today
	g.weather.today = g.weather.STORM
	fo.tick(g)
	g.weather.today = sky_was
	var edge_ok: bool = note(fo.fired and g.money == 8800.0 and g.lbl_tannoy.text.contains("It is blowing a bit"), "fireworks in a storm: " + g.lbl_tannoy.text) and sheet_ok
	g.phase = g.PH_PORT
	edge_ok = note(fo.shelf_lock(g) != "" and fo.cruise_cost() == 0.0, "the report is still up: last night's box is spent") and edge_ok
	fo.home()
	edge_ok = note(not fo.fired and not fo.showing() and fo.lit and fo.shelf_lock(g) == "" and fo.cruise_cost() == 1200.0 and fo.cost_note() == "" and fo.shelf_sub() == "Lit: $1,200", "back in port the switch is free again: " + fo.shelf_sub()) and edge_ok
	fo.toggle(g)
	edge_ok = note(not fo.lit and fo.cruise_cost() == 0.0 and fo.rows(g).is_empty(), "and can be thrown off for the next cruise") and edge_ok
	fo.toggle(g)
	# A cruise of one day (no route is that short, but the sum should not mind): up they go that evening, once. And with a commission aboard.
	var ch_was := [g.charters.offer, g.charters.taken]
	g.charters.offer = "temperance"
	g.charters.taken = true
	g.schedule = [{"type": "sea"}]
	g.phase = g.PH_SEA
	fo.sail(g)
	g.day = 1
	g.day_t = 0.5 * g.DAY_LEN
	fo.tick(g)
	edge_ok = note(not fo.fired, "a one-day cruise: not at noon") and edge_ok
	g.day_t = 0.71 * g.DAY_LEN
	fo.tick(g)
	fo.tick(g)
	edge_ok = note(fo.fired and g.money == 7600.0 and g.lbl_tannoy.text.contains("Fireworks off the starboard bow. Passengers are asked"), "a one-day cruise, chartered: $%d" % int(g.money)) and edge_ok
	g.charters.offer = ch_was[0]
	g.charters.taken = ch_was[1]
	g.schedule = was[13]      # the ship's own days again: head office reads them when something is bought
	g.phase = g.PH_PORT
	fo.home()
	# To the dollar: $29,999 does not buy Gold Taps and $30,000 does. An orchestra with no Theatre is sold, and the yard says what it thinks.
	fo.owned.erase("taps")
	fo.owned.erase("orchestra")
	g.money = 29999.0
	edge_ok = note(fo.block_reason(g, "taps") == "Can't afford" and not fo.buy(g, "taps") and g.money == 29999.0 and not fo.has("taps"), "a dollar short") and edge_ok
	g.money = 30000.0
	edge_ok = note(fo.buy(g, "taps") and g.money == 0.0 and not fo.buy(g, "orchestra") and not fo.has("orchestra"), "the exact money, and nothing left for the orchestra") and edge_ok
	var stages: Array = []      # [where it was in the list, the room]: put ashore for a moment, and back exactly where they were
	for i in range(g.rooms.size() - 1, -1, -1):
		if g.rooms[i].type == "theatre":
			stages.append([i, g.rooms[i]])
			g.rooms.remove_at(i)
	g.money = 25000.0
	edge_ok = note(g.count_rooms("theatre") == 0 and fo.buy(g, "orchestra") and g.lbl_tannoy.text.contains("There is no Theatre for them to play in") and fo.daily() == 150.0, "an orchestra with no Theatre: " + g.lbl_tannoy.text) and edge_ok
	stages.reverse()
	for s in stages:
		g.rooms.insert(s[0], s[1])
	# A Helipad and nobody in a Suite: nobody is flown anywhere, and the fitter still flies.
	var walker = guest(PaxTypes.default_type())
	g.pax.append(walker)
	fo.fly_out(g)
	edge_ok = note(walker.state != g.ST_GONE and fo.callout_fee() == 150.0, "a Helipad with no Suite guests") and edge_ok
	g.pax.clear()
	if built:
		# The stars after they are given: pull the Spa down in port and nothing changes until she next ties up, but the top bar says what is
		# coming. The follies that waited for stars stay bolted on when the stars go.
		gz.grant(5)
		edge_ok = note(gz.rate(g) == 5 and gz.at_risk(g) == "" and not gz.tip(g).contains("As she stands"), "five stars, and safe: " + gz.at_risk(g)) and edge_ok
		var spa_at: int = g.rooms.find(spa)      # as demolish() would leave the list, without the bulldozer's refund
		g.rooms.remove_at(spa_at)
		edge_ok = note(gz.stars == 5 and is_equal_approx(gz.fare_mult(), 1.06) and gz.at_risk(g) == "As she stands she will be down to four stars after the next cruise: the fifth wants a Spa."
			and gz.tip(g).replace("\n", " ").ends_with(gz.at_risk(g)) and gz.tip(g).split("\n").size() >= 3 and gz.next_wants(g).begins_with("Next star wants: nothing."), "the Spa pulled down: " + gz.at_risk(g)) and edge_ok
		var table_at: int = g.rooms.find(table)
		g.rooms.remove_at(table_at)
		edge_ok = note(gz.at_risk(g) == "As she stands she will be down to three stars after the next cruise: the fourth wants a Spa or a Captain's Table.", "and the Table: " + gz.at_risk(g)) and edge_ok
		fo.page.refresh()
		edge_ok = note(fo.page.lbl_next.text == gz.at_risk(g), "the Follies page says so too") and edge_ok
		cruise(95.0, 100, 0)
		edge_ok = note(gz.stars == 3 and gz.moved == -1 and gz.fare_mult() == 1.0 and gz.at_risk(g) == "" and gz.next_wants(g) == "Next star wants: a Spa or a Captain's Table.", "two stars gone in one cruise: %d, %s" % [gz.stars, gz.next_wants(g)]) and edge_ok
		edge_ok = note(fo.has("funnel") and fo.has("helipad") and fo.count() == 5 and fo.block_reason(g, "funnel") == "Fitted" and fo.block_reason(g, "helipad") == "Fitted" and fo.callout_fee() == 150.0
			and int(g.career.stats_of(g, false)["follies"]) == 5, "the Funnel and the Helipad outlast the stars they waited for") and edge_ok
		g.rooms.insert(table_at, table)
		g.rooms.insert(spa_at, spa)
		gz.grant(5)
	g.money = 305000.0

	# ---- the Dry Dock's second page, the Cruise shelf's switch and the top bar
	var panel = g.refit_panel
	g.open_refit()
	var page_ok: bool = note(panel.pages.size() == 1 and panel.tabs.size() == 2 and panel.page_on == 0 and not fo.page.visible, "the dock opens on its upgrades")
	panel.show_page(1)
	page_ok = note(fo.page.visible and fo.page.rows.size() == 5 and fo.page.lbl_next.text.begins_with("Next star wants:") and fo.page.rows["funnel"]["buy"].disabled and fo.page.rows["funnel"]["buy"].text == "Fitted"
		and panel.lbl_summary.text.begins_with("5 of 5 follies fitted, for $215,000"), "the follies page: " + panel.lbl_summary.text) and page_ok
	var font: Font = ThemeDB.fallback_font
	for id in fo.page.rows:
		var row: Dictionary = fo.page.rows[id]
		var pr: Panel = row["panel"]
		page_ok = note(fo.page.position.y + pr.position.y + pr.size.y <= 686.0 and pr.position.x + pr.size.x <= 1280.0, "row %s runs off the page" % id) and page_ok
		var does: Label = row["does"]
		page_ok = note(font.get_string_size(does.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= does.size.x * 2.0 - 40.0, "the words for %s do not fit" % id) and page_ok
	panel.close()
	g.open_refit()
	page_ok = note(panel.page_on == 0 and not fo.page.visible, "the dock reopens on its upgrades") and page_ok
	panel.close()
	g.menu.set_open("cruise")
	g.menu.refresh(0.0)
	var sw = g.menu.cruise["fireworks"]
	page_ok = note(not sw.locked and sw.active and sw.sub == fo.shelf_sub(), "the switch on the Cruise shelf") and page_ok
	g.menu.cruise_go("fireworks")
	g.menu.refresh(0.0)
	page_ok = note(not fo.lit and not sw.active, "the switch, switched off") and page_ok
	g.menu.cruise_go("fireworks")
	g.menu.set_open("")
	var badge: Control = g.hud["stars"]
	var glass: Control = g.hud["glass"]
	var widest: float = font.get_string_size("Day 14 of 14: Tumbleweed Atoll (anchored) 20s  ·  Aboard 200 / 200 beds  ·  Mood 100%  ·  3 furious!", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var bar_ok: bool = note(badge.get_parent() == glass.get_parent() and g.lbl_status.position.x + widest + 4.0 <= badge.position.x and badge.position.x + badge.size.x <= glass.position.x and badge.position.y >= 0.0 and badge.position.y + badge.size.y <= 40.0
		and gz.tip(g).contains("five stars") and gz.tip(g).contains("Next star wants"), "the badge at %d to %d, the line to %d, the glass at %d" % [int(badge.position.x), int(badge.position.x + badge.size.x), int(g.lbl_status.position.x + widest), int(glass.position.x)])

	# ---- the save file: what she has comes back, and a save from before either has one star and no follies
	var data: Dictionary = g.save_data()
	var save_ok: bool = note(data.has("gazette") and data.has("follies") and SaveGame.write(96, data), "written")
	gz.load_state({})
	fo.load_state({})
	save_ok = note(gz.stars == 1 and fo.count() == 0 and g.load_game(96) and gz.stars == 5 and gz.history.size() == 3 and fo.count() == 5 and fo.lit and not fo.fired and is_equal_approx(gz.mean(), 90.0), "read back: %d stars, %d follies" % [gz.stars, fo.count()]) and save_ok
	var old: Dictionary = data.duplicate(true)
	old.erase("gazette")
	old.erase("follies")
	var old_ok: bool = note(SaveGame.write(96, old) and g.load_game(96) and gz.stars == 1 and gz.history.is_empty() and fo.count() == 0 and not fo.lit and gz.fare_mult() == 1.0 and fo.callout_fee() == Engineering.CALLOUT_FEE
		and gz.next_wants(g) == "Next star wants: a cruise rated 60% or better.", "an old save: %d stars, %d follies" % [gz.stars, fo.count()])
	var odd: Dictionary = data.duplicate(true)
	odd["gazette"] = {"stars": 99, "history": [{"r": 250.0, "n": -4}, "nonsense", {"n": 3}, {"r": 70.0}, {"r": 70.0}, {"r": 70.0}]}
	odd["follies"] = {"owned": ["taps", "moat", 7], "lit": true}
	old_ok = note(SaveGame.write(96, odd) and g.load_game(96) and gz.stars == 5 and gz.history.size() == 3 and float(gz.history[0]["r"]) == 70.0 and fo.count() == 1 and fo.has("taps") and not fo.lit, "a mangled save") and old_ok
	var dark: Dictionary = data.duplicate(true)      # the barge, with its switch off: it comes back off
	dark["follies"] = {"owned": ["barge"], "lit": false}
	save_ok = note(SaveGame.write(96, dark) and g.load_game(96) and fo.has("barge") and not fo.lit and fo.cruise_cost() == 0.0 and fo.shelf_sub() == "Not lit", "the switch saved off") and save_ok
	SaveGame.remove(96)

	# ---- put the ship back as she was
	gz.load_state({})
	fo.load_state({})
	for r in [spa, table, suite]:
		if r != null and not r.dead:
			g.demolish(r)
	g.phase = was[0]
	g.autotest = was[1]
	g.money = was[2]
	g.day = was[3]
	g.day_t = was[4]
	g.career = was[5]
	g.rating = was[6]
	g.v_n = was[7]
	g.v_furious = was[8]
	g.wear_on = was[9]
	gz.on = was[10]
	fo.on = was[11]
	g.v_upkeep = was[12]
	g.schedule = was[13]
	g.reputation = was[14]
	for r in g.rooms:
		r.wear = 0.0
		r.dirt = 0.0
	print("STARS TEST: ", "PASS" if off_ok and star_ok and top_ok and fare_ok and buy_ok and taps_ok and orch_ok and heli_ok and fire_ok and edge_ok and career_ok and page_ok and bar_ok and save_ok and old_ok else "FAIL",
		"  both off ", off_ok, ", stars ", star_ok, ", five ", top_ok, ", fares ", fare_ok, ", buying ", buy_ok, ", gold taps ", taps_ok, " (", snappedf(plain_dirt, 0.01), " -> ", snappedf(gold_dirt, 0.01), "), orchestra ", orch_ok,
		", helipad ", heli_ok, ", fireworks ", fire_ok, ", corners ", edge_ok, ", goals ", career_ok, ", dock page ", page_ok, ", top bar ", bar_ok, ", saved ", save_ok, ", old save ", old_ok, why)
