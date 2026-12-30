extends SceneTree
# Headless test for scripts/refit.gd (and a smoke test of scripts/refit_panel.gd).
# Run:  godot --headless --path . -s tests/test_refit.gd

const Refit = preload("res://scripts/refit.gd")
const RefitPanel = preload("res://scripts/refit_panel.gd")

# The spec, written out again by hand: id -> [key, base, [[cost, value], ...]].
const EXPECT := {
	"lifeboats": ["pax_limit", 24.0, [[2500.0, 48.0], [5000.0, 80.0], [9000.0, 110.0], [13000.0, 150.0], [18000.0, 200.0]]],
	"hull": ["hull_cols", 28.0, [[10000.0, 35.0], [24000.0, 42.0]]],
	"engines": ["fuel_mult", 1.0, [[1200.0, 0.8], [1500.0, 0.65], [2500.0, 0.5]]],
	"hold": ["hold_bonus", 0.0, [[800.0, 120.0], [1600.0, 260.0], [3000.0, 420.0], [6000.0, 840.0], [11000.0, 1640.0]]],
	"livery": ["demand_bonus", 0.0, [[1500.0, 0.05], [3500.0, 0.10], [7000.0, 0.15]]],
	"quarters": ["crew_drain_mult", 1.0, [[2000.0, 0.85], [4500.0, 0.7]]],
	"sanitation": ["dirt_mult", 1.0, [[900.0, 0.6], [2000.0, 0.35]]],
	"gangway": ["board_gap_mult", 1.0, [[1500.0, 0.6], [6000.0, 0.45], [14000.0, 0.35]]],
	"stabilisers": ["arrival_mood", 0.0, [[2000.0, 4.0], [4500.0, 8.0]]],
	"pilot": ["port_fee_mult", 1.0, [[1000.0, 0.7], [2200.0, 0.45]]],
	"tenders": ["tender_beds", 0.0, [[9000.0, 60.0], [16000.0, 150.0]]],
}
const ORDER := ["lifeboats", "hull", "engines", "hold", "livery", "quarters", "sanitation", "gangway", "stabilisers", "pilot", "tenders"]

var failed := 0
var bought: Array = []


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0001


