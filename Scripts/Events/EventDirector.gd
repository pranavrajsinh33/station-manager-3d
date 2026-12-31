class_name EventDirector
extends RefCounted

const ROLES := {"Coffee spill":"Cleaner","Litter":"Cleaner","Gate jam":"Technician","Signal fault":"Technician","Stalled door":"Technician","Escalator jam":"Technician","Unattended bag":"Security","Fare evader":"Security"}
var ops
var issues: Array = []
var serial := 0
var weather := "Clear"
var weather_left := 0.0
var surge := 0.0
var power := 0.0
var cooldown := 50.0
var rng := RandomNumberGenerator.new()

func has(kind: String, lane := 0) -> bool:
	for issue in issues:
		if issue.kind == kind and (not lane or issue.lane == lane):
			return true
	return false

func find_issue(id: int) -> Dictionary:
	for issue in issues:
		if issue.id == id:
			return issue
	return {}

func issue_on(lane: int) -> Dictionary:
	for issue in issues:
		if int(issue.lane) == lane:
			return issue
	return {}

func spot(issue: Dictionary) -> Vector3:
	return Vector3(RailLayout.x(int(issue.lane),11.1 if issue.kind=="Gate jam" else 7.4),1.41,issue.z)

func create(kind: String, lane: int) -> void:
	if has(kind,lane) or issues.size()>=5:
		return
	serial += 1
	var issue := {"id":serial,"kind":kind,"lane":lane,"role":ROLES[kind],"assigned":false,"age":0.0,"z":rng.randf_range(-18,18)}
	if kind=="Gate jam":
		issue.z = 0
	issues.append(issue)
	ops.alert("%s on P%d • Send %s" % [kind,lane,issue.role])
	ops.game.audio.cue("alert",spot(issue))
	ops.markers()

func resolve(id: int) -> void:
	var issue := find_issue(id)
	if issue.is_empty():
		return
	issues.erase(issue)
	if issue.role=="Cleaner":
		ops.cleanliness = minf(100,ops.cleanliness+26)
	if issue.role=="Technician":
		ops.health = minf(100,ops.health+20)
	ops.alert("%s resolved • P%d" % [issue.kind,issue.lane])
	ops.xp += 5
	ops.markers()

func step(dt: float) -> void:
	surge = maxf(0,surge-dt)
	power = maxf(0,power-dt)
	weather_left = maxf(0,weather_left-dt)
	if weather_left<=0 and weather!="Clear":
		weather = "Clear"
		ops.alert("Weather cleared")
	for i in range(issues.size()-1,-1,-1):
		var issue: Dictionary = issues[i]
		issue.age += dt
		if issue.age>70 and not issue.assigned:
			ops.game.economy.post(&"fines",160)
			ops.game.rating.complaints += 2
			ops.alert("Outside crew • Rs 160")
			resolve(issue.id)
			ops.xp -= 5
	cooldown -= dt
	if cooldown>0:
		return
	var active_load: int = ops.game.rail.active.size()
	cooldown = maxf(14.0,rng.randf_range(30.0,52.0)-ops.game.cycle.day*1.4*ops.difficulty-active_load*1.2)
	var lane := rng.randi_range(1,RailLayout.COUNT)
	var draw := rng.randi_range(0,13)
	if draw<2:
		weather = "Rain" if draw==0 else "Fog"
		weather_left = 40
		ops.alert(weather+" • Slower travel")
	elif draw==2:
		surge = 26
		ops.alert("Festival crowd • Open overflow gates")
	elif draw==3 and not ops.has_upgrade("generator"):
		power = 12
		ops.alert("Power interruption • 12 seconds")
	else:
		var kind: String = ROLES.keys()[rng.randi_range(0,ROLES.size()-1)]
		if ops.health<40:
			kind = "Gate jam"
		if ops.cleanliness<45:
			kind = "Litter"
		if kind=="Stalled door":
			var train: TrainController = ops.game.rail.occupant(lane)
			if not train or train.state not in [TrainController.State.BOARD,TrainController.State.UNLOAD]:
				kind = "Escalator jam"
		if kind=="Signal fault" and (ops.game.rail.occupant(lane) or not ops.game.rail.reserved_for(lane,15.0).is_empty()):
			kind = "Gate jam"
		create(kind,lane)
