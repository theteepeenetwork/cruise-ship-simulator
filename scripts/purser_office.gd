extends Control
# Cruise Shipulator - the Purser's Office.
#
# Two pages on a corkboard: hire crew one applicant at a time, and see or dismiss
# the crew you have. The game (game.gd) owns the rules; this shows its state and
# calls hire_applicant() and dismiss().
#
# Positions below are screen pixels at 1280 x 764, as in the design. This control
# starts under the top bar, so everything is shifted up by TOP.

const ShelfButton = preload("res://scripts/shelf_button.gd")
const Roster = preload("res://scripts/roster.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Hulls = preload("res://scripts/hulls.gd")
const Order = preload("res://scripts/order.gd")
const JOBS := ["steward", "cleaner", "engineer", "officer"]      # officer: the Master-at-Arms

const TOP := 40.0
const PANEL := Color("122134")
const FILL := Color("2a4968")
const EDGE := Color("4a7299")
const GOLD := Color("dab25c")
const CREAM := Color("f4ecd5")
const MINT := Color("80d0bf")
const CORK := Color("b5824d")
const INK := Color("2b2118")
const SKY := Color("4a9db5")
const BOX := Rect2(180, 56, 920, 632)
const ROW := 48.0             # nine whole rows fit the list: nobody is left half showing below the fold
const LIST := Rect2(209, 225, 862, 432)

var g
var tab := "hire"            # hire or crew
var job := "steward"
var at := {"steward": 0, "cleaner": 0, "engineer": 0, "officer": 0}      # which applicant is on the card, per job
var filt := "all"            # all, steward, cleaner, engineer, officer, break, rise
var scroll := 0.0
var asking = null            # the crew member we are asking about dismissing
var fresh = null             # whoever was hired last: the crew list opens with them in view
var fresh_seen := false     # the list has been opened on them
var b := {}
var list: Control
var modal: Control
var font: Font
var bold: Font
var type: Font
var shoe_full: Texture2D
var shoe_empty: Texture2D
var hat: Texture2D
var t_next := 0.0
var rows: Array = []
var hover_row := -1
var dragging := false


func P(x: float, y: float) -> Vector2:
	return Vector2(x, y - TOP)


func R(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x, y - TOP, w, h)


func make(id: String, kind: String, title: String, r: Rect2, parent: Control) -> void:
	var nb := ShelfButton.new()
	nb.kind = kind
	nb.title = title
	nb.position = r.position
	nb.size = r.size
	nb.pressed.connect(func(): t_next = 0.0)
	parent.add_child(nb)
	b[id] = nb


func setup(game) -> void:
	g = game
	font = ThemeDB.fallback_font
	bold = ShelfButton.heavy()
	type = Roster.typewriter()
	var Menu = load("res://scripts/menu_bar.gd")
	shoe_full = Menu.tex("shoe_full")
	shoe_empty = Menu.tex("shoe_empty")
	hat = Menu.tex("crew")
	position = Vector2(0, TOP)
	size = Vector2(1280, 664)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	make("tab_hire", "plain", "Hire crew", R(756, 69, 110, 40), self)
	make("tab_crew", "plain", "Current crew", R(874, 69, 152, 40), self)
	make("close", "close", "", R(1043, 69, 40, 40), self)
	make("job_steward", "plain", "Steward", R(213, 134, 124, 42), self)
	make("job_cleaner", "plain", "Cleaner", R(342, 134, 124, 42), self)
	make("job_engineer", "plain", "Engineer", R(471, 134, 124, 42), self)
	make("job_officer", "plain", "Master-at-Arms", R(600, 134, 169, 42), self)
	make("prev", "plain", "Previous", R(215, 608, 150, 46), self)
	make("next", "plain", "Next", R(617, 608, 150, 46), self)
	make("hire", "hire", "Hire", R(802, 434, 266, 64), self)
	make("see", "plain", "See current crew", R(802, 434, 266, 46), self)
	var fx := 207.0
	for f in [["all", 100.0], ["steward", 104.0], ["cleaner", 100.0], ["engineer", 108.0], ["officer", 150.0], ["break", 118.0], ["rise", 108.0]]:
		make("f_" + str(f[0]), "plain", "", R(fx, 134, f[1], 40), self)
		b["f_" + str(f[0])].chosen.connect(func():
			filt = f[0]
			scroll = 0.0)
		fx += float(f[1]) + 6.0
	b["tab_hire"].chosen.connect(func(): tab = "hire")
	b["tab_crew"].chosen.connect(func(): tab = "crew")
	b["see"].chosen.connect(func(): tab = "crew")
	b["close"].chosen.connect(func(): visible = false)
	b["job_steward"].chosen.connect(func(): job = "steward")
	b["job_cleaner"].chosen.connect(func(): job = "cleaner")
	b["job_engineer"].chosen.connect(func(): job = "engineer")
	b["job_officer"].chosen.connect(func(): job = "officer")
	b["prev"].chosen.connect(step.bind(-1))
	b["next"].chosen.connect(step.bind(1))
	b["hire"].chosen.connect(hire)

	list = Control.new()
	list.position = LIST.position - Vector2(0, TOP)
	list.size = LIST.size
	list.clip_contents = true
	list.mouse_filter = Control.MOUSE_FILTER_STOP
	list.draw.connect(draw_list)
	list.gui_input.connect(list_input)
	list.mouse_exited.connect(func():
		hover_row = -1
		list.queue_redraw())
	add_child(list)

	modal = Control.new()
	modal.size = size
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.visible = false
	modal.draw.connect(draw_modal)
	add_child(modal)
	make("keep", "plain", "Keep them", R(446, 448, 190, 46), modal)
	make("go", "board", "Dismiss", R(646, 448, 190, 46), modal)
	b["keep"].chosen.connect(func(): asking = null)
	b["go"].chosen.connect(func():
		if asking != null:
			g.dismiss(asking)
		asking = null)


func toggle() -> void:
	visible = not visible
	if visible:
		asking = null
		if fresh_seen:
			fresh = null      # they have been seen: next time the list opens at the top as usual
		scroll = 0.0
		t_next = 0.0
		refresh()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if not Rect2(BOX.position - Vector2(0, TOP), BOX.size).has_point(e.position):
			visible = false      # a click on the ship behind shuts the office


func waiting(role: String) -> Array:
	return g.applicants.filter(func(a): return a["job"] == role)


func step(d: int) -> void:
	var n: int = waiting(job).size()
	if n > 0:
		at[job] = posmod(int(at[job]) + d, n)


func hire() -> void:
	var w: Array = waiting(job)
	if w.is_empty():
		return
	g.hire_applicant(w[clampi(int(at[job]), 0, w.size() - 1)])
	fresh = g.crew[-1]
	fresh_seen = false
	# The next applicant takes the same place in the queue.
	at[job] = 0 if w.size() <= 1 else mini(int(at[job]), w.size() - 2)


func on_break(c) -> bool:
	return c.goal == "rest" or c.goal == "skulk"


func shown() -> Array:
	match filt:
		"steward", "cleaner", "engineer", "officer":
			return g.crew.filter(func(c): return c.role == filt)
		"break":
			return g.crew.filter(on_break)
		"rise":
			return g.crew.filter(func(c): return c.ask > 0.0)
	return g.crew.duplicate()


func cash(v: float) -> String:
	return "$" + ShelfButton.commas(roundi(v))


func refresh() -> void:
	t_next -= g.get_process_delta_time()
	if t_next > 0.0:
		return
	t_next = 0.25
	if asking != null and not g.crew.has(asking):
		asking = null
	var hiring: bool = tab == "hire"
	var w: Array = waiting(job)
	at[job] = clampi(int(at[job]), 0, maxi(0, w.size() - 1))
	b["tab_hire"].active = hiring
	b["tab_crew"].active = not hiring
	b["tab_crew"].title = "Current crew: %d" % g.crew.size()
	for role in JOBS:
		var jb = b["job_" + role]
		jb.visible = hiring
		jb.active = job == role
		jb.title = "%s  ·  %d" % [Roster.job_name(role), waiting(role).size()]      # how many are waiting on the quay
	for id in ["prev", "next", "hire"]:
		b[id].visible = hiring and not w.is_empty()
	b["see"].visible = hiring and w.is_empty()
	b["hire"].sub = "for %s a day" % cash(g.WAGE[job])
	var resting: int = g.crew.filter(on_break).size()
	var slump: bool = g.count_rooms("mess") == 0
	var names := {"all": "Everyone: %d" % g.crew.size(), "steward": "Stewards: %d" % g.count_crew("steward"),
		"cleaner": "Cleaners: %d" % g.count_crew("cleaner"), "engineer": "Engineers: %d" % g.count_crew("engineer"), "officer": "Masters-at-Arms: %d" % g.count_crew("officer"), "break": ("Slumped: %d" if slump else "On a break: %d") % resting,
		"rise": "Pay rises: %d" % g.rises_asked()}
	for f in names:
		b["f_" + f].visible = not hiring
		b["f_" + f].title = names[f]
		b["f_" + f].active = filt == f
	list.visible = not hiring
	if fresh != null and not g.crew.has(fresh):
		fresh = null
	if not hiring and fresh != null and not fresh_seen and not shown().has(fresh):
		filt = "all"      # a filter that hides the new hand would hide the point
		for f in names:
			b["f_" + f].active = filt == f
	rows = shown()
	if not hiring and fresh != null and not fresh_seen:
		# New hires join the end of the list, which is below the fold on any ship worth the name.
		fresh_seen = true
		scroll = maxf(0.0, (rows.find(fresh) + 1) * ROW - LIST.size.y)
	scroll = clampf(scroll, 0.0, max_scroll())
	modal.visible = asking != null
	queue_redraw()
	list.queue_redraw()
	modal.queue_redraw()


func max_scroll() -> float:
	return maxf(0.0, rows.size() * ROW - LIST.size.y)


func targets() -> Dictionary:
	# Where the first-voyage tour should point when it wants someone hired.
	var out := {}
	for role in JOBS:
		var c: Control = b["hire"]
		if tab != "hire":
			c = b["tab_hire"]
		elif job != role:
			c = b["job_" + role]
		out["hire_" + role] = Rect2(c.global_position, c.size)
	return out


# ---------------------------------------------------------------- drawing
func face(ci: CanvasItem, r: Rect2, who) -> void:
	# A portrait: the applicant's own picture, or the sprite they wear on deck.
	ci.draw_rect(r, SKY)
	var is_dict: bool = who is Dictionary
	var key: String = str(who["face"]) if is_dict else str(who.face)
	var tex: Texture2D = Roster.portrait(key)
	if tex != null:
		ci.draw_texture_rect(tex, r, false)
	elif g.view.atlas != null:
		var kind: String = str(who["job"]) if is_dict else str(who.role)
		var id: int = absi(str(who["name"]).hash()) if is_dict else g.view.vid(who)
		var row: int = g.view.KINDS.find(kind)
		var cell: Vector2 = g.view.CELL
		ci.draw_texture_rect_region(g.view.atlas, r, Rect2(Vector2((id % 3 * 6 + 2) * cell.x + 4.0, row * cell.y + 9.0), Vector2(22, 22)))
	ci.draw_rect(r, INK, false, 2.0)


func wrap_words(text: String, f: Font, fs: int, width: float) -> Array:
	var out: Array = []
	var line := ""
	for word in text.split(" "):
		var trial: String = word if line == "" else line + " " + word
		if line != "" and f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = word
		else:
			line = trial
	if line != "":
		out.append(line)
	return out


func dotted(from: Vector2, to: Vector2) -> void:
	draw_dashed_line(from, to, Color(INK, 0.7), 2.0, 2.0)


func field(label: String, value: String, x: float, y: float, w: float) -> void:
	draw_string(font, P(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.8))
	if value != "":
		var fs := 17
		while fs > 12 and bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			fs -= 1
		draw_string(bold, P(x, y + 22.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
	dotted(P(x, y + 32.0), P(x + w, y + 32.0))


func info_box(head: String, small: String) -> void:
	draw_style_box(ShelfButton.box(PANEL, EDGE, 2, 8), R(802, 194, 266, 124))
	var lines: Array = wrap_words(head, bold, 17, 234.0)
	var y := 222.0
	for ln in lines:
		draw_string(bold, P(818, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, CREAM)
		y += 24.0
	draw_multiline_string(font, P(818, y + 4.0), small, HORIZONTAL_ALIGNMENT_LEFT, 234.0, 13, -1, CREAM)


func wage_box(label: String, figure: String) -> void:
	draw_style_box(ShelfButton.box(PANEL, EDGE, 2, 8), R(802, 334, 266, 84))
	draw_string(font, P(818, 363), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, CREAM)
	draw_string(bold, P(818, 396), figure, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, MINT)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.06, 0.1, 0.42))
	draw_style_box(ShelfButton.box(CORK, GOLD, 3, 12), R(BOX.position.x, BOX.position.y, BOX.size.x, BOX.size.y))
	for yy in range(134, 680, 18):      # pin holes in the cork
		for xx in range(196 + (yy / 18 % 2) * 9, 1090, 18):
			draw_rect(Rect2(P(xx, yy), Vector2(2, 2)), Color(0.36, 0.22, 0.1, 0.22))
	var head := StyleBoxFlat.new()
	head.bg_color = PANEL
	head.corner_radius_top_left = 9
	head.corner_radius_top_right = 9
	draw_style_box(head, R(183, 59, 914, 60))
	draw_string(type, P(206, 99), "The Purser's Office", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, CREAM)
	if tab == "hire":
		draw_hire()
	else:
		draw_crew_frame()


func draw_hire() -> void:
	var w: Array = waiting(job)
	var wages: float = g.wage_bill()
	var staffed := 0
	var closed := 0
	var dirty := 0
	for r in g.rooms:
		if g.STAFFED.has(r.type):
			staffed += 1
			if r.worker == null:
				closed += 1
		if g.DIRT.has(r.type):
			dirty += 1
	if job == "steward":
		var have: int = g.count_crew("steward")
		var resting := 0
		for c in g.crew:
			if c.role == "steward" and on_break(c):
				resting += 1
		var small := "One or two spare will cover the breaks."
		if staffed == 0:
			small = "Rooms that serve people stay closed without one."
		elif have < staffed:
			small = "%d short, so %s will stay closed." % [staffed - have, "a room" if staffed - have == 1 else "rooms"]
		elif closed > 0 and g.phase != g.PH_PORT:      # in port nobody is at a post, and nothing is wrong with that
			small = "%s%d %s closed right now." % ["%d on a break. " % resting if resting > 0 else "", closed, "room is" if closed == 1 else "rooms are"]
		info_box("%d %s a steward. You have %d." % [staffed, "room needs" if staffed == 1 else "rooms need", have], small)
	elif job == "engineer":
		var wearing: int = Engineering.count_wearing(g.rooms)
		var havee: int = g.count_crew("engineer")
		var bust: int = Engineering.count_broken(g.rooms)
		var worn: int = Engineering.count_worn(g.rooms)
		var each: int = roundi(Hulls.engineer_beds(g, Engineering.BEDS_EACH))
		var smalle: String = "One keeps up with about %d beds and cuts fuel per bed by %d%%. No engineer, no repairs at sea." % [each, roundi((1.0 - Engineering.TUNED) * 100.0)]
		if bust > 0:
			smalle = "%d out of order right now.%s" % [bust, "" if havee > 0 else " The shipyard charges $%d each." % int(Engineering.YARD_FEE)]
		elif worn > 0 and havee == 0:
			smalle = "%d wearing out, and nobody to see to %s." % [worn, "it" if worn == 1 else "them"]
		elif havee > 0 and g.total_beds() > havee * each * 1.2:
			smalle = "%d beds is a stretch for %s. One keeps up with about %d." % [g.total_beds(), "one engineer" if havee == 1 else "%d engineers" % havee, each]
		info_box("%d %s with use. You have %d %s." % [wearing, "room wears out" if wearing == 1 else "rooms wear out", havee, "engineer" if havee == 1 else "engineers"], smalle)
	elif job == "officer":
		var bars: int = Order.count_bars(g.rooms)
		var haveo: int = g.count_crew("officer")
		var loud: int = g.rowdy_aboard()
		var smallo: String = "One copes with about %d beds and a Bar. A singer led away is half forgiven. Without one, they sing on." % Order.BEDS_EACH
		if bars == 0:
			smallo = "Nowhere aboard serves drink, so there is nobody to keep in order."
		elif loud > 0:
			smallo = "%s rowdy right now%s" % ["One passenger is" if loud == 1 else "%d passengers are" % loud, "." if haveo > 0 else ", and nobody to see them to bed."]
		elif Order.hint(g.last_rowdy, haveo) != "":
			smallo = Order.hint(g.last_rowdy, haveo)
		elif haveo > 0 and (g.total_beds() > haveo * Order.BEDS_EACH * 1.5 or bars > haveo * 2):
			smallo = "%d beds and %d %s is a stretch for %s." % [g.total_beds(), bars, "room serving drink" if bars == 1 else "rooms serving drink", "one" if haveo == 1 else "%d of them" % haveo]
		info_box("%d %s drink. You have %d %s." % [bars, "room serves" if bars == 1 else "rooms serve", haveo, Roster.job_name("officer") if haveo == 1 else Roster.job_plural("officer")], smallo)
	else:
		var havec: int = g.count_crew("cleaner")
		info_box("%d %s to keep clean. You have %d %s." % [dirty, "room" if dirty == 1 else "rooms", havec, "cleaner" if havec == 1 else "cleaners"],
			"Without enough of them, rooms get filthy.")

	if w.is_empty():
		draw_style_box(ShelfButton.box(Color("5a3a1c"), Color("5a3a1c"), 0, 4), R(215, 193, 552, 390))
		ShelfButton.dashed(self, R(216, 194, 550, 388), CREAM, 2.0, 4.0)
		if hat != null:
			draw_texture_rect(hat, R(455, 290, 72, 72), false, CREAM)
		draw_string(type, P(215, 410), "No %s left on the quay." % (Roster.job_plural(job) if job == "officer" else job + "s"), HORIZONTAL_ALIGNMENT_CENTER, 552, 24, CREAM)
		draw_multiline_string(font, P(291, 452), "You have hired every last one of them. A few more turn up each time the ship comes home.", HORIZONTAL_ALIGNMENT_CENTER, 400, 15, -1, CREAM)
		wage_box("Daily wage bill", "%s a day" % cash(wages))
		return

	var a: Dictionary = w[clampi(int(at[job]), 0, w.size() - 1)]
	wage_box("Daily wage bill if you hire", "%s to %s" % [cash(wages), cash(wages + float(g.WAGE[job]))])

	# The papers: one sheet behind, one in front with a folded corner.
	draw_rect(R(223, 199, 552, 396), Color("e3d8b8"))
	draw_rect(R(223, 199, 552, 396), INK, false, 1.0)
	draw_rect(R(215, 193, 552, 396), CREAM)
	draw_rect(R(215, 193, 552, 396), INK, false, 2.0)
	draw_colored_polygon(PackedVector2Array([P(725, 192), P(768, 192), P(768, 235)]), Color("e3d8b8"))
	draw_colored_polygon(PackedVector2Array([P(725, 193), P(725, 235), P(767, 235)]), Color("d6c9a2"))
	draw_polyline(PackedVector2Array([P(725, 193), P(725, 235), P(767, 235), P(725, 193)]), INK, 1.5)
	draw_string(type, P(239, 219), "Seaman's papers", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(INK, 0.85))
	draw_rect(R(237, 231, 204, 208), Color.WHITE)
	face(self, R(243, 237, 192, 196), a)
	draw_rect(R(237, 231, 204, 208), INK, false, 2.0)
	for k in 2:      # the paperclip
		var cr := R(402 + k * 4, 214 + k * 6, 14 - k * 8, 36 - k * 10)
		draw_style_box(ShelfButton.box(Color(0, 0, 0, 0), Color("8fa3b3"), 2, 6), cr)

	# The quip: big typewriter text, at most five lines, centred in its box.
	var fs := 27
	var lines: Array = wrap_words(str(a["quip"]), type, fs, 284.0)
	while lines.size() > 5 and fs > 16:
		fs -= 1
		lines = wrap_words(str(a["quip"]), type, fs, 284.0)
	var lh: float = 34.0 * fs / 27.0
	var qy: float = 232.0 + (196.0 - lines.size() * lh) / 2.0 + lh * 0.78
	for ln in lines:
		draw_string(type, P(463, qy), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
		qy += lh

	field("Name", str(a["name"]), 239, 467, 268)
	field("Job", Roster.job_name(str(a["job"])), 531, 467, 212)
	field("Wage", "%s a day" % cash(g.WAGE[job]), 239, 523, 268)
	field("Walking pace", "", 531, 523, 212)
	var pace: int = int(a["pace"])
	for i in 5:
		var tex: Texture2D = shoe_full if i < pace else shoe_empty
		if tex != null:
			draw_texture_rect(tex, R(531 + i * 27, 532, 22.5, 17.5), false, INK)
	draw_string(bold, P(674, 546), Roster.PACE_WORDS[pace - 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# The purser's own pencilled note: the one thing worth knowing about them.
	var tr: String = str(a.get("trait", ""))
	var note: String = "Purser's note: nothing to declare." if Roster.trait_note(tr) == "" else "Purser's note: %s. %s" % [Roster.trait_name(tr), Roster.trait_note(tr)]
	var note_col: Color = Color("7a3b2a") if tr != "" else Color(INK, 0.7)
	if type.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= 510.0:
		draw_string(type, P(239, 575), note, HORIZONTAL_ALIGNMENT_LEFT, 510, 13, note_col)
	else:      # the longer notes take a second line, in a slightly smaller hand, rather than run off the paper
		var note_lines: Array = wrap_words(note, type, 12, 510.0)
		for i in mini(2, note_lines.size()):
			draw_string(type, P(239, 569 + i * 13), str(note_lines[i]), HORIZONTAL_ALIGNMENT_LEFT, 510, 12, note_col)

	draw_style_box(ShelfButton.box(PANEL, PANEL, 0, 6), R(453, 615, 76, 32))
	draw_string(bold, P(453, 636), "%d of %d" % [int(at[job]) + 1, w.size()], HORIZONTAL_ALIGNMENT_CENTER, 76, 14, CREAM)


func draw_crew_frame() -> void:
	var bill := "%s a day" % cash(g.wage_bill())
	var bw: float = font.get_string_size("Wage bill ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var fw: float = bold.get_string_size(bill, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	# In the header, left of the tabs: seven filters need the whole row below.
	var px: float = 742.0 - (bw + fw)
	draw_string(font, P(px, 94), "Wage bill ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CREAM)
	draw_string(bold, P(px + bw, 94), bill, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MINT)
	draw_rect(R(207, 185, 866, 474), CREAM)
	draw_rect(R(209, 187, 862, 38), FILL)
	for h in [["Name", 221.0], ["Job", 490.0], ["Energy", 590.0], ["Doing now", 746.0], ["Let go", 955.0]]:
		draw_string(bold, P(h[1], 211), h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CREAM)
	draw_rect(R(207, 185, 866, 474), INK, false, 2.0)


func pay_rect(i: int) -> Rect2:
	return Rect2(664, i * ROW - scroll + 6.0, 76, 34)


func fitted(text: String, width: float, fs: int) -> String:
	# A line too long for its column stops at a word and says so, rather than halfway through a letter.
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return text
	var out := ""
	for word in text.split(" "):
		var longer: String = word if out == "" else out + " " + word
		if font.get_string_size(longer + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			break
		out = longer
	return out.rstrip(".,:") + "..."


func wait_rect(i: int) -> Rect2:
	return Rect2(582, i * ROW - scroll + 6.0, 76, 34)


func wait_words(c) -> String:
	# What "Not now" buys: the same patience they have when nobody answers at all.
	return "Leaves after this cruise." if Roster.PATIENCE - c.waited <= 1 else "Will ask once more."


func dismiss_rect(i: int) -> Rect2:
	return Rect2(746, i * ROW - scroll + 6.0, 76, 34)


func draw_list() -> void:
	if rows.is_empty():
		list.draw_string(font, Vector2(0, 60), "Nobody here.", HORIZONTAL_ALIGNMENT_CENTER, LIST.size.x, 15, Color(INK, 0.8))
		return
	var mouse: Vector2 = list.get_local_mouse_position()
	for i in rows.size():
		var y: float = i * ROW - scroll
		if y < -ROW or y > LIST.size.y:
			continue
		var c = rows[i]
		if c == fresh:
			list.draw_rect(Rect2(0, y, LIST.size.x, ROW - 1.0), Color(MINT, 0.28))      # the new hand, so the eye finds them
		face(list, Rect2(12, y + 4.0, 38, 38), c)
		list.draw_string(bold, Vector2(60, y + 20.0), c.name, HORIZONTAL_ALIGNMENT_LEFT, 212, 15, INK)
		var asks: bool = c.ask > 0.0
		if asks:
			var left: int = Roster.PATIENCE - c.waited
			var wants: String = "Wants %s. Leaves %s." % [cash(c.wage + c.ask), "after this cruise" if left <= 1 else "in %d cruises" % left]
			if c.put_off:
				wants = "Told \"not now\". %s" % wait_words(c)
			var wfs := 12
			while wfs > 10 and bold.get_string_size(wants, HORIZONTAL_ALIGNMENT_LEFT, -1, wfs).x > 216.0:
				wfs -= 1
			list.draw_string(bold, Vector2(60, y + 38.0), wants, HORIZONTAL_ALIGNMENT_LEFT, 216, wfs, Color("a8361f"))
		else:
			# Sleeve stripes for service, then what the purser noted.
			var sx := 60.0
			for k in Roster.stripes_for(c.trips):
				list.draw_rect(Rect2(sx, y + 29.0, 5, 10), GOLD)
				list.draw_rect(Rect2(sx, y + 29.0, 5, 10), INK, false, 1.0)
				sx += 8.0
			if sx > 60.0:
				sx += 3.0
			var served: String = "New aboard" if c.trips == 0 else ("1 cruise" if c.trips == 1 else "%d cruises" % c.trips)
			if c.trait_id != "":
				served += "  ·  " + Roster.trait_name(c.trait_id)
			list.draw_string(font, Vector2(sx, y + 38.0), served, HORIZONTAL_ALIGNMENT_LEFT, 276.0 - sx, 12, Color(INK, 0.85))
		list.draw_string(font, Vector2(281, y + 20.0), Roster.job_name(c.role), HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if c.role != "officer" else 12, INK)
		list.draw_string(font, Vector2(281, y + 38.0), "%s a day" % cash(c.wage), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.85))
		var br := Rect2(381, y + 16.0, 88, 14)
		list.draw_rect(br, Color.WHITE)
		var colr := Color("2f8f7a")
		if c.energy < 25.0:
			colr = Color("c0452f")
		elif c.energy < 50.0:
			colr = Color("c98a2b")
		list.draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(c.energy, 0.0, 100.0) / 100.0, br.size.y)), colr)
		list.draw_rect(br, INK, false, 2.0)
		list.draw_string(font, Vector2(479, y + 28.0), "%d%%" % int(c.energy), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		var undecided: bool = asks and not c.put_off      # two buttons to choose from, where what they are doing would be
		if not undecided:
			list.draw_string(font, Vector2(537, y + 28.0), fitted(g.details.crew_doing(c), 120.0 if asks else 200.0, 14), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		else:
			var wr: Rect2 = wait_rect(i)
			var wover: bool = wr.has_point(mouse) and hover_row == i
			list.draw_style_box(ShelfButton.box(Color("38628b") if wover else FILL, Color("a9c9e6") if wover else EDGE, 2, 8), wr)
			list.draw_string(font, Vector2(wr.position.x, wr.position.y + 22.0), "Not now", HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, 14, CREAM)
		if asks:
			var pr: Rect2 = pay_rect(i)
			var pover: bool = pr.has_point(mouse) and hover_row == i
			list.draw_style_box(ShelfButton.box(Color("98e0d1") if pover else MINT, Color("4f9d8d"), 2, 8), pr)
			list.draw_string(bold, Vector2(pr.position.x, pr.position.y + 22.0), "Pay %s" % cash(c.wage + c.ask), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 14, PANEL)
		var dr: Rect2 = dismiss_rect(i)
		var over: bool = dr.has_point(mouse) and hover_row == i
		list.draw_style_box(ShelfButton.box(Color("38628b") if over else FILL, Color("a9c9e6") if over else EDGE, 2, 8), dr)
		list.draw_string(font, Vector2(dr.position.x, dr.position.y + 22.0), "Dismiss", HORIZONTAL_ALIGNMENT_CENTER, dr.size.x, 14, CREAM)
		list.draw_rect(Rect2(0, y + ROW - 1.0, LIST.size.x, 1), Color("d8caa0"))
	if max_scroll() > 0.0:
		var track := Rect2(LIST.size.x - 14.0, 0, 14, LIST.size.y)
		list.draw_rect(track, Color("d8caa0"))
		var th: float = maxf(30.0, track.size.y * LIST.size.y / (rows.size() * ROW))
		var ty: float = (track.size.y - th) * scroll / max_scroll()
		list.draw_style_box(ShelfButton.box(FILL, EDGE, 1, 5), Rect2(track.position.x + 2.0, ty + 2.0, 10, th - 4.0))


func list_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = clampf(scroll + ROW, 0.0, max_scroll())
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = clampf(scroll - ROW, 0.0, max_scroll())
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if max_scroll() > 0.0 and e.position.x >= LIST.size.x - 14.0:
				dragging = true
				scroll = clampf(e.position.y / LIST.size.y, 0.0, 1.0) * max_scroll()
			else:
				var i: int = int((e.position.y + scroll) / ROW)
				if i >= 0 and i < rows.size() and rows[i].ask > 0.0 and pay_rect(i).has_point(e.position):
					g.pay_rise(rows[i])
					t_next = 0.0
				elif i >= 0 and i < rows.size() and rows[i].ask > 0.0 and not rows[i].put_off and wait_rect(i).has_point(e.position):
					g.put_off_rise(rows[i])
					t_next = 0.0
				elif i >= 0 and i < rows.size() and dismiss_rect(i).has_point(e.position):
					asking = rows[i]
					t_next = 0.0
		list.queue_redraw()
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = false
	elif e is InputEventMouseMotion:
		if dragging:
			scroll = clampf(e.position.y / LIST.size.y, 0.0, 1.0) * max_scroll()
		var i2: int = int((e.position.y + scroll) / ROW)
		hover_row = i2 if i2 >= 0 and i2 < rows.size() else -1
		list.queue_redraw()


func draw_modal() -> void:
	if asking == null:
		return
	modal.draw_rect(R(183, 59, 914, 626), Color(0.05, 0.03, 0.0, 0.5))
	modal.draw_style_box(ShelfButton.box(PANEL, GOLD, 2, 10), R(420, 290, 440, 226))
	face(modal, R(445, 311, 88, 88), asking)
	var q := "Dismiss %s?" % asking.name
	var fs := 19
	while fs > 13 and bold.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 286.0:
		fs -= 1
	modal.draw_string(bold, P(549, 349), q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM)
	var left: int = g.count_crew(asking.role) - 1
	var need := 0
	for r in g.rooms:
		if (g.STAFFED if asking.role == "steward" else (Engineering.WEAR if asking.role == "engineer" else (Order.DRINK if asking.role == "officer" else g.DIRT))).has(r.type):
			need += 1
	var word: String = asking.role if left == 1 else asking.role + "s"
	if asking.role == "officer":
		word = Roster.job_name("officer") if left == 1 else Roster.job_plural("officer")
	modal.draw_multiline_string(font, P(549, 376), "You will have %d %s for %d %s." % [left, word, need, "room" if need == 1 else "rooms"], HORIZONTAL_ALIGNMENT_LEFT, 290, 14, -1, CREAM)
	var wages: float = g.wage_bill()
	var lw: float = font.get_string_size("Daily wage bill: ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	modal.draw_string(font, P(445, 428), "Daily wage bill: ", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CREAM)
	modal.draw_string(bold, P(445 + lw, 428), "%s to %s" % [cash(wages), cash(wages - asking.wage)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MINT)
