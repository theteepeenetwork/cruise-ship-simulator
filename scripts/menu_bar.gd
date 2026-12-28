extends Control
# Cruise Shipulator - the menu bar along the bottom and the shelves that open above it.
#
# The bar is 60 px tall and holds six controls: Build, Crew, Cruise, View, the
# forecast and BOARD. Build, Cruise and View each open a shelf; only one shelf is
# open at a time. The game (game.gd) owns the rules: this only reads its state and
# calls its functions.

const ShelfButton = preload("res://scripts/shelf_button.gd")

const BAR_Y := 704.0
const PANEL := Color("122134")
const GOLD := Color("dab25c")
const CREAM := Color("f4ecd5")

const TOOLS := [
	["wall", "Wall", "Drag to paint. Blocks the way, and queues stop at it."],
	["carpet", "Corridor", "Drag to paint. People walk faster on it and prefer it."],
	["stairs", "Stairs", "Between decks: cheap, single file, tiring."],
	["lift", "Lift", "Between decks: one car that carries eight."],
	["bulldoze", "Bulldoze", "Click a room, or drag over walls and corridor. Half your money back."],
]
const CRUISE := [
	["voyage", "Voyage", "Pick the route"],
	["tours", "Tours", "Trips ashore"],
	["provisions", "Provisions", "Food and drink"],
	["shows", "Shows", "Fill the theatre"],
	["prices", "Prices", "What guests pay"],
	["dock", "Dry Dock", "Upgrade the ship"],
]

var g
var open := ""               # which shelf is open: build, cruise, view, crew, or none
var btn := {}                # build, crew, cruise, view, forecast, board
var tiles := {}              # tool id -> its tile on the Build shelf
var cruise := {}             # voyage, tours, provisions, shows, prices, dock
var viewb := {}              # jam, deck, main, upper
var crewb := {}              # the stand-in hire and dismiss buttons
var shelves := {}            # name -> the shelf's panel
var status: Label
var strip: Label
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

	strip = Label.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(PANEL, 0.94)
	ssb.set_corner_radius_all(6)
	ssb.content_margin_left = 10
	ssb.content_margin_right = 10
	ssb.content_margin_top = 4
	ssb.content_margin_bottom = 4
	strip.add_theme_stylebox_override("normal", ssb)
	strip.add_theme_font_size_override("font_size", 13)
	strip.add_theme_color_override("font_color", CREAM)
	strip.position = Vector2(12, 672)
	strip.size = Vector2(1256, 26)
	strip.clip_text = true
	strip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	strip.visible = false
	add_child(strip)

	var bar: Panel = panel(Vector2(0, BAR_Y), Vector2(1280, 60), false)
	bar.visible = true

	# ---- the Build shelf
	var bs: Panel = panel(Vector2(0, 604), Vector2(1280, 101), false)
	shelves["build"] = bs
	var x := 12.0
	for t in g.BUILD_ORDER:
		var d: Dictionary = g.DEFS[t]
		var w := 73.0
		if t == "cabins":
			w = 80.0
		elif t == "mess":
			w = 77.0
		var b := make("tile", d["name"], Vector2(x, 9), Vector2(w, 84), bs)
		b.room_id = t
		b.cost = int(d["cost"])
		b.col = d["color"]
		b.size_tiles = d["size"]
		b.chosen.connect(pick.bind(t))
		tiles[t] = b
		x += w + 3.0
	x += 9.0
	var costs := {"wall": g.WALL_COST, "carpet": g.CARPET_COST, "stairs": g.STAIR_COST, "lift": g.LIFT_COST, "bulldoze": 0.0}
	for e in TOOLS:
		var w2 := 64.0 if e[0] == "bulldoze" else 58.0
		var b2 := make("tool", e[1], Vector2(x, 9), Vector2(w2, 84), bs)
		b2.room_id = e[0]
		b2.cost = int(costs[e[0]])
		b2.chosen.connect(pick.bind(e[0]))
		tiles[e[0]] = b2
		x += w2 + 3.0

	# ---- the Cruise shelf
	var cs: Panel = panel(Vector2(12, 620), Vector2(24 + CRUISE.size() * 146 - 6, 85), true)
	shelves["cruise"] = cs
	x = 12.0
	for e in CRUISE:
		var b3 := make("shelf", e[1], Vector2(x, 11), Vector2(140, 64), cs)
		b3.sub = e[2]
		b3.chosen.connect(cruise_go.bind(e[0]))
		cruise[e[0]] = b3
		x += 146.0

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

	# ---- Crew: a stand-in until the Purser's Office is built
	var ws: Panel = panel(Vector2(142, 620), Vector2(24 + 4 * 156 - 6, 85), true)
	shelves["crew"] = ws
	x = 12.0
	for e in [["hire_steward", "Hire steward", "$%d a day" % int(g.WAGE["steward"])], ["fire_steward", "Dismiss steward", "Newest goes first"],
			["hire_cleaner", "Hire cleaner", "$%d a day" % int(g.WAGE["cleaner"])], ["fire_cleaner", "Dismiss cleaner", "Newest goes first"]]:
		var b4 := make("shelf", e[1], Vector2(x, 11), Vector2(150, 64), ws)
		b4.sub = e[2]
		var role: String = str(e[0]).get_slice("_", 1)
		if str(e[0]).begins_with("hire"):
			b4.chosen.connect(func(): g.hire(role))
		else:
			b4.chosen.connect(func(): g.fire(role))
		crewb[e[0]] = b4
		x += 156.0

	# ---- the bar itself
	var widths := {"build": 122.0, "crew": 146.0, "cruise": 126.0, "view": 116.0}
	x = 12.0
	for id in ["build", "crew", "cruise", "view"]:
		var mb := make("menu", str(id).capitalize(), Vector2(x, 8), Vector2(widths[id], 46), bar)
		mb.icon = tex(id)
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
	btn["forecast"].chosen.connect(func(): show_forecast = not show_forecast)
	btn["board"] = make("board", "BOARD", Vector2(1092, 8), Vector2(176, 46), bar)
	btn["board"].chosen.connect(func(): g.start_voyage())

	tipper = Control.new()
	tipper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tipper.size = size
	tipper.draw.connect(draw_tip)
	add_child(tipper)


