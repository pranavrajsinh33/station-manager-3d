extends RefCounted

# Times are seconds on the station clock. A single live incident owns its
# restriction. Train identifiers survive a save without retaining scene nodes.
const S := TrainController.State
const TYPES := ["signal", "maintenance", "crowd", "freight", "rain", "breakdown", "medical"]
const NAMES := {
	"signal":"Signal failure", "maintenance":"Track maintenance", "crowd":"Overcrowding",
	"freight":"Freight obstruction", "rain":"Heavy rain", "breakdown":"Loco failure",
	"medical":"Medical stop"
}
const RESPONSES := {
	"signal":"Send technician", "crowd":"Send marshals", "freight":"Call shunter",
	"breakdown":"Send rescue loco", "medical":"Send medics"
}
const RESPONSE_TIME := {"signal":16.0, "crowd":14.0, "freight":20.0, "breakdown":22.0, "medical":10.0}

var kind := ""
var lane := 0
var second_lane := 0
var direction := 0
var service := ""
var remaining := 0.0
var responded := false
var next_at := 100.0
var pending := []
var wait_until := 0.0

func snapshot() -> Dictionary:
	return {"second_lane":second_lane,"kind":kind, "lane":lane, "direction":direction, "service":service,
		"remaining":remaining, "responded":responded, "next_at":next_at, "wait_until":wait_until, "pending":pending.duplicate()}

func restore(saved: Dictionary, elapsed: float) -> void:
	kind = String(saved.get("kind", ""))
	second_lane = int(saved.get("second_lane",0))
	lane = int(saved.get("lane", 0))
	direction = int(saved.get("direction", 0))
	service = String(saved.get("service", ""))
	remaining = float(saved.get("remaining", 0.0))
	responded = bool(saved.get("responded", false))
	next_at = float(saved.get("next_at", elapsed + 100.0))
	wait_until = float(saved.get("wait_until", 0.0))
	pending = saved.get("pending", []).duplicate()

func closed_reason(platform: int) -> String:
	if platform > 0 and platform in [lane,second_lane] and kind in ["maintenance", "signal", "crowd"]:
		return String(NAMES[kind])
	return ""

func exit_obstructed(travel_direction: int, line: int) -> bool:
	return kind == "freight" and direction == travel_direction and lane == line

func blocker(t: TrainController, outbound: bool, line: int) -> String:
	if outbound and exit_obstructed(t.direction, line):
		return "freight obstruction"
	if outbound and service == t.id and kind in ["breakdown", "medical"]:
		return String(NAMES[kind])
	return closed_reason(t.platform)

func closed_count() -> int:
	if second_lane:
		return 2
	return 1 if closed_reason(lane) != "" else 0

func free_lines(rail) -> Array[int]:
	var options: Array[int] = []
	for id in rail.tracks:
		if rail.occupant(int(id)) == null:
			options.append(int(id))
	return options

func challenge_event(rail, key: String) -> void:
	# Use empty platforms only. Never revoke a live movement authority.
	if key == "signal":
		var options := free_lines(rail)
		options.shuffle()
		lane = options[0]
		second_lane = options[1]
		kind = "signal"
		remaining = 75.0
	else:
		kind = "rain"
		remaining = 150.0
		rail.game.apply_weather()
	responded = false
	wait_until = 0.0
	rail.game.audio.cue_conflict()
	rail.notice.emit(summary())

func location() -> String:
	if second_lane:
		return "P%d + P%d" % [lane,second_lane]
	if kind == "freight":
		return "%s exit %d" % ["South" if direction == 1 else "North", lane]
	if not service.is_empty():
		return service + (" • P%d" % lane if lane else "")
	return "P%d" % lane if lane else "All lines"

func can_respond() -> bool:
	return not responded and RESPONSES.has(kind)

func summary() -> String:
	if kind.is_empty():
		return ""
	var timer := "%ds" % ceili(remaining) if remaining > 0.0 else "Stop required"
	var action := "Choose another platform"
	if kind == "rain":
		action = "Speed reduced 25%"
	elif kind == "freight":
		action = "Change exit"
	elif kind == "medical" or kind == "breakdown":
		action = "Exit held"
	if can_respond():
		action = String(RESPONSES[kind]) + " ›"
	elif responded:
		action = "Team dispatched"
	return "%s • %s • %s • %s" % [NAMES[kind], location(), timer, action]

