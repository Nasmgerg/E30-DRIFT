extends VBoxContainer
## Settings controls (volume, engine sound, fullscreen, V-Sync, quality, FPS counter),
## shared by the main menu and the pause menu. Changes apply and save at once.

signal closed


func _ready() -> void:
	add_theme_constant_override(&"separation", 12)
	add_child(UiStyle.label("Settings", 32))

	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = Settings.master_volume
	vol.custom_minimum_size = Vector2(280, 24)
	vol.value_changed.connect(func(v): Settings.master_volume = v; _save())
	add_child(_row("Volume", vol))

	# only when a second sound pack is in this build
	var packs: Array[StringName] = []
	for pack: StringName in CarAudio.PACKS:
		if CarAudio.has_pack(pack):
			packs.append(pack)
	if packs.size() > 1:
		var snd := OptionButton.new()
		for pack in packs:
			snd.add_item(CarAudio.PACKS[pack]["label"])
		snd.selected = maxi(packs.find(Settings.sound_pack), 0)
		snd.item_selected.connect(func(i): Settings.sound_pack = packs[i]; _save())
		add_child(_row("Engine sound", snd))

	var fs := CheckBox.new()
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(on): Settings.fullscreen = on; _save())
	add_child(_row("Fullscreen", fs))

	var vs := CheckBox.new()
	vs.button_pressed = Settings.vsync
	vs.toggled.connect(func(on): Settings.vsync = on; _save())
	add_child(_row("V-Sync", vs))

	var q := OptionButton.new()
	for n in Settings.QUALITY_NAMES:
		q.add_item(n)
	q.selected = Settings.quality
	q.item_selected.connect(func(i): Settings.quality = i; _save())
	add_child(_row("Graphics", q))

	var fps := CheckBox.new()
	fps.button_pressed = Settings.show_fps
	fps.toggled.connect(func(on): Settings.show_fps = on; _save())
	add_child(_row("Show FPS", fps))

	add_child(UiStyle.button("Back", func(): closed.emit()))


func _row(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := UiStyle.label(text, 20)
	l.custom_minimum_size = Vector2(160, 0)
	row.add_child(l)
	row.add_child(control)
	return row


func _save() -> void:
	Settings.apply()
	Settings.save_settings()
