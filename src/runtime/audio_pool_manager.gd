## Effetti sonori a bassa latenza (autoload "Sfx"): hitsound, click del metronomo, suoni UI.
## Interfaccia CONGELATA, proprietario: Agent B. Stub dell'Orchestrator (non suona niente).
## Agent B: suoni generati proceduralmente (originali), precaricati in RAM, pool con
## max_polyphony, warm-up silenzioso all'avvio per risvegliare l'audio Android.
extends Node

## Nomi validi: "don", "kat", "don_big", "kat_big", "hit", "click", "ui_tap", "ui_back", "combo_break".
func play(sound_name: String, volume: float = 1.0) -> void:
	pass


func set_enabled(enabled: bool) -> void:
	pass
