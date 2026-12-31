extends Button

var station_name: String
var code: String
var subtitle := "8 LINES  •  TRACK BOARD"
var fault_count := 0

func _init() -> void:
	flat = true
	custom_minimum_size = Vector2(236, 44)
	tooltip_text = "View all eight lines"
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func set_status(occupied: int, total: int, faults := 0) -> void:
	var next_sub := "%d/%d OCC  •  %d FAULT" % [occupied, total, faults] if faults > 0 else "%d/%d OCC  •  TRACK BOARD" % [occupied, total]
	if next_sub != subtitle or fault_count != faults:
		subtitle = next_sub
		fault_count = faults
		queue_redraw()

func _draw() -> void:
	var hovered := is_hovered()
	var bg := Color("19212c") if hovered else Color("12171e")
	var accent := TSWTheme.RED if fault_count > 0 else TSWTheme.AMBER
	# Dark obsidian base with hairline border and crisp left signal bar.
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	draw_rect(Rect2(Vector2.ZERO, size), TSWTheme.BORDER_BRIGHT if hovered else TSWTheme.BORDER, false, 1.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(4.0, size.y)), accent)

	var mid_y := size.y * 0.5
	# Crisp TSW-style station code pill.
	var pill_rect := Rect2(Vector2(10.0, mid_y - 12.0), Vector2(40.0, 24.0))
	draw_rect(pill_rect, accent)
	var mono := TSWTheme.mono_bold()
	var bold := TSWTheme.ui_bold()
	draw_string(mono, Vector2(pill_rect.position.x, mid_y + 4.5), code, HORIZONTAL_ALIGNMENT_CENTER, pill_rect.size.x, 12, TSWTheme.INK)

	# Station name & live line status.
	draw_string(bold, Vector2(58.0, mid_y - 2.0), station_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, size.x - 82.0, 14, TSWTheme.TEXT)
	draw_string(mono, Vector2(58.0, mid_y + 12.5), subtitle, HORIZONTAL_ALIGNMENT_LEFT, size.x - 82.0, 10, TSWTheme.RED if fault_count > 0 else TSWTheme.TEXT_MUTED)

	# Live chevron indicator on right edge.
	var cx := size.x - 14.0
	var chev_col := TSWTheme.CYAN_SOFT if hovered else TSWTheme.TEXT_MUTED
	draw_polyline(PackedVector2Array([Vector2(cx - 4.0, mid_y - 3.0), Vector2(cx, mid_y + 2.0), Vector2(cx + 4.0, mid_y - 3.0)]), chev_col, 1.8, true)
