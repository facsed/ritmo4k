# Percorsi di esecuzione

I nomi degli autoload sono definiti in project.godot. I percorsi sotto sono relativi a src.

| Flusso | Componenti da seguire |
|---|---|
| Importazione | Imports (runtime/import_queue.gd) → OszImporter o PackImporter → Library (runtime/beatmap_library.gd) → BeatmapInfo |
| Selezione | ui/logic/song_catalog.gd → SongListLogic.set_key → SongListView e LibraryStrip → ui/screens/song_select.gd. Il percorso completo identifica una difficoltà |
| Home | MainHub → MusicPlayerCard → MusicService. Game.library_request indica apertura esplicita, Game.library_return lo stato da ripristinare |
| Partita | Game.select → gameplay/gameplay_screen.gd → ModSystem, SongClock, TouchInputRouter, ruleset e ScoreProcessor |
| Skin | SkinLoader → SkinBuildPipeline e cache → ManiaPlayfield o TaikoPlayfield. ChartPreviewWidget riusa i campi. TouchLayout alimenta router ed editor |
| Storico | Game.save_result → GuestProfile.stamp → ScoreStorage. Game.best_scores legge l'indice, Game.load_events il singolo replay su richiesta |

Core conserva logica e modelli puri. Runtime adatta I/O, clock e periferiche. UI e gameplay presentano i dati. Per modificare un contratto controllare anche [CONTRATTI.md](CONTRATTI.md).
