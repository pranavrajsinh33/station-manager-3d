class_name RatingManager
extends RefCounted

signal changed(stars: float, satisfaction: float)
var weights := {"punctuality": 30, "queue": 25, "cleanliness": 20, "comfort": 15, "safety": 10}
var scores := {}
var stars := 3.0
var satisfaction := 75.0
var complaints := 0
var has_feedback := false

func _init() -> void:
	for key in weights:
		scores[key] = satisfaction

func update_metric(key: String, score: float) -> void:
	if not weights.has(key):
		return
	scores[key] = clampf(score, 0, 100)
	var total := 0.0
	var weight := 0.0
	for metric in weights:
		total += scores[metric] * weights[metric]
		weight += weights[metric]
	satisfaction = total / maxf(1, weight)
	has_feedback = true
	changed.emit(stars, satisfaction)

func settle() -> float:
	var before := stars
	var gain := (satisfaction - 70) / 150.0 if has_feedback else 0.0
	stars = clampf(stars + clampf(gain - complaints * 0.01, -0.4, 0.2), 1, 5)
	complaints = 0
	has_feedback = false
	changed.emit(stars, satisfaction)
	return stars - before
