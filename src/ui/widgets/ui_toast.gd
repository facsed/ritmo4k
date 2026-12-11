## Messaggio breve in basso al centro che scompare da solo ("Mappa importata", "Offset salvato").
## Uso: `UiToast.show_on(self, "Fatto!")` da qualsiasi Control della schermata.
class_name UiToast
extends PanelContainer

const DURATION := 2.4


static func show_on(host: Control, text: String, color: Color = Palette.ACCENT_MANIA) -> void:
	if host == null or not host.is_inside_tree():
		return
	# Un solo toast alla volta: quello nuovo sostituisce il precedente.
	for c in host.get_children():
		if c is UiToast:
			c.queue_free()
	var t := UiToast.new()
	t.add_theme_stylebox_override("panel", UiTheme.box(Palette.SURFACE_ELEVATED, color, 1, 12, 20, 12))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_child(l)
	host.add_child(t)
	t.z_index = 50
	t.anchor_left = 0.5
	t.anchor_right = 0.5
	t.anchor_top = 1.0
	t.anchor_bottom = 1.0
	t.grow_horizontal = Control.GROW_DIRECTION_BOTH
	t.grow_vertical = Control.GROW_DIRECTION_BEGIN
	t.offset_bottom = -96
	t.modulate.a = 0.0
	var tw: Tween = t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.15)
	tw.tween_interval(DURATION)
	tw.tween_property(t, "modulate:a", 0.0, 0.3)
	tw.tween_callback(t.queue_free)
