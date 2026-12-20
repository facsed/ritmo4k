extends RefCounted

const SERIF := preload("res://assets/fonts/SourceSerif4.ttf")
const SANS := preload("res://assets/fonts/Rubik-Variable.ttf")


const PATHS := {
	"grid": "M3 3h3v3H3z M10 3h3v3h-3z M17 3h3v3h-3z M3 10h3v3H3z M10 10h3v3h-3z M17 10h3v3h-3z M3 17h3v3H3z M10 17h3v3h-3z M17 17h3v3h-3z",
	"list": "M3 5h1 M3 12h1 M3 19h1 M9 5h12 M9 12h12 M9 19h12",
	"layers": "M2 7l10 -5 10 5 -10 5z M2 12l10 5 10 -5 M2 17l10 5 10 -5",
	"target": "M20 12a8 8 0 1 1 -16 0a8 8 0 1 1 16 0 M1 12h6 M17 12h6 M12 1v6 M12 17v6",
	"mod": "M2 6h5 M11 6h11 M2 12h12 M18 12h4 M2 18h5 M11 18h11 M11 6a2 2 0 1 1 -4 0a2 2 0 1 1 4 0 M18 12a2 2 0 1 1 -4 0a2 2 0 1 1 4 0 M11 18a2 2 0 1 1 -4 0a2 2 0 1 1 4 0",
	"keys": "M4 3h16q2 0 2 2v14q0 2 -2 2H4q-2 0 -2 -2V5q0 -2 2 -2 M7 3v18 M12 3v18 M17 3v18",
	"search": "M17 10a7 7 0 1 1 -14 0a7 7 0 1 1 14 0 M15 15l7 7",
	"diamond": "M12 2l10 10 -10 10 -10 -10z"
}
static var _icons: Dictionary = {}


static func icon(key: String) -> Texture2D:
	if not _icons.has(key):
		var fill := "#e6b9fa" if key == "diamond" else ("white" if key == "grid" else "none")
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 24 24"><path d="%s" stroke="#f8f6ff" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" fill="%s"/></svg>' % [PATHS[key],fill]
		var img := Image.new()
		if img.load_svg_from_string(svg) == OK:
			_icons[key] = ImageTexture.create_from_image(img)
	return _icons.get(key)


static func decorate(b: Button, key: String) -> void:
	b.icon = icon(key)
	b.add_theme_constant_override("h_separation", 13)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var style := (b.get_theme_stylebox(state) if b.has_theme_stylebox_override(state) else UiTheme.get_theme().get_stylebox(state, "MoonAction")).duplicate() as StyleBoxFlat
		if style != null:
			style.content_margin_left = 16
			style.content_margin_right = 16
			b.add_theme_stylebox_override(state,style)


static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size.y = 1
	line.color = Color(Palette.MIST, 0.62)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func button(caption: String, action: Callable, width: int, fs: int = 23, outline: bool = false) -> Button:
	var b := Ui.button(caption, action, "MoonAction", 56)
	b.custom_minimum_size.x = width
	b.add_theme_font_size_override("font_size", fs)
	if outline:
		b.add_theme_font_override("font", SERIF)
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiTheme.box(Color(Palette.NIGHT, 0.32 if state == "normal" else 0.8), Palette.MOONLIGHT, 2, 7, 10, 0))
	var icons := {"Pack":"grid","Chart":"list","Mod":"mod","Skin":"layers","Pratica":"target","Anteprima chart":"keys"}
	if icons.has(caption):
		decorate(b,icons[caption])
	return b


static func label(fs: int, serif: bool = false) -> Label:
	var l := Ui.label("")
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_override("font", SERIF if serif else SANS)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Palette.MOONLIGHT)
	return l


static func option(items: Array[String], width: int) -> OptionButton:
	var b := OptionButton.new()
	b.custom_minimum_size = Vector2(width,56)
	b.fit_to_longest_item = false
	b.clip_text = true
	b.add_theme_font_override("font", SERIF)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	for item in items:
		b.add_item(item)
	return b


class Play extends Button:
	func _ready() -> void:
		theme_type_variation = "MoonPlay"
		accessibility_name = "Gioca"
		custom_minimum_size = Vector2(206, 62)
		focus_mode = Control.FOCUS_ALL

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var fill := Palette.LAVENDER if is_pressed() else (Color.WHITE if is_hovered() else Palette.IVORY)
		draw_colored_polygon(PackedVector2Array([Vector2(3,3), Vector2(w-25,3), Vector2(w-3,25), Vector2(w-3,h-3), Vector2(3,h-3)]), Color(fill, 0.45 if disabled else 1.0))
		var p := size * 0.5
		draw_string(SERIF, p + Vector2(-60,11), "Gioca", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Palette.OCEAN)
		p.x += 50
		draw_colored_polygon(PackedVector2Array([p+Vector2(-6,-10),p+Vector2(10,0),p+Vector2(-6,10)]), Palette.OCEAN)


class PackGrid extends Control:
	signal chosen(index: int)
	const ROW := 86
	var scroll: ScrollContainer
	var layout: RefCounted
	var columns := 1
	var selected := 0
	var _pressed_at := Vector2.ZERO

	func _ready() -> void:
		scroll = get_parent()
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_ALL
		scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: queue_redraw())
		scroll.resized.connect(refresh)
		resized.connect(refresh)

	func refresh() -> void:
		if layout == null:
			return
		columns = maxi(1, int(size.x / 280))
		custom_minimum_size.y = ROW * ceili(float(layout.pack_names.size()) / columns)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if layout == null:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed_at = event.position
				return
			if _pressed_at.distance_to(event.position) > 8:
				return
			var i := floori(event.position.y / ROW) * columns + floori(event.position.x * columns / size.x)
			if i >= 0 and i < layout.pack_keys.size():
				chosen.emit(i)
				accept_event()
		if event is InputEventKey and event.pressed:
			var steps := {KEY_LEFT:-1, KEY_RIGHT:1, KEY_DOWN:columns, KEY_UP:-columns}
			if steps.has(event.keycode):
				selected = clampi(selected + int(steps[event.keycode]), 0, layout.pack_keys.size() - 1)
				scroll.scroll_vertical = maxi(0, int(selected / columns) * ROW - ROW)
				queue_redraw()
				accept_event()
			elif event.keycode == KEY_ENTER:
				chosen.emit(selected)
				accept_event()

	func _draw() -> void:
		if layout == null:
			return
		var first := maxi(0, floori(float(scroll.scroll_vertical) / ROW) - 1)
		var last := first + ceili(scroll.size.y / ROW) + 3
		var width := size.x / columns
		for i in range(first * columns, mini(last * columns, layout.pack_keys.size())):
			var p := Vector2((i % columns) * width, int(i / columns) * ROW)
			var color := Palette.LAVENDER if i == selected else Palette.MOONLIGHT
			var key: String = layout.pack_keys[i]
			var count: int = layout.view(key).charts.size()
			draw_string(SERIF, p+Vector2(12,32), layout.pack_names[i], HORIZONTAL_ALIGNMENT_LEFT, width-24, 23, color)
			draw_string(SANS, p+Vector2(12,60), "%d chart" % count if key.is_empty() else "%d chart  ·  %s" % [count,key], HORIZONTAL_ALIGNMENT_LEFT,width-24,15,Palette.MIST)
			draw_line(p+Vector2(12,78),p+Vector2(width-12,78),Color(color,0.9 if i == selected else 0.35),2)