func respond(rail) -> void:
	if not can_respond():
		return
	responded = true
	if remaining > 0.0:
		remaining = minf(remaining, float(RESPONSE_TIME[kind]))
	rail.notice.emit("%s • %s • Response dispatched" % [NAMES[kind], location()])
	rail._refresh()

func _begin(rail, event: String) -> bool:
	match event:
		"maintenance", "signal", "crowd":
			# Maintenance is planned only on an empty platform. A new
			# fault or crowd can invalidate a provisional route on red.
			if event != "maintenance":
				for waiting in rail.active:
					if waiting.platform and waiting.can_route() and not waiting.held_for_pass and not waiting.loop_stop:
						lane = waiting.platform
						rail.cancel_route(waiting)
						rail.notice.emit("%s • P%d unavailable • Reroute from the outer signal" % [waiting.id, lane])
						remaining = 48.0
						break
			var options: Array[int] = []
			for id in rail.tracks:
				if int(id) <= 6 and rail.occupant(int(id)) == null:
					options.append(int(id))
			if lane == 0:
				if options.size() < 2:
					return false
				lane = options.pick_random()
			remaining = 68.0 if event == "maintenance" else 48.0
		"freight":
			var exits := [1, 3, 5, 7, -1, -3, -5, -7]
			for t in rail.active:
				if t.green:
					exits.erase(t.direction * t.exit_lane)
			if exits.is_empty():
				return false
			var selected := int(exits.pick_random())
			direction = signi(selected)
			lane = absi(selected)
			remaining = 55.0
		"breakdown":
			for t in rail.active:
				if t.spec.has("engine") and t.state in [S.UNLOAD, S.BOARD, S.READY] and not t.green:
					service = t.id
					lane = t.platform
					break
			if service.is_empty():
				return false
			remaining = 65.0
		"medical":
			for t in rail.active:
				if t.required and t.kind != "goods" and t.can_route() and not t.platform:
					# The passenger train now needs a full-length berth and
					# normal manual clearance, even on the automatic desk.
					t.required = 0
					t.due += t.approach_seconds() + float(t.spec.dwell)
					service = t.id
					break
			if service.is_empty():
				return false
			remaining = -1.0 # Treatment starts at the platform.
		"rain":
			remaining = 75.0
		_:
			return false
	kind = event
	if kind == "rain":
		rail.game.apply_weather()
	rail.game.audio.cue_conflict()
	rail.notice.emit(summary())
	return true

func _finish(rail) -> void:
	var was_raining := kind == "rain"
	var text := "%s • %s • Cleared" % [NAMES[kind], location()]
	kind = ""
	lane = 0
	second_lane = 0
	direction = 0
	service = ""
	responded = false
	remaining = 0.0
	next_at = rail.elapsed + randf_range(135.0, 225.0)
	if was_raining:
		rail.game.apply_weather()
	rail.notice.emit(text)

func advance(rail, dt: float) -> bool:
	if kind.is_empty():
		if rail.elapsed < next_at:
			return false
		if pending.is_empty():
			pending = TYPES.duplicate()
			pending.shuffle()
		for event in pending:
			if _begin(rail, event):
				wait_until = 0.0
				pending.erase(event)
				return true
			# A through passenger may spend only a moment at the outer
			# signal. Watch for its arrival before choosing a fallback.
			if event == pending.front() and event in ["medical", "breakdown"]:
				if wait_until == 0.0:
					wait_until = rail.elapsed + 80.0
				if rail.elapsed < wait_until:
					return false
		# Special cases need a suitable train. Give them first choice on
		# future arrivals while allowing other events to continue.
		next_at = rail.elapsed + 1.0
		if pending.size() <= 2:
			var more := TYPES.duplicate()
			more.shuffle()
			for candidate in more:
				if not pending.has(candidate):
					pending.append(candidate)
		return false
	if kind == "medical" and remaining < 0.0:
		var patient: TrainController = rail.get_train(service)
		if patient == null:
			_finish(rail)
			return true
		lane = patient.platform
		if patient.state in [S.UNLOAD, S.BOARD, S.READY]:
			remaining = float(RESPONSE_TIME.medical) if responded else 38.0
			rail.notice.emit(summary())
			return true
		return false
	remaining -= dt
	if remaining <= 0.0:
		_finish(rail)
		return true
	return false
