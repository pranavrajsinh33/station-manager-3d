extends Control

var train: TrainController
var station_code: String

func _init() -> void:
	custom_minimum_size = Vector2(0, 38)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func update_route(service: TrainController, code: String) -> void:
	train = service
	station_code = code
	queue_redraw()

func _draw() -> void:
	var mono := TSWTheme.mono_bold()
	# Recessed dark telemetry strip.
	draw_rect(Rect2(Vector2.ZERO, size), Color("090c10e6"))
	draw_rect(Rect2(Vector2.ZERO, size), TSWTheme.BORDER, false, 1.0)

	var left := 28.0
	var mid := size.x * 0.5
	var right := size.x - left
	var y := 13.0
	var position_ratio := 0.0
	var lane := station_code
	var outer_text := "OUTER"
	var exit_text := "EXIT"
	var color := TSWTheme.AMBER
	if train:
		if train.approach_lane:
			outer_text = TrainController.outer_label(train.approach_lane, true).to_upper()
		if train.exit_lane:
			exit_text = TrainController.exit_label(train.exit_lane).to_upper()
		if train.platform:
			lane += " P%d" % train.platform
		elif train.required:
			lane = "NON-STOP" if train.auto_pass() else "VIA P%d" % train.required
		match train.state:
			TrainController.State.APPROACH:
				position_ratio = 0.5 * clampf(1.0-train.route_distance(train.timer)/minf(-1.0,train.start_distance),0.0,1.0)
			TrainController.State.THROUGH:
				var distance := train.route_distance(train.timer)
				var span := -train.start_distance if distance<0.0 else TrainController.EXIT_CLEAR_Z
				position_ratio = clampf(0.5+0.5*distance/maxf(span,1.0),0.0,1.0)
			TrainController.State.DEPART:
				position_ratio = 0.5 + 0.5 * minf(1.0, train.travel_z(train.timer) / TrainController.EXIT_CLEAR_Z)
			TrainController.State.OUTER:
				position_ratio = 0.0
			TrainController.State.HELD:
				position_ratio = 0.0
				outer_text = "HELD"
			_:
				position_ratio = 0.5
		if train.is_delayed() or train.blocked:
			color = TSWTheme.RED
		elif train.green or train.entry_green:
			color = TSWTheme.GREEN
		elif train.state == TrainController.State.HELD:
			color = TSWTheme.TEXT_MUTED

	var cursor := lerpf(left, right, position_ratio)
	# Track rail bed and active progress segment.
	draw_line(Vector2(left, y), Vector2(right, y), Color("2b3644"), 3.0)
	if position_ratio > 0.0:
		draw_line(Vector2(left, y), Vector2(cursor, y), color, 3.0)
	# Station ticks.
	for x in [left, mid, right]:
		draw_rect(Rect2(Vector2(x - 3.5, y - 3.5), Vector2(7.0, 7.0)), TSWTheme.BORDER_BRIGHT)
		draw_rect(Rect2(Vector2(x - 1.5, y - 1.5), Vector2(3.0, 3.0)), TSWTheme.INK)
	# Entry & Exit aspect lamps with subtle halo.
	if train and train.platform:
		var ec := TSWTheme.GREEN if train.entry_aspect() else TSWTheme.RED
		var xc := TSWTheme.GREEN if train.green else TSWTheme.RED
		draw_circle(Vector2(left + 18.0, y), 6.0, Color(ec.r, ec.g, ec.b, 0.22))
		draw_circle(Vector2(left + 18.0, y), 3.2, ec)
		draw_circle(Vector2(right - 18.0, y), 6.0, Color(xc.r, xc.g, xc.b, 0.22))
		draw_circle(Vector2(right - 18.0, y), 3.2, xc)

	var labels: Array[String] = [outer_text, lane, exit_text]
	for i in 3:
		var width := minf(92.0, size.x / 3.0)
		var x := lerpf(0.0, size.x - width, i * 0.5)
		draw_string(mono, Vector2(x, 32.5), labels[i], HORIZONTAL_ALIGNMENT_CENTER, width, 9, TSWTheme.TEXT_MUTED)

	if train and train.state in [TrainController.State.UNLOAD, TrainController.State.BOARD]:
		var center := Vector2(mid, y)
		draw_circle(center, 10.5, Color("0a0d11"))
		draw_arc(center, 9.5, 0.0, TAU, 36, Color("2b3644"), 2.2, true)
		var amount := train.progress_ratio()
		draw_arc(center, 9.5, -PI / 2.0, -PI / 2.0 + TAU * amount, 36, TSWTheme.AMBER, 2.2, true)
		var seconds := ceili(maxf(0.0, float(train.spec.dwell) - train.dwell))
		draw_string(mono, Vector2(mid - 11.0, y + 3.5), str(seconds), HORIZONTAL_ALIGNMENT_CENTER, 22.0, 10, TSWTheme.TEXT)
	elif train:
		# Sharp TSW-style train consist marker.
		draw_rect(Rect2(cursor - 9.0, y - 5.5, 18.0, 11.0), color)
		draw_rect(Rect2(cursor - 6.0, y - 3.0, 12.0, 3.0), TSWTheme.INK)
