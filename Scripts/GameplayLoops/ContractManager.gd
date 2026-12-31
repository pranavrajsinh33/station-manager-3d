class_name ContractManager
extends RefCounted

var offers: Array = JSON.parse_string(FileAccess.get_file_as_string("res://Data/contracts.json"))
var offer: Dictionary
var decision := 0
var served := 0
var punctual := 0

func begin(day: int) -> void:
	offer = offers[(day - 1) % offers.size()]
	decision = 0
	served = 0
	punctual = 0

func record(kind: String, completed: bool, on_time: bool) -> void:
	if kind == offer.kind:
		if completed:
			served += 1
		if on_time:
			punctual += 1

func settle(economy: EconomyManager, scheduled: int) -> String:
	if decision != 1:
		return "No contract"
	if served >= offer.minimum and punctual * 100 >= scheduled * offer.percent:
		economy.post(&"contracts", int(offer.reward))
		return "Contract paid +Rs %d" % offer.reward
	return "Contract missed"
