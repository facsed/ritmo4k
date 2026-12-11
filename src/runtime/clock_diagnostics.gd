## Diagnostica dell'orologio (Node opzionale): registra gli ultimi 30 s di campioni di SongClock in
## un buffer circolare, li esporta in CSV in user://diagnostica/ e mostra un piccolo riquadro.
##
## Si attiva con l'argomento `--diag-clock` (dopo "--" sulla riga di comando) oppure con
## l'impostazione di debug `Settings.debug_clock_overlay`. Uso tipico (gameplay):
##   ClockDiagnostics.attach_if_requested(_clock, self)
## F8 esporta subito il CSV; all'uscita dalla schermata l'esportazione è automatica.
##
## Colonne del CSV (tempi in ms; sys_usec in microsecondi):
##   sys_usec            istante di sistema del campione (Time.get_ticks_usec)
##   playback_pos_ms     AudioStreamPlayer.get_playback_position() (ms di brano)
##   since_last_mix_ms   AudioServer.get_time_since_last_mix() (ms reali)
##   output_latency_ms   latenza d'uscita (+ pitch shift) usata (ms reali)
##   raw_audio_ms        campione dato al filtro = pos + (since_mix − latenza) × rate
##   filter_ms           uscita del filtro (audio filtrato, senza offset)
##   err_ms              campione − stima del filtro prima della correzione (ms di brano)
##   freq_ppm            correzione di frequenza del filtro (deriva del quarzo audio)
##   rate                velocità di riproduzione
class_name ClockDiagnostics
extends Node

const WINDOW_S := 30.0
## Capacità: 30 s a 250 campioni/s (copre anche schermi a 240 Hz).
const CAPACITY := 7500
const DIR := "user://diagnostica"
const ARG := "diag-clock"

## Esporta da solo il CSV quando il nodo esce dall'albero.
var auto_export: bool = true
## Mostra il riquadro con le statistiche.
var overlay_enabled: bool = true
## Percorso dell'ultimo CSV esportato ("" = nessuno).
var last_export_path: String = ""

var _clock: SongClock
var _usec := PackedInt64Array()
var _cols: Array[PackedFloat64Array] = []   # una colonna per campo (vedi COLUMNS)
var _head: int = 0      # prossima posizione da scrivere
var _count: int = 0
var _label: Label
var _next_overlay_usec: int = 0

const COLUMNS: Array[String] = ["playback_pos_ms", "since_last_mix_ms", "output_latency_ms",
		"raw_audio_ms", "filter_ms", "err_ms", "freq_ppm", "rate"]


func _init() -> void:
	_usec.resize(CAPACITY)
	for i in COLUMNS.size():
		var c := PackedFloat64Array()
		c.resize(CAPACITY)
		_cols.append(c)


## true se la diagnostica è richiesta (argomento --diag-clock o impostazione di debug).
static func is_requested() -> bool:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.trim_prefix("--") == ARG:
			return true
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("/root/Settings") if tree != null else null
	return settings != null and bool(settings.get("debug_clock_overlay"))


## Crea la diagnostica (figlia di parent) e la collega al clock, solo se richiesta.
static func attach_if_requested(clock: SongClock, parent: Node) -> ClockDiagnostics:
	if clock == null or not is_requested():
		return null
	var d := ClockDiagnostics.new()
	d.name = "DiagnosticaOrologio"
	parent.add_child(d)
	d.attach(clock)
	return d


func attach(clock: SongClock) -> void:
	_clock = clock
	clock.diagnostics = self


func _ready() -> void:
	if not overlay_enabled:
		return
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 150)  # sotto la barra della vita e il punteggio
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)


func _exit_tree() -> void:
	if auto_export and _count > 0:
		export_csv()
	if _clock != null and is_instance_valid(_clock) and _clock.diagnostics == self:
		_clock.diagnostics = null


func _process(_delta: float) -> void:
	if _label == null:
		return
	var now: int = Time.get_ticks_usec()
	if now < _next_overlay_usec:
		return
	_next_overlay_usec = now + 250_000
	_label.text = overlay_text()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F8:
		var p: String = export_csv()
		print("[diagnostica] CSV esportato: ", ProjectSettings.globalize_path(p))


