extends Control
# Cruise Shipulator - the Hall of Ships: a wall of portraits.
#
# Every ship that has retired, in a brass frame, with her best rating, her stars, her cruises and her pennants, and the
# one still afloat at the end of the row. Six to a wall. scripts/hall.gd keeps the list. It also draws the retired ships'
# line in the Ship's Log (class Shelf), where the copies written at each handover are loaded from.

const UITheme = preload("res://scripts/ui_theme.gd")
const Hulls = preload("res://scripts/hulls.gd")
const Pennants = preload("res://scripts/pennants.gd")
const Stars = preload("res://scripts/stars.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const CommandPanel = preload("res://scripts/command_panel.gd")

const PER_WALL := 6
const FRAME := Vector2(388, 296)

var g
var wall := 0
var frames: Array = []
var lbl_sub: Label
var lbl_wall: Label
var btn_prev: Button
var btn_next: Button
var btn_close: Button


class Plate extends Control:
	# Her stars and her pennants, under the portrait.
	const Racks = preload("res://scripts/pennants.gd")
	const Gazette = preload("res://scripts/stars.gd")
	var stars := 1
	var pennants: Array = []
	var t := 0.0

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			t += delta
			queue_redraw()

	func _draw() -> void:
		Gazette.draw_stars(self, Vector2(12, 12), stars, 9.5, 23.0)
		for i in pennants.size():
			Racks.flag(self, Vector2(166 + i * 24, 2), str(pennants[i]), t + i, 0.9)


func setup(game) -> void:
	g = game
	size = Vector2(1280, 764)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UITheme.build()
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.16, 0.09, 0.11)
	back.size = size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	for i in 32:      # striped wallpaper, as in every hall of anything
		var s := ColorRect.new()
		s.color = Color(0.2, 0.115, 0.135)
		s.position = Vector2(i * 40.0, 56)
		s.size = Vector2(20, 640)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(s)
	UITheme.header_strip(self, 56.0)
	var head := _label(self, Vector2(16, 2), Vector2(500, 36), 22, UITheme.BRASS)
	UITheme.heading(head, 22)
	head.text = "Hall of Ships"
	lbl_sub = _label(self, Vector2(16, 36), Vector2(1000, 18), 12, UITheme.MUTED)
	btn_prev = _button("Earlier", Rect2(16, 708, 140, 42), func(): turn(-1))
	lbl_wall = _label(self, Vector2(166, 718), Vector2(200, 22), 13, UITheme.MUTED)
	btn_next = _button("Later", Rect2(376, 708, 140, 42), func(): turn(1))
	btn_close = _button("Close", Rect2(1062, 706, 202, 46), close)
	UITheme.primary(btn_close)


