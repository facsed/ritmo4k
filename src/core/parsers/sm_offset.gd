## Offset dei chart .sm / .ssc: funzioni pure (niente Settings, niente nodi).
##
## Convenzione del formato: #OFFSET è in secondi ed è il tempo del battito 0 rispetto all'inizio
## dell'audio CAMBIATO DI SEGNO: #OFFSET:-0.009 = battito 0 a +9 ms nell'audio, #OFFSET:0.009 =
## battito 0 a -9 ms (le note arrivano 9 ms prima). Quindi il battito 0 sta a -OFFSET×1000 ms.
## Questo valore si applica fedelmente; poi si somma la compensazione scelta dal giocatore
## (globale per i .sm/.ssc + quella del singolo pack), con il segno "positivo = note più tardi".
class_name SmOffset
extends RefCounted


## Tempo (ms) del battito 0 nell'audio, per il solo #OFFSET del file.
static func file_offset_ms(offset_seconds: float) -> float:
	return -offset_seconds * 1000.0


## Compensazione dell'utente (ms): globale + eventuale voce del pack.
static func compensation_ms(global_ms: float, pack_offsets: Dictionary, pack_name: String) -> float:
	var extra: float = 0.0
	if pack_name != "" and pack_offsets.has(pack_name):
		extra = float(pack_offsets[pack_name])
	return global_ms + extra


## Spostamento totale (ms) da sommare al tempo di ogni nota calcolato dal battito 0.
static func total_offset_ms(offset_seconds: float, global_ms: float, pack_offsets: Dictionary, pack_name: String) -> float:
	return file_offset_ms(offset_seconds) + compensation_ms(global_ms, pack_offsets, pack_name)
