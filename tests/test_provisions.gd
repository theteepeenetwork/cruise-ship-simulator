extends SceneTree
# Headless test for scripts/provisions.gd.
# Run:  godot --headless --path . -s tests/test_provisions.gd

const Provisions = preload("res://scripts/provisions.gd")
const Ports = preload("res://scripts/ports.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.006


func _init() -> void:
	# ---------------------------------------------------------------- buying and capacity
	var p = Provisions.new(100)
	check(p.capacity == 100 and p.total_units() == 0 and p.free_space() == 100, "new hold is empty with the capacity passed in")
	check(Provisions.new().capacity == Provisions.DEFAULT_CAPACITY, "default capacity is DEFAULT_CAPACITY (%d)" % Provisions.DEFAULT_CAPACITY)
	var q: float = p.quote("food", "decent", 40, "port_sunburn")
	var c: float = p.buy("food", "decent", 40, "port_sunburn")
	check(near(q, c) and near(c, 40.0 * 4.2), "quote matches charge within capacity (40 decent food = $%.2f)" % c)
	check(p.units("food") == 40 and p.units("food", "decent") == 40 and p.free_space() == 60, "stock went up by 40, free space down to 60")
	q = p.quote("drink", "", 100, "port_sunburn")
	c = p.buy("drink", "", 100, "port_sunburn")
	check(p.units("drink") == 60 and p.total_units() == 100, "buying 100 with 60 free only loads 60")
	check(near(q, c) and near(c, 60.0 * 2.4), "over-capacity quote matches charge and only bills what fits ($%.2f)" % c)
	check(near(p.buy("gifts", "", 10, "port_sunburn"), 0.0) and p.units("gifts") == 0, "full hold: buy returns 0 and loads nothing")
	check(near(p.quote("gifts", "", 10, "port_sunburn"), 0.0), "full hold: quote is 0")
	check(near(p.buy("food", "decent", -5, "port_sunburn"), 0.0) and near(p.buy("socks", "", 5, "port_sunburn"), 0.0),
		"negative units and unknown lines buy nothing")
	var p2 = Provisions.new(400)
	check(p2.max_affordable("gifts", "", "port_sunburn", 58.5) == 10, "max_affordable: $58.50 buys 10 gifts at $5.85")
	check(p2.max_affordable("drink", "", "port_sunburn", 99999.0) == 400, "max_affordable is capped by the hold")

	# ---------------------------------------------------------------- port prices
	check(near(Provisions.unit_price("drink", "standard", "sangria_sands"), 1.2), "drink is half price in Sangria Sands ($1.20)")
	check(near(Provisions.unit_price("drink", "standard", "shiverdal"), 4.56), "drink is extortionate in Shiverdal ($4.56)")
	check(Provisions.unit_price("food", "decent", "longjohn_inlet") < Provisions.unit_price("food", "decent", "port_sunburn")
		and Provisions.unit_price("food", "decent", "lilo_lagoon") > Provisions.unit_price("food", "decent", "port_sunburn"),
		"food: Longjohn Inlet < home < Lilo Lagoon")
	check(near(Provisions.unit_price("food", "decent", "atlantis"), 4.2), "unknown port charges list price")
	check(Provisions.unit_price("food", "slop", "port_sunburn") < Provisions.unit_price("food", "decent", "port_sunburn")
		and Provisions.unit_price("food", "decent", "port_sunburn") < Provisions.unit_price("food", "fancy", "port_sunburn"),
		"food tiers cost slop < decent < fancy")
	var a = Provisions.new(400)
	var b = Provisions.new(400)
	check(a.buy("gifts", "", 50, "scaffoldia") < b.buy("gifts", "", 50, "columnopolis"), "same gifts cost less in Scaffoldia than Columnopolis")
	var sp: Dictionary = Provisions.speciality("drink", "sangria_sands")
	check(sp["kind"] == "cheap" and str(sp["note"]) != "", "Sangria Sands drink is flagged a bargain with a note")
	sp = Provisions.speciality("gifts", "knitwear_sound")
	check(sp["kind"] == "dear" and str(sp["note"]) != "", "Knitwear Sound gifts are flagged a rip-off with a note")
	sp = Provisions.speciality("food", "port_sunburn")
	check(sp["kind"] == "" and sp["note"] == "", "ordinary prices are not flagged")
	var all_known := true
	var cheap := 0
	var dear := 0
	for id in Ports.ids():
		if not Provisions.PORT_PRICES.has(id):
			all_known = false
		for line in Provisions.LINES:
			var k: String = Provisions.speciality(line, id)["kind"]
			cheap += 1 if k == "cheap" else 0
			dear += 1 if k == "dear" else 0
	for id in Provisions.PORT_PRICES:
		if Ports.get_port(id).is_empty():
			all_known = false
	check(all_known, "every port in ports.gd has a price row and every price row is a real port")
	check(cheap >= 4 and dear >= 4, "there are bargains (%d) and rip-offs (%d) to plan around" % [cheap, dear])
	check(Provisions.line_for_room("buffet") == "food" and Provisions.line_for_room("bar") == "drink"
		and Provisions.line_for_room("shop") == "gifts" and Provisions.line_for_room("pool") == "", "line_for_room maps buffet/bar/shop")

	# ---------------------------------------------------------------- consuming and running out
	var s = Provisions.new(400)
	s.buy("drink", "", 2, "port_sunburn")
	var r: Dictionary = s.consume("drink")
	check(r["ok"] == true and r["tier"] == "standard" and near(r["price_mult"], 1.0) and r["complaint"] == "" and r["left"] == 1,
		"a drink in stock is served at full price with no complaint")
	s.consume("drink")
	r = s.consume("drink")
	check(r["ok"] == false and near(r["price_mult"], 0.0) and near(r["happy"], -Provisions.OUT_PENALTY) and str(r["complaint"]) != "",
		"third drink of two: substitute, no charge, -%.0f happy, '%s'" % [Provisions.OUT_PENALTY, r["complaint"]])
	check(s.units("drink") == 0 and s.stats["missed"]["drink"] == 1 and s.stats["served"]["drink"] == 2, "stock stays at zero and the miss is counted")
	var r2: Dictionary = s.consume("drink")
	check(r2["complaint"] != r["complaint"], "complaints rotate ('%s')" % r2["complaint"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r3: Dictionary = s.consume("drink", rng)
	check(Provisions.COMPLAINTS["drink"].has(r3["complaint"]), "an injected rng picks a complaint from the list")
	for line in Provisions.LINES:
		var e = Provisions.new(10)
		var out: Dictionary = e.consume(line)
		if out["ok"] or str(out["complaint"]) == "" or str(out["tier_name"]) == "":
			check(false, "empty %s gives a substitute and complaint" % line)
	check(s.summary().contains("Drink OUT") and s.summary().contains("Hold 0/400"), "summary flags the empty line: %s" % s.summary())

	var f = Provisions.new(400)
	f.buy("food", "slop", 1, "port_sunburn")
	f.buy("food", "fancy", 1, "port_sunburn")
	f.buy("food", "decent", 1, "port_sunburn")
	check(f.serving_tier("food") == "fancy", "fanciest food is served first")
	var m1: Dictionary = f.consume("food")
	var m2: Dictionary = f.consume("food")
	var m3: Dictionary = f.consume("food")
	check(m1["tier"] == "fancy" and m2["tier"] == "decent" and m3["tier"] == "slop", "food runs down fancy -> decent -> slop")
	check(float(m1["happy"]) > float(m2["happy"]) and float(m2["happy"]) > float(m3["happy"]), "happiness: fancy > decent > slop")
	check(float(m1["price_mult"]) > float(m2["price_mult"]) and float(m2["price_mult"]) > float(m3["price_mult"]), "buffet price: fancy > decent > slop")
	check(f.consume("food")["ok"] == false and f.serving_tier("food") == "", "then the buffet runs out")

	# ---------------------------------------------------------------- spoilage
	var g = Provisions.new(1000)
	g.buy("food", "slop", 100, "port_sunburn")
	g.buy("food", "decent", 100, "port_sunburn")
	g.buy("food", "fancy", 100, "port_sunburn")
	g.buy("drink", "", 100, "port_sunburn")
	g.buy("gifts", "", 100, "port_sunburn")
	var eod: Dictionary = g.end_of_day()
	var lost: Dictionary = eod["lost"]
	check(lost["slop"] == 3 and lost["decent"] == 8 and lost["fancy"] == 16, "100 of each food loses 3 slop, 8 decent, 16 fancy overnight")
	check(eod["total"] == 27 and g.units("food") == 273 and str(eod["text"]) != "", "total lost 27 is reported and removed: %s" % eod["text"])
	check(g.units("drink") == 100 and g.units("gifts") == 100, "drink and gifts do not spoil")
	check(g.stats["spoiled"] == 27, "spoilage is counted for the report")
	var h = Provisions.new(100)
	var eod2: Dictionary = h.end_of_day()
	check(eod2["total"] == 0 and eod2["text"] == "", "an empty hold loses nothing and says nothing")
	var j = Provisions.new(1000)
	j.buy("food", "fancy", 10, "port_sunburn")      # 1.6 units expected
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 3
	var n: int = j.end_of_day(rng2)["total"]
	check(n == 1 or n == 2, "with an rng the fraction rounds by chance (lost %d of 10 fancy)" % n)

	# ---------------------------------------------------------------- recommendation
	var r16: Dictionary = Provisions.recommended(16, 3)
	var r40: Dictionary = Provisions.recommended(40, 3)
	var r40long: Dictionary = Provisions.recommended(40, 6)
	check(int(r40["food"]) > int(r16["food"]) and int(r40["drink"]) > int(r16["drink"]) and int(r40["gifts"]) > int(r16["gifts"]),
		"more passengers need more of everything")
	check(int(r40long["food"]) > int(r40["food"]) and int(r40long["drink"]) == 2 * int(r40["drink"]), "more days need more (drink exactly doubles)")
	check(int(r40long["food"]) > 2 * int(r40["food"]), "food more than doubles over twice the days (spoilage)")
	check(int(Provisions.recommended(40, 3, "fancy")["food"]) > int(r40["food"]) and int(Provisions.recommended(40, 3, "slop")["food"]) < int(r40["food"]),
		"fancy food needs a bigger order than decent, slop a smaller one")
	check(int(Provisions.recommended(0, 3)["total"]) == 0 and int(Provisions.recommended(40, 0)["total"]) == 0, "no passengers or no days needs nothing")
	check(int(r40["food"]) >= 130 and int(r40["drink"]) >= 130 and int(r40["gifts"]) >= 80,
		"40 pax x 3 days covers the busy end of demand (130 meals, 130 drinks, 80 gifts): %s" % str(r40))

	# A simulated cruise on the recommended load never runs out at typical demand.
	var sim = Provisions.new(Provisions.DEFAULT_CAPACITY)
	for line in Provisions.LINES:
		sim.buy(line, "decent" if line == "food" else "", int(r40[line]), "port_sunburn")
	for d in 3:
		for i in 40:
			sim.consume("food")
			sim.consume("drink")
		for i in 24:
			sim.consume("gifts")
		sim.end_of_day()
	check(sim.total_missed() == 0, "recommended load lasts 40 pax x 3 days at 40 meals, 40 drinks, 24 gifts a day (left: %s)" % sim.summary())

	# ---------------------------------------------------------------- balance: 40 passengers x 3 days
	var cost: float = Provisions.cost_of(r40, "decent")
	var sales: float = 105.0 * 14.0 + 105.0 * 9.0 + 60.0 * 22.0      # mid-range meals, drinks, shop visits
	var pct_sales: float = cost / sales * 100.0
	var pct_cruise: float = cost / 9000.0 * 100.0
	print("")
	print("  BALANCE 40 pax x 3 days, decent food, home prices")
	print("    recommended: food %d  drink %d  gifts %d  = %d units (default hold %d)" % [
		int(r40["food"]), int(r40["drink"]), int(r40["gifts"]), int(r40["total"]), Provisions.DEFAULT_CAPACITY])
	print("    cost $%.2f   vs typical buffet+bar+shop sales $%.0f = %.1f%%   vs whole-cruise revenue $9000 = %.1f%%" % [cost, sales, pct_sales, pct_cruise])
	for tier in ["slop", "fancy"]:
		var rt: Dictionary = Provisions.recommended(40, 3, tier)
		var ct: float = Provisions.cost_of(rt, tier)
		var mult: float = Provisions.tier_info("food", tier)["price_mult"]
		var st: float = 105.0 * 14.0 * mult + 105.0 * 9.0 + 60.0 * 22.0
		print("    %-6s food: %d units, load costs $%.2f, sales about $%.0f (%.1f%%)" % [tier, int(rt["food"]), ct, st, ct / st * 100.0])
	var r16c: float = Provisions.cost_of(r16, "decent")
	print("    starter ship 16 pax x 3 days: %d units, $%.2f (of about $7,000 spare cash)" % [int(r16["total"]), r16c])
	print("    40 pax x 10 days would need %d units: more than one hold, so restock in port" % int(Provisions.recommended(40, 10)["total"]))
	print("")
	check(int(r40["total"]) <= Provisions.DEFAULT_CAPACITY, "the 40 x 3 load (%d) fits the default hold (%d)" % [int(r40["total"]), Provisions.DEFAULT_CAPACITY])
	check(pct_sales >= 25.0 and pct_sales <= 45.0, "it costs 25-45%% of the sales it supports (%.1f%%)" % pct_sales)
	check(pct_cruise >= 5.0 and pct_cruise <= 25.0, "and a noticeable but not ruinous slice of the whole cruise's revenue (%.1f%%)" % pct_cruise)
	check(r16c < 7000.0 * 0.15, "a starter ship can easily afford its first load ($%.0f)" % r16c)
	check(int(Provisions.recommended(40, 10)["total"]) > Provisions.DEFAULT_CAPACITY, "a 10-day cruise cannot carry everything from home")

	# ---------------------------------------------------------------- shortfall and auto-fill
	var t = Provisions.new(400)
	t.buy("drink", "", 100, "port_sunburn")
	var sf: Dictionary = t.shortfall(40, 3)
	check(int(sf["drink"]) == int(r40["drink"]) - 100 and int(sf["food"]) == int(r40["food"]), "shortfall subtracts what is aboard")
	var plan: Dictionary = t.autofill_plan(40, 3, "decent", "port_sunburn", 99999.0)
	check(plan["short"] == false and int(plan["food"]) == int(sf["food"]) and near(plan["cost"], Provisions.cost_of(sf, "decent", "port_sunburn")),
		"auto-fill plan with plenty of money buys exactly the shortfall ($%.2f)" % float(plan["cost"]))
	var poor: Dictionary = t.autofill_plan(40, 3, "decent", "port_sunburn", 200.0)
	check(poor["short"] == true and float(poor["cost"]) <= 200.0 and int(poor["total"]) > 0, "auto-fill plan never costs more than the money ($%.2f of $200)" % float(poor["cost"]))
	var tiny = Provisions.new(100)
	var squeezed: Dictionary = tiny.autofill_plan(40, 3, "decent", "port_sunburn", 99999.0)
	check(squeezed["short"] == true and int(squeezed["total"]) <= 100 and int(squeezed["food"]) > 0 and int(squeezed["gifts"]) > 0,
		"auto-fill plan shrinks every line to fit a small hold (%d units)" % int(squeezed["total"]))
	var spent := 0.0
	for line in Provisions.LINES:
		spent += t.buy(line, "decent" if line == "food" else "", int(plan[line]), "port_sunburn")
	check(near(spent, plan["cost"]) and int(t.shortfall(40, 3)["total"]) == 0, "buying the plan costs what it said and clears the shortfall")

	# ---------------------------------------------------------------- report
	check(t.report_text().begins_with("Provisions:"), "stats track spending; report: %s" % t.report_text().strip_edges())
	check(s.report_text().contains("Bar ran out of stock"), "report names the room that ran dry")
	t.reset_stats()
	check(near(t.stats["spent"], 0.0) and t.units("drink") > 0, "reset_stats clears the totals but keeps the stock")

	print("")
	print("PROVISIONS TESTS: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
