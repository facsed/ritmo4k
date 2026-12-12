# Prompt per Gemini Deep Research — Ritmo4K, versione 0.4

> Copia tutto il testo sotto la riga e incollalo in Gemini con Deep Research attivo.

---

## Ruolo e obiettivo

Agisci come un ingegnere senior di giochi ritmici. Sei esperto di:
- Godot 4 e GDScript;
- UI per il mobile gaming;
- formati di chart osu!mania, osu!taiko e StepMania/Etterna (`.sm`, `.ssc`);
- rendering delle skin.

Devi produrre un **rapporto tecnico di ricerca con piano d'implementazione** per la prossima iterazione (0.4) di un gioco ritmico esistente, **Ritmo4K**. Il rapporto andrà a un team di **agenti di programmazione che lavorano in parallelo**, quindi deve contenere:
- raccomandazioni concrete, verificabili e applicabili a Godot 4.8 / GDScript;
- fonti citate (documentazione Godot, sorgenti di ppy/osu, etternagame/etterna, stepmania/stepmania, osu-wiki, issue GitHub);
- per ogni proposta: perché, come (passi e API Godot precise), come testarla, rischi;
- un'**organizzazione dei compiti multi-agente** (vedi la sezione 9).

Rispondi in **italiano**. Dove una fonte è incerta o datata, dillo.

## Contesto: stato attuale (dicembre 2026, versione 0.3)

**Cos'è.** Gioco ritmico originale per Android (target principale) e PC, in **Godot 4.8-stable + GDScript** con tipizzazione statica. Renderer *Mobile*, viewport 1280×720 `canvas_items`/`expand`, orientamento orizzontale. Due modalità:
- **4K**: 4 colonne, compatibile con osu!mania 4K;
- **Tamburo**: compatibile con osu!taiko.

Legge `.osu`, `.osz` e `.osk`. Grafica e suoni integrati sono procedurali e originali; le skin `.osk` le importa l'utente.

**Architettura a 3 livelli a dipendenza unidirezionale:**
- **`src/core/`**: logica pura su RefCounted, testata headless.
  - Parser `.osu`, `HitWindows`, `ManiaRuleset`/`TaikoRuleset` con finestre attive (`get_visible_range`, `on_seek`).
  - `ScoreProcessor`, `ModSystem`, `OffsetConfig` (offset audio per profilo di dispositivo, visivo per frequenza di refresh, per mappa), `CalibrationStats`.
  - Modelli delle skin: `ManiaSkinSpec`/`TaikoSkinSpec`, `ManiaLayout`/`TaikoLayout`, atlas MaxRects.
- **`src/runtime/`**:
  - `SongClock`, con filtro alpha-beta simmetrico e tempi distinti: giudizio, visivo, grezzo;
  - `TouchInputRouter`: tocchi, tastiera e mouse come dito su PC. Gestisce le zone di tocco e i `blocked_rects`; lavora in `_input()` e consuma l'evento con `set_input_as_handled`;
  - `SkinLoader`: import asincrono con atlas da 2048 px, mipmap, cache su disco e ritaglio delle parti trasparenti prima dell'upload;
  - `BeatmapLibrary`: cache binaria, scansione incrementale, ricerca fuzzy;
  - archivio punteggi `scores_index.json` (JSON Lines) più replay compressi per partita.
- **`src/gameplay/`**:
  - `ManiaPlayfield` e `TaikoPlayfield`. Con skin importata disegnano dall'atlas con `draw_texture_rect_region`; con la skin integrata usano forme SDF in un MultiMesh con shader `canvas_item`;
  - HUD (punteggio, accuratezza, combo disegnata con `draw_string` e il font di default del tema), barra errori, pausa, pratica A-B con pannello in alto in orizzontale, overlay delle prestazioni.
- **`src/ui/`**:
  - tema procedurale;
  - hub con una card "Continua" che porta al song select sull'ultima mappa giocata;
  - song select con lista a inerzia, anteprima audio e **anteprima del chart** (`ChartPreviewWidget`: un playfield in `preview_mode` guidato con `set_time()`, senza giudizi);
  - risultati, impostazioni, wizard di calibrazione in 3 fasi, importazione.
- 313 test unitari, smoke test in autoplay su ogni mappa, golden render dei playfield.
- I punteggi locali per mappa esistono già (`best_scores`, indice per mappa), ma **non c'è una classifica durante la partita**.

## Richieste (una sezione del rapporto per ciascuna)

### 1. Note lunghe (LN) con teste non rettangolari

