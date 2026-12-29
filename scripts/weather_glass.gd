extends Control
# Cruise Shipulator - the weather glass in the top bar. Shows the forecast in port and
# the sea state at sea (scripts/weather.gd), and opens the forecast when clicked.

const WeatherArt = preload("res://scripts/weather_art.gd")

var g
var shown := -1
var t := 0.0


func setup(game) -> void:
	g = game
	position = Vector2(828, 4)
	size = Vector2(32, 32)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _process(delta: float) -> void:
	if g == null:
		return
	visible = g.weather.on      # no weather, no glass: the test runs that leave it off look as they always did
	if not visible:
		return
	t += delta
	var state: int = g.weather.rough_now(g)
	if state != shown:
		shown = state
	tooltip_text = g.weather.glass_tip(g)
	queue_redraw()      # the needle trembles


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		g.sfx("click")
		g.menu.show_forecast = not g.menu.show_forecast
		if g.menu.show_forecast:      # the forecast takes the panel from whatever was selected, as its own button does
			g.tool = ""
			g.selected = null
			g.sel_pax = null
			g.sel_crew = null
		accept_event()


func _draw() -> void:
	WeatherArt.glass(self, size, maxi(0, shown), t)
