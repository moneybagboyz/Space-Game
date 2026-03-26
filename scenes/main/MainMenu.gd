extends Control
## MainMenu — UI built entirely in code; no layout stored in .tscn.

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(300, 0)
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "VOID DOCTRINE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var designer_btn := Button.new()
	designer_btn.text = "[ SHIP DESIGNER ]"
	designer_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/ship_designer/ShipDesigner.tscn"))
	vbox.add_child(designer_btn)

	var fleet_btn := Button.new()
	fleet_btn.text = "[ FLEET BUILDER ]"
	fleet_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/fleet_builder/FleetBuilder.tscn"))
	vbox.add_child(fleet_btn)

	var quit_btn := Button.new()
	quit_btn.text = "[ QUIT ]"
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	vbox.add_child(quit_btn)
