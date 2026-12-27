extends Control
# Cruise Shipulator - quayside provisioning overlay.
# Three cards (food, drink, gifts) with this port's prices and buy buttons, and a strip
# along the bottom showing the hold, the bill so far and the money left. Built in code.
# The panel never touches money or stock: it emits purchase_requested and the game
# applies it (provisions.buy + deduct the cost), then calls refresh().

const Provisions = preload("res://scripts/provisions.gd")
const Ports = preload("res://scripts/ports.gd")

const UITheme = preload("res://scripts/ui_theme.gd")

signal purchase_requested(line: String, tier: String, units: int)
signal closed

const SCREEN := Vector2(1280, 764)
const CARD_W := 406.0
const CARD_H := 462.0
const CARD_Y := 58.0
const CARD_X := [16.0, 437.0, 858.0]
const FOOT := Rect2(16, 530, 1248, 222)
const BAR := Rect2(16, 40, 1216, 24)       # the hold bar, inside the footer

const C_GOLD := UITheme.BRASS
const C_DIM := UITheme.MUTED
const C_GOOD := UITheme.TEAL_LT
const C_BAD := UITheme.CORAL_LT
const LINE_COL := {
	"food": UITheme.CORAL,
	"drink": UITheme.SKY,
	"gifts": UITheme.BRASS,
}

var prov = null                # the Provisions instance being shown (never modified here)
var money := 0.0
var start_money := 0.0         # money when the panel opened, to show the bill so far
var port_id := ""
var pax := 0
var days_left := 0
var food_tier := "decent"      # which food tier the buy buttons are buying

var lbl_title: Label
var lbl_sub: Label
var lbl_funds: Label
var cards := {}                # line -> Dictionary of that card's controls
var bar_segs := {}             # line -> ColorRect
var lbl_hold: Label
var lbl_legend: Label
var lbl_spent: Label
var lbl_left: Label
var lbl_tip: Label
var btn_auto: Button
var btn_done: Button


func _init() -> void:
	position = Vector2.ZERO
	size = SCREEN
	mouse_filter = Control.MOUSE_FILTER_STOP     # swallow every click while open
	theme = UITheme.build()
	visible = false
	_build()


# ---------------------------------------------------------------- public API
# `provisions` is a scripts/provisions.gd instance. `days_left` is how many days of
# sailing the stock still has to cover (the whole cruise when opened at home).
func open(provisions, p_money: float, p_port_id: String, p_pax: int, p_days_left: int) -> void:
	prov = provisions
	money = p_money
	start_money = p_money
	port_id = p_port_id
	pax = p_pax
	days_left = p_days_left
	var serving: String = prov.serving_tier("food")
	food_tier = serving if serving != "" else "decent"
	visible = true
	_refresh()


# Call after handling purchase_requested (whether or not the purchase went through).
func refresh(provisions, p_money: float) -> void:
	prov = provisions
	money = p_money
	_refresh()


func close() -> void:
	visible = false


# Pick the food tier the buy buttons use (also handy for tests and tutorials).
func set_food_tier(tier: String) -> void:
	food_tier = Provisions.resolve_tier("food", tier)
	_refresh()


