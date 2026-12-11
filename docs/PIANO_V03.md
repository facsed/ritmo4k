# Piano versione 0.3 (dal rapporto `docs/RICERCA.md`)

Orchestrator. Il rapporto di ricerca è un input da verificare, non un ordine: qui sotto cosa è
stato controllato sul codice e sul sorgente di Godot, e come è diviso il lavoro.

## Verifiche fatte prima di partire (Wave 0)
| Affermazione del rapporto | Esito della verifica |
|---|---|
| ClockSmoother asimmetrico (10% / 5%) e scarto dei campioni decrescenti ⇒ orologio in anticipo | **Vero** nel codice (`src/runtime/clock_smoother.gd`). Da sostituire con un filtro simmetrico (PLL con clipping). |
| La calibrazione usa un orologio diverso da quello del gioco | **Vero** (`calibration_wizard.gd` usa `Time.get_ticks_usec` + `Sfx`). |
| Ritardo encoder MP3 (Xing/LAME) non compensato da Godot | **Probabilmente falso**: `modules/minimp3/audio_stream_mp3.cpp` usa `mp3dec_ex_open_buf(..., MP3D_SEEK_TO_SAMPLE)` e `mp3dec_ex_read_frame`, cioè l'API gapless di minimp3 che salta il frame Xing e applica delay/padding del tag LAME. Resta utile un **offset per formato MP3** configurabile (default 0) per le mappe tarate su altri decoder. |
| Pitch shift con FFT 2048 = 32 ms | **Già risolto**: usiamo FFT 1024 / oversampling 4 (16 ms, compensati sul clock) e il bus col pitch shift è usato solo se rate ≠ 1 e "mantieni intonazione". |
| `player.play(t + latenza)` tronca l'attacco del brano | **Esagerato**: il player parte quando `t + latenza ≥ 0`, quindi da ~0; la troncatura è al massimo un frame. Nessuna modifica necessaria oltre ai test. |
| Input accumulato = fino a mezzo frame di ritardo medio | **Vero**: da disattivare `Input.use_accumulated_input` in partita; `agile_event_flushing` attivato in project.godot (Wave 0). |
| Offset della mappa non va moltiplicato per il rate | Scelta di convenzione: oggi audio+mappa sono sommati e scalati per il rate. Si separa: offset dispositivo/visivo in ms reali (× rate), offset mappa e MP3 in ms di brano (non scalati). |
| SkinLoader sincrono, senza atlas/mipmap/cache, solo fotogramma -0 | **Vero**. |
| scores.json monolitico con tutti gli eventi | **Vero**. |

## Wave (worktree in `C:\Users\xokol\claudio\wt\*`, merge dell'Orchestrator a fine wave)
- **Wave 0 (Orchestrator)**: project.godot (`agile_event_flushing`, shader globals `beat_pulse`/`kiai_amount`), questo piano.
- **Wave 1, in parallelo**:
  - **A Audio & offset** (`wt/audio`): filtro dell'orologio simmetrico, modello offset a 3 livelli con profili per dispositivo audio, input non accumulato in partita, diagnostica dell'orologio, statistica robusta della calibrazione (MAD + media troncata) e traccia metronomo sintetica.
  - **C Skin** (`wt/skin`): specifica completa skin.ini 4K/Tamburo, import asincrono con atlas, mipmap, compressione opzionale, cache su disco, animazioni multi-fotogramma, Percy prima dell'upload.
  - **D Storage & prestazioni core** (`wt/perf`): scores in indice + file per partita, scansione incrementale solo intestazioni, finestre attive nei ruleset, dirty flag HUD.
- **Wave 2, in parallelo** (dopo il merge della 1):
  - **E Rendering** (`wt/render`): playfield che disegnano le skin fedelmente dall'atlas, modalità procedurale con shader SDF ed effetti additivi, overlay prestazioni, 120 Hz / vsync.
  - **F Wizard offset** (`wt/wizard`): schermata a tutto schermo in 3 fasi sul vero SongClock e sul vero playfield, profili, impostazioni.
- **Wave 3**: QA, integrazione, eseguibile Windows.