## Chiamata da SongClock a ogni campione audio.
func record(sys_usec: int, playback_pos_ms: float, since_last_mix_ms: float, output_latency_ms: float,
		raw_audio_ms: float, filter_ms: float, err_ms: float, freq_ppm: float, rate: float) -> void:
	_usec[_head] = sys_usec
	var vals: Array[float] = [playback_pos_ms, since_last_mix_ms, output_latency_ms, raw_audio_ms,
			filter_ms, err_ms, freq_ppm, rate]
	for i in vals.size():
		_cols[i][_head] = vals[i]
	_head = (_head + 1) % CAPACITY
	_count = mini(_count + 1, CAPACITY)
	# oltre 30 s i campioni vecchi escono dalla finestra anche se il buffer non è pieno
	while _count > 1 and sys_usec - _usec[_oldest()] > int(WINDOW_S * 1_000_000.0):
		_count -= 1


func sample_count() -> int:
	return _count


## Statistiche sugli ultimi window_s secondi: { count, err_mean, err_std, err_p99, freq_ppm,
## latency_ms, rate_hz } (err in ms reali, cioè diviso per il rate).
func stats(window_s: float = 5.0) -> Dictionary:
	var out: Dictionary = {"count": 0, "err_mean": 0.0, "err_std": 0.0, "err_p99": 0.0,
			"freq_ppm": 0.0, "latency_ms": 0.0, "rate_hz": 0.0}
	if _count == 0:
		return out
	var newest: int = (_head - 1 + CAPACITY) % CAPACITY
	var t_end: int = _usec[newest]
	var errs := PackedFloat64Array()
	var first_usec: int = t_end
	for k in _count:
		var i: int = (newest - k + CAPACITY) % CAPACITY
		if t_end - _usec[i] > int(window_s * 1_000_000.0):
			break
		errs.append(_cols[5][i] / maxf(0.01, _cols[7][i]))
		first_usec = _usec[i]
	var n: int = errs.size()
	var mean: float = 0.0
	for e in errs:
		mean += e / n
	var var_acc: float = 0.0
	var abs_e := PackedFloat64Array()
	for e in errs:
		var_acc += (e - mean) * (e - mean)
		abs_e.append(absf(e))
	abs_e.sort()
	out["count"] = n
	out["err_mean"] = mean
	out["err_std"] = sqrt(var_acc / maxf(1.0, float(n - 1)))
	out["err_p99"] = abs_e[mini(n - 1, int(n * 0.99))]
	out["freq_ppm"] = _cols[6][newest]
	out["latency_ms"] = _cols[2][newest]
	out["rate_hz"] = float(n - 1) / maxf(0.001, float(t_end - first_usec) / 1_000_000.0)
	return out


func overlay_text() -> String:
	var s: Dictionary = stats(5.0)
	var lines: PackedStringArray = ["OROLOGIO (diagnostica, F8 = CSV)"]
	if int(s["count"]) == 0:
		lines.append("in attesa dell'audio…")
	else:
		lines.append("campioni %d/s  latenza %.1f ms" % [roundi(float(s["rate_hz"])), float(s["latency_ms"])])
		lines.append("scarto audio−filtro: media %+.2f  σ %.2f  p99 %.1f ms" % [
				float(s["err_mean"]), float(s["err_std"]), float(s["err_p99"])])
		lines.append("deriva stimata %+.0f ppm" % float(s["freq_ppm"]))
	if _clock != null and is_instance_valid(_clock):
		lines.append("resync %d  offset giudizio %.1f ms  dispositivo %s" % [
				_clock.filter_resync_count(), _clock.judge_offset_ms(), AudioServer.output_device])
	return "\n".join(lines)


## Scrive il CSV (path vuoto = user://diagnostica/orologio_AAAAMMGG_HHMMSS.csv). Restituisce il percorso.
func export_csv(path: String = "") -> String:
	if path == "":
		DirAccess.make_dir_recursive_absolute(DIR)
		var stamp: String = Time.get_datetime_string_from_system(false, true).replace("-", "").replace(":", "").replace(" ", "_")
		path = DIR.path_join("orologio_%s.csv" % stamp)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("[ClockDiagnostics] impossibile scrivere " + path)
		return ""
	f.store_line("sys_usec," + ",".join(COLUMNS))
	for k in _count:
		var i: int = (_oldest() + k) % CAPACITY
		var row: PackedStringArray = [str(_usec[i])]
		for c in _cols:
			row.append("%.3f" % c[i])
		f.store_line(",".join(row))
	f.close()
	last_export_path = path
	return path


func _oldest() -> int:
	return (_head - _count + CAPACITY) % CAPACITY
