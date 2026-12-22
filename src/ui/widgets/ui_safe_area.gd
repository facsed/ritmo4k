## Contenitore con margini che rispettano la "safe area" del dispositivo (notch, foro della
## fotocamera, barre dei gesti) più un margine base. Si aggiorna quando cambia la finestra.
## Su PC in finestra la safe area copre tutto lo schermo utile, quindi resta solo il margine base.
class_name UiSafeArea
extends MarginContainer

## Margine minimo su ogni lato (px del viewport).
var base_margin: float = UiTheme.PADDING


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_update_margins)
	_update_margins()


func _update_margins() -> void:
	# La finestra può cambiare misura quando la schermata è già uscita ma non ancora liberata.
	if not is_inside_tree():
		return
	var extra: Vector4 = safe_insets(get_viewport_rect().size)
	add_theme_constant_override("margin_left", int(base_margin + extra.x))
	add_theme_constant_override("margin_top", int(base_margin + extra.y))
	add_theme_constant_override("margin_right", int(base_margin + extra.z))
	add_theme_constant_override("margin_bottom", int(base_margin + extra.w))


## Ingombro (sinistra, sopra, destra, sotto) da evitare, convertito in pixel del viewport.
## Confronta il rettangolo della finestra con la safe area dello schermo: dove la finestra
## esce dalla zona sicura serve margine in più. Limitato al 12% per lato per sicurezza.
static func safe_insets(viewport_size: Vector2) -> Vector4:
	if DisplayServer.get_name() == "headless":
		return Vector4.ZERO
	return insets_for(viewport_size, DisplayServer.get_display_safe_area(),
			DisplayServer.window_get_position(), DisplayServer.window_get_size(), OS.has_feature("mobile"))


## Versione pura di safe_insets (testabile). Su PC la "safe area" è l'area di lavoro dello
## schermo PRINCIPALE (senza barra delle applicazioni): una finestra su un secondo monitor, o
## parzialmente fuori schermo, riceveva margini enormi. Come TouchInputRouter.viewport_safe_rect,
## fuori dai dispositivi mobili non si aggiunge nulla.
static func insets_for(viewport_size: Vector2, safe: Rect2i, win_pos: Vector2i, win_size: Vector2i, is_mobile: bool) -> Vector4:
	if not is_mobile:
		return Vector4.ZERO
	if win_size.x <= 0 or win_size.y <= 0:
		return Vector4.ZERO
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var scale: Vector2 = viewport_size / Vector2(win_size)
	var left: float = maxf(0.0, safe.position.x - win_pos.x) * scale.x
	var top: float = maxf(0.0, safe.position.y - win_pos.y) * scale.y
	var right: float = maxf(0.0, (win_pos.x + win_size.x) - safe.end.x) * scale.x
	var bottom: float = maxf(0.0, (win_pos.y + win_size.y) - safe.end.y) * scale.y
	var mx: float = viewport_size.x * 0.12
	var my: float = viewport_size.y * 0.12
	return Vector4(minf(left, mx), minf(top, my), minf(right, mx), minf(bottom, my))