# ---------------------------------------------------------------- building
func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, sz: Vector2, handler: Callable, font_size: int = 13) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _rect(parent: Control, pos: Vector2, sz: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _build() -> void:
	_rect(self, Vector2.ZERO, SCREEN, UITheme.BACKDROP)
	UITheme.header_strip(self, 56.0)
	lbl_title = _label(self, Vector2(16, 2), Vector2(800, 36), 22, C_GOLD)
	UITheme.heading(lbl_title, 22)
	lbl_sub = _label(self, Vector2(16, 36), Vector2(900, 18), 12, C_DIM)
	lbl_funds = _label(self, Vector2(864, 8), Vector2(400, 30), 18)
	lbl_funds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	for i in Provisions.LINES.size():
		var line: String = Provisions.LINES[i]
		_build_card(line, float(CARD_X[i]))

	var foot := Panel.new()
	foot.position = FOOT.position
	foot.size = FOOT.size
	add_child(foot)
	var head := _label(foot, Vector2(16, 10), Vector2(300, 22), 15, C_GOLD)
	head.text = "THE HOLD"
	lbl_hold = _label(foot, Vector2(316, 12), Vector2(916, 20), 13)
	lbl_hold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rect(foot, BAR.position, BAR.size, UITheme.DEEP)
	for line in Provisions.LINES:
		var col: Color = LINE_COL[line]
		bar_segs[line] = _rect(foot, BAR.position, Vector2(0, BAR.size.y), col)
	lbl_legend = _label(foot, Vector2(16, 68), Vector2(1216, 18), 12, C_DIM)
	lbl_spent = _label(foot, Vector2(16, 100), Vector2(420, 24), 17)
	lbl_left = _label(foot, Vector2(16, 128), Vector2(420, 24), 17, C_GOOD)
	lbl_tip = _label(foot, Vector2(16, 164), Vector2(560, 50), 12, C_DIM)
	btn_auto = _button(foot, "", Vector2(600, 104), Vector2(400, 56), _on_auto, 16)
	btn_done = _button(foot, "Done", Vector2(1016, 104), Vector2(216, 56), _on_done, 18)
	UITheme.primary(btn_done)
	var note := _label(foot, Vector2(600, 168), Vector2(632, 46), 12, C_DIM)
	note.text = "Auto-fill tops all three lines up to the recommendation, using the food chosen above. " \
		+ "If the hold or the money will not stretch, every line is trimmed to fit."


func _build_card(line: String, x: float) -> void:
	var info: Dictionary = Provisions.LINE_INFO[line]
	var panel := Panel.new()
	panel.position = Vector2(x, CARD_Y)
	panel.size = Vector2(CARD_W, CARD_H)
	add_child(panel)
	var w := CARD_W - 28.0
	var c := {}
	var col: Color = LINE_COL[line]
	_rect(panel, Vector2(14, 6), Vector2(w, 4), col)
	var title := _label(panel, Vector2(14, 9), Vector2(w, 32), 19, C_GOLD)
	title.text = str(info["name"]).to_upper()
	var sub := _label(panel, Vector2(14, 40), Vector2(w, 18), 12, C_DIM)
	sub.text = "Sold in the %s. One unit is one %s." % [info["room_name"], info["unit"]]
	c["stock"] = _label(panel, Vector2(14, 64), Vector2(w, 24), 16)
	c["detail"] = _label(panel, Vector2(14, 88), Vector2(w, 18), 12, C_DIM)
	c["cover"] = _label(panel, Vector2(14, 108), Vector2(w, 18), 12)
	c["rec"] = _label(panel, Vector2(14, 128), Vector2(w, 18), 12)

	_rect(panel, Vector2(14, 154), Vector2(w, 1), Color(1, 1, 1, 0.15))
	c["price"] = _label(panel, Vector2(14, 162), Vector2(210, 24), 16)
	c["flag"] = _label(panel, Vector2(224, 164), Vector2(w - 210, 22), 14)
	c["flag"].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	c["note"] = _label(panel, Vector2(14, 188), Vector2(w, 36), 12, C_DIM)

	_rect(panel, Vector2(14, 230), Vector2(w, 1), Color(1, 1, 1, 0.15))
	# Tier picker (food), or a plain name plate for the single-tier lines.
	var tiers: Array = Provisions.tiers_of(line)
	var tier_btns := {}
	if tiers.size() > 1:
		var bw := (w - 8.0 * float(tiers.size() - 1)) / float(tiers.size())
		for i in tiers.size():
			var t: String = tiers[i]
			var b := _button(panel, "", Vector2(14.0 + float(i) * (bw + 8.0), 240), Vector2(bw, 46), _on_tier.bind(t))
			b.toggle_mode = true
			tier_btns[t] = b
	else:
		var plate := _label(panel, Vector2(14, 240), Vector2(w, 46), 15)
		plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plate.text = str(Provisions.tier_info(line)["name"])
	c["tiers"] = tier_btns
	c["tier_fx"] = _label(panel, Vector2(14, 292), Vector2(w, 18), 12, C_GOOD)
	c["tier_desc"] = _label(panel, Vector2(14, 312), Vector2(w, 36), 12, C_DIM)

	c["buy_head"] = _label(panel, Vector2(14, 356), Vector2(w, 18), 12, C_GOLD)
	var bw4 := (w - 24.0) / 4.0
	c["b10"] = _button(panel, "", Vector2(14, 378), Vector2(bw4, 48), _on_buy.bind(line, "10"))
	c["b50"] = _button(panel, "", Vector2(14 + (bw4 + 8.0), 378), Vector2(bw4, 48), _on_buy.bind(line, "50"))
	c["bmax"] = _button(panel, "", Vector2(14 + (bw4 + 8.0) * 2.0, 378), Vector2(bw4, 48), _on_buy.bind(line, "max"))
	c["brec"] = _button(panel, "", Vector2(14 + (bw4 + 8.0) * 3.0, 378), Vector2(bw4, 48), _on_buy.bind(line, "rec"))
	c["status"] = _label(panel, Vector2(14, 432), Vector2(w, 18), 12, C_BAD)
	cards[line] = c


# ---------------------------------------------------------------- helpers
func _money(v: float) -> String:
	# 12345.0 -> "$12,345"
	var s := str(int(round(absf(v))))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0.0 else "$") + s + out


