extends Control
# Cruise Shipulator - the menu bar along the bottom and the shelves that open above it.
#
# The bar is 60 px tall and holds six controls: Build, Crew, Cruise, View, the
# forecast and BOARD. Build, Cruise and View each open a shelf; only one shelf is
# open at a time. The game (game.gd) owns the rules: this only reads its state and
# calls its functions.

const Hulls = preload("res://scripts/hulls.gd")
const ShelfButton = preload("res://scripts/shelf_button.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Order = preload("res://scripts/order.gd")
const Seats = preload("res://scripts/seats.gd")
const Advice = preload("res://scripts/advice.gd")

const BAR_Y := 704.0
const PANEL := Color("122134")
const GOLD := Color("dab25c")
const CREAM := Color("f4ecd5")

const SHELF_Y := 620.0      # where the Cruise shelf's top edge is, and how tall the shelf, without the Purser's line
const SHELF_H := 85.0
const ADVICE_H := 26.0      # the strip the Purser's line takes along the top of the shelf, and the gap under it
const ADVICE_GAP := 6.0
const TILE_NAME := 11      # the size of the names on the Build shelf: a size under the rest of the bar, so sixteen rooms fit
const TOOLS := [
	["wall", "Wall", "Drag to paint. Blocks the way, and queues stop at it."],
	["carpet", "Corridor", "Drag to paint. People walk faster on it and prefer it."],
	["stairs", "Stairs", "Between decks: cheap, single file, tiring."],
	["lift", "Lift", "Between decks: one car that carries eight."],
	["bulldoze", "Bulldoze", "Click a room, or drag over walls and corridor. Half your money back."],
]
const CRUISE_W := 129.0       # nine buttons across the Cruise shelf
const CRUISE := [
	["voyage", "Voyage", "Pick the route"],
	["tours", "Tours", "Trips ashore"],
	["provisions", "Provisions", "Food and drink"],
	["shows", "Shows", "Fill the theatre"],
	["prices", "Prices", "What guests pay"],
	["dock", "Dry Dock", "Upgrade the ship"],
	["charter", "Charter", "Commissions"],
	["season", "Season", "Five cruises"],      # the Gazette's cards (scripts/season.gd)
	["fireworks", "Fireworks", "No barge yet"],      # a switch, not a door: it wants a Fireworks Barge (scripts/follies.gd)
]

var g
var open := ""               # which shelf is open: build, cruise, view, crew, or none
var btn := {}                # build, crew, cruise, view, forecast, board
var tiles := {}              # tool id -> its tile on the Build shelf
var cruise := {}             # voyage, tours, provisions, shows, prices, dock, charter, fireworks
var advice_strip: ShelfButton      # the Purser's advice, along the top of the Cruise shelf (scripts/advice.gd)
var viewb := {}              # jam, deck, main, upper
var shelves := {}            # name -> the shelf's panel
var status: Label
var tipper: Control
var hovered = null
var tip_key := ""
var fc_t := 0.0
var show_forecast := false
var had_upper := -1
var padlock: Texture2D


static func tex(file: String) -> Texture2D:
	var bytes := FileAccess.get_file_as_bytes("res://assets/ui/%s.png" % file)
	var img := Image.new()
	if bytes.is_empty() or img.load_png_from_buffer(bytes) != OK:
		return null
	return ImageTexture.create_from_image(img)


func make(kind: String, title: String, at: Vector2, sz: Vector2, parent: Control) -> ShelfButton:
	var b := ShelfButton.new()
	b.kind = kind
	b.title = title
	b.position = at
	b.size = sz
	b.padlock = padlock
	b.mouse_entered.connect(func(): hovered = b)
	b.mouse_exited.connect(func():
		if hovered == b:
			hovered = null)
	parent.add_child(b)
	return b


func panel(at: Vector2, sz: Vector2, rounded: bool) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = GOLD
	if rounded:
		sb.set_border_width_all(2)
		sb.border_width_bottom = 0
		sb.corner_radius_top_left = 10
		sb.corner_radius_top_right = 10
	else:
		sb.border_width_top = 2
	p.add_theme_stylebox_override("panel", sb)
	p.position = at
	p.size = sz
	p.visible = false
	add_child(p)
	return p


func setup(game) -> void:
	g = game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 764)
	padlock = tex("padlock")

	var bar: Panel = panel(Vector2(0, BAR_Y), Vector2(1280, 60), false)
	bar.visible = true

	# ---- the Build shelf
	var bs: Panel = panel(Vector2(0, 604), Vector2(1280, 101), false)
	shelves["build"] = bs
	var x := 8.0
	for t in g.BUILD_ORDER:
		var d: Dictionary = g.DEFS[t]
		# Sixteen rooms and five tools across 1,280: each tile is as wide as its name needs, and no narrower than its price.
		var w: float = maxf(56.0, ceilf(ThemeDB.fallback_font.get_string_size(str(d["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, TILE_NAME).x) + 6.0)
		var b := make("tile", d["name"], Vector2(x, 9), Vector2(w, 84), bs)
		b.name_size = TILE_NAME
		b.room_id = t
		b.cost = int(d["cost"])
		b.col = d["color"]
		b.size_tiles = d["size"]
		b.chosen.connect(pick.bind(t))
		tiles[t] = b
		x += w + 2.0
	x += 6.0
	var costs := {"wall": g.WALL_COST, "carpet": g.CARPET_COST, "stairs": g.STAIR_COST, "lift": g.LIFT_COST, "bulldoze": 0.0}
	for e in TOOLS:
		var w2 := 56.0 if e[0] == "bulldoze" else 52.0
		var b2 := make("tool", e[1], Vector2(x, 9), Vector2(w2, 84), bs)
		b2.name_size = TILE_NAME
		b2.room_id = e[0]
		b2.cost = int(costs[e[0]])
		b2.chosen.connect(pick.bind(e[0]))
		tiles[e[0]] = b2
		x += w2 + 2.0

	# ---- the Cruise shelf
	var cs: Panel = panel(Vector2(12, 620), Vector2(24 + CRUISE.size() * (CRUISE_W + 6) - 6, 85), true)
	shelves["cruise"] = cs
	x = 12.0
	for e in CRUISE:
		var b3 := make("shelf", e[1], Vector2(x, 11), Vector2(CRUISE_W, 64), cs)
		b3.sub = e[2]
		b3.chosen.connect(cruise_go.bind(e[0]))
		cruise[e[0]] = b3
		x += CRUISE_W + 6.0
	advice_strip = make("advice", "", Vector2(12, 9), Vector2(cs.size.x - 24.0, ADVICE_H), cs)
	advice_strip.visible = false
	advice_strip.chosen.connect(func(): g.advice.go(g, g.advice.best(g)))

	# ---- the View shelf
	var vs: Panel = panel(Vector2(430, 620), Vector2(340, 85), true)
	shelves["view"] = vs
	viewb["jam"] = make("shelf", "Jam map", Vector2(12, 11), Vector2(150, 64), vs)
	viewb["jam"].sub = "Show the queues"
	viewb["jam"].chosen.connect(func(): g.show_heat = not g.show_heat)
	viewb["deck"] = make("shelf", "Add deck", Vector2(168, 11), Vector2(160, 64), vs)
	viewb["deck"].sub = "%s, in port" % g.cash(g.UPPER_COST)
	viewb["deck"].chosen.connect(func(): g.deck_button())
	viewb["main"] = make("shelf", "Main deck", Vector2(168, 11), Vector2(130, 64), vs)
	viewb["main"].sub = "Deck one"
	viewb["main"].chosen.connect(func(): g.show_deck(0))
	viewb["upper"] = make("shelf", "Upper deck", Vector2(304, 11), Vector2(130, 64), vs)
	viewb["upper"].sub = "Deck two"
	viewb["upper"].chosen.connect(func(): g.show_deck(1))

	# ---- the bar itself
	var widths := {"build": 122.0, "crew": 146.0, "cruise": 126.0, "view": 116.0}
	x = 12.0
	for id in ["build", "crew", "cruise", "view"]:
		var mb := make("menu", str(id).capitalize(), Vector2(x, 8), Vector2(widths[id], 46), bar)
		mb.icon = tex(id)
		if id == "crew":      # Crew has no shelf: it opens the Purser's Office
			mb.chosen.connect(func():
				set_open("")
				g.office.toggle())
		else:
			mb.chosen.connect(toggle.bind(id))
		btn[id] = mb
		x += float(widths[id]) + 8.0
	status = Label.new()
	status.position = Vector2(x + 10.0, 8)
	status.size = Vector2(862.0 - x - 10.0, 46)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", CREAM)
	status.add_theme_constant_override("line_spacing", -2)
	bar.add_child(status)
	btn["forecast"] = make("forecast", "", Vector2(870, 8), Vector2(214, 46), bar)
	btn["forecast"].chosen.connect(func():
		show_forecast = not show_forecast
		if show_forecast:      # the forecast takes the panel from whatever was selected
			g.tool = ""
			g.selected = null
			g.sel_pax = null
			g.sel_crew = null)
	btn["board"] = make("board", "BOARD", Vector2(1092, 8), Vector2(176, 46), bar)
	btn["board"].chosen.connect(func(): g.start_voyage())

	tipper = Control.new()
	tipper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tipper.size = size
	tipper.draw.connect(draw_tip)
	add_child(tipper)


func watch(b) -> void:
	# Give a button that lives elsewhere the same hover tooltip.
	b.mouse_entered.connect(func(): hovered = b)
	b.mouse_exited.connect(func():
		if hovered == b:
			hovered = null)


func toggle(id: String) -> void:
	g.office.visible = false
	set_open("" if open == id else id)


func set_open(id: String) -> void:
	if open == "build" and id != "build":
		g.tool = ""
	open = id
	for k in shelves:
		shelves[k].visible = k == open


func pick(id: String) -> void:
	g.select_tool(id)


func cruise_go(id: String) -> void:
	if id == "fireworks":      # the switch is thrown where it stands: the shelf stays open to show it
		g.follies.toggle(g)
		return
	set_open("")
	match id:
		"voyage":
			g.open_planner()
		"tours":
			g.open_tours()
		"provisions":
			g.open_provisions()
		"shows":
			g.open_shows()
		"prices":
			g.open_prices()
		"dock":
			g.open_refit()
		"charter":
			g.charter_panel.show_offer()
		"season":
			g.season_panel.show_season()


func refresh(delta: float) -> void:
	var port: bool = g.phase == g.PH_PORT
	var at_call: bool = g.phase == g.PH_SEA and not g.port_today.is_empty()
	for id in ["build", "crew", "cruise", "view"]:
		btn[id].active = open == id
	btn["crew"].active = g.office.visible
	btn["crew"].badge = str(g.crew.size())
	var asks: int = g.rises_asked()
	btn["crew"].badge_hot = asks > 0
	btn["crew"].tip = "" if asks == 0 else ("%d of the crew would like a pay rise." % asks if asks > 1 else "One of the crew would like a pay rise.")
	var worn: String = Engineering.hint(g.rooms, g.count_crew("engineer"))      # worn rooms and no engineer
	if worn != "":
		btn["crew"].tip = worn if asks == 0 else btn["crew"].tip + "\n" + worn
	var loud: String = Order.hint(g.last_rowdy, g.count_crew("officer")) if g.rowdy_on else ""      # last cruise was noisy and nobody keeps order
	if loud != "":
		btn["crew"].tip = loud if btn["crew"].tip == "" else btn["crew"].tip + "\n" + loud

	var boats: String = g.boats_tip()
	var boats_buy: bool = boats != "" and not g.refit.is_maxed("lifeboats")
	# Three more things the Cruise button can have to say: beds past the biggest lifeboats there are (quietly: there is
	# nothing to buy), a port on the route the ship has outgrown, and a commission waiting for an answer.
	var quiet: String = Seats.quiet_note(g)
	var route: String = Seats.route_note(g) if port else ""
	var letter: String = g.charters.note(g)
	var cards: String = g.season.note(g)
	var notes: Array = [boats if boats_buy else quiet, route, letter, cards].filter(func(s): return s != "")
	btn["cruise"].badge = "!" if not notes.is_empty() else ""
	btn["cruise"].badge_hot = boats_buy or route != "" or letter != "" or cards != ""
	btn["cruise"].tip = "\n".join(PackedStringArray(notes))

	if open == "build":
		for id in tiles:
			var b = tiles[id]
			b.active = g.tool == id
			if (id == "stairs" or id == "lift") and not g.upper_deck:
				b.locked = true
				b.dear = false
				b.tip = "Needs an upper deck. Add one from View." if Hulls.can(g, "second_deck") else Hulls.text(g, "no_deck")
				continue
			if g.DEFS.has(id) and not g.lux.may_build(g, id):      # the Spa and the Captain's Table wait for rank
				b.locked = true
				b.dear = false
				b.tip = g.lux.lock_tip(g, id)
				continue
			b.locked = false
			b.dear = g.money < b.cost
			if b.dear:
				b.tip = "Too dear. You need $%s more." % ShelfButton.commas(ceili(b.cost - g.money))
			elif g.DEFS.has(id):
				b.tip = g.room_tip(id)
			else:
				for e in TOOLS:
					if e[0] == id:
						b.tip = e[2]
	elif open == "cruise":
		# The Purser's line, when he has one: the shelf grows a strip along its top to hold it, and the buttons move down.
		var word: Dictionary = g.advice.current(g, Time.get_ticks_msec() / 1000.0)
		var said: String = str(word["text"])
		var lift: float = (ADVICE_H + ADVICE_GAP) if said != "" else 0.0
		if advice_strip.visible != (said != "") or shelves["cruise"].size.y != SHELF_H + lift:
			advice_strip.visible = said != ""
			shelves["cruise"].position.y = SHELF_Y - lift
			shelves["cruise"].size.y = SHELF_H + lift
			for id in cruise:
				cruise[id].position.y = 11.0 + lift
		advice_strip.title = said
		advice_strip.sub = Advice.door_word(word["a"])
		advice_strip.tip = "" if (word["a"] as Dictionary).is_empty() else ("Dry Dock opens when she is home." if not port and str(word["a"].get("open", "")) in ["dock", "follies", "view"] else "")
		lock(cruise["tours"], not port, "Tours are booked before you sail.")
		lock(cruise["provisions"], not (port or at_call), "No shops at sea. Opens when you dock at a port of call.")
		var no_theatre: bool = port and g.count_rooms("theatre") == 0
		lock(cruise["shows"], not port or no_theatre, "Build a Theatre first." if no_theatre else "The bill is set before you sail.")
		lock(cruise["dock"], not port, "The ship is in the water, and in use. Only while you are tied up at home.")
		cruise["dock"].sub = "Lifeboats are full" if boats_buy else ("No bigger boats" if quiet != "" else "Upgrade the ship")
		if port and (boats_buy or quiet != ""):
			cruise["dock"].tip = boats if boats_buy else quiet
		cruise["voyage"].sub = "A port is too small" if route != "" else "Pick the route"
		cruise["voyage"].tip = route
		lock(cruise["charter"], g.charters.current().is_empty(), g.charters.shelf_tip(g))
		cruise["charter"].sub = g.charters.shelf_sub()
		lock(cruise["season"], g.season.shelf_lock(g) != "", g.season.shelf_lock(g))
		cruise["season"].sub = g.season.shelf_sub()
		lock(cruise["fireworks"], g.follies.shelf_lock(g) != "", g.follies.shelf_lock(g))
		cruise["fireworks"].sub = g.follies.shelf_sub()
		cruise["fireworks"].active = g.follies.lit and not cruise["fireworks"].locked
		if not cruise["fireworks"].locked:
			cruise["fireworks"].tip = g.follies.shelf_tip()
	elif open == "view":
		var up: int = 1 if g.upper_deck else 0
		if up != had_upper:
			had_upper = up
			viewb["deck"].visible = up == 0
			viewb["main"].visible = up == 1
			viewb["upper"].visible = up == 1
			shelves["view"].size.x = 446.0 if up == 1 else 340.0
		viewb["jam"].active = g.show_heat
		viewb["main"].active = g.view_deck == 0
		viewb["upper"].active = g.view_deck == 1
		var room_up: bool = Hulls.can(g, "second_deck")
		lock(viewb["deck"], not port or not room_up, "A whole new deck is a job for the shipyard. Ask again in port." if room_up else Hulls.text(g, "no_deck"))
		viewb["deck"].sub = "%s, in port" % g.cash(g.UPPER_COST) if room_up else "Not on this hull"
	lock(btn["board"], not port, "They are coming up the gangway as we speak. Ready again when this cruise ends." if g.phase == g.PH_BOARDING else "Everyone is already aboard. Ready again when this cruise ends.")

	fc_t -= delta
	if fc_t <= 0.0:
		fc_t = 0.25
		var f = btn["forecast"]
		if g.total_beds() == 0:
			f.tone = 0
			f.title = "No beds yet"
			f.tip = "Build a Check-in and some Cabin Blocks, and the forecast appears here."
		else:
			var net: int = g.forecast_net()
			f.tone = 1 if net >= 0 else -1
			f.title = "Profit" if net >= 0 else "Loss"
			f.figure = ("+$" if net >= 0 else "−$") + ShelfButton.commas(net)
			f.tip = ""
		f.active = show_forecast

	var t := ""
	var tool: String = g.tool
	if tool == "":
		if g.is_lift(g.hover):
			var hl: Dictionary = g.lifts[g.lift_foot(g.hover)]
			t = "Lift: %d aboard, carried %d this cruise. Holds %d." % [(hl["riders"] as Array).size(), int(hl["carried"]), g.LIFT_CAP]
		elif g.show_heat:
			t = "Jam map is on. Bigger square, bigger queue."
	elif tool == "bulldoze":
		t = "Click a room, or drag over walls and corridor. Half your money back."
	elif tool == "wall" or tool == "carpet":
		t = "Drag across the deck to paint. Right-click to stop."
	elif tool == "stairs" or tool == "lift":
		t = "Click a square that is clear on both decks. Tab swaps decks."
	elif g.money < float(g.DEFS[tool]["cost"]):
		t = "Not enough money for this one."
	else:
		t = "Click the deck to place. R turns the door. Click %s again to stop." % g.DEFS[tool]["name"]
	if t != status.text:
		status.text = t

	var key := ""
	# A bar button with its shelf open keeps quiet: its tooltip would lie across the shelf it has just opened.
	# So does the Build tile in hand: its card is open and says more, and its tooltip would lie across the deck being built on.
	var in_hand: bool = open == "build" and g.tool != "" and tiles.has(g.tool) and hovered == tiles[g.tool]
	if hovered != null and hovered.tip != "" and hovered.is_visible_in_tree() and not (hovered.kind == "menu" and hovered.active) and not in_hand:
		key = "%d|%s" % [hovered.get_instance_id(), hovered.tip]
	if key != tip_key:
		tip_key = key
		tipper.queue_redraw()


func lock(b, on: bool, why: String) -> void:
	b.locked = on
	b.tip = why if on else ""


func draw_tip() -> void:
	if tip_key == "" or hovered == null:
		return
	var font: Font = ThemeDB.fallback_font
	var ts: Vector2 = font.get_multiline_string_size(hovered.tip, HORIZONTAL_ALIGNMENT_LEFT, 190, 13)
	var w: float = minf(210.0, ts.x + 20.0)
	var h: float = ts.y + 14.0
	var at := Vector2(hovered.global_position.x + (hovered.size.x - w) / 2.0, hovered.global_position.y - 9.0 - h)
	if hovered == g.details.btn_act and hovered.global_position.y + hovered.size.y + 9.0 + h < BAR_Y:
		at.y = hovered.global_position.y + hovered.size.y + 9.0      # under the details panel's button, not over the rows it is about
	at.x = clampf(at.x, 4.0, 1276.0 - w)
	tipper.draw_style_box(ShelfButton.box(Color("0c1826"), CREAM, 2, 6), Rect2(at, Vector2(w, h)))
	tipper.draw_multiline_string(font, at + Vector2(10, 7 + font.get_ascent(13)), hovered.tip, HORIZONTAL_ALIGNMENT_LEFT, 190, 13, -1, CREAM)


func rect_of(c: Control) -> Rect2:
	return Rect2(c.global_position, c.size)


func targets() -> Dictionary:
	# Where the first-voyage tour should point for each thing it asks for. When the
	# shelf that holds a control is shut, it points at the button that opens it.
	var out := {"board": rect_of(btn["board"]), "info": rect_of(btn["forecast"]),
		"forecast": rect_of(btn["forecast"])}
	for id in tiles:
		out["build:" + str(id)] = rect_of(tiles[id]) if open == "build" else rect_of(btn["build"])
	out["provisions"] = rect_of(cruise["provisions"]) if open == "cruise" else rect_of(btn["cruise"])
	for k in ["hire_steward", "hire_cleaner"]:
		out[k] = rect_of(btn["crew"])
	return out
