# Prompt per Gemini Deep Research — Ritmo4K, prossima iterazione

> Copia tutto il testo sotto la riga e incollalo in Gemini con Deep Research attivo.

---

## Ruolo e obiettivo

Agisci come un ingegnere senior di giochi ritmici (esperto di Godot 4, audio a bassa latenza, rendering 2D mobile e del formato skin di osu!). Devi produrre un **rapporto tecnico di ricerca con piano d'implementazione** per la prossima iterazione di un gioco ritmico esistente, chiamato **Ritmo4K**.

Il rapporto sarà passato a un agente di programmazione, che lo implementerà nel codice esistente. Servono quindi:
- raccomandazioni concrete, verificabili e applicabili a Godot 4.8 / GDScript;
- fonti citate (documentazione ufficiale Godot, sorgente di ppy/osu e osu-wiki, issue GitHub, talk/articoli tecnici);
- per ogni proposta: perché, come (passi e API Godot precise), come misurarla/testarla, rischi.

Rispondi in **italiano**.

## Contesto: stato attuale del gioco (dicembre 2026, versione 0.2)

**Cos'è.** Gioco ritmico originale per Android e PC in **Godot 4.8-stable + GDScript** (tipizzazione statica, renderer *Mobile*, viewport 1280×720 `canvas_items`/`expand`, orizzontale). Ha due modalità:
- **4K**: 4 colonne, compatibile con le mappe osu!mania 4K;
- **Tamburo**: compatibile con osu!taiko.

Legge `.osu`, `.osz` e `.osk`. Grafica e suoni sono procedurali e originali: nessun asset di osu! nel gioco.

**Architettura a 3 livelli:**
- `src/core/`: logica pura su RefCounted, testata headless.
  - Parser `.osu` v14, `OszImporter`.
  - `HitWindows`, `ManiaRuleset`, `TaikoRuleset` (note lock, note lunghe CLASSIC/MODERN, note grandi, rulli, girandole).
  - `ScoreProcessor` V1 e standardizzato, `HealthProcessor`, `ModSystem`, `ChartDensityCalculator`.
- `src/runtime/`:
  - `SongClock` con `ClockSmoother`, `AudioLoader`, `Sfx` (AudioStreamWAV sintetizzati, pool di 16 player).
  - `TouchInputRouter` con `TouchLayout` e `FingerLaneTracker`.
  - `SkinLoader`, `BeatmapLibrary` (scansione con WorkerThreadPool, cache JSON).
- `src/gameplay/`:
  - `ManiaPlayfield` e `TaikoPlayfield`, disegnati interamente in `_draw()` senza un nodo per nota, con effetti in pool.
  - `ScrollMapper` (posizione integrata sugli SV), HUD, barra errori, pausa, pratica A-B.
- `src/ui/`:
  - tema procedurale, hub, song select con anteprima e grafico di densità scorrevole;
  - risultati con scatter degli scarti e "applica scarto medio";
  - wizard di calibrazione, impostazioni con editor dei layout touch, importazione.
- 167 test unitari più uno smoke test che gioca ogni mappa in autoplay.

**Orologio e offset: come funziona oggi.**
- `SongClock.time_ms()` = `ClockSmoother.time_at(Time.get_ticks_usec()) − audio_offset_ms × rate`.
- Il ClockSmoother avanza con l'orologio di sistema × rate. A ogni `_process` riceve un campione audio = `(get_playback_position() + (AudioServer.get_time_since_last_mix() − get_output_latency() [− latenza FFT del pitch shift]) × rate) × 1000`.
- Regole del ClockSmoother:
  - scarta i campioni minori del precedente;
  - scarto > 80 ms × rate: salto immediato;
  - altrimenti correzione parziale **asimmetrica**: 10% dello scarto se l'audio è avanti, 5% se è indietro;
  - uscita monotonica.
