## Frequenza dei frame durante la partita: vsync e limite FPS.
##
## PC: modalità vsync ("mailbox" | "on" | "off" | "adaptive") e limite FPS (0 = nessun limite)
## letti da Settings se le chiavi esistono ("vsync_mode", "max_fps"), altrimenti dagli argomenti
## di debug "--vsync=" e "--max-fps=", altrimenti si lascia la configurazione del progetto.
## Mailbox è il migliore per un gioco ritmico su PC: nessun tearing e latenza quasi da vsync spento
## (il frame più recente sostituisce quello in coda); se il driver non lo supporta Godot ripiega su On.
##
## Android: Engine.max_fps = 0 e vsync acceso. Non blocchiamo MAI a 60: su uno schermo a 90/120 Hz
## il gioco deve poter andare alla frequenza del pannello (note più fluide, input campionato più spesso).
## ATTENZIONE (da verificare nell'export): su alcuni dispositivi con Android 15 il sistema limita le
## app a 60 Hz se non dichiarano una frequenza preferita (segnalazione godot#104179). Va controllato
## con l'overlay prestazioni (--perf) su un telefono a 120 Hz: se resta a 60 serve impostare la
## frequenza preferita della superficie (Surface.setFrameRate / preferredDisplayModeId) nel template
## Android o con un plugin, oppure una versione di Godot che lo faccia da sola.
class_name FrameRatePolicy
extends RefCounted

const VSYNC_NAMES: Dictionary = {
	"off": DisplayServer.VSYNC_DISABLED,
	"on": DisplayServer.VSYNC_ENABLED,
	"adaptive": DisplayServer.VSYNC_ADAPTIVE,
	"mailbox": DisplayServer.VSYNC_MAILBOX,
}

var _prev_vsync: int = -1
var _prev_max_fps: int = 0
var _applied: bool = false


## Modalità vsync da un nome (-1 = nome sconosciuto: non cambiare). Pura, testabile.
static func vsync_from_name(name: String) -> int:
	return int(VSYNC_NAMES.get(name.strip_edges().to_lower(), -1))


## Limite FPS da usare: su mobile sempre 0 (nessun limite, segue il pannello), altrimenti il
## valore richiesto (negativo = non cambiare). Pura, testabile.
static func effective_max_fps(requested: int, is_mobile: bool) -> int:
	if is_mobile:
		return 0
	return requested


## Applica la politica (da chiamare all'inizio della partita). restore() rimette i valori di prima.
func apply(args: Dictionary = {}) -> void:
	_prev_vsync = DisplayServer.window_get_vsync_mode()
	_prev_max_fps = Engine.max_fps
	_applied = true
	var mobile: bool = OS.has_feature("mobile")
	var vs_name: String = str(_setting("vsync_mode", args.get("vsync", "")))
	var fps_req: int = int(str(_setting("max_fps", args.get("max-fps", "-1"))).to_int())
	if mobile:
		# su mobile il vsync resta acceso (FIFO): niente tearing, nessun consumo inutile
		Engine.max_fps = 0
		return
	var mode: int = vsync_from_name(vs_name)
	if mode >= 0:
		DisplayServer.window_set_vsync_mode(mode as DisplayServer.VSyncMode)
	var fps: int = effective_max_fps(fps_req, false)
	if fps >= 0:
		Engine.max_fps = fps


func restore() -> void:
	if not _applied:
		return
	_applied = false
	if not OS.has_feature("mobile") and _prev_vsync >= 0:
		DisplayServer.window_set_vsync_mode(_prev_vsync as DisplayServer.VSyncMode)
	Engine.max_fps = _prev_max_fps


## Valore di un'impostazione se la chiave esiste in Settings (proprietario Orchestrator), altrimenti fallback.
static func _setting(key: String, fallback: Variant) -> Variant:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	if settings != null:
		var v: Variant = settings.get(key)
		if v != null:
			return v
	return fallback
