extends SceneTree
# Headless test for scripts/prices.gd (and a smoke test of scripts/prices_panel.gd).
# Run:  godot --headless --path . -s tests/test_prices.gd

const Prices = preload("res://scripts/prices.gd")
const PricesPanel = preload("res://scripts/prices_panel.gd")

var failed := 0
var changed_count := 0
var closed_count := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0001


func _init() -> void:
	var p = Prices.new()

	# ---------------------------------------------------------------- defaults
	check(Prices.CATS == ["fare", "buffet", "bar", "shop", "pool", "theatre", "casino"], "seven categories in the expected order")
	var ok := true
	for c in Prices.CATS:
		ok = ok and p.level(c) == 2 and near(p.mult(c), 1.0) and near(p.joy(c, 1.0), 0.0) \
			and near(p.balk_chance(c, 1.0), 0.0) and near(p.attract(c), 0.0)
	check(ok, "every category starts at Fair: x1.0, no joy change, no balks, no attraction bonus")
	check(near(p.fare_mult(), 1.0) and near(p.demand_mult(), 1.0) and near(p.arrival_mood(), 0.0), "fare starts neutral")
	check(Prices.level_name(0) == "Giveaway" and Prices.level_name(1) == "Cheap" and Prices.level_name(2) == "Fair"
		and Prices.level_name(3) == "Steep" and Prices.level_name(4) == "Daylight Robbery", "level names")
	check(Prices.level_name(-3) == "Giveaway" and Prices.level_name(99) == "Daylight Robbery", "level_name clamps out-of-range levels")
	ok = true
	for arr in [Prices.OUTLET_MULT, Prices.JOY_PER_SALE, Prices.BALK_CHANCE, Prices.ATTRACT, Prices.FARE_MULT, Prices.FARE_DEMAND, Prices.FARE_MOOD, Prices.LEVEL_NAMES]:
		var a: Array = arr
		ok = ok and a.size() == 5
	check(ok, "every tunable table has five entries")

	# ---------------------------------------------------------------- clamps and unknowns
	p.set_level("bar", 9)
	check(p.level("bar") == 4, "set_level clamps high to 4")
	p.set_level("bar", -5)
	check(p.level("bar") == 0, "set_level clamps low to 0")
	p.set_level("bar", 3)
	check(p.level("bar") == 3, "set_level stores an in-range level")
	p.set_level("spa", 4)
	check(not p.levels.has("spa") and p.level("spa") == 2, "unknown category is ignored by set_level and reads as Fair")
	check(near(p.mult("spa"), 1.0) and near(p.joy("spa", 1.0), 0.0) and near(p.balk_chance("spa", 0.6), 0.0)
		and near(p.attract("spa"), 0.0) and not p.balks("spa", 0.6, 0.0), "unknown category is neutral everywhere")
	p.record_sale("spa", 50.0)
	p.record_balk("spa")
	check(near(p.sales("spa"), 0.0) and p.balks_count("spa") == 0 and near(p.total_sales(), 0.0), "unknown category records nothing")
	check(p.describe("spa") != "", "describe() copes with an unknown category")

	# ---------------------------------------------------------------- outlet multipliers
	ok = true
	var want_mult := [0.6, 0.8, 1.0, 1.25, 1.6]
	var want_attract := [6.0, 3.0, 0.0, -4.0, -10.0]
	for n in 5:
		p.set_level("buffet", n)
		ok = ok and near(p.mult("buffet"), float(want_mult[n])) and near(p.attract("buffet"), float(want_attract[n]))
	check(ok, "outlet multiplier and attraction bonus per level")

	# ---------------------------------------------------------------- joy
	p.set_level("bar", 4)
	check(near(p.joy("bar", 1.0), -1.5), "robbery costs 1.5 happiness for an average spender")
	check(near(p.joy("bar", 0.6), -1.5 / 0.6), "a penny pincher minds more (%.2f)" % p.joy("bar", 0.6))
	check(near(p.joy("bar", 1.45), -1.5 / 1.45), "a high roller minds less (%.2f)" % p.joy("bar", 1.45))
	p.set_level("bar", 3)
	check(near(p.joy("bar", 1.0), -0.4), "steep costs 0.4")
	p.set_level("bar", 0)
	check(near(p.joy("bar", 1.0), 1.5) and near(p.joy("bar", 0.6), 2.5), "a giveaway delights, pinchers most of all (+%.2f)" % p.joy("bar", 0.6))
	check(p.joy("bar", 1.45) < p.joy("bar", 1.0), "a high roller is less impressed by a bargain")
	p.set_level("bar", 1)
	check(near(p.joy("bar", 1.0), 0.7), "cheap gives +0.7")
	p.set_level("bar", 2)
	check(near(p.joy("bar", 0.6), 0.0), "fair is neutral whatever the trait")
	p.set_level("bar", 4)
	var j0: float = p.joy("bar", 0.0)
	var jn: float = p.joy("bar", -3.0)
	check(is_finite(j0) and is_finite(jn) and j0 < 0.0 and jn < 0.0, "spend_trait <= 0 is guarded (no divide by zero, sign kept)")

	# ---------------------------------------------------------------- balks
	check(near(p.balk_chance("bar", 1.0), 0.3), "robbery: 30% of average spenders balk")
	check(near(p.balk_chance("bar", 0.6), 0.3 / 0.6), "penny pinchers balk more (%.2f)" % p.balk_chance("bar", 0.6))
	check(near(p.balk_chance("bar", 1.45), 0.3 / 1.45), "high rollers balk less (%.2f)" % p.balk_chance("bar", 1.45))
	check(near(p.balk_chance("bar", 0.2), 0.9) and near(p.balk_chance("bar", 0.0), 0.9), "balk chance is capped at 0.9")
	p.set_level("bar", 3)
	check(near(p.balk_chance("bar", 1.0), 0.08), "steep: 8% balk")
	check(p.balks("bar", 1.0, 0.05) and not p.balks("bar", 1.0, 0.20), "balks() compares the roll with the chance")
	check(not p.balks("bar", 1.0, 0.08), "a roll equal to the chance buys")
	ok = true
	for n in 3:
		p.set_level("bar", n)
		ok = ok and near(p.balk_chance("bar", 0.6), 0.0) and not p.balks("bar", 0.6, 0.0)
	check(ok, "nobody balks at Fair or below, even on a roll of 0")

	# ---------------------------------------------------------------- fare
	ok = true
	var want_fare := [0.7, 0.85, 1.0, 1.15, 1.35]
	var want_demand := [1.3, 1.15, 1.0, 0.78, 0.5]
	var want_mood := [9.0, 5.0, 0.0, -3.0, -7.0]
	for n in 5:
		p.set_level("fare", n)
		ok = ok and near(p.fare_mult(), float(want_fare[n])) and near(p.demand_mult(), float(want_demand[n])) \
			and near(p.arrival_mood(), float(want_mood[n])) and near(p.mult("fare"), float(want_fare[n]))
	check(ok, "fare multiplier, demand and arrival mood per level; mult(\"fare\") is the fare multiplier")
	p.set_level("buffet", 4)
	p.set_level("fare", 2)
	check(near(p.fare_mult(), 1.0) and near(p.mult("buffet"), 1.6), "fare and outlet levels are independent")

	# ---------------------------------------------------------------- rooms
	check(Prices.cat_for_room("buffet") == "buffet" and Prices.cat_for_room("bar") == "bar"
		and Prices.cat_for_room("shop") == "shop" and Prices.cat_for_room("boutique") == "shop"
		and Prices.cat_for_room("pool") == "pool" and Prices.cat_for_room("theatre") == "theatre"
		and Prices.cat_for_room("casino") == "casino", "cat_for_room maps the outlets")
	check(Prices.cat_for_room("cabin") == "" and Prices.cat_for_room("") == "" and Prices.cat_for_room("fare") == "", "other rooms have no price category")

	# ---------------------------------------------------------------- describe
	ok = true
	for c in Prices.CATS:
		var seen := {}
		for n in 5:
			p.set_level(c, n)
			var s: String = p.describe(c)
			ok = ok and s != "" and not seen.has(s)
			seen[s] = true
	check(ok, "describe() gives a different non-empty line for each level of every category")
	p.set_level("shop", 2)
	p.set_level("bar", 2)
	check(p.describe("shop") == p.describe("bar"), "categories without their own line share the generic one")
	p.set_level("bar", 4)
	p.set_level("shop", 4)
	check(p.describe("shop") != p.describe("bar"), "and some levels have category-specific lines")

	# ---------------------------------------------------------------- stats and report
	var q = Prices.new()
	check(q.report_text() == "", "report is empty before anything happens")
	q.record_sale("bar", 12.5)
	q.record_sale("bar", 7.5)
	q.record_sale("shop", 30.0)
	check(near(q.sales("bar"), 20.0) and near(q.sales("shop"), 30.0) and near(q.sales("pool"), 0.0) and near(q.total_sales(), 50.0), "record_sale adds up per category")
	check(q.report_text() == "", "plain sales at Fair are not worth a report line")
	q.record_balk("bar")
	q.record_balk("bar")
	check(q.balks_count("bar") == 2 and q.report_text() == "", "a couple of walk-aways are not notable")
	q.set_level("bar", 4)
	for i in 9:
		q.record_balk("bar")
	var rep: String = q.report_text()
	print("    report: %s" % rep.replace("\n", " | "))
	check(q.balks_count("bar") == 11 and q.total_balks() == 11, "record_balk counts")
	check(rep.contains("11") and rep.contains("the bar") and rep.contains("Daylight Robbery") and rep.split("\n").size() == 1, "report names the outlet, the count and the price level")
	q.set_level("casino", 3)
	for i in 5:
		q.record_balk("casino")
	rep = q.report_text()
	print("    report: %s" % rep.replace("\n", " | "))
	var lines: PackedStringArray = rep.split("\n")
	check(lines.size() == 2 and lines[0].contains("the bar") and lines[1].contains("the casino") and lines[1].contains("Steep"), "two lines, worst outlet first")
	q.set_level("pool", 3)
	for i in 4:
		q.record_balk("pool")
	check(q.report_text().split("\n").size() == 2, "never more than two lines")
	q.reset_stats()
	check(near(q.total_sales(), 0.0) and q.total_balks() == 0 and q.report_text() == "" and q.level("bar") == 4, "reset_stats clears the figures but keeps the levels")
	q.set_level("buffet", 0)
	q.record_sale("buffet", 480.0)
	rep = q.report_text()
	print("    report: %s" % rep)
	check(rep.contains("the buffet") and rep.contains("Giveaway") and rep.contains("480") and rep.split("\n").size() == 1, "a busy bargain outlet gets a mention")

	# ---------------------------------------------------------------- save / load
	var d: Dictionary = q.to_dict()
	var r2 = Prices.new()
	d["nonsense"] = 3
	d["pool"] = 77
	r2.from_dict(d)
	check(r2.level("bar") == 4 and r2.level("buffet") == 0 and r2.level("pool") == 4 and not r2.levels.has("nonsense"), "to_dict / from_dict round-trips levels, clamped, ignoring junk")

	# ---------------------------------------------------------------- panel smoke test
	var panel = PricesPanel.new()
	root.add_child(panel)
	panel.changed.connect(func() -> void: changed_count += 1)
	panel.closed.connect(func() -> void: closed_count += 1)
	var pp = Prices.new()
	panel.open(pp, {"bar": {"base": 14.0, "have": true, "last_sales": 900.0, "last_balks": 3}, "casino": {"have": false}, "pool": {}, "shop": 5})
	check(panel.visible, "panel opens with a patchy info dictionary")
	var bar_btns: Array = panel.rows["bar"]["btns"]
	var steep: Button = bar_btns[3]
	steep.pressed.emit()
	check(pp.level("bar") == 3 and changed_count == 1, "clicking a level button sets it and emits changed")
	var price_lbl: Label = panel.rows["bar"]["price"]
	check(price_lbl.text == "$14 -> $17.50", "bar row shows the price (%s)" % price_lbl.text)
	var fare_btns: Array = panel.rows["fare"]["btns"]
	var fare_steep: Button = fare_btns[3]
	fare_steep.pressed.emit()
	var eff: Label = panel.rows["fare"]["effect"]
	check(eff.text.begins_with("-22% bookings"), "fare row shows the effect on bookings (%s)" % eff.text)
	var none_lbl: Label = panel.rows["casino"]["none"]
	check(none_lbl.text == "(none aboard)", "missing outlet is marked (none aboard)")
	var cas_btns: Array = panel.rows["casino"]["btns"]
	var cas_cheap: Button = cas_btns[1]
	cas_cheap.pressed.emit()
	check(pp.level("casino") == 1 and changed_count == 3, "but is still settable")
	check(PricesPanel.money_text(1234.5) == "$1,234.50" and PricesPanel.money_text(14.0) == "$14" and PricesPanel.money_text(0.0) == "$0", "money formatting")
	panel.open(pp)
	check(panel.visible, "panel opens with no info at all")
	panel.btn_close.pressed.emit()
	check(not panel.visible and closed_count == 1, "Close hides the panel and emits closed")
	panel.free()

	print("")
	print("PRICES: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
