extends Node3D

const S := TrainController.State
const GOLD := Color("ffbf41")
const MINT := Color("55ffb4")
const RED := Color("ff684d")
var service: Array[Label3D] = []
var status: Array[Label3D] = []
var number: int

func setup(lane: int) -> void:
	number = lane
	position = Vector3(RailLayout.x(lane,9.1),4.35,0)
	for face in [-1,1]:
		service.append(_row(face,0.27,51))
		status.append(_row(face,-0.25,42))

func _row(face: int, y: float, pixels: int) -> Label3D:
	var label := Label3D.new()
	label.position = Vector3(0,y,face*0.19)
	label.rotation.y = PI if face<0 else 0.0
	label.font_size = pixels
	label.pixel_size = 0.0074
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.visibility_range_end = 80
	label.visibility_range_end_margin = 6
	add_child(label)
	return label

func show_train(t: TrainController, closure := "") -> void:
	var heading := "PF %02d   AHMEDABAD" % number
	var message := "LINE CLEAR"
	var tint := GOLD
	if not closure.is_empty():
		message = "CLOSED • " + closure.to_upper()
		tint = RED
	elif t:
		heading = "%02d  %s   %s" % [number,t.service_no(),t.destination.to_upper()]
		if t.held_for_pass and t.state==S.READY:
			message = "HELD FOR PASSING TRAIN"
		elif t.loop_stop:
			message = "FREIGHT   •   STAND BACK"
			tint = RED
		elif t.required:
			message = "NON-STOP   •   STAND BACK"
			tint = RED
		else:
			match t.state:
				S.OUTER,S.HELD:
					message = TrainController.outer_label(t.approach_lane).to_upper()
				S.APPROACH:
					message = "ARRIVING   •   STAND BACK"
				S.UNLOAD:
					message = "ALLOW PASSENGERS TO EXIT"
				S.BOARD:
					message = "BOARDING   •   %02d s" % ceili(maxf(0,float(t.spec.dwell)-t.dwell))
					tint = MINT
				S.READY:
					message = "AWAITING EXIT SIGNAL" if t.exit_blocker.is_empty() else "EXIT HELD"
				S.PA:
					message = "DOORS CLOSING"
					tint = RED
				S.DEPART:
					message = "DEPARTING"
					tint = MINT
	if service[0].text != heading:
		var font := ThemeDB.fallback_font
		var metres := font.get_string_size(heading,HORIZONTAL_ALIGNMENT_LEFT,-1,51).x*0.0074
		for label in service:
			label.text = heading
			label.scale.x = minf(1.0,5.55/maxf(metres,0.1))
	if status[0].text != message:
		for label in status:
			label.text = message
			label.modulate = tint
