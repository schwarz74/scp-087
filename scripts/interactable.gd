class_name Interactable
extends StaticBody3D

signal interacted(interactable: Interactable)

@export var interact_id: String = ""
@export var prompt_text: String = "[E] Inspect"
@export var inspect_title: String = ""
@export_multiline var inspect_body: String = ""
@export var one_shot: bool = false

var has_been_used: bool = false


func get_prompt() -> String:
	if one_shot and has_been_used:
		return ""
	return prompt_text


func trigger_interact() -> void:
	if one_shot and has_been_used:
		return
	has_been_used = true
	interacted.emit(self)