- All'avvio il player parte dalla posizione `t + latenza` per compensare l'uscita.
- **Input**: `TouchInputRouter._input()` legge `SongClock.time_ms()` nel momento in cui Godot consegna l'evento, non usa il timestamp dell'evento del sistema operativo. Giudizi e note derivano da quel tempo.
- **Offset visivo**: il playfield disegna con `t_visivo = t − visual_offset_ms × rate`. Non c'è compensazione esplicita della latenza di presentazione (vsync, pipeline di rendering, compositor).
- **Calibrazione attuale** (schermata `calibration_wizard`):
  - **non usa SongClock**: usa `Time.get_ticks_usec()` più `AudioServer.get_time_to_next_mix() + get_output_latency()` per schedulare i click del metronomo (`Sfx.play("click")` ogni 500 ms);
  - 16 tocchi, scarta i primi 4, offset audio = **mediana**;
  - seconda fase con solo un impulso visivo: offset visivo = −mediana.
- Audio di gioco: mp3/ogg/wav da file, caricati con `AudioStreamMP3/OggVorbis.load_from_file` (decoder di Godot). Mix rate 48 kHz, `audio/driver/output_latency` = 15 ms.
- **Problema riportato dall'utente**: "problemi di offset", cioè la sincronia percepita non è giusta o non è stabile. La causa non è ancora stata identificata.

**Skin: come funziona oggi.**
- `.osk` = zip estratto in `user://skins/<nome>/`, con indice dei file senza distinzione di maiuscole.
- `skin.ini` v2.7: [General], [Colours], [Mania] con Keys: 4 (ColumnStart/Width/Spacing/LineWidth, HitPosition, ScorePosition, ComboPosition, UpsideDown, KeysUnderNotes, JudgementLine, NoteBodyStyle, NoteImage0..3 con H/L/T, KeyImage0..3 con D, Hit0..Hit300g, LightingN/L).
- Per ogni chiave: ricerca `@2x.png`, poi `.png`, poi `-0@2x`, poi `-0`. Ogni PNG viene decodificato **in modo sincrono sul thread principale** con `Image.load_from_file` e convertito con `ImageTexture.create_from_image`: niente atlas, mipmap, compressione o cache su disco.
- **Animazioni**: viene caricato solo il fotogramma `-0`, quindi lighting, hit burst e note animate non sono animati.
- Scaler "Percy" per le code LN più alte di 4096 px: `get_used_rect`, ritaglio della fascia trasparente, resize.
- **Problema riportato dall'utente**: l'importazione è inefficiente e le skin ricreate dal `.osk` non assomigliano abbastanza all'originale. Va capito come ricostruirle fedelmente: posizionamento, scale, ancore, animazioni, colori, regole di fallback.

**Rendering: come funziona oggi.**
- Playfield in `_draw()` con `draw_rect` / `draw_texture_rect` / primitive vettoriali per cerchi e anelli del Tamburo, `queue_redraw()` ogni frame.
- Tema UI con StyleBoxFlat, icone generate da codice. Nessuno shader, nessun MultiMesh, nessun atlas.
- Target: telefoni Android di fascia media a 60/90/120 Hz e PC.

## Richieste di ricerca (una sezione del rapporto per ciascuna)

### 1. Wizard visivo dell'offset (nuova schermata a schermo intero)

Progetta una **schermata dedicata a tutto schermo che riproduce il gameplay reale**: lo stesso playfield, le stesse note che scendono, lo stesso SongClock e lo stesso input. Si preme "Inizia test" e parte una sequenza guidata che misura e propone gli offset.

