## Tema locale di impostazioni, importazione e calibrazione.
extends RefCounted

const Style := preload("res://src/ui/widgets/library_controls.gd")
static var _theme: Theme
static var _revision: int = 0


static func install(screen: Control) -> void:
	if _theme == null or _revision != Palette.revision:
		_revision = Palette.revision
		_theme = UiTheme.get_theme().duplicate() as Theme
		_configure(_theme)
	screen.theme = _theme
	var sky := HubBackdrop.new()
	sky.home = false
	sky.modulate = Color(0.78,0.78,0.86)
	screen.add_child(sky)


static func _configure(t: Theme) -> void:
	t.set_font("font","HeaderLabel",Style.SERIF)
	t.set_font_size("font_size","HeaderLabel",32)
	t.set_color("font_color","HeaderLabel",Palette.IVORY)
	t.set_color("font_color","MutedLabel",Palette.MIST)
	t.set_color("font_color","SmallLabel",Palette.MIST)
	t.set_stylebox("panel","CardPanel",UiTheme.box(Color(Palette.NIGHT,0.72), Color(Palette.MIST,0.6),1,8,16,14))
	for kind in ["Button","ChipButton","AccentButton","OptionButton"]:
		var primary: bool = kind == "AccentButton"
		var chip: bool = kind == "ChipButton"
		for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
			var on: bool = state.contains("pressed")
			var fill := Color(Palette.OCEAN,0.65) if state != "normal" else Color(Palette.OCEAN,0.82)
			var border := Color(Palette.MIST,0.55)
			var ink := Palette.MOONLIGHT
			if primary:
				fill = Palette.LAVENDER if on else (Color.WHITE if state == "hover" else Palette.IVORY)
				ink = Palette.OCEAN
			if on and chip:
				ink = Palette.LAVENDER
				border = Palette.IVORY
				fill = Palette.tint("413867e0")
			if state == "disabled":
				fill = Color(Palette.NIGHT,0.3)
				ink = Color(Palette.MIST,0.6)
			var box := UiTheme.box(fill,border,1,5,10,6)
			if chip:
				box.set_border_width_all(1)
				if on:
					box.shadow_color = Color(Palette.IVORY, 0.33)
					box.shadow_size = 5
			if state == "focus":
				box = UiTheme.box(Color.TRANSPARENT, Palette.LAVENDER,2,5,10,6)
			t.set_stylebox(state,kind,box)
			t.set_color("font_color" if state == "normal" else "font_" + state + "_color",kind,ink)
	t.set_stylebox("fill","ProgressBar",UiTheme.box(Palette.LAVENDER,Palette.LAVENDER,0,3,0,0))
	t.set_stylebox("background","ProgressBar",UiTheme.box(Palette.OCEAN,Palette.OCEAN,0,3,0,0))


static func heading(text: String, fs: int = 30) -> Label:
	var label := Ui.label(text)
	label.add_theme_font_override("font",Style.SERIF)
	label.add_theme_font_size_override("font_size",fs)
	label.add_theme_color_override("font_color",Palette.IVORY)
	label.add_theme_color_override("font_shadow_color", Palette.tint("110f25"))
	label.add_theme_constant_override("shadow_outline_size", 3)
	return label


static func divider() -> ColorRect:
	var line := Style.rule()
	line.color = Color(Palette.MIST,0.38)
	return line


static func vertical_line() -> ColorRect:
	var line := divider()
	line.custom_minimum_size = Vector2(1,0)
	return line


static func nav_icon(i: int) -> Texture2D:
	var paths := [
		"M8 6h8q4 0 5 5l1 6q0 5-5 0l-2-2H9l-2 2q-5 5-5 0l1-6q1-5 5-5 M6 11h5 M8.5 8.5v5 M15 10h1 M18 12h1",
		"M3 9v6 M7 5v14 M12 2v20 M17 6v12 M21 9v6",
		"M3 4h18v16H3z M9 4v16 M15 4v16 M3 14h18",
		"M2 5h20v14H2z M5 9h1 M9 9h1 M13 9h1 M17 9h1 M5 12h1 M9 12h1 M13 12h1 M17 12h1 M8 15h8"
	]
	if i == 4:
		return Style.icon("layers")
	var image := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 24 24"><path d="%s" stroke="#f8f6ff" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" fill="none"/></svg>' % paths[i]
	if image.load_svg_from_string(svg) == OK:
		return ImageTexture.create_from_image(image)
	return null


class Launch extends Button:
	func _ready() -> void:
		theme_type_variation = "MoonPlay"
		accessibility_name = "Avvia calibrazione guidata"
		custom_minimum_size = Vector2(206,66)
		focus_mode = Control.FOCUS_ALL

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var fill := Palette.LAVENDER if is_pressed() else (Color.WHITE if is_hovered() else Palette.IVORY)
		draw_colored_polygon(PackedVector2Array([Vector2(3,3), Vector2(w-25,3), Vector2(w-3,25), Vector2(w-3,h-3), Vector2(3,h-3)]), fill)
		var p := size * 0.5
		draw_string(Style.SERIF, p + Vector2(-60,10), "Avvia", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Palette.OCEAN)
		p.x += 50
		draw_colored_polygon(PackedVector2Array([p+Vector2(-6,-10),p+Vector2(10,0),p+Vector2(-6,10)]), Palette.OCEAN)
