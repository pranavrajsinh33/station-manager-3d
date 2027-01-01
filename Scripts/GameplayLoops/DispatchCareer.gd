extends RefCounted

# Cumulative progress belongs to the station save. A challenge is an optional
# overlay on the same service stream, with no second clock or train queue.
const TITLES := ["Trainee","Assistant Station Master","Station Master","Station Superintendent","Chief Station Superintendent","Divisional Controller"]
const LEVELS := [0,120,450,1200,2600,5000]
const BADGES := ["Trainee","Bronze","Silver","Gold","Platinum","Diamond"]
const CHALLENGES := {
	"clean":{"title":"Clear Run","goal":5,"xp":60,"level":1,"rule":"Dispatch five consecutive services on time. A late train restarts the count."},
	"vip":{"title":"VIP Movement","goal":3,"xp":110,"level":1,"rule":"Clear three priority 1 trains with at least five seconds to spare."},
	"monsoon":{"title":"Monsoon Chaos","goal":3,"xp":150,"level":1,"rule":"Start heavy rain. Dispatch three services on time in 150 seconds at reduced speed."},
	"festival":{"title":"Diwali Special","goal":8,"xp":180,"level":2,"rule":"Dispatch eight new passenger stops on time. Larger crowds add four seconds of boarding time."},
	"signal":{"title":"Signal Failure","goal":3,"xp":180,"level":2,"rule":"Two free platforms close. Send a technician before recovery and dispatch three trains on time within 150 seconds."},
	"freight":{"title":"Freight Night","goal":4,"xp":200,"level":2,"rule":"Dispatch four on-time goods trains during Night freight (00:00–05:00). Progress carries across nights."},
	"rush":{"title":"Morning Rush","goal":30,"xp":300,"level":3,"rule":"Handle 30 trains from 08:00–11:00 over one or more mornings. Delays over ten seconds restart the count."},
	"perfect":{"title":"Perfect Punctuality","goal":95,"xp":500,"level":3,"rule":"Maintain at least 95% on time over the next 24 game hours, with a minimum of 30 services."}
}

var xp := 0
var active := ""
var progress := 0
var attempts := 0
var deadline := 0.0
var first_uid := 0
var repaired := false
var medals := {}
var last_result := ""

func rank() -> int:
	var index := 0
	while index+1 < LEVELS.size() and xp >= int(LEVELS[index+1]):
		index += 1
	return index

func title() -> String:
	return TITLES[rank()]

func snapshot() -> Dictionary:
	return {"xp":xp,"active":active,"progress":progress,"attempts":attempts,"deadline":deadline,
		"first_uid":first_uid,"repaired":repaired,"medals":medals.duplicate(),"last_result":last_result}

func restore(saved: Dictionary, rail) -> void:
	xp = int(saved.get("xp",int(rail.total)*5+int(rail.punctual)*10+int(rail.overtakes)*5))
	active = String(saved.get("active",""))
	if not CHALLENGES.has(active):
		active = ""
	progress = int(saved.get("progress",0))
	attempts = int(saved.get("attempts",0))
	deadline = float(saved.get("deadline",0))
	first_uid = int(saved.get("first_uid",0))
	repaired = bool(saved.get("repaired",false))
	medals = saved.get("medals",{}).duplicate()
	last_result = String(saved.get("last_result",""))

func reward(key: String) -> int:
	var full := int(CHALLENGES[key].xp)
	return roundi(full*0.25) if medals.has(key) else full

func award(rail, amount: int) -> void:
	var before := rank()
	xp += amount
	if rank() > before:
		rail.notice.emit("Promotion • "+title()+" • "+str(xp)+" XP")
		rail.game.audio.cue("complete")

func blocked_reason(rail, key: String) -> String:
	if not CHALLENGES.has(key) or rail.game.training:
		return "Unavailable"
	if int(CHALLENGES[key].level) > rank()+1:
		return "Level %d" % CHALLENGES[key].level
	if not active.is_empty():
		return "In progress"
	if key in ["monsoon","signal"] and rail.incidents.kind != "":
		return "Incident active"
	if key == "signal" and rail.incidents.free_lines(rail).size() < 3:
		return "Need 3 free lines"
	return ""

