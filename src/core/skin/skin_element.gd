## Un elemento della skin effettivamente trovato nei file: i suoi fotogrammi nell'atlas e come
## animarli. È la struttura che il playfield (Wave 2) legge per disegnare.
class_name SkinElement
extends RefCounted

var key: String = ""
var group: String = "mania"
## Nome file (senza estensione) che è stato trovato.
var source_name: String = ""
## 0 = trovato col primo nome (scelto in skin.ini o predefinito), 1+ = nomi di ripiego.
var fallback_level: int = 0
var mode: int = SkinElementDef.FrameMode.STATIC
## Durata di un fotogramma in ms (0 = non animato nel tempo).
var frame_ms: float = 0.0
var frames: Array[SkinFrame] = []
## Ordine dei fotogrammi (vuoto = naturale).
var sequence: PackedInt32Array = PackedInt32Array()


func frame_count() -> int:
	return frames.size()


func first_frame() -> SkinFrame:
	return frames[0] if not frames.is_empty() else null


## Dimensione logica del primo fotogramma (unità della skin, @2x già dimezzato).
func logical_size() -> Vector2:
	var f: SkinFrame = first_frame()
	return f.logical_size() if f != null else Vector2.ZERO


## Lunghezza totale dell'animazione in ms (0 se statica).
func duration_ms() -> float:
	return frame_ms * float(_sequence_length())


## Indice del fotogramma da mostrare dopo elapsed_ms dall'inizio dell'animazione.
## LOOP/HOLD_LOOP ripartono da capo; ONCE resta sull'ultimo; STATIC/BEAT/VARIANTS = 0
## (per BEAT e VARIANTS sceglie il chiamante con frame_for_step()).
func frame_index_at(elapsed_ms: float) -> int:
	var n: int = _sequence_length()
	if n <= 1 or frame_ms <= 0.0:
		return _seq(0)
	var step: int = int(floorf(maxf(0.0, elapsed_ms) / frame_ms))
	match mode:
		SkinElementDef.FrameMode.LOOP, SkinElementDef.FrameMode.HOLD_LOOP:
			return _seq(step % n)
		SkinElementDef.FrameMode.ONCE:
			return _seq(mini(step, n - 1))
	return _seq(0)


## True se un'animazione ONCE è finita dopo elapsed_ms.
func is_finished(elapsed_ms: float) -> bool:
	return mode == SkinElementDef.FrameMode.ONCE and elapsed_ms >= duration_ms()


## Fotogramma per un passo discreto (battuta, variante casuale): step modulo il numero di fotogrammi.
func frame_for_step(step: int) -> int:
	var n: int = _sequence_length()
	if n <= 0:
		return 0
	return _seq(posmod(step, n))


func frame_at(elapsed_ms: float) -> SkinFrame:
	if frames.is_empty():
		return null
	return frames[clampi(frame_index_at(elapsed_ms), 0, frames.size() - 1)]


func _sequence_length() -> int:
	return sequence.size() if not sequence.is_empty() else frames.size()


func _seq(i: int) -> int:
	if sequence.is_empty():
		return i
	return mini(sequence[i], frames.size() - 1)


func to_dict() -> Dictionary:
	var fr: Array = []
	for f in frames:
		fr.append(f.to_dict())
	return {
		"key": key, "group": group, "source": source_name, "fallback": fallback_level,
		"mode": mode, "frame_ms": frame_ms, "frames": fr, "sequence": Array(sequence),
	}


static func from_dict(d: Dictionary) -> SkinElement:
	var e := SkinElement.new()
	e.key = str(d.get("key", ""))
	e.group = str(d.get("group", "mania"))
	e.source_name = str(d.get("source", ""))
	e.fallback_level = int(d.get("fallback", 0))
	e.mode = int(d.get("mode", 0))
	e.frame_ms = float(d.get("frame_ms", 0.0))
	for fd in d.get("frames", []):
		if fd is Dictionary:
			e.frames.append(SkinFrame.from_dict(fd))
	for i in d.get("sequence", []):
		e.sequence.append(int(i))
	return e