func _tier_for(line: String) -> String:
	return food_tier if line == "food" else Provisions.resolve_tier(line)


# How many units a buy button would ask for: "10", "50", "max" (all the hold and the
# money allow) or "rec" (up to the recommendation). Never more than can be afforded or fitted.
func _amount(line: String, kind: String) -> int:
	if prov == null:
		return 0
	var limit: int = prov.max_affordable(line, _tier_for(line), port_id, money)
	if kind == "max":
		return limit
	if kind == "rec":
		var sf: Dictionary = prov.shortfall(pax, days_left, food_tier)
		return mini(int(sf[line]), limit)
	return mini(int(kind), limit)


# ---------------------------------------------------------------- refresh
func _refresh() -> void:
	if prov == null:
		return
	var port: Dictionary = Ports.get_port(port_id)
	var port_name: String = str(port.get("name", "the quayside"))
	lbl_title.text = "PROVISIONS  -  %s" % port_name
	lbl_sub.text = "%d passengers and %d %s of sailing to cater for. Whatever is not in the hold when you leave, they do without." % [
		pax, days_left, "day" if days_left == 1 else "days"]
	lbl_funds.text = "Funds %s" % _money(money)

	var rec: Dictionary = Provisions.recommended(pax, days_left, food_tier)
	var sf: Dictionary = prov.shortfall(pax, days_left, food_tier)
	for line in Provisions.LINES:
		_refresh_card(line, int(rec[line]), int(sf[line]))

	# ---- the hold
	var cap: int = prov.capacity
	var total: int = prov.total_units()
	var free: int = prov.free_space()
	lbl_hold.text = "%d of %d units used, room for %d more" % [total, cap, free]
	var x := BAR.position.x
	var legend := ""
	for line in Provisions.LINES:
		var n: int = prov.units(line)
		var seg: ColorRect = bar_segs[line]
		var sw := BAR.size.x * float(n) / float(maxi(1, cap))
		seg.position = Vector2(x, BAR.position.y)
		seg.size = Vector2(sw, BAR.size.y)
		x += sw
		var info: Dictionary = Provisions.LINE_INFO[line]
		legend += "%s %d      " % [info["name"], n]
	lbl_legend.text = legend + "Empty %d" % free
	if int(rec["total"]) > cap:
		lbl_legend.text += "      The full recommendation (%d) will not fit: plan to restock at a port of call." % int(rec["total"])
	lbl_spent.text = "Spent this visit: %s" % _money(start_money - money)
	lbl_left.text = "Funds left: %s" % _money(money)
	lbl_left.add_theme_color_override("font_color", C_GOOD if money >= 0.0 else C_BAD)
	lbl_tip.text = "Food goes off a little every night (the fancier, the faster) and the best food is served first. " \
		+ "Drink and gifts keep for ever. Leftovers stay aboard for the next cruise."

	var plan: Dictionary = prov.autofill_plan(pax, days_left, food_tier, port_id, money)
	var plan_total: int = int(plan["total"])
	var plan_cost: float = plan["cost"]
	if int(sf["total"]) == 0:
		btn_auto.text = "Fully stocked for this trip"
	elif plan_total == 0:
		btn_auto.text = "Auto-fill: no room or no money"
	else:
		btn_auto.text = "Auto-fill to recommended\n%d units for %s%s" % [plan_total, _money(plan_cost), "  (all that fits)" if plan["short"] else ""]
	btn_auto.disabled = plan_total == 0