func begin(rail, key: String) -> void:
	if not blocked_reason(rail,key).is_empty():
		return
	active = key
	progress = 0
	attempts = 0
	repaired = false
	first_uid = rail.uid_counter+1
	deadline = 0.0
	if key == "perfect":
		deadline = rail.elapsed+DayCycleManager.DURATION
	elif key in ["monsoon","signal"]:
		deadline = rail.elapsed+150.0
		rail.incidents.challenge_event(rail,key)
	rail.notice.emit("Challenge started • "+String(CHALLENGES[key].title))
	rail._refresh()

func cancel(rail) -> void:
	if active.is_empty():
		return
	last_result = String(CHALLENGES[active].title)+" • Stopped"
	active = ""
	deadline = 0.0
	rail.notice.emit(last_result)
	rail._refresh()

func _finish(rail, won: bool) -> void:
	var key := active
	active = ""
	deadline = 0.0
	var bonus := reward(key) if won else 0
	last_result = String(CHALLENGES[key].title)+(" • Completed +%d XP" % bonus if won else " • Target missed")
	rail.notice.emit(last_result)
	if won:
		medals[key] = int(medals.get(key,0))+1
		award(rail,bonus)
	rail.game.call_deferred("save")

func record(rail, t: TrainController, late: int, served: bool) -> void:
	var punctual := served and late == 0
	var last_gain := 5 if served else 0
	if punctual:
		last_gain += 10
		if t.priority == 1:
			last_gain += 5
		if t.arrival_variance > 0:
			last_gain += 5
	award(rail,last_gain)
	if active.is_empty():
		return
	var period: String = rail.game.cycle.period
	match active:
		"clean":
			progress = progress+1 if punctual else 0
		"rush":
			if period != "Morning rush":
				return
			progress = progress+1 if served and late <= 10 else 0
		"perfect":
			attempts += 1
			progress += int(punctual)
			return
		"vip":
			if punctual and t.priority == 1 and t.time_remaining() >= 5.0:
				progress += 1
		"freight":
			if punctual and t.kind == "goods" and period == "Night freight":
				progress += 1
		"festival":
			if punctual and t.uid >= first_uid and t.festival:
				progress += 1
		"signal","monsoon":
			if punctual:
				progress = mini(3,progress+1)
	if progress >= int(CHALLENGES[active].goal) and (active != "signal" or repaired):
		_finish(rail,true)

func advance(rail) -> void:
	if active.is_empty() or deadline <= 0.0:
		return
	if active == "signal":
		if rail.incidents.kind == "signal" and rail.incidents.responded:
			repaired = true
		if not repaired and rail.incidents.kind != "signal":
			_finish(rail,false)
			return
		if repaired and progress == 3:
			_finish(rail,true)
			return
	if rail.elapsed+0.00001 >= deadline:
		_finish(rail,active == "perfect" and attempts >= 30 and progress*100 >= attempts*95)

func counter() -> String:
	if active.is_empty():
		return ""
	if active == "perfect":
		return "%d%%" % floori(100.0*progress/maxi(1,attempts))
	return "%d/%d" % [progress,CHALLENGES[active].goal]

func compact(rail) -> String:
	if active.is_empty():
		return ""
	var text := "%s %s" % [CHALLENGES[active].title,counter()]
	if deadline > 0.0:
		var left := maxi(0,ceili(deadline-rail.elapsed))
		text += "  %02d:%02d" % [left/60,left%60]
	return text

func summary(rail) -> String:
	if active.is_empty():
		return last_result
	var value := "%s • %s" % [CHALLENGES[active].title,counter()]
	if active == "perfect":
		value += " • %d served" % attempts
	if deadline > 0:
		var left := maxi(0,ceili(deadline-rail.elapsed))
		value += " • %02d:%02d left" % [left/60,left%60]
	if active == "signal":
		value += " • Crew sent" if repaired else " • Send technician"
	if active == "rush" and rail.game.cycle.period != "Morning rush":
		value += " • Resumes at 08:00"
	if active == "freight" and rail.game.cycle.period != "Night freight":
		value += " • Resumes at midnight"
	return value
