extends RefCounted
# Cruise Shipulator - the self-test for the Purser's Advice (scripts/advice.gd).
#
# Run with the others by `--autotest --savetest` (scripts/selftests.gd calls run()). It works on the real
# test ship: nothing while it is switched off, seats before beds, "when funds allow", never anything owned
# or locked, the stars and follies only once the yard is empty, where a click goes, the button on the
# report sheet and the strip on the Cruise shelf. One line, ending in PASS or FAIL. What needs no ship is
# in tests/test_advice.gd.

const Advice = preload("res://scripts/advice.gd")
const Forecast = preload("res://scripts/forecast.gd")

const SHORT := "CRUISE 1 REPORT\n\nPassengers: 30      Rating: **** (80%)\nTicket sales:   $5000\nProfit:         $2000\n\nReputation 60%. Next cruise: 80% full at $200 a ticket"
const LONG := "CRUISE 9 REPORT\n\nPassengers: 44      Rating: ** (10%)\nTicket sales:   $23857\nOnboard spend:  $12108\nExcursions:     $1193\nEvents:         -$3640\nProvisions:    -$1900\nShow fees:     -$270\nPort fees:     -$800\nRunning costs: -$11147  (fireworks $1,200)\nCrew wages:    -$5533\nRefunds:       -$9862  (37 furious)\nProfit:         $4006\n" \
	+ "Shipping Gazette: two stars, one fewer than before. Next star wants: 75% or better over her last three cruises (now 61%).\nShelves: 2 customers found them empty, 50 units of food went off\nBreakdowns: 9. 4 still out of order: the shipyard will charge $800 to mend them.\nRowdy passengers: 2. Escorted to bed: 2.\nSuites: 4 guests, fares $2,400, spent $800 aboard.\nWeather: a storm on day 2. 12 queasy.\n" \
	+ "Spa: 55 treatments, 45 of them to calm somebody down, $2794. Captain's Table: 24 dinners, $2376.\nCharter lost: The Long Way Round (37 furious). Forfeit $1,950 and 4 reputation.\nTheatre: 5 shows, fees $270. 93 tickets, $1,496.\n  Hit: Quartet, 28 tickets, $706 for a $180 fee\n  Flop: Bingo, 21 tickets, $309 for a $90 fee\nExcursions: 2 trips, 31 went ashore, $1,193.\n  Best: Glass-bottomed Boat, 19 tickets\n\n" \
	+ "Top complaints:\n  685x  Desperate for toilets\n  236x  The Toilets are out of order!\n  218x  The Pool is closed!\n  207x  The Gift Shop is out of order!\n\nLongest queue: Bar (31 people, 72 gave up)\n\nGoals met: Two Score and Seasick, Not a Fluke, Coach Party. Bonus $3250.\n\nReputation 42%. Next cruise: 56% full at $249 a ticket"

