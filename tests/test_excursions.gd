extends SceneTree
# Headless test for scripts/excursions.gd.
# Run:  godot --headless --path . -s tests/test_excursions.gd

const Excursions = preload("res://scripts/excursions.gd")
const Ports = preload("res://scripts/ports.gd")

const CAY := "flipflop_cay"
const BANANA := "Banana Boat of Regret"       # price 40, cost 18, capacity 12, appeal 7, risk 0.20
const SPRINT := "Lounger Reservation Sprint"  # price 20, cost 6, capacity 24, appeal 4, risk 0.05
const GLASS := "Glass-ish Bottom Boat"        # price 35, cost 15, capacity 16, appeal 5, risk 0.10

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.006


func find(list: Array, ex_name: String) -> Dictionary:
	for e in list:
		var d: Dictionary = e
		if str(d["name"]) == ex_name:
			return d
	return {}


func _init() -> void:
	var X = Excursions
	var ex = X.new()

	# ---------------------------------------------------------------- constants
	check(X.PRICE_MULT == [0.75, 1.0, 1.35] and X.UPTAKE_MULT == [1.3, 1.0, 0.65] and X.PRICE_JOY == [3.0, 0.0, -3.0],
		"price, uptake and joy tables match the design")
	check(near(X.QUAY_UPTAKE, 0.25) and X.COACH_IDS == ["banger", "standard", "luxury"] and X.LEVEL_NAMES.size() == 3,
		"quay uptake is 0.25 and there are three coaches and three levels")

	# ---------------------------------------------------------------- defaults
	check(ex.is_offered(CAY, BANANA) and ex.level_of(CAY, BANANA) == 1 and ex.coach_of(CAY, BANANA) == "standard",
		"defaults: offered, Standard price, standard coach")
	var ok := true
	var n_ex := 0
	for id in Ports.ids():
		var port: Dictionary = Ports.get_port(str(id))
		var raw: Array = port["excursions"]
		var eff: Array = ex.offer(str(id))
		if eff.size() != raw.size() or ex.all_for(str(id)).size() != raw.size():
			ok = false
			continue
		for i in raw.size():
			var r: Dictionary = raw[i]
			var d: Dictionary = eff[i]
			n_ex += 1
			for k in r:
				if not d.has(k):
					ok = false
			if d["name"] != r["name"] or d["capacity"] != r["capacity"] or not near(float(d["duration"]), float(r["duration"])):
				ok = false
			if not near(float(d["price"]), float(r["price"])) or not near(float(d["cost"]), float(r["cost"])):
				ok = false
			if not near(float(d["risk"]), float(r["risk"])) or not near(float(d["appeal"]), float(r["appeal"])):
				ok = false
			if not near(float(d["base_price"]), float(r["price"])) or int(d["level"]) != 1 or str(d["coach"]) != "standard":
				ok = false
			if not near(float(d["uptake"]), 1.0) or not near(float(d["joy_adj"]), 0.0) or d["offered"] != true:
				ok = false
	check(ok and n_ex > 20, "by default every port offers every excursion unchanged, with the extra keys (%d excursions)" % n_ex)
	var raw_banana: Dictionary = X.base(CAY, BANANA)
	check(near(float(raw_banana["price"]), 40.0) and int(raw_banana["capacity"]) == 12, "base() finds the raw excursion")

	# ---------------------------------------------------------------- price levels
	ex.set_level(CAY, BANANA, 0)
	var d: Dictionary = find(ex.offer(CAY), BANANA)
	check(near(float(d["price"]), 30.0) and near(float(d["uptake"]), 1.3) and near(float(d["joy_adj"]), 3.0) and int(d["level"]) == 0,
		"Bargain: $40 becomes $30, uptake 1.3, joy +1")
	check(near(float(d["base_price"]), 40.0) and near(float(d["cost"]), 18.0) and near(float(d["risk"]), 0.20),
		"the price level leaves base_price, cost and risk alone")
	ex.set_level(CAY, BANANA, 2)
	d = find(ex.offer(CAY), BANANA)
	check(near(float(d["price"]), 54.0) and near(float(d["uptake"]), 0.65) and near(float(d["joy_adj"]), -3.0) and ex.level_of(CAY, BANANA) == 2,
		"Premium: $40 becomes $54, uptake 0.65, joy -1.5")
	ex.set_level(CAY, SPRINT, 0)
	d = find(ex.offer(CAY), SPRINT)
	check(near(float(d["price"]), 15.0), "prices are whole dollars")
	ex.set_level(CAY, BANANA, 9)
	check(ex.level_of(CAY, BANANA) == 2, "a level above 2 is clamped to Premium")
	ex.set_level(CAY, BANANA, -4)
	check(ex.level_of(CAY, BANANA) == 0, "a level below 0 is clamped to Bargain")
	var raw_now: Dictionary = X.base(CAY, BANANA)
	check(near(float(raw_now["price"]), 40.0), "the port table itself is never modified")

	# ---------------------------------------------------------------- coaches
	ex.set_level(CAY, BANANA, 1)
	ex.set_coach(CAY, BANANA, "banger")
	d = find(ex.offer(CAY), BANANA)
	check(near(float(d["cost"]), 12.6) and near(float(d["risk"]), 0.36) and near(float(d["joy_adj"]), -1.0) and near(float(d["appeal"]), 6.0),
		"old banger: cost x0.7, risk x1.8, joy -1, appeal -1")
	check(near(float(d["price"]), 40.0) and str(d["coach"]) == "banger", "the coach does not change the ticket price")
	ex.set_coach(CAY, BANANA, "luxury")
	d = find(ex.offer(CAY), BANANA)
	check(near(float(d["cost"]), 25.2) and near(float(d["risk"]), 0.06) and near(float(d["joy_adj"]), 2.0) and near(float(d["appeal"]), 9.0),
		"luxury coach: cost x1.4, risk x0.3, joy +2, appeal +2")
	ex.set_level(CAY, BANANA, 2)
	d = find(ex.offer(CAY), BANANA)
	check(near(float(d["joy_adj"]), -1.0), "joy adjustments add up (Premium -1.5 with luxury +2 is +0.5)")
	ex.set_coach(CAY, BANANA, "hovercraft")
	check(ex.coach_of(CAY, BANANA) == "luxury", "an unknown coach is ignored")

	# ---------------------------------------------------------------- clamps
	var c = X.new()
	ok = true
	var max_risk := 0.0
	for id in Ports.ids():
		var port: Dictionary = Ports.get_port(str(id))
		var raw: Array = port["excursions"]
		for r in raw:
			var rd: Dictionary = r
			c.set_coach(str(id), str(rd["name"]), "banger")
		for e in c.offer(str(id)):
			var ed: Dictionary = e
			var risk: float = ed["risk"]
			max_risk = maxf(max_risk, risk)
			if risk < 0.0 or risk > 0.95 or float(ed["appeal"]) < 1.0:
				ok = false
		for r in raw:
			var rd: Dictionary = r
			c.set_coach(str(id), str(rd["name"]), "luxury")
		for e in c.offer(str(id)):
			var ed: Dictionary = e
			if float(ed["appeal"]) > 10.0 or float(ed["risk"]) < 0.0:
				ok = false
	check(ok, "risk stays within 0..0.95 and appeal within 1..10 for every excursion and coach (worst risk %.2f)" % max_risk)
	c.set_coach("knitwear_sound", "Glacier Helicopter Flyby", "luxury")
	d = find(c.offer("knitwear_sound"), "Glacier Helicopter Flyby")
	check(near(float(d["appeal"]), 10.0), "appeal 10 with a luxury coach stays 10")
	check(near(clampf(0.6 * 1.8, 0.0, X.RISK_MAX), 0.95), "RISK_MAX caps a hopeless coach at 95%")

	# ---------------------------------------------------------------- offered toggle
	ex.set_offered(CAY, GLASS, false)
	check(not ex.is_offered(CAY, GLASS) and ex.offer(CAY).size() == 2 and find(ex.offer(CAY), GLASS).is_empty(),
		"an excursion taken off sale disappears from offer()")
	var all: Array = ex.all_for(CAY)
	d = find(all, GLASS)
	check(all.size() == 3 and d["offered"] == false and find(all, SPRINT)["offered"] == true,
		"all_for() still lists it, with offered false")
	ex.set_offered(CAY, GLASS, true)
	check(ex.is_offered(CAY, GLASS) and ex.offer(CAY).size() == 3, "and it can go back on sale")

	# ---------------------------------------------------------------- unknown ids
	var u = X.new()
	u.set_offered("atlantis", "Bubble Tour", false)
	u.set_level("atlantis", "Bubble Tour", 2)
	u.set_coach("atlantis", "Bubble Tour", "luxury")
	u.set_offered(CAY, "Bubble Tour", false)
	u.set_level(CAY, "Bubble Tour", 2)
	u.set_coach(CAY, "Bubble Tour", "banger")
	check(u.plan.is_empty(), "setters ignore unknown ports and unknown excursions")
	check(u.offer("atlantis").is_empty() and u.all_for("atlantis").is_empty() and u.offer("").is_empty(),
		"an unknown port offers nothing")
	check(not u.is_offered("atlantis", "Bubble Tour") and not u.is_offered(CAY, "Bubble Tour"),
		"an unknown excursion is not offered")
	check(u.level_of("atlantis", "x") == 1 and u.coach_of("atlantis", "x") == "standard",
		"getters give the defaults for unknown ids")
	var f: Dictionary = u.forecast("atlantis", 50, true)
	check(int(f["sales"]) == 0 and near(float(f["income"]), 0.0) and near(float(f["margin"]), 0.0),
		"the forecast for an unknown port is zero")
	check(X.base("atlantis", "x").is_empty() and not X.exists(CAY, "x") and X.exists(CAY, BANANA) and X.coach_name("hovercraft") == "",
		"base(), exists() and coach_name() cope with unknown ids")

	# ---------------------------------------------------------------- forecast
	var fc = X.new()
	f = fc.forecast(CAY, 16, true)
	# appeals 4, 7, 5 of 16: 4 + 7 + 5 takers.
	check(int(f["sales"]) == 16 and near(float(f["income"]), 4 * 20.0 + 7 * 40.0 + 5 * 35.0) and near(float(f["cost"]), 4 * 6.0 + 7 * 18.0 + 5 * 15.0),
		"forecast splits takers by appeal (16 takers: $%.0f in, $%.0f out)" % [float(f["income"]), float(f["cost"])])
	check(near(float(f["margin"]), float(f["income"]) - float(f["cost"])), "margin is income minus cost")
	f = fc.forecast(CAY, 1000, true)
	check(int(f["sales"]) == 24 + 12 + 16, "forecast sales are capped by capacity (%d seats)" % int(f["sales"]))
	check(near(float(f["income"]), 24 * 20.0 + 12 * 40.0 + 16 * 35.0), "and so is the income")
	var f_desk: Dictionary = fc.forecast(CAY, 32, true)
	var f_quay: Dictionary = fc.forecast(CAY, 32, false)
	check(int(f_quay["sales"]) < int(f_desk["sales"]) and int(f_quay["sales"]) > 0 and absi(int(f_quay["sales"]) - int(roundf(32 * 0.25))) <= 1,
		"without a desk only about 25%% buy (%d against %d)" % [int(f_quay["sales"]), int(f_desk["sales"])])
	f = fc.forecast(CAY, 0, true)
	check(int(f["sales"]) == 0 and near(float(f["income"]), 0.0), "no takers, no sales")
	f = fc.forecast(CAY, -5, true)
	check(int(f["sales"]) == 0, "negative takers are treated as none")
	for n in [SPRINT, BANANA, GLASS]:
		fc.set_level(CAY, n, 2)
	var f_prem: Dictionary = fc.forecast(CAY, 16, true)
	for n in [SPRINT, BANANA, GLASS]:
		fc.set_level(CAY, n, 0)
	var f_barg: Dictionary = fc.forecast(CAY, 16, true)
	check(int(f_prem["sales"]) < 16 and int(f_barg["sales"]) > 16, "Premium sells fewer tickets and Bargain more (%d / 16 / %d)" % [int(f_prem["sales"]), int(f_barg["sales"])])
	for n in [SPRINT, BANANA, GLASS]:
		fc.set_offered(CAY, n, false)
	f = fc.forecast(CAY, 16, true)
	check(int(f["sales"]) == 0 and near(float(f["margin"]), 0.0), "nothing offered, nothing forecast")
	fc.set_offered(CAY, BANANA, true)
	fc.set_level(CAY, BANANA, 1)
	f = fc.forecast(CAY, 10, true)
	check(int(f["sales"]) == 10 and near(float(f["income"]), 400.0), "one excursion on sale takes all the takers")

	# ---------------------------------------------------------------- auto_plan
	var ap = X.new()
	ap.set_offered(CAY, BANANA, false)
	ap.set_level(CAY, SPRINT, 2)
	ap.set_coach(CAY, GLASS, "banger")
	ap.set_level("sangria_sands", "Donkey Selfie Trek", 0)
	ap.auto_plan([CAY, "atlantis", CAY])
	check(ap.is_offered(CAY, BANANA) and ap.level_of(CAY, SPRINT) == 1 and ap.coach_of(CAY, GLASS) == "standard",
		"auto_plan puts every excursion on the itinerary back to offered and standard")
	check(ap.level_of("sangria_sands", "Donkey Selfie Trek") == 0, "auto_plan leaves ports off the itinerary alone")
	ap.auto_plan([])
	check(ap.offer(CAY).size() == 3, "auto_plan copes with an empty itinerary")

	# ---------------------------------------------------------------- stats
	var st = X.new()
	check(st.report_text() == "" and st.total_sales() == 0 and near(st.total_margin(), 0.0), "a quiet cruise has an empty report")
	for i in 5:
		st.record_sale(CAY, BANANA, 40.0, 18.0)
	for i in 2:
		st.record_sale(CAY, SPRINT, 20.0, 6.0)
	check(st.total_sales() == 7, "total_sales counts every ticket")
	check(near(st.total_margin(), 5 * 22.0 + 2 * 14.0) and near(st.total_income(), 240.0), "total_margin is price minus cost over every sale ($%.0f)" % st.total_margin())
	var txt: String = st.report_text()
	print("    report: " + txt.replace("\n", "\n            "))
	check(txt.contains(BANANA) and txt.contains("7 sold") and txt.contains("$138") and not txt.contains("\n"),
		"the report names the best seller, the sales and the profit in one line")
	st.record_late(CAY, BANANA)
	st.record_late(CAY, BANANA)
	st.record_late(CAY, SPRINT)
	for i in 4:
		st.record_turned_away(CAY)
	st.record_turned_away("sangria_sands")
	txt = st.report_text()
	print("    report: " + txt.replace("\n", "\n            "))
	var lines: PackedStringArray = txt.split("\n")
	check(lines.size() == 3, "sales, breakdowns and people turned away make three lines")
	check(st.total_late() == 3 and lines.size() == 3 and lines[1].contains("3 passengers") and lines[1].contains(BANANA),
		"the breakdown line counts the late coaches and names the worst offender")
	check(st.total_turned_away() == 5 and lines.size() == 3 and lines[2].contains("5 passengers"),
		"the last line counts the passengers turned away")
	ok = true
	for l in lines:
		if l.length() > 110 or l.strip_edges() == "":
			ok = false
	check(ok, "every report line is short")
	var lone = X.new()
	lone.record_turned_away(CAY)
	txt = lone.report_text()
	check(txt != "" and not txt.contains("\n") and txt.contains("One passenger") and lone.total_sales() == 0,
		"turning people away is reported even when nothing was sold")
	var loss = X.new()
	loss.record_sale(CAY, BANANA, 10.0, 25.0)
	check(loss.total_margin() < 0.0 and loss.report_text().contains("loss"), "a loss-making programme says so")
	# Somebody misses the coach: sold, refunded, and no money in it either way. The report's row (whole dollars, cents dropped) says the same.
	var bk = X.new()
	bk.record_sale(CAY, BANANA, 45.9, 20.0)
	bk.record_sale(CAY, BANANA, 45.9, 20.0)
	bk.record_refund(CAY, BANANA, 45.9, 20.0)
	check(bk.total_sales() == 2 and bk.total_refunded() == 1 and near(bk.total_margin(), 25.9) and bk.report_text().contains("2 sold (1 refunded), $25 "),
		"a refunded ticket counts as sold and earns nothing (%s)" % bk.report_text().get_slice("\n", 0))
	st.set_level(CAY, BANANA, 2)
	st.reset_stats()
	check(st.report_text() == "" and st.total_sales() == 0 and st.total_late() == 0 and st.total_turned_away() == 0 and near(st.total_margin(), 0.0),
		"reset_stats wipes the lot")
	check(st.level_of(CAY, BANANA) == 2, "but keeps the player's plan")

	print("")
	print("EXCURSIONS: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
