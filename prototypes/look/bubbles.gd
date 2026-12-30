extends Node2D
# Icon bubbles over people, the same for both looks: drawn flat on top, placed by iso.to_view.

const INK := Color("211c33")
var d
var iso
var want := []      # [index of a person, icon]


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	for w in want:
		bubble(iso.to_view(d.people[w[0]]["pos"], 1.34), w[1])
	bubble(iso.to_view(Vector2(11.88, 1.36) * 30.0 - Vector2(30, 0), 0.95), "zed")


func bubble(tip: Vector2, icon: String) -> void:
	var r := Rect2(tip + Vector2(-20, -45), Vector2(40, 34))
	for pass_n in 2:
		var g: float = 2.5 if pass_n == 0 else 0.0
		var s := StyleBoxFlat.new()
		s.bg_color = INK if pass_n == 0 else Color.WHITE
		s.set_corner_radius_all(int(10 + g))
		s.anti_aliasing = true
		draw_colored_polygon(PackedVector2Array([tip + Vector2(-7 - g, -13), tip + Vector2(7 + g, -13), tip + Vector2(0, g)]), s.bg_color)
		draw_style_box(s, r.grow(g))
	var c: Vector2 = r.get_center()
	match icon:
		"food":
			draw_line(c + Vector2(-6, -9), c + Vector2(-6, 10), INK, 3.0, true)
			for x in [-10, -6, -2]:
				draw_line(c + Vector2(x, -10), c + Vector2(x, -3), INK, 2.0, true)
			draw_line(c + Vector2(-10, -3), c + Vector2(-2, -3), INK, 2.5, true)
			draw_line(c + Vector2(7, -10), c + Vector2(7, 10), INK, 3.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(7, -10), c + Vector2(11, -5), c + Vector2(11, 1), c + Vector2(7, 1)]), INK)
		"swim":
			for y in [-6, 1, 8]:
				var pts := PackedVector2Array()
				for i in 13:
					pts.append(c + Vector2(-12 + i * 2, y + sin(i * 1.05) * 2.2))
				draw_polyline(pts, Color("2a86c4"), 3.0, true)
		"zed":
			for q in [[Vector2(-10, 0), 8.0], [Vector2(2, -8), 10.0]]:
				var a: Vector2 = c + q[0]
				var s2: float = q[1]
				draw_polyline(PackedVector2Array([a, a + Vector2(s2, 0), a + Vector2(0, s2), a + Vector2(s2, s2)]), Color("4a56a8"), 3.0, true)
		"smile":
			draw_circle(c, 12.0, Color("5cb74f"), true, -1.0, true)
			draw_circle(c + Vector2(-4, -3), 1.8, INK)
			draw_circle(c + Vector2(4, -3), 1.8, INK)
			draw_arc(c + Vector2(0, 0), 6.5, 0.3, PI - 0.3, 12, INK, 2.2, true)
