extends Control
# Stand-alone preview of the price-setting panel with sample state.
# Run:   godot --path . res://tests/prices_preview.tscn -- --stay   (stays open to click around)
# Shot:  godot --path . res://tests/prices_preview.tscn             (saves res://prices_shot.png and quits)
#        --out=NAME   save the screenshot as res://NAME.png instead

const Prices = preload("res://scripts/prices.gd")
const PricesPanel = preload("res://scripts/prices_panel.gd")

var panel: Control
var prices


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "prices_shot"
	for a in args:
		if a.begins_with("--out="):
			out = a.substr(6)
	prices = Prices.new()
	prices.set_level("fare", 3)
	prices.set_level("buffet", 1)
	prices.set_level("bar", 4)
	prices.set_level("shop", 2)
	prices.set_level("pool", 0)
	prices.set_level("theatre", 3)
	prices.set_level("casino", 4)
	var info := {
		"fare": {"base": 400.0, "have": true, "last_sales": 15200.0},
		"buffet": {"base": 12.0, "have": true, "last_sales": 1836.0, "last_balks": 0},
		"bar": {"base": 14.0, "have": true, "last_sales": 2247.5, "last_balks": 41},
		"shop": {"base": 25.0, "have": true, "last_sales": 975.0, "last_balks": 1},
		"pool": {"base": 0.0, "have": true},
		"theatre": {"base": 18.0, "have": true, "last_sales": 640.0, "last_balks": 12},
		"casino": {"base": 30.0, "have": false},
	}
	panel = PricesPanel.new()
	add_child(panel)
	panel.changed.connect(func() -> void:
		print("LEVELS  ", prices.levels))
	panel.closed.connect(func() -> void:
		print("CLOSED  ", prices.levels)
		get_tree().quit())
	panel.open(prices, info)
	if not args.has("--stay"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://%s.png" % out)
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()