# Every line a report can have, at its longest, on one cruise.
const EVERY := "CRUISE 29 REPORT\n\nPassengers: 200      Rating: *** (70%)\nTicket sales:   $123857\nOnboard spend:  $82108\nExcursions:     $11193\nEvents:         -$3640\nProvisions:    -$11900\nShow fees:     -$1270\nPort fees:     -$8000\nRunning costs: -$41147  (fireworks $1,200)\nCrew wages:    -$45533\nRefunds:       -$19862  (137 furious)\nProfit:         $84006\nShipping Gazette: four stars, one fewer than before; fares up 3%. Next star wants: 85% or better over her last three cruises (now 61%), a Spa or a Captain's Table and no more than 5 in 100 furious (now 14).\nShelves: 376 customers found them empty, 243 units of food went off\nBreakdowns: 19. 14 still out of order: the shipyard will charge $2,800 to mend them.\nTaken ill: 37. Treated in the Sick Bay: 21. Got over it in bed: 12. Still green at the gangway: 4, refunded $1,248.\nRowdy passengers: 22. Escorted to bed: 12.\nSuites: 12 guests, 6 went home happy, 3 went home cross. Word gets round: reputation -2.\nWeather: went round a storm for $1,222 of fuel and met a chop instead. 6 rough days, 96 queasy.\nSpa: 155 treatments, 45 of them to calm somebody down, $12794. Captain's Table: 124 dinners, $12376.\nCharter lost: The Long Way Round (137 furious). Forfeit $11,950 and 4 reputation.\nTheatre: 15 shows, fees $1,270. 493 tickets, $11,496.\n  Hit: Quartet, 128 tickets, $1,706 for a $180 fee\n  Flop: Bingo, 21 tickets, $309 for a $90 fee\n  Mishaps: 3 shows went wrong. It happens.\n  Bingo died on stage, Quartet did not turn up.\nExcursions: 129 sold, $11,193 profit. Best seller: Chariot Ride, Mostly Controlled (61).\n11 passengers came back late on broken-down coaches. Worst: Chariot Ride, Mostly Controlled (11).\n22 passengers wanted a trip and could not get one. They waved the coach off.\n112 passengers looked at the prices at the Duty Free (Daylight Robbery) and walked away.\nAnother 47 turned their noses up at the Gift Shop (Daylight Robbery).\nBetween decks: 712 trips by lift, 1904 by stairs. Longest queue for the stairs: 41s. Longest wait for a lift: 38s.\n\nTop complaints:\n  1685x  Desperate for toilets\n  1236x  The Toilets are out of order!\n  1218x  The Pool is closed!\n  1207x  The Gift Shop is out of order!\n\nLongest queue: Captain's Table (31 people, 172 gave up)\n\nGoals met: Two Score and Seasick, Not a Fluke, Coach Party, Spanner in the Works, Nobody Stormed Off. Bonus $13250.\nPROMOTED to Commodore of Cocktails.\n\nReputation 42%. Next cruise: 56% full at $249 a ticket\nPurser's advice, when funds allow: an upper deck, $6,000. There is no clear deck left for more Toilets. A second deck doubles it, and wants stairs."

var g
var why := ""


func note(ok: bool, what: String) -> bool:
	if not ok:
		why += " [" + what + "]"
	return ok


func none_owned(found: Array) -> bool:
	# Nothing on the list is a Dry Dock upgrade already at its last level, a folly already fitted, or a room head office has not signed for.
	for a in found:
		var act: Array = a["do"]
		if str(act[0]) == "refit" and g.refit.is_maxed(str(act[1])):
			return false
		if str(act[0]) == "folly" and (g.follies.has(str(act[1])) or g.gazette.stars < int(g.follies.get_folly(str(act[1]))["stars"])):
			return false
		if str(act[0]) == "build" and not g.lux.may_build(g, str(act[1])):
			return false
	return true


