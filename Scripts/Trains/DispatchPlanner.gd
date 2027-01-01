extends RefCounted

const S := TrainController.State
const MODES := ["CLASSIC", "MANUAL", "ASSISTED"]
var mode := "CLASSIC"
var plans := {}
var assisted := {}
var waits := {}

func snapshot() -> Dictionary:
	return {"mode":mode, "plans":plans.duplicate(true), "assisted":assisted.duplicate(), "waits":waits.duplicate(true)}

func restore(saved: Dictionary) -> void:
	mode = String(saved.get("mode", "CLASSIC"))
	plans = saved.get("plans", {})
	assisted = saved.get("assisted", {})
	waits = saved.get("waits", {})

func forget(id: String) -> void:
	plans.erase(id)
	assisted.erase(id)
	waits.erase(id)

func target(id: String, fallback := 0) -> int:
	return int(plans[id].platform) if plans.has(id) else fallback

func order(rail, id: String, platform: int, line: int) -> void:
	if platform == 0:
		plans.erase(id)
	elif line in [1,3,5,7]:
		for item in rail.get_upcoming(0):
			if item.id == id and rail.fits(item.kind, item.length_m, item.required != 0, platform):
				plans[id] = {"platform":platform, "line":line, "mode":mode}
				break
	rail._refresh()

func reserve(t: TrainController, platform: int, policy: String, manual: bool, line := 0) -> void:
	plans.erase(t.id)
	assisted.erase(t.id)
	if policy == "ASSISTED":
		assisted[t.id] = true
	t.manual_signals = t.required != 0 and t.kind != "goods" and (policy == "MANUAL" or (policy == "CLASSIC" and manual))
	t.reserve(platform)
	if line in [1,3,5,7]:
		t.exit_lane = line
		t.prepare_path()

func apply_orders(rail) -> void:
	for t in rail.get_outer_queue():
		if not plans.has(t.id):
			continue
		if rail.incidents.service == t.id and rail.incidents.kind == "medical":
			plans.erase(t.id)
			continue
		var plan: Dictionary = plans[t.id]
		if rail.available(t, int(plan.platform)):
			reserve(t, int(plan.platform), plan.mode, false, int(plan.line))
			rail.notice.emit("%s • Planned P%d • %s" % [t.id,t.platform,plan.mode])

# Compare estimated occupancy intervals. Only the interlocking can grant authority.
func forecast(rail, item: Dictionary, platform: int, line: int, calls: Array) -> String:
	var closure: String = rail.incidents.closed_reason(platform)
	if closure != "":
		return closure
	var tenant: TrainController = rail.occupant(platform)
	if tenant:
		return "P%d now occupied by %s" % [platform, tenant.id]
	if rail.incidents.exit_obstructed(item.direction,line):
		return "Exit %d obstructed" % line
	var start := float(item.eta)
	var finish := start + _duration(rail,item)
	for other in calls:
		if other.id == item.id or not plans.has(other.id):
			continue
		var end := float(other.eta) + _duration(rail,other)
		if other.eta >= finish or end <= start:
			continue
		if target(other.id) == platform:
			return "P%d overlap with %s" % [platform,other.id]
		if other.direction == item.direction and int(plans[other.id].line) == line and absf(end-finish) < 14.0:
			return "Exit %d overlap with %s" % [line,other.id]
	return ""

func _duration(rail, item: Dictionary) -> float:
	var dwell := 0.0 if item.required else float(rail.data.fleet[item.kind].dwell)
	if rail.game.progression.active == "festival" and not item.required and item.kind != "goods":
		dwell += 4.0
	return dwell + (24.0 if item.required else 42.0) / (0.75 if rail.incidents.kind == "rain" else 1.0)

# A connection needs passengers off the feeder. A pass needs the rear clear.
func options(rail, train: TrainController) -> Array:
	var result := []
	for t in rail.active:
		if t == train or t.scored or t.held_for_pass or t.state not in [S.OUTER,S.APPROACH,S.UNLOAD]:
			continue
		_candidate(result,train,t.id,t.direction,t.priority,t.required,t.kind)
	for item in rail.get_upcoming(3):
		_candidate(result,train,item.id,item.direction,item.priority,item.required,item.kind)
	return result

func _candidate(result: Array, t: TrainController, id: String, direction: int, priority: int, required: int, kind: String) -> void:
	if direction == t.direction and priority < t.priority:
		result.append({"id":id,"action":"Pass"})
	elif not required and kind != "goods" and t.kind != "goods":
		result.append({"id":id,"action":"Connect"})

func wait_for(rail, t: TrainController, choice: Dictionary) -> void:
	if not rail.can_hold(t) or t.required or t.held_for_pass or choice not in options(rail,t):
		return
	waits[t.id] = {"id":choice.id,"action":choice.action,"until":rail.elapsed + 120.0}
	t.held_for_pass = true
	rail._refresh()

func update_waits(rail) -> void:
	for id in waits.keys():
		var t: TrainController = rail.get_train(id)
		if not t or not t.held_for_pass:
			waits.erase(id)
			continue
		var rule: Dictionary = waits[id]
		var other: TrainController = rail.get_train(rule.id)
		var done := false
		if other:
			done = other.pass_recorded if rule.action == "Pass" else other.state in [S.BOARD,S.READY,S.PA,S.DEPART]
		var expired: bool = rail.elapsed >= float(rule.until)
		if done or expired:
			t.held_for_pass = false
			waits.erase(id)
			rail.notice.emit("%s • %s %s • Hold released" % [id,"Timeout waiting for" if expired else rule.action,rule.id])