- Confronta gli approcci dei giochi ritmici noti (osu! lazer, Etterna, Quaver, Rhythm Doctor, Project Sekai, beatmania IIDX, Arcaea, DJMAX) per la calibrazione **audio** (tocco a tempo con il suono) e **visiva** (allineamento di ciò che si vede), anche con metodi senza input come lo "slider di allineamento visivo".
- Indica come separare **latenza audio, latenza di input e latenza di display**, quali test servono per ciascuna e in che ordine.
- Statistica robusta: numero di battiti, scarto dei primi, mediana o media troncata, rilevazione di outlier, intervallo di confidenza, quando ripetere il test.
- UX passo passo (testi, feedback in tempo reale, anteprima prima di salvare, offset per dispositivo audio, ad esempio cuffie Bluetooth e speaker).
- Come riusare `ManiaPlayfield`/`TaikoPlayfield` e `SongClock` invece della logica separata attuale, così l'offset misurato è coerente con il gioco.

### 2. Problemi di offset: trovare la causa

Analizza le possibili cause di offset errato o instabile **nell'implementazione descritta sopra** e proponi una diagnosi e una correzione per ciascuna, ordinate per probabilità e impatto. Valuta almeno queste ipotesi:

1. **Bias della correzione asimmetrica** del ClockSmoother (10% avanti, 5% indietro): con campioni audio rumorosi l'orologio deriva sistematicamente in anticipo? Quanto, in ms? Quale filtro è migliore (simmetrico, PLL, regressione lineare sui campioni, filtro di Kalman, approccio di osu! lazer `DecouplingFramedClock` / `InterpolatingFramedClock`)?
2. **Granularità di `get_playback_position()`** e affidabilità di `get_time_since_last_mix()` e `get_output_latency()` su Windows (WASAPI) e Android (OpenSL/AAudio) in Godot 4.x. Riporta i valori reali, le issue note e i workaround.
3. **Ritardo dell'encoder MP3** (encoder delay/padding LAME, circa 20–50 ms): il decoder di Godot lo compensa (tag LAME/Xing)? Come lo gestiscono osu! stable (BASS) e lazer, e quale offset universale applicano le mappe osu! per gli mp3?
4. **Latenza dell'input**: Godot consegna gli eventi una volta per frame. Considera `Input.use_accumulated_input`, l'agile event flushing (`input_devices/buffering/agile_event_flushing` su Android), il timestamp dell'evento se disponibile, e il polling a frequenza superiore al frame rate. Stima l'errore a 60/120 Hz e indica come compensarlo.
5. **Latenza di display**: vsync, triple buffering e renderer Mobile. Quanto anticipare il disegno e come stimarlo per dispositivo?
6. **Coerenza** tra l'orologio della calibrazione attuale (tempo di sistema) e il SongClock del gioco.
7. **Offset con rate diverso da 1**, pitch shift (latenza FFT) e lead-in all'avvio (`player.play(t + latenza)`).
8. Offset globale, per mappa e per dispositivo audio: quale modello dati serve.

Per ogni ipotesi: come verificarla con uno strumento o test da aggiungere (log dei campioni, grafico drift, registrazione audio in loopback, test automatici con clock sintetico), e la correzione proposta in GDScript/Godot.

### 3. Importazione skin `.osk`: efficienza e ricostruzione fedele

- **Specifica completa** del rendering di una skin osu!mania 4K e osu!taiko a partire da skin.ini e dalle immagini:
  - posizioni e scale (sistema 480/768 px, `@2x`, ColumnStart/Width/Spacing, HitPosition, ScorePosition, ComboPosition, LightPosition, StageLeft/Right/Bottom/Hint, `mania-stage-*`, WidthForNoteHeightScale, NoteBodyStyle, KeysUnderNotes, UpsideDown);
  - ancore e origini di ogni sprite;
  - animazioni (`-0..-n`, AnimationFramerate, LightFramePerSecond, lighting N/L, hit burst);
  - colori ([Colours], ColourColumnLine, ColourLight, ColourHold, Colour1..4);
  - regole di fallback quando un elemento manca, versioni (`Version: latest`).
  
  Usa come riferimento il **sorgente di ppy/osu** (ad esempio `osu.Game.Rulesets.Mania/Skinning/Legacy/*`, `LegacyManiaSkinConfiguration`, `osu.Game.Rulesets.Taiko/Skinning/Legacy/*`) e la osu-wiki "Skinning". Riscrivi le regole in parole tue, senza copiare codice.