func _init() -> void:
	var r = Refit.new()

	# ---------------------------------------------------------------- catalogue
	check(r.ids() == ORDER, "ids() lists the eleven upgrades in order")
	check(Refit.UPGRADES.size() == 11, "UPGRADES has eleven entries")
	var keys := {}
	var shape_ok := true
	for u in Refit.UPGRADES:
		keys[u["key"]] = true
		for f in ["id", "name", "blurb", "key", "base", "levels"]:
			if not u.has(f):
				shape_ok = false
		if str(u["name"]) == "" or str(u["blurb"]).length() < 20:
			shape_ok = false
		var lv: Array = u["levels"]
		for l in lv:
			if not (l.has("cost") and l.has("value") and l.has("text")) or str(l["text"]) == "":
				shape_ok = false
	check(shape_ok, "every upgrade has id, name, blurb, key, base and levels with cost/value/text")
	check(keys.size() == 11, "every upgrade has its own effect key")
	check(str(r.get_upgrade("lifeboats")["blurb"]).to_lower().contains("seat"), "the lifeboat blurb grumbles about seats")
	check(r.get_upgrade("hull")["id"] == "hull", "get_upgrade returns the entry")
	check(r.get_upgrade("jacuzzi").is_empty(), "get_upgrade of an unknown id is empty")

	# ---------------------------------------------------------------- every upgrade, level by level
	var total_all := 0.0
	for id in ORDER:
		var e: Array = EXPECT[id]
		var key: String = e[0]
		var base: float = e[1]
		var lv: Array = e[2]
		var ok := true
		var why := ""
		if str(r.get_upgrade(id)["key"]) != key:
			ok = false
			why += " key"
		if r.level(id) != 0 or r.max_level(id) != lv.size() or r.is_maxed(id):
			ok = false
			why += " start"
		if not near(r.value(key), base) or not near(r.value_at(id, 0), base):
			ok = false
			why += " base"
		if r.text_at(id, 0) == "":
			ok = false
			why += " base-text"
		var run := 0.0
		for n in range(1, lv.size() + 1):
			var cost: float = lv[n - 1][0]
			var val: float = lv[n - 1][1]
			if not near(r.next_cost(id), cost):
				ok = false
				why += " cost%d" % n
			if r.can_buy(id, cost - 1.0) or not r.can_buy(id, cost):
				ok = false
				why += " can_buy%d" % n
			if not near(r.value_at(id, n), val) or r.text_at(id, n) == "" or r.text_at(id, n) == r.text_at(id, n - 1):
				ok = false
				why += " value_at%d" % n
			var before: float = r.spent()
			var paid: float = r.buy(id)
			run += cost
			if not near(paid, cost) or r.level(id) != n or not near(r.value(key), val) or not near(r.spent() - before, cost):
				ok = false
				why += " buy%d" % n
		total_all += run
		if not r.is_maxed(id) or not near(r.next_cost(id), -1.0) or r.can_buy(id, 999999.0):
			ok = false
			why += " maxed"
		var spent_before: float = r.spent()
		if not near(r.buy(id), 0.0) or r.level(id) != lv.size() or not near(r.spent(), spent_before):
			ok = false
			why += " buy-at-max"
		if not near(r.value_at(id, 99), float(lv[lv.size() - 1][1])) or not near(r.value_at(id, -3), base):
			ok = false
			why += " value_at-clamp"
		if r.text_at(id, 99) != r.text_at(id, lv.size()) or r.text_at(id, -3) != r.text_at(id, 0):
			ok = false
			why += " text_at-clamp"
		check(ok, "%s: key %s, base %s, %d level(s), costs and values as specified%s" % [id, key, str(base), lv.size(), ("  [" + why + " ]") if why != "" else ""])
	check(near(r.spent(), total_all) and near(total_all, 186700.0), "spent() adds up to the whole catalogue ($%.0f)" % r.spent())

	# ---------------------------------------------------------------- texts
	check(r.text_at("engines", 1) == "Fuel bill -20%", "text_at gives the level's effect text (%s)" % r.text_at("engines", 1))
	check(r.text_at("jacuzzi", 1) == "" and near(r.value_at("jacuzzi", 1), 0.0), "text_at / value_at of an unknown id are blank / 0")
	check(Refit.BASE_TEXT == "Standard issue", "BASE_TEXT is the fallback level-0 text")

	# ---------------------------------------------------------------- unknown ids and keys
	check(r.level("jacuzzi") == 0 and r.max_level("jacuzzi") == 0, "unknown id: level 0, max level 0")
	check(near(r.next_cost("jacuzzi"), -1.0) and not r.can_buy("jacuzzi", 999999.0), "unknown id: next_cost -1, cannot buy")
	var s0: float = r.spent()
	check(near(r.buy("jacuzzi"), 0.0) and near(r.spent(), s0) and not r.levels.has("jacuzzi"), "unknown id: buy does nothing")
	r.set_level("jacuzzi", 2)
	check(r.level("jacuzzi") == 0 and not r.levels.has("jacuzzi"), "unknown id: set_level does nothing")
	check(near(r.value("jacuzzi_heat"), 0.0), "unknown key: value 0")
	check(near(r.cheapest_for("jacuzzi_heat", 1.0), -1.0), "unknown key: cheapest_for -1")

	# ---------------------------------------------------------------- reset / set_level / max_all
	r.reset()
	var clean := near(r.spent(), 0.0)
	for id in ORDER:
		var e2: Array = EXPECT[id]
		if r.level(id) != 0 or not near(r.value(e2[0]), e2[1]):
			clean = false
	check(clean, "reset() puts every upgrade back to level 0 and spent back to 0")
	check(r.summary() != "" and not r.summary().contains("Lifeboats"), "summary with nothing bought is a cheeky line (%s)" % r.summary())
	r.set_level("lifeboats", 2)
	check(r.level("lifeboats") == 2 and near(r.value("pax_limit"), 80.0) and near(r.spent(), 0.0), "set_level sets the level without charging")
	r.set_level("lifeboats", 99)
	check(r.level("lifeboats") == 5 and near(r.value("pax_limit"), 200.0), "set_level clamps to the top level")
	r.set_level("lifeboats", -4)
	check(r.level("lifeboats") == 0 and near(r.value("pax_limit"), 24.0), "set_level clamps to 0")
	r.max_all()
	var all_max := true
	for id in ORDER:
		var e3: Array = EXPECT[id]
		var lv3: Array = e3[2]
		if not r.is_maxed(id) or not near(r.value(e3[0]), float(lv3[lv3.size() - 1][1])):
			all_max = false
	check(all_max and near(r.spent(), 0.0), "max_all() takes everything to its top value, free of charge")
	check(near(r.value("pax_limit"), 200.0) and near(r.value("hull_cols"), 42.0) and near(r.value("fuel_mult"), 0.5), "maxed: 200 passengers, 42 columns, half the fuel bill")
	r.reset()

	# ---------------------------------------------------------------- summary
	r.buy("lifeboats")
	r.buy("engines")
	r.buy("engines")
	var sm: String = r.summary()
	check(sm.contains("Lifeboats") and sm.contains("Engine") and not sm.contains("New Ship") and not sm.contains("\n"), "summary lists what has been bought on one line (%s)" % sm)
	check(near(r.spent(), 2500.0 + 1200.0 + 1500.0), "spent() totals the purchases ($%.0f)" % r.spent())

	# ---------------------------------------------------------------- cheapest_for
	r.reset()
	check(near(r.cheapest_for("pax_limit", 24.0), 0.0) and near(r.cheapest_for("pax_limit", 10.0), 0.0), "cheapest_for: already there costs 0")
	check(near(r.cheapest_for("pax_limit", 40.0), 2500.0), "cheapest_for: lifeboats for 40 passengers $2,500")
	check(near(r.cheapest_for("pax_limit", 48.0), 2500.0), "cheapest_for: exactly 48 is still one level")
	check(near(r.cheapest_for("pax_limit", 49.0), 7500.0), "cheapest_for: 49 passengers needs two levels ($7,500)")
	check(near(r.cheapest_for("pax_limit", 110.0), 16500.0), "cheapest_for: 110 passengers needs three levels ($16,500)")
	check(near(r.cheapest_for("pax_limit", 201.0), -1.0) and near(r.cheapest_for("pax_limit", 200.0), 47500.0), "cheapest_for: 200 costs $47,500 and 201 passengers is impossible")
	r.buy("lifeboats")
	check(near(r.cheapest_for("pax_limit", 40.0), 0.0) and near(r.cheapest_for("pax_limit", 100.0), 14000.0), "cheapest_for counts only the levels still to buy")
	check(near(r.cheapest_for("hull_cols", 40.0), 34000.0) and near(r.cheapest_for("hold_bonus", 200.0), 2400.0) and near(r.cheapest_for("hold_bonus", 1640.0), 22400.0), "cheapest_for works for hull and hold too, to the 2,000-unit hold a ship of 200 needs")
	check(near(r.cheapest_for("arrival_mood", 6.0), 6500.0) and near(r.cheapest_for("demand_bonus", 0.5), -1.0), "cheapest_for: mood +6 costs $11,500; demand +50% is impossible")
	check(near(r.cheapest_for("fuel_mult", 1.0), 0.0) and near(r.cheapest_for("fuel_mult", 1.5), -1.0), "cheapest_for on a multiplier: 0 if already >=, else impossible")
	check(r.level("lifeboats") == 1 and near(r.spent(), 2500.0), "cheapest_for changes nothing")

	# ---------------------------------------------------------------- two instances
	var other = Refit.new()
	check(other.level("lifeboats") == 0 and near(other.spent(), 0.0), "a second Refit starts clean (no shared state)")

	# ---------------------------------------------------------------- panel smoke test
	var p = RefitPanel.new()
	root.add_child(p)
	p.buy_requested.connect(func(id: String) -> void: bought.append(id))
	r.reset()
	r.set_level("gangway", 3)
	p.open(r, 2600.0)
	check(p.visible and p.rows.size() == 11, "panel: opens with eleven rows")
	check(p.block_reason("gangway") == "Maxed out" and p.block_reason("hull") == "Can't afford" and p.block_reason("lifeboats") == "", "panel: block reasons (maxed / can't afford / fine)")
	var b_life: Button = p.rows["lifeboats"]["buy"]
	var b_hull: Button = p.rows["hull"]["buy"]
	var b_gang: Button = p.rows["gangway"]["buy"]
	check(not b_life.disabled and b_hull.disabled and b_gang.disabled, "panel: Buy is disabled when maxed or unaffordable")
	check(p.pips("lifeboats") == "○○○○○" and p.pips("gangway") == "●●●", "panel: pips text")
	b_life.pressed.emit()
	check(bought == ["lifeboats"] and r.level("lifeboats") == 0 and near(p.money, 2600.0), "panel: Buy emits buy_requested and changes nothing itself")
	var cost: float = r.buy("lifeboats")
	p.refresh(2600.0 - cost)
	check(b_life.disabled and p.block_reason("lifeboats") == "Can't afford" and p.pips("lifeboats") == "●○○○○", "panel: refresh shows the new level and the emptier wallet")
	var fits := true
	for id in p.rows:
		var row: Panel = p.rows[id]["panel"]
		if row.position.y + row.size.y > 686.0 or row.position.x + row.size.x > 1280.0:
			fits = false
	check(fits, "panel: all eleven rows sit above the footer, inside the window")
	var clear: bool = p.spare != null and p.spare.position.y + p.spare.size.y <= 686.0
	for id in ORDER:
		var one: Panel = p.rows[id]["panel"]
		clear = clear and not Rect2(one.position, one.size).intersects(Rect2(p.spare.position, p.spare.size))
		for id2 in ORDER:
			if id2 != id:
				var third: Panel = p.rows[id2]["panel"]
				clear = clear and not Rect2(one.position, one.size).intersects(Rect2(third.position, third.size))
	check(clear, "panel: no two rows overlap, and the twelfth berth is drawn empty")
	var closed_seen: Array = []
	p.closed.connect(func() -> void: closed_seen.append(true))
	p.btn_done.pressed.emit()
	check(closed_seen.size() == 1 and not p.visible, "panel: Done hides the panel and emits closed")
	p.free()

	print("")
	print("REFIT: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
