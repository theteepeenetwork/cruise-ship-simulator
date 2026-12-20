extends Control
# Stand-alone preview of the provisioning panel with sample state.
# Run:   godot --path . res://tests/provisions_preview.tscn
# Shot:  godot --path . res://tests/provisions_preview.tscn -- --shot   (saves res://provisions_shot.png and quits)
#        add --port=<port id> to shop somewhere else, --fancy / --slop to pick a food tier,
#        --auto to press "Auto-fill" before the screenshot, --empty to start with a bare hold.

const Provisions = preload("res://scripts/provisions.gd")
const ProvisionsPanel = preload("res://scripts/provisions_panel.gd")

var panel: Control
var prov
var money := 7000.0
var port_id := "longjohn_inlet"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--port="):
			port_id = a.substr(7)
	prov = Provisions.new(Provisions.DEFAULT_CAPACITY)
	if not args.has("--empty"):
		# Leftovers from an imaginary previous leg.
		prov.buy("food", "decent", 60, "port_sunburn")
		prov.buy("food", "slop", 15, "port_sunburn")
		prov.buy("drink", "", 90, "port_sunburn")
		prov.buy("gifts", "", 25, "port_sunburn")
	panel = ProvisionsPanel.new()
	add_child(panel)
	panel.purchase_requested.connect(_on_purchase)
	panel.closed.connect(func() -> void:
		print("CLOSED  ", prov.summary())
		get_tree().quit())
	panel.open(prov, money, port_id, 40, 3)
	if args.has("--fancy"):
		panel.set_food_tier("fancy")
	if args.has("--slop"):
		panel.set_food_tier("slop")
	if args.has("--auto"):
		panel.btn_auto.pressed.emit()
	if args.has("--shot"):
		await get_tree().create_timer(1.5).timeout
		var path := ProjectSettings.globalize_path("res://provisions_shot.png")
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT SAVED ", path)
		get_tree().quit()


# Stand-in for the game: pay for it if the money is there, then refresh the panel.
func _on_purchase(line: String, tier: String, units: int) -> void:
	var cost: float = prov.quote(line, tier, units, port_id)
	if cost > 0.0 and cost <= money:
		money -= prov.buy(line, tier, units, port_id)
		print("BOUGHT %d %s (%s) for $%.2f" % [units, line, tier, cost])
	panel.refresh(prov, money)