func _label(parent: Control, pos: Vector2, sz: Vector2, font_size: int, color: Color = UITheme.CREAM) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = sz
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(text: String, at: Rect2, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = at.position
	b.size = at.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(handler)
	add_child(b)
	return b


func shown() -> Array:
	return g.hall.ships + [g.hall.entry(g)]


func open() -> void:
	wall = (shown().size() - 1) / PER_WALL      # the newest
	visible = true
	refresh()


func close() -> void:
	visible = false


func turn(by: int) -> void:
	wall = clampi(wall + by, 0, (shown().size() - 1) / PER_WALL)
	refresh()


func refresh() -> void:
	for f in frames:
		remove_child(f)
		f.queue_free()
	frames = []
	var all: Array = shown()
	var walls: int = (all.size() - 1) / PER_WALL + 1
	var n: int = g.hall.ships.size()
	lbl_sub.text = "Nobody has retired yet. The hooks are up and the polish is drying." if n == 0 else ("One ship, yours and not for sale, with the wall to herself. Please do not lean on the frame." if n == 1 else "%d ships, all of them yours, none of them for sale. Please do not lean on the frames." % n)
	btn_prev.visible = walls > 1
	btn_next.visible = walls > 1
	lbl_wall.visible = walls > 1
	btn_prev.disabled = wall == 0
	btn_next.disabled = wall == walls - 1
	lbl_wall.text = "Wall %d of %d" % [wall + 1, walls]
	for k in PER_WALL:
		var i: int = wall * PER_WALL + k
		var p := Panel.new()
		p.position = Vector2(41.0 + (k % 3) * (FRAME.x + 17.0), 74.0 + (k / 3) * (FRAME.y + 16.0))
		p.size = FRAME
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", UITheme.row("" if i < all.size() else "dim"))
		add_child(p)
		frames.append(p)
		if i >= all.size():
			var bare := _label(p, Vector2(12, 134), Vector2(FRAME.x - 24.0, 22), 13, UITheme.FAINT)
			bare.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bare.text = "A hook, and nothing on it"
			continue
		var s: Dictionary = all[i]
		var afloat: bool = i == all.size() - 1
		CommandPanel.portrait(p, str(s["hull"]), Rect2(12, 12, FRAME.x - 24.0, 156), true)
		_label(p, Vector2(14, 174), Vector2(FRAME.x - 28.0, 26), 18, UITheme.BRASS).text = Hulls.title(str(s["hull"]))
		var tag := _label(p, Vector2(FRAME.x - 174.0, 178), Vector2(160, 20), 12, UITheme.TEAL_LT if afloat else UITheme.FAINT)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.text = "Still afloat" if afloat else ("Copy no. %d in the Log" % (int(s["copy"]) - SaveGame.KEPT + 1) if int(s["copy"]) >= SaveGame.KEPT and SaveGame.exists(int(s["copy"])) else "Retired")
		_label(p, Vector2(14, 202), Vector2(FRAME.x - 28.0, 20), 12, UITheme.MUTED).text = str(Hulls.find(str(s["hull"]))["kind"])
		var cruises: int = int(s["cruises"])
		_label(p, Vector2(14, 224), Vector2(FRAME.x - 28.0, 22), 14).text = "Best rating %d.  %d cruise%s.  %d seats." % [roundi(float(s["rating"])), cruises, "" if cruises == 1 else "s", int(s["seats"])] if cruises > 0 else "Not sailed yet. She is thinking about it."
		var plate := Plate.new()
		plate.stars = int(s["stars"])
		plate.pennants = s["pennants"]
		plate.position = Vector2(12, 254)
		plate.size = Vector2(FRAME.x - 24.0, 34)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(plate)


func _gui_input(_e: InputEvent) -> void:
	accept_event()


# ---------------------------------------------------------------- the Ship's Log
class Shelf extends Control:
	# The copies written at each handover, one at a time, newest first; and the way into the Hall. Not there at all until
	# there is a copy or a retired ship.
	const Theming = preload("res://scripts/ui_theme.gd")
	const Saves = preload("res://scripts/savegame.gd")
	const Table = preload("res://scripts/hulls.gd")
	const TALL := 104.0
	var g
	var base := 0.0            # how tall the log is without it
	var at := 0
	var slots: Array = []
	var sure := false
	var lbl: Label
	var note: Label
	var btn_older: Button
	var btn_load: Button
	var btn_hall: Button

	func build(game, panel: Panel) -> void:
		g = game
		base = panel.size.y
		position = Vector2(0, base)
		size = Vector2(panel.size.x, TALL)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(self)
		var rule := ColorRect.new()
		rule.position = Vector2(20, 0)
		rule.size = Vector2(size.x - 40.0, 1)
		rule.color = Color(1, 1, 1, 0.15)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rule)
		lbl = Label.new()
		lbl.position = Vector2(20, 20)
		lbl.size = Vector2(460, 22)
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 13)
		add_child(lbl)
		note = Label.new()
		note.position = Vector2(20, 54)
		note.size = Vector2(880, 40)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 12)
		add_child(note)
		btn_older = _press("Next copy", Rect2(490, 14, 110, 32), _on_older)
		btn_load = _press("Load", Rect2(610, 14, 130, 32), _on_load)
		btn_hall = _press("Hall of Ships", Rect2(760, 14, 140, 32), func(): g.hall.panel.open())

	func _press(text: String, r: Rect2, handler: Callable) -> Button:
		var b := Button.new()
		b.text = text
		b.position = r.position
		b.size = r.size
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(handler)
		add_child(b)
		return b

	func refresh() -> void:
		slots = Saves.kept()
		slots.reverse()
		sure = false
		visible = not slots.is_empty() or not g.hall.ships.is_empty()
		(get_parent() as Control).size.y = base + (TALL if visible else 0.0)
		show_one()

	func show_one() -> void:
		at = clampi(at, 0, maxi(0, slots.size() - 1))
		btn_older.visible = slots.size() > 1
		btn_load.visible = not slots.is_empty()
		btn_hall.disabled = g.hall.ships.is_empty()
		btn_load.text = "Sure? Load her" if sure else "Load"
		if slots.is_empty():
			lbl.text = "The copies of your retired ships are not in the log. Somebody has tidied up."
			note.text = ""
			return
		var d: Dictionary = Saves.read(slots[at])
		btn_load.disabled = d.is_empty() or (g.phase != g.PH_PORT and not g.game_over)
		var no: int = slots[at] - Saves.KEPT + 1      # the number on her frame in the Hall, and on the file
		lbl.text = "Copy %d, %s: %s" % [no, Table.title(Table.known(d.get("hull"))), Saves.summary(slots[at])] if not d.is_empty() else "Copy %d: unreadable (damaged, or from a newer version)" % no
		note.text = "This leaves the ship you are on now. Save her in a slot first: the autosave follows whichever ship you sail next." if sure else "%s written the moment before a handover, and never written over. Loading one puts you back on her, till and all." % ("The only copy," if slots.size() == 1 else "One of %d copies, each" % slots.size())
		if d.is_empty():
			note.text = "Nobody can read this one. If she is in the Hall, she stays there. Only the way back to her is lost."
		note.add_theme_color_override("font_color", Theming.CORAL_LT if sure else Theming.MUTED)

	func _on_older() -> void:
		at = (at + 1) % slots.size()
		sure = false
		show_one()

	func _on_load() -> void:
		if not sure:
			sure = true
			show_one()
			return
		sure = false
		if g.load_game(slots[at]):
			g.menu_bg.visible = false
		else:
			show_one()