**Problema riportato dall'utente.** La testa della LN viene disegnata sopra il corpo. Con note a barra va bene. Con note a **cerchio** invece si vede il corpo rettangolare largo quanto la colonna, il cerchio della testa sopra, e il corpo che esce dai lati del cerchio.

**Ipotesi da verificare:**
- (a) Il ritaglio delle parti trasparenti fatto all'import: se si ritaglia `mania-noteXL` e lo si stira poi a tutta la colonna, si perdono i margini trasparenti che nella skin originale restringevano il corpo.
- (b) Larghezza, ancore o scala di corpo e coda calcolate male rispetto alla testa.
- (c) L'ordine di disegno o la coda (`noteT`) non gestiti come fa il client di riferimento.

**Cosa chiedo:**
- Come il client di riferimento (osu! lazer `LegacyBodyPiece`/`LegacyHoldNoteHeadPiece`/`LegacyHoldNoteTailPiece` e stable) disegna testa, corpo e coda:
  - larghezza e ancore;
  - NoteBodyStyle (stretch/repeat);
  - `WidthForNoteHeightScale`;
  - corpo che parte dal centro della testa;
  - coda capovolta;
  - corpo durante la tenuta e dopo il rilascio (colore e opacità).
- Regole per un **ritaglio sicuro** in un atlas: conservare l'offset e la dimensione originale (stile `AtlasTexture.margin` / "trim rect"), cioè disegnare con il rettangolo originale.
- Anche per la **skin integrata**: come fare LN belle con teste rotonde, ad esempio con corpo più stretto della testa e terminale arrotondato in SDF.
- Casi di test visivi.

### 2. Wizard dell'offset che non risponde (bug)

**Problema riportato dall'utente.** Il wizard si apre e preseleziona il profilo audio delle impostazioni, ma **non si può selezionare né premere nulla**; funziona solo Esc (esci senza salvare).

**Implementazione attuale.** Il wizard crea un `TouchInputRouter` figlio con `mouse_as_touch = true` su PC. Il router intercetta in `_input()`, quindi prima della GUI, ogni clic sinistro che non cade in `blocked_rects`, e lo consuma. I `blocked_rects` (pannello, striscia, pulsante indietro) vengono ricalcolati al cambio di layout. I pulsanti sono `Button` dentro un pannello con contenuto scorrevole.

**Ipotesi:**
- i `blocked_rects` sono calcolati prima che il pannello abbia posizione e dimensione definitive, oppure in coordinate diverse da quelle dell'evento (viewport contro finestra con stretch `expand`);
- il router è attivo anche nella fase 0, dove non serve.

**Cosa chiedo:**
- L'ordine di propagazione dell'input in Godot 4.8: `_input`, GUI, `_shortcut_input`, `_unhandled_input`.
- Il pattern corretto per far convivere zone di gioco a tutto schermo e controlli GUI:
  - router in `_unhandled_input` o `_gui_input` su un Control a tutto schermo con `mouse_filter`;
  - oppure il router attivo solo nelle fasi di gioco;
  - oppure `Viewport.gui_get_hovered_control()`.
- Pro e contro di ciascun approccio per latenza e touch multipunto.
- Test automatici che simulino clic e tocchi sui pulsanti, ad esempio con `Input.parse_input_event` e controllo che il segnale `pressed` arrivi.
- UX da rivedere eventualmente: tasti grandi, navigazione da tastiera e controller, focus.

### 3. Anteprima del chart con autoplay nel song select