func _refresh_card(line: String, rec: int, short: int) -> void:
	var c: Dictionary = cards[line]
	var tier := _tier_for(line)
	var tinfo: Dictionary = Provisions.tier_info(line, tier)
	var have: int = prov.units(line)

	# ---- stock
	var lbl_stock: Label = c["stock"]
	lbl_stock.text = "In the hold: %d" % have if have > 0 else "In the hold: NOTHING"
	lbl_stock.add_theme_color_override("font_color", UITheme.CREAM if have > 0 else C_BAD)
	var lbl_detail: Label = c["detail"]
	if line == "food":
		var parts := PackedStringArray()
		for t in Provisions.tiers_of(line):
			parts.append("%s %d" % [Provisions.tier_info(line, t)["name"], prov.units(line, t)])
		lbl_detail.text = "  /  ".join(parts)
	else:
		lbl_detail.text = "Does not spoil."
	var cover: float = prov.days_cover(line, pax)
	var lbl_cover: Label = c["cover"]
	lbl_cover.text = "Enough for about %.1f days at sea." % cover if pax > 0 else ""
	lbl_cover.add_theme_color_override("font_color", C_DIM if cover >= float(days_left) else C_BAD)
	var lbl_rec: Label = c["rec"]
	if short > 0:
		lbl_rec.text = "Recommended for this trip: %d. You are %d short." % [rec, short]
		lbl_rec.add_theme_color_override("font_color", C_BAD)
	else:
		lbl_rec.text = "Recommended for this trip: %d. You have plenty." % rec
		lbl_rec.add_theme_color_override("font_color", C_GOOD)

	# ---- this port's price
	var price: float = Provisions.unit_price(line, tier, port_id)
	var lbl_price: Label = c["price"]
	lbl_price.text = "Price here: $%.2f each" % price
	var sp: Dictionary = Provisions.speciality(line, port_id)
	var mult: float = sp["mult"]
	var pct := int(round((mult - 1.0) * 100.0))
	var lbl_flag: Label = c["flag"]
	var lbl_note: Label = c["note"]
	if sp["kind"] == "cheap":
		lbl_flag.text = "BARGAIN  %d%%" % pct
		lbl_flag.add_theme_color_override("font_color", C_GOOD)
	elif sp["kind"] == "dear":
		lbl_flag.text = "RIP-OFF  +%d%%" % pct
		lbl_flag.add_theme_color_override("font_color", C_BAD)
	else:
		lbl_flag.text = "usual price" if pct == 0 else "%s%d%%" % ["+" if pct > 0 else "", pct]
		lbl_flag.add_theme_color_override("font_color", C_DIM)
	lbl_note.text = str(sp["note"]) if sp["kind"] != "" else "Nothing special about the %s here." % str(Provisions.LINE_INFO[line]["name"]).to_lower()
	lbl_note.add_theme_color_override("font_color", C_DIM if sp["kind"] == "" else (C_GOOD if sp["kind"] == "cheap" else C_BAD))

	# ---- tier
	var tier_btns: Dictionary = c["tiers"]
	for t in tier_btns:
		var b: Button = tier_btns[t]
		b.text = "%s\n$%.2f" % [Provisions.tier_info(line, t)["name"], Provisions.unit_price(line, t, port_id)]
		b.set_pressed_no_signal(t == tier)
	var happy: float = tinfo["happy"]
	var pm: float = tinfo["price_mult"]
	var spoil: float = tinfo["spoil"]
	var fx := PackedStringArray()
	if line == "food":
		fx.append("Mood as usual" if is_zero_approx(happy) else "Mood %s%.1f a meal" % ["+" if happy > 0.0 else "", happy])
		fx.append("buffet charges x%.2f" % pm)
		fx.append("%d%% goes off nightly" % int(round(spoil * 100.0)))
	else:
		fx.append("One kind only. Keeps for ever.")
	var lbl_fx: Label = c["tier_fx"]
	lbl_fx.text = ",  ".join(fx)
	lbl_fx.add_theme_color_override("font_color", C_BAD if happy < 0.0 else C_GOOD)
	var lbl_desc: Label = c["tier_desc"]
	lbl_desc.text = tinfo["desc"]

	# ---- buy buttons
	var lbl_head: Label = c["buy_head"]
	lbl_head.text = "BUY %s" % str(tinfo["name"]).to_upper()
	var limit: int = prov.max_affordable(line, tier, port_id, money)
	for kind in ["10", "50", "max", "rec"]:
		var key: String = "b" + kind
		var b: Button = c[key]
		var n := _amount(line, kind)
		var cost: float = price * float(n)
		var head := "+%d" % n      # the real amount: less than the label if money or space is short
		if kind == "max":
			head = "Max +%d" % n
		elif kind == "rec":
			head = "Top up +%d" % n
		b.text = "%s\n%s" % [head, _money(cost)] if n > 0 else ("%s\n-" % ("+" + kind if kind.is_valid_int() else ("Max" if kind == "max" else "Top up")))
		b.disabled = n <= 0
	var lbl_status: Label = c["status"]
	if prov.free_space() <= 0:
		lbl_status.text = "The hold is full."
	elif limit <= 0:
		lbl_status.text = "You cannot afford any."
	else:
		lbl_status.text = ""


# ---------------------------------------------------------------- buttons
func _on_tier(tier: String) -> void:
	set_food_tier(tier)


func _on_buy(line: String, kind: String) -> void:
	var n := _amount(line, kind)
	if n > 0:
		purchase_requested.emit(line, _tier_for(line), n)


func _on_auto() -> void:
	if prov == null:
		return
	# Work the whole order out first: money and stock change as the game handles each line.
	var plan: Dictionary = prov.autofill_plan(pax, days_left, food_tier, port_id, money)
	for line in Provisions.LINES:
		var n: int = int(plan[line])
		if n > 0:
			purchase_requested.emit(line, _tier_for(line), n)


func _on_done() -> void:
	closed.emit()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
