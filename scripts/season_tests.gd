extends RefCounted
# Cruise Shipulator - the self-test for the Five Stars round: what the Purser learned (relief stewards, Theatres, swaps,
# Suites, and never "nothing wants buying" below five stars), what the Gazette minded, and the Gazette's Season.
#
# Run last of all by `--autotest --savetest` (scripts/selftests.gd), on the real test ship, which it leaves changed.
# Two lines, each ending in PASS or FAIL. What needs no ship is in tests/test_season.gd.

const Advice = preload("res://scripts/advice.gd")
const AdviceTests = preload("res://scripts/advice_tests.gd")
const Minded = preload("res://scripts/minded.gd")
const Ports = preload("res://scripts/ports.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const Season = preload("res://scripts/season.gd")
const Swap = preload("res://scripts/swap.gd")

const SLOT := 95
# The longest the block can be, for the sheet on which everything happened.
const MINDED := "What the Gazette minded:\n  Bored: 23 points a head. A Theatre, $5,000, where the forward Casino upstairs stands, would help.\n  Queues and shut doors: 19 points a head. The Captain's Table had the worst of it, and no clear deck for more.\n  Dirt and breakdowns: 11 points a head. Spread the busiest rooms out, so the cleaners pass them all.\n\n"
const SEASON_LINE := "Season: Cold Comfort, cruise 4 of 5. Calls in the fjords: 3 of 4. Mean 74%, 75% wanted.\n"

var g
var why := ""


func note(ok: bool, what: String) -> bool:
	if not ok:
		why += " [" + what + "]"
	return ok


func run(game) -> void:
	g = game
	purser()
	season()


func purser() -> void:
	why = ""
	var adv = g.advice
	adv.on = true
	adv.said = {}
	g.phase = g.PH_PORT
	g.lux.open_all = false
	g.gazette.on = true
	g.gazette.stars = 2
	g.money = 60000.0
	g.reputation = 85.0
	g.demand = 1.0

	# ---- a spare for every five staffed rooms, once they all have one
	while g.ship_size() < Advice.RELIEF_FROM:
		var at: Array = Advice.scan(g, "cabins")
		if at.is_empty() or g.place_room("cabins", at[0], int(at[1]), true) == null:
			break
	var rooms: int = Advice.staffed_rooms(g)
	for c in g.crew.duplicate():
		if c.role == "steward" and g.count_crew("steward") > rooms:
			g.dismiss(c)
	while g.count_crew("steward") < rooms:
		g.hire("steward")
	var a: Dictionary = adv.rule(g, "relief")
	var ok: bool = note(g.ship_size() >= Advice.RELIEF_FROM and str(a.get("id", "")) == "relief" and a["do"] == ["hire", "steward"], "relief: %s" % str(a))
	while g.count_crew("steward") < rooms + int(rooms / float(Advice.ROOMS_A_SPARE)):
		g.hire("steward")
	ok = note(adv.rule(g, "relief").is_empty(), "and no more than that") and ok

	# ---- swaps: never the last of a kind, never at sea, never a cabin; one press does both, at the usual prices
	var swap_ok := true
	for r in g.rooms.duplicate():      # one of each to begin with
		if Swap.GIVES.has(r.type) and g.count_rooms(r.type) > 1:
			g.demolish(r)
	swap_ok = note(Swap.find(g, "theatre").is_empty(), "nothing goes that is the last of its kind") and swap_ok
	var where: Array = Advice.scan(g, "bar")
	swap_ok = note(not where.is_empty() and g.place_room("bar", where[0], int(where[1]), true) != null, "a second Bar") and swap_ok
	var s: Dictionary = Swap.find(g, "suite")
	swap_ok = note(not s.is_empty() and s["room"].type == "bar", "a Suite for a Bar: %s" % str(s)) and swap_ok
	if not s.is_empty():
		g.phase = g.PH_SEA
		swap_ok = note(Swap.find(g, "suite").is_empty() and not Swap.carry_out(g, s) and adv.swap(g, "x", "suite", "").is_empty(), "never at sea") and swap_ok
		g.phase = g.PH_PORT
		var till: float = g.money
		var n: int = g.rooms.size()
		var beds: int = g.cabin_beds()
		var suites: int = g.count_rooms("suite")
		var shut: int = g.rooms.filter(func(r): return g.find_path(g.GANGWAY + Vector2i(1, 0), r.entry).is_empty()).size()
		g.swap_panel.show_swap(s)
		swap_ok = note(g.swap_panel.visible and g.modal_open() and g.swap_panel.lbl_sum.text.contains("$4,000") and g.swap_panel.lbl_sum.text.contains("$900") and g.swap_panel.lbl_sum.text.contains("$3,100"), "the card has the sum: %s" % g.swap_panel.lbl_sum.text) and swap_ok
		swap_ok = note(Rect2(0, 40, 1280, 664).encloses(g.swap_panel.card.get_rect()) and not g.swap_panel.card.get_rect().intersects(g.swap_panel.both()), "beside the site, not on it: %s, %s" % [str(g.swap_panel.card.get_rect()), str(g.swap_panel.both())]) and swap_ok
		g.swap_panel.btn_leave.pressed.emit()
		swap_ok = note(not g.swap_panel.visible and g.money == till and g.rooms.size() == n, "left alone, nothing changes") and swap_ok
		g.swap_panel.show_swap(s)
		g.swap_panel.btn_do.pressed.emit()
		swap_ok = note(is_equal_approx(till - g.money, 4000.0 - 900.0) or g.money > till - 3100.0, "paid %d" % int(till - g.money)) and swap_ok      # a goal met on the spot may pay a bonus as well
		swap_ok = note(g.rooms.size() == n and g.count_rooms("suite") == suites + 1 and g.count_rooms("bar") == 1 and g.cabin_beds() == beds and g.rooms.filter(func(r): return g.find_path(g.GANGWAY + Vector2i(1, 0), r.entry).is_empty()).size() <= shut, "both halves done, and nobody walled in: %d rooms of %d, %d suites, %d bars, beds %d of %d, shut off before %d" % [g.rooms.size(), n, g.count_rooms("suite"), g.count_rooms("bar"), g.cabin_beds(), beds, shut]) and swap_ok
		swap_ok = note(not Swap.still(g, s), "and it cannot be done twice") and swap_ok

	# ---- below five stars there is always something to be said
	var words_ok := true
	for stars in [1, 2, 3, 4]:
		g.gazette.stars = stars
		for tops in [[], [[Minded.BORED, 23.0]], [[Minded.QUEUES, 5.0], [Minded.SINGING, 3.0]]]:
			for heads in [0, 40]:
				g.minded.heads = heads
				g.minded.tops = tops
				for same in [true, false]:
					g.minded.rooms_then = g.rooms.size() if same else 0
					g.minded.crew_then = g.crew.size()
					words_ok = note(not adv.words(g, {}).contains("nothing wants buying") and adv.words(g, {}).begins_with("Purser's advice: "), "%d stars: %s" % [stars, adv.words(g, {})]) and words_ok
	g.gazette.stars = 3
	g.minded.heads = 40
	g.minded.tops = [[Minded.SINGING, 9.0]]
	g.minded.rooms_then = g.rooms.size()
	g.minded.crew_then = g.crew.size()
	var m: Dictionary = adv.rule(g, "minded")
	words_ok = note(not m.is_empty() and str(m["why"]).contains("9 points a head"), "what they minded: %s" % str(m)) and words_ok
	g.hire("steward")
	words_ok = note(adv.rule(g, "minded").is_empty(), "one thing, then sail and see") and words_ok

	# ---- the fifth star wants a Suite: he names one that can be had, and never by himself pulls a Cabin Block down
	var levels: Dictionary = g.refit.levels.duplicate(true)
	for up in g.refit.UPGRADES:
		g.refit.levels[str(up["id"])] = g.refit.max_level(str(up["id"]))
	g.gazette.stars = 4
	var had: Array = g.rooms.filter(func(r): return r.type == "suite").map(func(r): return [r.rect.position, r.door])
	for r in g.rooms.duplicate():
		if r.type == "suite":
			g.demolish(r)
	adv.said = {}
	var fifth: Dictionary = adv.room_or_swap(g, "star", "suite", "")
	var hand: Dictionary = adv.by_hand(g)
	words_ok = note(not fifth.is_empty() and fifth["do"][0] in ["build", "swap"] and (hand.is_empty() or hand["do"] == ["pull", "suite"]) and adv.rule(g, "suites").is_empty(), "the fifth star's Suite: %s, %s" % [str(fifth), str(hand)]) and words_ok
	var star: Dictionary = adv.rule(g, "star")
	words_ok = note(not star.is_empty() and str(star["why"]).contains("star wants one"), "and the star rule: %s" % str(star)) and words_ok
	for h in had:
		g.place_room("suite", h[0], int(h[1]), true)
	g.refit.levels = levels

	# ---- a suggestion is made twice, and then rests
	adv.said = {}
	var v: int = g.voyage
	adv.named(g, {"id": "week", "afford": true})
	var rest: Array = []
	for i in 9:
		g.voyage = v + i
		rest.append(adv.hushed(g, "week"))
	g.voyage = v
	adv.said = {}
	words_ok = note(rest == [false, false, true, true, true, true, true, false, false], "said twice, then quiet for five: %s" % str(rest)) and words_ok

	# ---- every remedy is a thing she can have, or a thing to do
	var cure_ok := true
	g.gazette.stars = 3
	for cause in Minded.N:
		var r: Dictionary = g.minded.remedy(g, cause)
		var it: Dictionary = r["item"]
		cure_ok = note(str(r["text"]).ends_with(".") and str(r["text"]).length() < 120, "%s: %s" % [Minded.NAMES[cause], r["text"]]) and cure_ok
		if not it.is_empty():
			cure_ok = note(it["do"][0] != "build" or (g.lux.may_build(g, it["do"][1]) and not adv.spot(g, it["do"][1]).is_empty()), "a room that fits: %s" % r["text"]) and cure_ok
			cure_ok = note(it["do"][0] != "refit" or not g.refit.is_maxed(it["do"][1]), "a refit not owned: %s" % r["text"]) and cure_ok

	# ---- the sheet: the block at its longest, on the longest report there is, with a Season's line as well
	var rv = g.report_panel
	rv.show_report(AdviceTests.SHORT.replace("\n\nReputation", "\n\n" + MINDED + "Reputation"), 2000.0)
	var sheet_ok: bool = note(rv.fits() and rv.font_px >= 12 and rv.drawn_text().contains("What the Gazette minded:"), "short: %d pt" % rv.font_px)
	rv.show_report(AdviceTests.EVERY.replace("Top complaints:", MINDED + "Top complaints:").replace("Theatre: 15 shows", SEASON_LINE + "Theatre: 15 shows"), 84006.0)
	sheet_ok = note(rv.fits() and rv.font_px >= 12 and rv.position.x >= 0.0 and rv.position.x + rv.size.x <= 1280.0 and rv.drawn_text().contains("172 gave up") and rv.drawn_text().contains("Season: Cold Comfort"),
		"everything: %d pt on %d wide, left %d of %d, right %d of %d" % [rv.font_px, int(rv.size.x), rv.body.get_content_height(), int(rv.body.size.y), rv.side.get_content_height(), int(rv.side.size.y)]) and sheet_ok
	rv.visible = false
	print("PURSER TEST: ", "PASS" if ok and swap_ok and words_ok and cure_ok and sheet_ok else "FAIL", "  relief ", ok, ", swaps ", swap_ok, ", never nothing ", words_ok, ", remedies ", cure_ok, ", report ", sheet_ok, why)


func season() -> void:
	why = ""
	var s = g.season
	# ---- off, there is none of it anywhere
	s.on = false
	var off_ok: bool = note(s.rows(g).is_empty() and s.settle(g) == "" and s.note(g) == "" and s.shelf_lock(g) != "" and not g.career_stats(false).has("pennants"), "off")

	# ---- the first cards: at three stars, two of them, different
	s.on = true
	s.quiet = false
	s.auto = ""
	s.begun = false
	s.offers = []
	s.card = ""
	s.pennants = []
	s.last = ""
	g.phase = g.PH_PORT
	g.charter_panel.visible = false
	g.wear_on = true
	g.rowdy_on = true
	g.weather.on = true
	g.gazette.stars = 2
	s.home(g)
	var deal_ok: bool = note(g.career.rank() >= Season.FROM_RANK or s.offers.is_empty(), "nothing at two stars")
	g.gazette.stars = 3
	s.home(g)
	deal_ok = note(s.offers.size() == 2 and s.offers[0] != s.offers[1] and s.begun and g.season_panel.pending and s.note(g) != "", "two cards: %s" % str(s.offers)) and deal_ok
	var desk: Array = s.offers.duplicate()
	g.gazette.stars = 1
	s.home(g)
	deal_ok = note(s.offers == desk, "and they stay on the desk until one is picked") and deal_ok

	# ---- a card won is not dealt again until all eight are
	var seen := {}
	for i in 60:
		s.pennants = ["tour", "cold", "dry", "net"]
		s.deal(g)
		for id in s.offers:
			seen[id] = true
	deal_ok = note(not s.pennants.any(func(id): return seen.has(id)) and seen.size() == (4 if g.ship_size() >= Season.SKELETON_FROM else 3) and seen.has("skeleton") == (g.ship_size() >= Season.SKELETON_FROM), "dealt %s to a ship of %d" % [str(seen.keys()), g.ship_size()]) and deal_ok      # Skeleton Crew is for ships big enough to have one
	s.pennants = Season.CARDS.map(func(c): return str(c["id"]))
	s.deal(g)
	deal_ok = note(s.offers.size() == 2, "and then they come round again") and deal_ok

	# ---- five cruises, a save in the middle, a prize at the end
	s.pennants = []
	s.pick(g, "quiet")
	var till: float = g.money
	var text := ""
	var run_ok: bool = note(s.card == "quiet" and s.offers.is_empty() and s.size == g.ship_size(), "picked")
	for i in Season.CRUISES:
		g.phase = g.PH_PORT
		if i == 2:
			run_ok = note(SaveGame.write(SLOT, g.save_data()) and g.load_game(SLOT) and s.card == "quiet" and s.log.size() == 2 and s.size > 0, "saved and loaded after two: %s, %d" % [s.card, s.log.size()]) and run_ok
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path(SLOT)))
			till = g.money
		s.sail(g)
		g.phase = g.PH_SEA
		g.v_n = 40
		g.v_rowdy = 1
		g.v_escorted = 1
		g.rating = 82.0
		g.schedule = Ports.plan_days(["sangria_sands"])
		g.day = 1
		var rows: Array = s.rows(g)
		run_ok = note(rows.size() == 3 and str(rows[0][1]).contains("%d of 5" % (i + 1)) and rows.all(func(r): return not r[2]), "at sea: %s" % str(rows)) and run_ok
		g.phase = g.PH_REPORT
		text = s.settle(g)
		if i < Season.CRUISES - 1:
			run_ok = note(text.begins_with("Season: Quiet Please, cruise %d of 5." % (i + 1)), text) and run_ok
	run_ok = note(text.begins_with("Season won: Quiet Please.") and g.money == till + Season.PRIZE and s.pennants == ["quiet"] and s.card == "" and g.career_stats(false)["pennants"] == ["quiet"], "won: %s, %d" % [text, int(g.money - till)]) and run_ok
	till = g.money
	g.phase = g.PH_PORT
	s.home(g)
	run_ok = note(s.offers.size() == 2 and not s.offers.has("quiet"), "two more: %s" % str(s.offers)) and run_ok
	s.pick(g, "shipshape")
	s.sail(g)
	g.phase = g.PH_REPORT
	for r in g.rooms:
		r.wear = 100.0 if r.type == "toilet" else 0.0
	text = s.settle(g)
	run_ok = note(text.begins_with("Season lost: Shipshape (") and g.money == till and s.card == "" and s.pennants == ["quiet"], "lost early, and free: %s" % text) and run_ok
	for r in g.rooms:
		r.wear = 0.0

	# ---- every card has its rows, at sea and in port, and every screen of the panel fits
	var show_ok := true
	for c in Season.CARDS:
		for phase in [g.PH_PORT, g.PH_SEA]:
			g.phase = phase
			s.card = str(c["id"])
			s.log = [{"r": 70.0, "regions": ["ruins"], "fjords": 1, "dry": 1, "over": 0, "dear": 0, "sang": 1, "broken": 0, "dodged": 0}]
			show_ok = note(s.rows(g).size() >= 2 and s.shelf_sub() == "Cruise 2 of 5", "rows of %s" % c["title"]) and show_ok
			g.season_panel.show_season()
			show_ok = note(fits_screen(), "%s under way: %s" % [c["title"], str(g.season_panel.card.get_combined_minimum_size())]) and show_ok
	s.card = ""
	s.log = []
	g.phase = g.PH_PORT
	for i in range(0, 8, 2):
		s.offers = [str(Season.CARDS[i]["id"]), str(Season.CARDS[i + 1]["id"])]
		g.season_panel.show_season()
		show_ok = note(fits_screen() and g.season_panel.picks.size() == 2 and g.modal_open(), "the desk with %s: %s" % [str(s.offers), str(g.season_panel.card.get_combined_minimum_size())]) and show_ok
	g.season_panel.picks[1].pressed.emit()
	show_ok = note(s.card == "net" and not g.season_panel.visible, "the button picks: %s" % s.card) and show_ok
	g.season_panel.show_season()
	g.season_panel.btn_give_up.pressed.emit()
	show_ok = note(s.card == "net" and g.season_panel.visible, "giving up is asked twice") and show_ok
	g.season_panel.btn_give_up.pressed.emit()
	show_ok = note(s.card == "" and not g.season_panel.visible, "and then done") and show_ok

	# ---- a save at every stage comes back as it was, with a commission beside it and the rating written into its letter
	var kept_ok := true
	var one := {"r": 81.5, "regions": ["ruins"], "fjords": 1, "dry": 1, "over": 0, "dear": 0, "sang": 1, "broken": 0, "dodged": 0}
	var ch = g.charters
	var ch_was := [ch.on, ch.quiet]
	ch.on = true
	ch.quiet = true
	var all: Array = Season.CARDS.map(func(c): return str(c["id"]))
	for stage in [["the desk", ["cold", "net"], "", 0, []], ["mid-Season", [], "dry", 2, ["net"]], ["the last cruise", [], "quiet", 4, ["net"]], ["all eight won", ["tour", "people"], "", 0, all]]:
		s.offers = stage[1].duplicate()
		s.card = stage[2]
		s.log = []
		for i in int(stage[3]):
			s.log.append(one.duplicate(true))
		s.pennants = stage[4].duplicate()
		s.size = 72
		s.asked = 83
		s.past = [70.0, 81.5, 90.0]
		ch.offer = "recluse"
		ch.taken = true
		ch.size = 200
		ch.asked = 93
		var then: Dictionary = JSON.parse_string(JSON.stringify(s.save_state()))
		SaveGame.write(SLOT, g.save_data())
		s.offers = []
		s.card = "tour"
		s.pennants = []
		ch.asked = 0
		ch.offer = ""
		var loaded: bool = g.load_game(SLOT)
		kept_ok = note(loaded and JSON.stringify(JSON.parse_string(JSON.stringify(s.save_state()))) == JSON.stringify(then), "saved at %s: %s" % [stage[0], str(s.save_state())]) and kept_ok
		kept_ok = note(ch.taken and ch.asked == 93 and ch.want_text(ch.current(), ch.current()["conds"][-1], 200) == "93% or better" and not g.season_panel.pending, "and the letter with it: %d" % ch.asked) and kept_ok
	var old: Dictionary = ch.save_state()
	old.erase("asked")
	ch.load_state(old)      # accepted before the bar followed her form
	kept_ok = note(ch.taken and ch.asked == 0 and ch.want_text(ch.current(), ch.current()["conds"][0], 200) == "90% or better", "an old letter keeps its old terms") and kept_ok

	# ---- a letter that would lose the Season says so
	s.card = "dry"
	s.size = 200
	s.log = [one.merged({"dry": 0}, true), one.merged({"dry": 0}, true)]
	kept_ok = note(s.clash(g, "antiquarians") != "" and s.clash(g, "cartographers") != "" and s.clash(g, "thrift") == "", "every cruise left must stay at sea") and kept_ok
	s.log = [one.duplicate(true)]
	kept_ok = note(s.clash(g, "antiquarians") == "", "two of four left") and kept_ok
	s.card = "skeleton"
	kept_ok = note(s.clash(g, "recluse").contains("crew at most"), "fewer aboard, fewer hands") and kept_ok
	s.card = ""
	s.log = []
	s.offers = []
	s.pennants = []
	kept_ok = note(s.clash(g, "recluse") == "", "no Season, no clash") and kept_ok
	ch.offer = ""
	ch.taken = false
	ch.asked = 0
	ch.on = ch_was[0]
	ch.quiet = ch_was[1]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path(SLOT)))

	# ---- the Cruise shelf holds nine buttons, and their words fit
	g.menu.set_open("cruise")
	g.menu.refresh(0.0)
	var shelf: Control = g.menu.shelves["cruise"]
	var font: Font = ThemeDB.fallback_font
	for id in g.menu.cruise:
		var b = g.menu.cruise[id]
		show_ok = note(b.position.x + b.size.x <= shelf.size.x and shelf.position.x + shelf.size.x <= 1280.0 and 14.0 + font.get_string_size(b.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= b.size.x and 14.0 + font.get_string_size(b.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 21.0 <= b.size.x, "the %s button: %s" % [id, b.sub]) and show_ok
	for words in ["A port is too small", "Two cards waiting", "A letter is waiting", "Lifeboats are full", "No bigger boats"]:
		show_ok = note(14.0 + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= g.menu.CRUISE_W - 6.0, "\"%s\" on a button" % words) and show_ok
	g.menu.set_open("")
	print("SEASON TEST: ", "PASS" if off_ok and deal_ok and run_ok and show_ok and kept_ok else "FAIL", "  off ", off_ok, ", the deal ", deal_ok, ", five cruises ", run_ok, ", panels ", show_ok, ", saves and letters ", kept_ok, why)


func fits_screen() -> bool:
	var sz: Vector2 = g.season_panel.card.get_combined_minimum_size()
	return g.season_panel.visible and sz.x <= 1240.0 and sz.y <= 700.0