**Desiderio.** Scorrendo la lista, l'anteprima non deve mostrare solo le note che scendono senza essere colpite. Deve mostrare un **autoplay**:
- colpi perfetti con i recettori che si illuminano;
- esplosioni o lighting;
- combo che sale;
- giudizio massimo (il nostro "MAX", l'equivalente di "marvelous") a schermo;
- sincronizzata con l'audio di anteprima che parte dal `PreviewTime`.

**Cosa chiedo:**
- Architettura: usare un vero `Ruleset` con un `AutoplayDriver` sul tempo dell'anteprima, oppure "giudizi finti" generati direttamente dagli oggetti, che è più leggero.
- Come gestire il salto a `PreviewTime` (stato iniziale con combo coerente o da zero), il loop dell'anteprima e i cambi rapidi di selezione.
- Costo su mobile con la lista che scorre: limiti di frame time, `SubViewport` o disegno diretto, pausa quando non è visibile.
- Come fanno altri client (osu! lazer, Quaver, Etterna, Malody) nella selezione brani.
- Test: determinismo, nessuna allocazione per frame.

### 4. Font della combo (e numeri di gioco) più belli

**Desiderio.** Il font di default della combo non piace all'utente. Lo stile dev'essere da **mobile gaming**: numeri grandi, spessi, leggibili, con carattere.

**Cosa chiedo:**
- Font **open source con licenza compatibile** (OFL/Apache) adatti a numeri di gioco, con link e licenza. Esempi da valutare: famiglie condensed/heavy, display arrotondati, mono per i numeri. Indica quali includono cifre tabulari.
- Come usarli bene in Godot 4.8:
  - `FontFile` e `FontVariation` (spessore, spaziatura);
  - MSDF (`multichannel_signed_distance_field`) per scalare senza sgranare;
  - outline e ombra;
  - cifre a larghezza fissa per evitare tremolii.
- Animazioni della combo: pop di scala al colpo, colore per soglie, rottura della combo, cache del testo.
- Alternative: cifre disegnate proceduralmente (SDF) per uno stile unico.
- Coerenza con il resto della UI e con le skin importate (se una skin ha cifre `score-*`/`combo-*`, usare quelle).

### 5. Importare chart e pack di Etterna (StepMania)

**Desiderio.** Poter giocare i chart e i **pack** della comunità Etterna in 4K.

**Cosa chiedo:**
- **Formato** `.sm` e `.ssc`, spiegato in parole tue:
  - tag (`#OFFSET`, `#BPMS`, `#STOPS`, `#DELAYS`, `#WARPS`, `#SPEEDS`, `#SCROLLS`, `#FAKES`, `#TIMESIGNATURES`, `#TICKCOUNTS`);
  - sezioni `#NOTES` (dance-single 4K, difficoltà, misure e suddivisioni: 4/8/12/16/24/32/48/64/192);
  - tipi di nota (1, 2/3 hold, 4 roll, M mina, F fake, L lift);
  - timing per chart nel `.ssc`;
  - conversione robusta da beat a ms con BPM variabili, stop e warp;
  - errori comuni (offset negativi, BOM, fine riga, file malformati).
- **Mappatura sul nostro modello**:
  - note normali e lunghe;
  - roll (trattarli come LN?);
  - mine (supportarle o ignorarle?);
  - offset `#OFFSET` e convenzioni sul "global offset" di Etterna/StepMania (ad esempio lo scarto di circa 9 ms tra ITG e altre comunità);
  - SV contro `#SCROLLS`/`#SPEEDS`;
  - banner e background.
- **Pack**: struttura delle cartelle (`Pack/Song/*.sm` più audio e immagini), importazione da `.zip`/`.rar`/`.7z` (cosa è fattibile in Godot senza librerie native), metadati del pack, raggruppamento nel song select.
- **Etterna in particolare**:
  - chartkey;
  - sistema di valutazione MSD e skillset;
  - giudizio Wife3 (curva e finestre);
  - "J4"/"J5"/"J7".
  
  Dire cosa ha senso replicare in modo originale (ad esempio una modalità di giudizio alternativa) e cosa no.
- **Aspetti legali e di licenza**: i chart dei pack sono contenuti della comunità con audio protetto. Proponi un flusso in cui è l'utente a importare file suoi, come per `.osz`, senza download integrati da server terzi, a meno che non siano chiaramente consentiti. Licenze di Etterna e StepMania se si consulta il loro codice: riscrivere, non copiare.
- Test: corpus di file `.sm`/`.ssc` sintetici con casi limite, confronto dei tempi in ms con un riferimento.

### 6. Menu della modalità pratica in verticale

**Desiderio.** Oggi il pannello "Pratica" (punto A, punto B, velocità, ripeti) sta in alto in orizzontale e copre parte del campo e la futura classifica. L'utente lo vuole **verticale, sul lato destro, centrato**.

**Cosa chiedo:**
- Layout responsive, da 16:9 a 21:9 e su tablet 4:3, con safe area e notch.
- Dimensioni dei bersagli touch (linee guida Material/Apple, ≥ 48 dp).
- Comprimibile o espandibile.
- Come non sovrapporsi alle zone di tocco del 4K e del Tamburo (che lì sono `blocked_rects`).
- Riferimenti di UX da giochi mobile.

### 7. Classifica dei punteggi locali durante la partita

**Desiderio.** Una classifica visibile **mentre si gioca il chart**, come quella dei client desktop noti:
- i migliori punteggi locali della mappa a lato;
- il proprio punteggio live che sale e sorpassa le posizioni con un'animazione;
- grafica e font **orientati al mobile gaming**.

**Cosa chiedo:**
- Che dati mostrare (posizione, punteggio, accuratezza, combo massima, mod, data) e come confrontare in modo equo le partite con mod o rate diversi.
- Calcolo live del confronto:
  - punteggio attuale contro punteggio finale altrui;
  - oppure "punteggio al tempo t" ricavato dai replay salvati (`replays/<id>.r4k` contiene gli eventi) per un confronto alla pari durante il brano.
  
  Costo e prestazioni.
- Posizionamento (lato sinistro, compatibile con il menu pratica a destra), comportamento in pausa e in pratica, opzione per nasconderla.
- Animazioni del sorpasso senza allocazioni per frame.
- Predisposizione futura per classifiche online, senza implementarla ora.

### 8. "Continua" dell'hub trasformato in player musicale (widget stile app musicale)

**Desiderio.** La card "Continua" dell'hub va trasformata in un **player della musica di sottofondo**, come il widget di un'app di streaming:
- copertina (sfondo della mappa);
- titolo e artista;
- play/pausa;
- barra di avanzamento;
- l'ultima canzone giocata che suona in loop nell'hub;
- tocco sulla card per andare al song select su quella mappa (la funzione attuale di "Continua").

**Cosa chiedo:**
- Architettura di un **servizio musicale globale** (autoload) che sopravvive ai cambi di schermata:
  - passaggio dalla musica dell'hub all'anteprima del song select, con dissolvenze;
  - priorità rispetto al gameplay e al wizard;
  - ripresa dal punto giusto.
- Opzionale: brano precedente e successivo dalla cronologia.
- Integrazione con il sistema: controlli media di Android (MediaSession) e Windows (SMTC). Indica se fattibili da Godot senza plugin nativi; altrimenti dire che sono "fase futura".
- Gestione del focus audio su Android (chiamate, altre app), pausa all'uscita in background.
- UX e design del widget (stati, animazioni, accessibilità), con riferimenti.

### 9. Organizzazione multi-agente del lavoro

Il lavoro sarà eseguito da **più agenti di programmazione in parallelo**:
- ognuno in un git worktree separato;
- con un perimetro esclusivo di file;
- un orchestratore che fa i merge e passa un quality gate (test unitari, smoke test, golden render).

**Cosa chiedo:**
- Una proposta di **suddivisione in stream** (ad esempio: LN e rendering; wizard e input; anteprima con autoplay e classifica live; font e HUD; import StepMania/Etterna; hub e player musicale; menu pratica). Per ogni stream:
  - obiettivo;
  - file e cartelle probabilmente coinvolti (tra quelli citati sopra);
  - dipendenze dagli altri stream;
  - criteri di accettazione misurabili;
  - test da scrivere.
- **Ordine in ondate**: cosa può partire subito in parallelo, cosa dipende da cosa (ad esempio il font della combo serve sia all'HUD sia alla classifica), e quali contratti o API concordare prima (ad esempio l'API di un servizio musicale, o gli eventi di autoplay riusabili tra anteprima e classifica).
- Rischi di conflitto tra stream (file condivisi come `gameplay_screen.gd`, `main_hub.gd`, impostazioni) e come evitarli.
- Una **fase finale di QA** con la checklist dei controlli manuali su PC e Android.

## Formato del rapporto richiesto

1. **Sintesi esecutiva**: massimo 10 punti, con le 3 azioni più importanti.
2. Una sezione per ciascuna delle richieste 1–8, ognuna con:
   - stato dell'arte;
   - diagnosi applicata al nostro codice;
   - proposta;
   - passi in Godot 4.8 (API e impostazioni per nome);
   - test;
   - rischi.
3. La sezione 9: piano multi-agente con stream, ondate e dipendenze, in forma di tabella più l'elenco dei contratti da concordare.
4. **Tabella delle costanti** proposte (dimensioni, durate delle animazioni, soglie, finestre di giudizio), ciascuna con la fonte.
5. **Bibliografia** con link.

## Vincoli

- Godot 4.8 e GDScript con tipizzazione statica. Logica pura testabile separata dai nodi. Niente nodi per nota durante la partita (pool o `_draw`).
- **Originalità**: niente asset, nomi o testi di osu!, Etterna, StepMania, Malody, Taiko no Tatsujin nell'interfaccia. Compatibilità dei formati sì. Font solo con licenza libera e compatibile con la distribuzione su store.
- Target principale Android di fascia media (60/90/120 Hz), PC secondario.
- Nessuna dipendenza da plugin nativi senza segnalarlo esplicitamente come opzionale.