func toggle(id: String) -> void:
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


func set_info(text: String) -> void:
	if text != strip.text:
		strip.text = text
	strip.visible = text != ""
	var y := 672.0
	if open == "build":
		y = 572.0
	elif open != "":
		y = 588.0
	if strip.position.y != y:
		strip.position.y = y


func refresh(delta: float) -> void:
	var port: bool = g.phase == g.PH_PORT
	var at_call: bool = g.phase == g.PH_SEA and not g.port_today.is_empty()
	for id in ["build", "crew", "cruise", "view"]:
		btn[id].active = open == id
	btn["crew"].badge = str(g.crew.size())

	if open == "build":
		for id in tiles:
			var b = tiles[id]
			b.active = g.tool == id
			if (id == "stairs" or id == "lift") and not g.upper_deck:
				b.locked = true
				b.dear = false
				b.tip = "Needs an upper deck. Add one from View."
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
		lock(cruise["tours"], not port, "Tours are booked before you sail.")
		lock(cruise["provisions"], not (port or at_call), "No shops at sea. Opens when you dock at a port of call.")
		var no_theatre: bool = port and g.count_rooms("theatre") == 0
		lock(cruise["shows"], not port or no_theatre, "Build a Theatre first." if no_theatre else "The bill is set before you sail.")
		lock(cruise["dock"], not port, "The ship is in the water, and in use. Only while you are tied up at home.")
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
		lock(viewb["deck"], not port, "A whole new deck is a job for the shipyard. Ask again in port.")
	lock(btn["board"], not port, "Everyone is already aboard. Ready again when this cruise ends.")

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
		if g.show_heat:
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
	if hovered != null and hovered.tip != "" and hovered.is_visible_in_tree():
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
	at.x = clampf(at.x, 4.0, 1276.0 - w)
	tipper.draw_style_box(ShelfButton.box(Color("0c1826"), CREAM, 2, 6), Rect2(at, Vector2(w, h)))
	tipper.draw_multiline_string(font, at + Vector2(10, 7 + font.get_ascent(13)), hovered.tip, HORIZONTAL_ALIGNMENT_LEFT, 190, 13, -1, CREAM)


func rect_of(c: Control) -> Rect2:
	return Rect2(c.global_position, c.size)


func targets() -> Dictionary:
	# Where the first-voyage tour should point for each thing it asks for. When the
	# shelf that holds a control is shut, it points at the button that opens it.
	var out := {"board": rect_of(btn["board"]), "info": rect_of(strip) if strip.visible else rect_of(btn["forecast"]),
		"forecast": rect_of(btn["forecast"])}
	for id in tiles:
		out["build:" + str(id)] = rect_of(tiles[id]) if open == "build" else rect_of(btn["build"])
	out["provisions"] = rect_of(cruise["provisions"]) if open == "cruise" else rect_of(btn["cruise"])
	for k in ["hire_steward", "hire_cleaner"]:
		out[k] = rect_of(crewb[k]) if open == "crew" else rect_of(btn["crew"])
	return out