- **Pipeline di importazione efficiente in Godot 4.8**:
  - decodifica PNG su WorkerThreadPool;
  - creazione delle texture sul thread principale o thread-safe;
  - atlas o `AtlasTexture`;
  - mipmap e compressione (ETC2/ASTC su mobile, `Image.compress`);
  - cache convertita su disco (`.res`/`.ctex`) per non ridecodificare a ogni avvio;
  - caricamento pigro, limiti di memoria texture su mobile;
  - gestione di immagini enormi (code LN alte 40.000 px).
- Un **piano di test di fedeltà**: confronto visivo con screenshot di riferimento, skin di prova con casi limite.

### 4. Piano di ottimizzazione della grafica

- Raccomandazioni concrete per il rendering 2D in Godot 4.8 su mobile:
  - `_draw()` con `queue_redraw` per frame, oppure MultiMeshInstance2D o CanvasItem batching (stato del batching 2D in Godot 4.x);
  - atlas, draw call, overdraw, shader per glow/kiai/hit;
  - Renderer Mobile o Compatibility su Android;
  - 120 Hz (`DisplayServer.window_set_vsync_mode`, `Engine.max_fps`, `physics_ticks`);
  - risoluzione dinamica e `scaling_3d` non pertinenti in 2D: cosa invece funziona.
- Come rendere più belli e "premium" gli elementi procedurali attuali (note, recettori, effetti di colpo, sfondo) senza asset esterni: shader SDF, gradienti, particelle GPU, motion trail.
- Strumenti di profilazione in Godot 4.8 (profiler, monitor di rendering, `RenderingServer.get_rendering_info`, Android GPU Inspector) e metriche obiettivo (frame time, draw call, jitter).

### 5. Revisione per l'ottimizzazione generale del gioco (se necessaria)

- Checklist dei punti caldi tipici di un gioco ritmico in GDScript:
  - allocazioni per frame, cicli su tutte le note invece di finestre attive, `Dictionary`/`Array` non tipizzati;
  - parsing e caricamento sul thread principale, garbage di stringhe, segnali per nota;
  - JSON dei punteggi che cresce (oggi salviamo tutti gli eventi di ogni partita in un unico `scores.json`).
- Quando conviene passare porzioni a GDExtension/C++ o C#, e quando non conviene.
- Avvio dell'app e caricamento della libreria con centinaia di mappe.
- Priorità: cosa fare subito, cosa dopo, cosa è inutile.

## Formato del rapporto richiesto

1. **Sintesi esecutiva**: massimo 10 punti, con le 3 azioni più importanti.
2. Una sezione per ognuna delle 5 richieste, con questa struttura:
   - stato dell'arte;
   - diagnosi applicata al nostro codice;
   - proposta;
   - passi d'implementazione in Godot 4.8 (API e impostazioni di progetto per nome);
   - test e metriche;
   - rischi.
3. **Piano d'implementazione ordinato** in iterazioni (ognuna con obiettivo, file probabilmente coinvolti tra quelli citati sopra, criteri di accettazione misurabili).
4. **Tabella delle costanti e dei valori numerici** proposti (soglie, latenze, dimensioni texture), ciascuno con la fonte.
5. **Bibliografia** con link.

## Vincoli

- Godot 4.8 e GDScript, tipizzazione statica; logica pura testabile separata dai nodi.
- Niente asset, nomi o testi di osu! o di altri giochi nell'interfaccia; compatibilità dei formati sì. Le skin `.osk` le importa l'utente.
- Target principale Android (fascia media), PC secondario.
- Se una fonte è incerta o datata (Godot 3 contro 4), dillo esplicitamente.