func run(game) -> void:
	g = game
	var adv = g.advice
	var levels: Dictionary = g.refit.levels.duplicate()
	var was := [adv.on, g.money, g.lux.open_all, g.gazette.on, g.gazette.stars, g.follies.on, g.follies.owned.duplicate(), g.wear_on, g.phase, g.reputation, g.tool]
	g.phase = g.PH_PORT
	g.wear_on = false
	g.money = 50000.0
	g.reputation = 85.0

	# ---- off: not a word, anywhere
	adv.on = false
	var off_ok: bool = note(adv.line(g) == "" and adv.best(g).is_empty(), "off")

	# ---- beds past seats: Lifeboats, at the yard's price, and plainly "when funds allow" when the till is short
	adv.on = true
	g.refit.set_level("lifeboats", 0)
	g.apply_refit()
	var beds: int = g.total_beds()
	var boats: Dictionary = adv.rule(g, "lifeboats")
	var seat_ok: bool = note(beds > g.pax_limit() and Advice.wanted(g) > g.pax_limit(), "the test ship has %d beds, %d seats, %d wanted" % [beds, g.pax_limit(), Advice.wanted(g)])
	seat_ok = note(str(boats.get("id", "")) == "lifeboats" and float(boats.get("price", 0.0)) == g.refit.next_cost("lifeboats") and str(boats.get("open", "")) == "dock" and adv.rule(g, "cabins").is_empty(), "lifeboats: %s" % str(boats)) and seat_ok
	var poor: Dictionary = adv.best(g, 0.0)
	var rich: Dictionary = adv.best(g, 1e6)
	var funds_ok: bool = note(not poor.is_empty() and not poor["afford"] and Advice.say(poor).begins_with("Purser's advice, when funds allow: ") and Advice.say(poor).contains("$"), "no money: %s" % Advice.say(poor))
	funds_ok = note(not rich.is_empty() and rich["afford"] and not Advice.say(rich).contains("when funds allow") and adv.line(g) == Advice.say(adv.best(g)), "money: %s" % Advice.say(rich)) and funds_ok

	# ---- never anything owned: every seat bought, then the whole yard
	g.refit.set_level("lifeboats", g.refit.max_level("lifeboats"))
	g.apply_refit()
	var owned_ok: bool = note(adv.rule(g, "lifeboats").is_empty() and none_owned(adv.candidates(g)), "lifeboats all bought")
	for up in Advice.YARD:
		g.refit.set_level(up, g.refit.max_level(up))
	g.apply_refit()
	var yard: Array = adv.candidates(g)
	owned_ok = note(Advice.yard_empty(g) and none_owned(yard) and yard.all(func(a): return str(a["do"][0]) != "refit") and adv.rule(g, "refit").is_empty() and adv.rule(g, "bargain").is_empty(), "the yard empty") and owned_ok

	# ---- never anything locked: a Spa before the rank for it
	g.lux.open_all = false
	var lock_ok := true
	if g.career.rank() < 3:
		lock_ok = note(adv.rule(g, "rank").is_empty() and adv.room(g, "x", "spa", "").is_empty() and adv.room(g, "x", "table", "").is_empty() and none_owned(adv.candidates(g)), "a Spa before the rank")
	g.gazette.on = true
	g.gazette.stars = 3
	g.follies.on = true
	g.follies.owned = {}
	if g.career.rank() < 3 and g.count_rooms("spa") == 0 and g.count_rooms("table") == 0:
		lock_ok = note(adv.rule(g, "star").is_empty(), "the fourth star's Spa before the rank") and lock_ok
	g.lux.open_all = true

	# ---- the yard empty: the next star's want, then the follies, cheapest first, and only those she has the stars for
	var star: Dictionary = adv.rule(g, "star")
	var late_ok := true
	if g.count_rooms("spa") == 0 and g.count_rooms("table") == 0:
		late_ok = note(not star.is_empty() and str(star["why"]) == "The Gazette's fourth star wants one." and ["a Spa", "an upper deck", "Stairs"].has(str(star["name"])), "fourth star: %s" % str(star))
	g.gazette.stars = 1
	late_ok = note(none_owned([adv.rule(g, "folly")] if not adv.rule(g, "folly").is_empty() else []), "follies at one star") and late_ok
	g.gazette.stars = g.gazette.TOP
	var bought := 0
	var last_price := 0.0
	for i in 8:
		var f: Dictionary = adv.rule(g, "folly")
		if f.is_empty():
			break
		late_ok = note(not g.follies.has(str(f["do"][1])) and str(f["open"]) == "follies" and float(f["price"]) >= last_price and str(f["why"]) != "", "folly %s" % str(f["name"])) and late_ok
		if g.follies.block_reason(g, str(f["do"][1])) != "" and float(f["price"]) <= g.money:
			late_ok = note(false, "advised a folly the yard refuses: %s" % str(f["name"])) and late_ok
		last_price = float(f["price"])
		g.follies.owned[str(f["do"][1])] = true
		bought += 1
	late_ok = note(bought >= 3 and adv.rule(g, "folly").is_empty(), "%d follies advised, and then none" % bought) and late_ok
	g.follies.owned = {}
	g.refit.set_level("lifeboats", 0)
	late_ok = note(adv.rule(g, "folly").is_empty() and adv.rule(g, "star").is_empty(), "no follies while the yard has seats to sell") and late_ok
	g.refit.set_level("lifeboats", g.refit.max_level("lifeboats"))
	g.follies.on = false
	g.gazette.on = false
	late_ok = note(adv.rule(g, "folly").is_empty() and adv.rule(g, "star").is_empty(), "nor with the Gazette away") and late_ok

	# ---- the click: each line opens what sells it
	adv.go(g, Advice.item("lifeboats", "Lifeboats", 1.0, "", "dock", ["refit", "lifeboats"]))
	var go_ok: bool = note(g.refit_panel.visible and g.refit_panel.page_on == 0, "dock")
	adv.go(g, Advice.item("folly", "a Gold Funnel", 1.0, "", "follies", ["folly", "funnel"]))
	go_ok = note(g.refit_panel.visible and g.refit_panel.page_on == 1, "follies page") and go_ok
	g.refit_panel.close()
	g.tool = ""
	adv.go(g, Advice.item("wants", "a Buffet", 1.0, "", "build:buffet", ["build", "buffet"]))
	go_ok = note(g.menu.open == "build" and g.tool == "buffet" and not g.refit_panel.visible, "build") and go_ok
	g.tool = ""
	adv.go(g, Advice.item("cleaner", "a cleaner", 1.0, "", "crew:cleaner", ["hire", "cleaner"], true))
	go_ok = note(g.office.visible and g.office.tab == "hire" and g.office.job == "cleaner" and g.menu.open == "", "office") and go_ok
	g.office.visible = false
	adv.go(g, Advice.item("x", "an upper deck", 1.0, "", "view", ["deck"]))
	go_ok = note(g.menu.open == "view", "view") and go_ok
	g.menu.set_open("")
	adv.go(g, Advice.item("stores", "stores for the hold", 1.0, "", "stores", ["stores"]))
	go_ok = note(g.prov_panel.visible, "stores") and go_ok
	g.prov_panel.close()
	adv.go(g, Advice.item("port", "Tenders", 0.0, "", "voyage", ["route", "sangria_sands"]))
	go_ok = note(g.planner.visible, "voyage") and go_ok
	g.planner.close()
	adv.go(g, {})
	go_ok = note(g.menu.open == "" and not g.refit_panel.visible and not g.office.visible, "nothing") and go_ok

	# ---- the report: the line is a button along the foot of the sheet, short report or long, and nothing is under 12 pt
	var rv = g.report_panel
	var said: String = "Purser's advice, when funds allow: Lifeboats, $18,000. 148 beds, 150 lifeboat seats, and custom for more of both. Seats first: a bed without one sails empty."
	rv.show_report(SHORT + "\n" + said, 2000.0)
	var b: Button = rv.advice_btn
	var foot: Control = g.btn_next
	var sheet_ok: bool = note(b.visible and b.text == said and not rv.body.get_parsed_text().contains("Purser") and rv.drawn_text().contains(said) and not rv.wide and rv.font_px == 13 and rv.fits(), "short, with advice")
	sheet_ok = note(b.position.y >= rv.body.position.y + rv.body.size.y and b.position.y + b.size.y <= foot.position.y and b.position.x >= 0.0 and b.position.x + b.size.x <= rv.size.x and b.get_minimum_size().y <= b.size.y + 0.5, "the button sits between the text and Back to port (%s, needs %s)" % [str(b.size), str(b.get_minimum_size())]) and sheet_ok
	rv.show_report(LONG + "\n" + said, 4006.0)
	sheet_ok = note(b.visible and rv.wide and rv.fits() and rv.font_px >= 12 and b.position.y + b.size.y <= foot.position.y and b.position.x + b.size.x <= rv.size.x and b.get_minimum_size().y <= b.size.y + 0.5
		and rv.position.x >= 0.0 and rv.position.x + rv.size.x <= 1280.0 and rv.position.y + rv.size.y <= g.menu.BAR_Y and absf(foot.position.x + foot.size.x / 2.0 - rv.size.x / 2.0) < 1.0, "long, with advice: %d pt, wide %s, fits %s" % [rv.font_px, str(rv.wide), str(rv.fits())]) and sheet_ok
	rv.show_report(LONG, 4006.0)
	sheet_ok = note(not b.visible and rv.wide and rv.fits() and rv.font_px >= 12, "long, without") and sheet_ok
	rv.show_report(EVERY, 84006.0)
	sheet_ok = note(rv.fits() and rv.font_px >= 12 and rv.position.x >= 0.0 and rv.position.x + rv.size.x <= 1280.0 and b.position.y + b.size.y <= foot.position.y and rv.drawn_text().contains("172 gave up"), "everything at once: %d pt on a sheet %d wide, %d of %d px" % [rv.font_px, int(rv.size.x), rv.side.get_content_height(), int(rv.side.size.y)]) and sheet_ok
	rv.show_report(SHORT.replace("Profit:", "Excursions:     $0\nShow fees:     -$0\nRefunds:       -$0  (0 furious)\nProfit:") + "\nShelves: 0 customers found them empty, 11 units of food went off", 2000.0)
	sheet_ok = note(rv.drawn_text().contains("Ticket sales") and not rv.drawn_text().contains("Excursions") and not rv.drawn_text().contains("Show fees") and not rv.drawn_text().contains("Refunds") and not rv.drawn_text().contains("Shelves"), "what did not happen is left out") and sheet_ok
	rv.show_report(SHORT.replace("Profit:", "Refunds:       -$48  (0 furious)\nProfit:") + "\nShelves: 3 customers found them empty, 11 units of food went off", 2000.0)
	sheet_ok = note(rv.drawn_text().contains("Refunds") and rv.drawn_text().contains("Shelves: 3"), "and what did is not") and sheet_ok
	rv.show_report(SHORT, 2000.0)
	sheet_ok = note(not b.visible and not rv.wide and rv.size.x == 600.0 and absf(rv.position.x - 340.0) < 1.0 and absf(foot.position.x - 210.0) < 1.0, "and a short one puts the sheet back as it was") and sheet_ok

	# ---- short of something and not a square of deck left for it: he says so, and does not say that nothing is wanted
	var full_ok: bool = true
	var wants_was: Dictionary = Forecast.wants(g, Advice.aboard(g))
	if not (wants_was["short"] as Array).is_empty():
		full_ok = note(adv.words(g, {}).begins_with("Purser's advice: nothing that will fit. She is short of ") and not adv.words(g, {}).contains(" for,"), "no room: " + adv.words(g, {}))
	else:
		full_ok = note(adv.words(g, {}) == Advice.NOTHING, "nothing wanted: " + adv.words(g, {}))
	sheet_ok = sheet_ok and full_ok

	# ---- the Cruise shelf: a strip along its top when there is advice, and the shelf as it was when there is none
	g.refit.set_level("lifeboats", 0)
	g.apply_refit()
	adv.cached_at = -1.0
	g.menu.set_open("cruise")
	g.menu.refresh(0.0)
	var shelf: Control = g.menu.shelves["cruise"]
	var strip = g.menu.advice_strip
	var shelf_ok: bool = note(strip.visible and strip.title == adv.line(g) and strip.title.begins_with("Purser's advice") and strip.sub != "", "strip: %s" % strip.title)
	shelf_ok = note(shelf.position.y + shelf.size.y == 705.0 and shelf.position.y == 620.0 - 32.0 and strip.position.y + strip.size.y <= g.menu.cruise["voyage"].position.y and g.menu.cruise["voyage"].position.y + g.menu.cruise["voyage"].size.y <= shelf.size.y, "the shelf grows upwards to hold it") and shelf_ok
	adv.on = false
	adv.cached_at = -1.0
	g.menu.refresh(0.0)
	shelf_ok = note(not strip.visible and shelf.position.y == 620.0 and shelf.size.y == 85.0 and g.menu.cruise["voyage"].position.y == 11.0, "and is as it was without") and shelf_ok
	g.menu.set_open("")

	# ---- and from the report: a click on the button takes her back to port first, then opens the door
	adv.on = true
	g.phase = g.PH_REPORT
	rv.show_report(SHORT + "\n" + said, 2000.0)
	rv.visible = true
	rv.advice_btn.pressed.emit()
	var home_ok: bool = note(g.phase == g.PH_PORT and not rv.visible and g.refit_panel.visible and g.refit_panel.page_on == 0, "from the report: phase %d, sheet %s, dock %s" % [g.phase, str(rv.visible), str(g.refit_panel.visible)])
	g.refit_panel.close()

	# ---- as she was
	for up in levels:
		g.refit.set_level(up, int(levels[up]))
	for up in Advice.YARD:
		if not levels.has(up):
			g.refit.set_level(up, 0)
	g.apply_refit()
	adv.on = was[0]
	g.money = was[1]
	g.lux.open_all = was[2]
	g.gazette.on = was[3]
	g.gazette.stars = was[4]
	g.follies.on = was[5]
	g.follies.owned = was[6]
	g.wear_on = was[7]
	g.phase = was[8]
	g.reputation = was[9]
	g.tool = was[10]
	adv.cached_at = -1.0
	print("ADVICE TEST: ", "PASS" if off_ok and seat_ok and funds_ok and owned_ok and lock_ok and late_ok and go_ok and sheet_ok and shelf_ok and home_ok else "FAIL",
		"  off ", off_ok, ", seats first ", seat_ok, ", when funds allow ", funds_ok, ", nothing owned ", owned_ok, ", nothing locked ", lock_ok, ", stars and follies last ", late_ok, " (", bought, " follies)",
		", clicks ", go_ok, ", report ", sheet_ok, ", shelf ", shelf_ok, ", from the report ", home_ok, why)
