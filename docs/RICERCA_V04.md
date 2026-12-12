Ritmo4K v0.4: Rapporto tecnico di ricerca e piano d'implementazione multi-agente
Questo rapporto definisce la diagnosi tecnica, le soluzioni architetturali per Godot 4.8-stable (rilasciato il 10 dicembre 2026)1 e il piano operativo parallelo per gli 8 stream di sviluppo dell'iterazione 0.4 di Ritmo4K. Ogni proposta rispetta rigorosamente i vincoli del progetto: target primario Android di fascia media a 60/90/120 Hz con renderer Mobile e viewport 1280×720 (canvas_items/expand), architettura unidirezionale a tre livelli (src/core/, src/runtime/, src/gameplay/ + src/ui/), GDScript con tipizzazione statica, zero nodi per singola nota in gameplay, nessuna dipendenza obbligatoria da plugin nativi e completa originalità di asset e interfaccia3.
Sintesi esecutiva
Le dieci conclusioni operative principali per la release 0.4 sono elencate di seguito; le prime tre costituiscono le azioni prioritarie ad alto impatto da sbloccare per prime.
[Priorità 1] Conservare trim_offset e orig_size nell'atlas e rifattorizzare il rendering delle note lunghe (LN): il ritaglio dei pixel trasparenti operato da SkinLoader elimina il padding laterale intenzionale delle texture mania-noteXL, stirando il corpo a piena colonna oltre le teste circolari. Preservare il rettangolo originale per ogni voce dell'atlas e ancorare il corpo al centro di testa e coda risolve il difetto su tutte le skin .osk e abilita una capsula SDF rastremata nella skin integrata3.
[Priorità 2] Rimuovere l'intercettazione bloccante di TouchInputRouter dal wizard di calibrazione: il router consuma i clic sinistri in _input() (prima della GUI) mentre i blocked_rects risultano non ancora stabilizzati o disallineati sotto stretch expand3. Spostare il router su _unhandled_input(), disattivarlo nelle fasi non interattive e filtrare il multi-touch tramite un registro dinamico di Control elimina il blocco senza introdurre frame di latenza.
[Priorità 3] Concordare 8 contratti statici in Wave 0 prima di aprire i worktree paralleli: fissare le firme di AtlasEntry, TouchInputRouter, GameTypography, MusicService, PreviewAutoplayController, LeaderboardProvider, ChartData e i margini del playfield permette di eseguire 5 stream in parallelo in Wave 1 e 3 in Wave 2, concentrando i file condivisi (gameplay_screen.gd, settings_screen.gd, project.godot) in un unico stream I di Wave 33.
Anteprima chart con autoplay a zero allocazioni nel song select: un controller puro RefCounted in src/core/ con cursore O(1) e ricerca binaria su seek() guida ChartPreviewWidget sul tempo audio reale da PreviewTime con disegno diretto clippato (clip_contents = true), evitando il render pass aggiuntivo di un SubViewport continuo su GPU mobile3.
Tipografia mobile-gaming in MSDF con cifre tabulari (tnum): adottare font a licenza aperta con supporto tnum documentato (Rubik variabile o Barlow Condensed / Exo 2, verificando OFL.txt e get_supported_feature_list() all'import)8, configurando msdf_pixel_range >= 2 × outline_size, preload dei glifi numerici e divieto assoluto di variation_embolden su MSDF12.
Parser .sm/.ssc scritto da zero e import pack .zip con preset +9 ms: riscrivere integralmente in GDScript il lexer MSDfile e la conversione beat→ms (#OFFSET, #BPMS, #STOPS, #DELAYS, #WARPS, #SCROLLS, #SPEEDS, #FAKES, split timing .ssc)15. Usare ZIPReader integrato in Godot 4.8 per i pack .zip17, gestire .rar/.7z con avviso utente esplicito (niente plugin nativi in v0.4) e offrire una compensazione configurabile per il bias storico ITG di +9 ms18.
Flusso import "bring your own files" e modalità di precisione originale: importare i pack solo da file locali dell'utente; evitare il porting di MinaCalc in GDScript in v0.420, sostituendolo con #METER e densità NPS nativa, un hash di contenuto canonico ispirato al principio del ChartKey21 e una modalità originale "Precisione Stretta" priva di nomenclatura di terze parti3.
Menu pratica verticale sul lato destro con target ≥ 48 dp e safe area 4.8: spostare il pannello sul margine destro centrato verticalmente e renderlo collassabile in una linguetta compatta, usando DisplayServer.get_display_safe_area() e screen_get_dpi() per rispettare i 48×48 dp di Material Design e i 44×44 pt di Apple HIG da 4:3 a 21:922.
Classifica locale live a sinistra con pacing al tempo t dai replay .r4k: pre-campionare al caricamento della mappa i top 10 replay locali in PackedInt32Array (~43 KB in RAM, avanzamento O(1) per frame), animando i sorpassi con smorzamento indipendente dal refresh rate su un pool fisso a zero allocazioni3.
Autoload MusicService a doppio deck con gestione lifecycle Android: trasformare la card "Continua" dell'hub in un widget player collegato a un servizio audio globale con priorità (Gameplay > Wizard > SongSelect > Hub), crossfade morbido e pausa automatica su NOTIFICATION_APPLICATION_PAUSED26. Android MediaSession e Windows SMTC restano classificati come estensioni native opzionali di fase futura28.
1. Note lunghe (LN) con teste non rettangolari
Stato dell'arte
Nel client di riferimento osu!mania (sia stable sia lazer), una nota lunga è composta da tre elementi grafici per corsia configurabili nella sezione [Mania] di skin.ini: testa (mania-note*H / NoteImage#H), corpo (mania-note*L / NoteImage#L) e coda (mania-note*T / NoteImage#T)5. Secondo le guide di riferimento dello skinning mania (Skinship), i centri verticali della testa e della coda sono allineati rispettivamente all'inizio e alla fine del corpo, così che la testa disegnata sopra la giunzione copra l'estremità iniziale del corpo5. Le immagini delle note vengono adattate orizzontalmente a ColumnWidth5, mentre il parametro WidthForNoteHeightScale consente di regolare lo spessore verticale delle note (valori maggiori aumentano l'altezza/spessore)5; va notato che la trasposizione di WidthForNoteHeightScale da stable a lazer ha generato divergenze tracciate in ppy/osu#26907 (chiusa come duplicato di #24664)36.
Il comportamento verticale del corpo è governato da NoteBodyStyle con tre valori documentati in ppy/osu#35502 e nei wiki della comunità5: 0 stira (stretch) NoteL tra NoteH e NoteT; 1 ripete (tile) NoteL dalla coda verso la testa (ritagliando l'eventuale resto in alto, default di stable e fondamento delle "Percy LN", dove gli autori creano texture del corpo alte fino a 40.000 px con parte superiore trasparente per evitare ripetizioni visibili e accorciare visivamente la fine della LN)5; 2 ripete NoteL dalla testa verso la coda5. Anche osu! lazer ha incontrato regressioni su NoteBodyStyle documentate in ppy/osu#3550238. Per quanto riguarda la coda (NoteT), molte skin moderne impiegano una texture 1×1 trasparente integrando la chiusura nel corpo5; per il ribaltamento verticale in upscroll intervengono UpsideDown e NoteFlipWhenUpsideDown (con l'eccezione storica delle skin con Version < 2.5, che in stable non venivano ribaltate in upscroll, come discusso dai maintainer in ppy/osu#28373)5.
Sull'ordine di disegno (z-order), stable impila i corpi e le code delle LN sotto le note successive per non oscurare la lettura dei pattern adiacenti (in lazer il comportamento opposto è stato segnalato come difetto di giocabilità in ppy/osu#22272)39, mentre KeysUnderNotes (0 o 1) controlla se i recettori stanno dietro o davanti alle note31. Quando una LN viene persa o rilasciata anticipatamente, il corpo si oscura; in lazer un bug di mancato reset dello stato nel pool causava l'oscuramento indebito di LN non ancora colpite (ppy/osu#29223, risolto nel PR #37008 / release 2026.401.0-lazer)42. Nota sulla copertura delle fonti: il codice C# letterale di LegacyBodyPiece.cs, LegacyHoldNoteHeadPiece.cs e LegacyHoldNoteTailPiece.cs (in particolare l'esatta logica di flip della coda in downscroll e i coefficienti RGB/alpha precisi di tenuta/rilascio) non è risultato direttamente accessibile negli estratti disponibili; i moltiplicatori cromatici proposti sotto rappresentano pertanto valori progettuali da validare sui golden render rispetto a skin .osk reali.
Diagnosi applicata al nostro codice
Incrociando le tre ipotesi con l'architettura attuale di Ritmo4K (SkinLoader + ManiaLayout + ManiaPlayfield)3, emerge una causa primaria confermata (ipotesi a) associata a due concause geometriche (ipotesi b e c).
La causa primaria risiede nel ritaglio distruttivo delle parti trasparenti eseguito da SkinLoader prima del packing MaxRects nell'atlas da 2048 px3. Nelle skin osu!mania a note circolari, gli autori disegnano mania-noteXL.png sulla stessa larghezza di tela della testa circolare (ad esempio 128 px), riempiendo però solo la fascia centrale (ad esempio 72 px) e lasciando 28 px trasparenti per lato. Eliminando quei margini trasparenti senza registrarne offset e dimensioni originali, e disegnando la sub-regione con draw_texture_rect_region() sull'intera column_width, il corpo viene stirato orizzontalmente al 100% della colonna, sporgendo inevitabilmente ai lati del cerchio della testa3.
A ciò si aggiungono due concause: l'ancoraggio del corpo al bordo inferiore del rettangolo della testa anziché al suo centro y_head_center — che lascia spigoli rettangolari esposti attorno alla curvatura inferiore del cerchio5 — e l'assenza di una separazione in passaggi di disegno (corpi/code prima di teste/tap) combinata con la gestione incompleta di NoteBodyStyle e NoteT38.
Proposta
La soluzione si articola in quattro interventi coordinati tra SkinLoader, ManiaLayout e ManiaPlayfield.
1. Ritaglio sicuro dell'atlas (TrimRect esplicito): ogni voce AtlasEntry in src/core/skin/ (e nella cache su disco di SkinLoader) deve conservare, oltre al rettangolo impacchettato region: Rect2i, le dimensioni originali del PNG orig_size: Vector2i, l'offset della porzione opaca trim_offset: Vector2i e un flag is_empty: bool per gli asset totalmente trasparenti (come le NoteT 1×1 trasparenti31), riproducendo la semantica di AtlasTexture.margin4. Quando ManiaPlayfield proietta un elemento su un rettangolo logico dest_rect (di larghezza column_width), calcola la scala scale = dest_rect.size / Vector2(entry.orig_size) e ricava il rettangolo di disegno effettivo draw_rect = Rect2(dest_rect.position + Vector2(entry.trim_offset) * scale, Vector2(entry.region.size) * scale). In questo modo, qualunque margine trasparente laterale o verticale della skin originale viene preservato al pixel senza sprecare spazio nell'atlas.
2. Geometria di corpo, testa e coda + NoteBodyStyle: la testa e la coda vengono dimensionate preservando l'aspect ratio di orig_size rispetto a column_width (o scalate verticalmente tramite WidthForNoteHeightScale quando > 033). Il corpo si estende esattamente da y_start = y_head_center (oppure y_hitline mentre la LN è attivamente tenuta) fino a y_end = y_tail_center5; se la durata residua produce y_start <= y_end (in downscroll), il corpo non viene disegnato. Per NoteBodyStyle = 0 si esegue un singolo draw_texture_rect_region(); per 1 (tiling dalla coda alla testa) e 2 (dalla testa alla coda)38 si itera per tile di altezza tile_h = orig_body_h * (column_width / orig_body_w) tagliando l'ultimo frammento tramite src_rect, evitando TextureRect.STRETCH_TILE che in Godot non supporta AtlasTexture con margin non nullo45. Se NoteT esiste e !is_empty, viene centrata su y_tail_center applicando il ribaltamento verticale coerente con UpsideDown, NoteFlipWhenUpsideDown e Version >= 2.55.
3. Ordine di disegno a 3 passaggi e stato visivo: in ManiaPlayfield._draw() il rendering viene separato in tre passaggi sequenziali: prima tutti i corpi e le code delle LN visibili (così da restare sempre sotto le note successive39), poi tutte le teste LN e le note tap normali, infine recettori (quando KeysUnderNotes == 031) e hit lighting. La modulazione cromatica del corpo distingue tre stati progettuali: Color(1.0, 1.0, 1.0, 1.0) in arrivo, Color(1.12, 1.12, 1.12, 1.0) in tenuta attiva e Color(0.45, 0.45, 0.45, 0.65) dopo rilascio anticipato o head-miss, con reset esplicito dello stato visivo su ogni on_seek() o riutilizzo per scongiurare difetti analoghi a ppy/osu#2922342.
4. Skin integrata SDF per teste circolari: nella skin procedurale (MultiMeshInstance2D + shader canvas_item)3, le LN con testa rotonda usano una capsula verticale SDF arrotondata larga 0,60× il diametro della testa (body_width_ratio = 0.60), ancorata a y_head_center fino a y_tail_center con cappuccio semicircolare superiore e bordo luminoso da 2 px. Il tipo di primitiva (0 = tap/head, 1 = LN body), il rapporto d'aspetto locale e lo stato (idle/holding/dropped) sono codificati in INSTANCE_CUSTOM47, mantenendo il disegno a 1–2 draw call totali tramite due MultiMeshInstance2D ordinati (prima corpi, poi teste).
Passi in Godot 4.8
Estendere src/core/skin/atlas_entry.gd con orig_size: Vector2i, trim_offset: Vector2i, is_empty: bool e incrementare la costante di versione della cache disco di SkinLoader (es. ATLAS_CACHE_VERSION = 2) per rigenerare automaticamente le cache v0.3 prive di trim_offset.
Aggiornare src/core/skin/mania_skin_spec.gd per parsare NoteBodyStyle (int, default 138), WidthForNoteHeightScale (float, default 0.0), NoteFlipWhenUpsideDown (bool, default true), KeysUnderNotes (bool, default true31) e Version (float, default 2.748).
Modificare src/runtime/skin_loader.gd usando Image.get_used_rect() per ricavare trim_offset = used_rect.position e orig_size = img.get_size() prima del ritaglio; aggiungere un padding di 2 px con estrusione dei bordi tra le voci nell'atlas MaxRects per prevenire texture bleeding con i mipmap4.
Implementare la funzione pura compute_trimmed_dest_rect(dest_rect: Rect2, entry: AtlasEntry) -> Rect2 in src/core/skin/mania_layout.gd e ristrutturare ManiaPlayfield._draw() in tre passaggi con tiling manuale per NoteBodyStyle 1 e 2 via CanvasItem.draw_texture_rect_region()43.
Estendere lo shader canvas_item della skin integrata con una funzione SDF sd_capsule_vertical guidata da INSTANCE_CUSTOM47 su un MultiMeshInstance2D dedicato ai corpi disegnato prima del MultiMeshInstance2D delle teste46.
Test
Eseguire test unitari in src/core/ su compute_trimmed_dest_rect() con margini asimmetrici, texture quadrate e texture 1×1 vuote (is_empty == true), oltre al calcolo dei frammenti di tiling per NoteBodyStyle 0, 1 e 2.
Aggiungere alla suite golden render un caso con skin circolare sintetica avente NoteL con 25% di margine trasparente per lato (NoteBodyStyle = 0 e 1), asserendo 0 pixel del corpo fuori dal diametro della testa.
Aggiungere un golden render con tre LN affiancate (in arrivo, tenuta attiva, rilasciata/oscurata) più una nota tap subito sopra la coda per verificare z-order e modulazione colore.
Aggiungere golden render per la skin integrata SDF (capsula 0,60× in downscroll e upscroll) e per una LN ultra-corta da 30 ms (verifica assenza di rettangoli invertiti).
Rischi
Texture "Percy LN" fino a 40.000 px di altezza5: non possono essere impacchettate nell'atlas da 2048 px senza distorcere il rapporto tra porzione opaca e trasparente. Mitigazione: intercettare in SkinLoader i NoteL con orig_size.y > 2048, calcolare used_rect prima di qualsiasi ridimensionamento e gestirli come texture dedicata fuori dall'atlas (clamped a 4096 px preservando la frazione trim_offset.y / orig_size.y).
Bleeding lungo le giunzioni dei tile ripetuti con mipmap: su GPU mobile il filtro trilineare vicino al bordo della sub-regione può campionare texel adiacenti. Mitigazione: estrudere di 2 px il bordo delle regioni nell'atlas e applicare un inset di 0,5 px sulle coordinate src_rect verticali nei tile ripetuti.
2. Wizard dell'offset che non risponde (bug)
Stato dell'arte
In Godot 4.8 ogni InputEvent inviato dal DisplayServer al Viewport segue un ordine fisso di propagazione6. Prima viene chiamato Node._input(event) su tutti i nodi attivi: se uno di essi chiama Viewport.set_input_as_handled(), l'evento si ferma subito e non raggiunge mai la GUI6. Nel secondo stadio l'evento passa ai controlli GUI (Control._gui_input(event) e segnale gui_input), filtrati tramite Control.mouse_filter (MOUSE_FILTER_STOP, PASS, IGNORE), dove pulsanti e slider chiamano Control.accept_event()6. Nel terzo stadio i soli eventi InputEventKey, InputEventShortcut e InputEventJoypadButton non consumati passano a Node._shortcut_input(event), seguiti da _unhandled_key_input(event) e infine da Node._unhandled_input(event), stadio ufficialmente consigliato da Godot per gli input di gameplay a tutto schermo6.
Sul fronte mobile, va segnalata una sfumatura architetturale di lunga data (documentata originariamente nella issue del 2017 godotengine/godot#10039, fonte storica da verificare sempre sul target Godot 4.8 Android)52: i Control GUI elaborano i clic mouse (incluso l'evento mouse sintetizzato dal primo dito quando emulate_mouse_from_touch è attivo53), mentre gli eventi multi-touch grezzi InputEventScreenTouch e InputEventScreenDrag non vengono filtrati da Control.mouse_filter e continuano verso _unhandled_input()52. Inoltre, in _input() e _unhandled_input() la proprietà InputEventMouse.position è espressa nel sistema di coordinate del Viewport7, mentre i rettangoli effettivi dei Control dentro contenitori (ScrollContainer, VBoxContainer) si stabilizzano solo dopo il pass di layout successivo a _ready().
Diagnosi applicata al nostro codice
Il bug riportato — wizard che preseleziona il profilo ma ignora ogni clic/selezione rispondendo solo a Esc3 — discende direttamente da due fattori congiunti. Primo, TouchInputRouter è attivo come figlio del wizard già nella Fase 0 con mouse_as_touch = true su PC e intercetta ogni evento in _input(), cioè prima della GUI3: Esc funziona solo perché è un InputEventKey non catturato dalla logica mouse-as-touch. Secondo, se blocked_rects è calcolato prima della stabilizzazione del layout dello ScrollContainer, oppure in uno spazio di coordinate non coerente con il CanvasTransform sotto stretch canvas_items/expand3, il test di inclusione fallisce e il router consuma il clic sinistro chiamando set_input_as_handled(), impedendo al Button di riceverlo6.
Proposta
Il confronto tra i pattern disponibili in Godot 4.8 indica chiaramente un'architettura ibrida come unica opzione pienamente affidabile sia su PC sia su Android multi-touch:
Pattern
Latenza gameplay
Compatibilità GUI Mouse/PC
Compatibilità Multi-Touch Android
Verdetto
A. Router in _input() + blocked_rects statici (attuale)
Stesso frame
Fragile: starvation se i rect sono stale o disallineati3
Buona solo se rect sempre sincronizzati
Scartare
B. Router su Control fullscreen in _gui_input()
Stesso frame
Ottima via mouse_filter49
Insufficiente: InputEventScreenTouch non è filtrato dal sistema GUI multi-touch52
Scartare per Android
C. Controllo Viewport.gui_get_hovered_control()54
Stesso frame
Buona su mouse PC
Inaffidabile: nessun hover persistente per più dita simultanee
Solo ausiliario su PC
D. Router in _unhandled_input() + set_enabled() per fase + registro live Control bloccanti
Stesso frame (microsecondi dopo _input)
Completa: precedenza nativa alla GUI6
Completa: multi-touch grezzo in _unhandled_input() filtrato sui Control visibili
Raccomandato
Nel Pattern D il router passa da _input() a _unhandled_input() senza aggiungere alcun frame di latenza (tutti gli stadi di input si completano nello stesso tick prima di _process)6. Nel wizard, TouchInputRouter viene abilitato con set_enabled(true) esclusivamente nelle Fasi 1 e 2 (dove servono i tap ritmici) e disabilitato (set_process_unhandled_input(false)) in Fase 0 e nel riepilogo. Al posto di un array statico blocked_rects, il router mantiene un registro di riferimenti ai nodi Control (register_blocked_control / unregister_blocked_control): all'arrivo di un evento touch o mouse-as-touch, interroga on-demand ogni controllo visibile (ctrl.is_visible_in_tree()) proiettando il punto in coordinate locali con ctrl.make_canvas_position_local(event.position) e testando Rect2(Vector2.ZERO, ctrl.size).has_point(local_pos)55. Ciò elimina alla radice i bug di tempistica del layout e gli scarti da expand o animazioni di apertura.
Lato UX, tutti i pulsanti di selezione profilo e navigazione del wizard vanno portati a un'altezza minima di 56–64 px (≥ 48 dp su mobile25), impostando focus_mode = Control.FOCUS_ALL e call_deferred("grab_focus") sul controllo primario di ogni fase per supportare pienamente tastiera (Tab, Frecce, Invio, Esc) e controller50.
Passi in Godot 4.8
In src/runtime/touch_input_router.gd, spostare il gestore da _input(event: InputEvent) a _unhandled_input(event: InputEvent)6.
Aggiungere set_enabled(enabled: bool) -> void che aggiorna set_process_unhandled_input(enabled) e rilascia gli eventuali tocchi attivi quando disattivato.
Sostituire la gestione blocked_rects con _blocked_controls: Array[Control], metodi register_blocked_control(ctrl: Control) / unregister_blocked_control(ctrl: Control) e helper _is_point_blocked(viewport_pos: Vector2) -> bool basato su is_visible_in_tree() e CanvasItem.make_canvas_position_local()55.
Aggiungere in _unhandled_input() un controllo ausiliario per mouse_as_touch su PC che ignori l'evento se get_viewport().gui_get_hovered_control() restituisce un Control con mouse_filter == Control.MOUSE_FILTER_STOP49.
In src/ui/calibration_wizard.gd, attivare _touch_router.set_enabled(...) solo in Fase 1 e Fase 2, registrare pannello, pulsante Indietro e controlli persistenti, verificare che i contenitori decorativi di sfondo usino Control.MOUSE_FILTER_IGNORE49 e invocare call_deferred("grab_focus") sul pulsante principale all'ingresso di ogni fase50.
Test
Creare tests/ui/test_calibration_wizard_input.gd, istanziare il wizard sia a 1280×720 sia in ultrawide simulato 1680×720 (expand) e attendere 2 process_frame per il layout.
Per ogni pulsante di Fase 0 (profili audio, "Avanti", "Indietro"), generare InputEventMouseButton (press + release, BUTTON_LEFT) al centro globale btn.get_global_transform_with_canvas() * (btn.size * 0.5), iniettarlo tramite Input.parse_input_event(ev)58 e asserire l'emissione del segnale pressed.
In Fase 1, inviare un InputEventScreenTouch sul pulsante "Indietro" e uno sulla zona di tap: asserire che il primo non registri un tap di calibrazione mentre il secondo sì.
Verificare la navigazione da tastiera (KEY_DOWN, KEY_ENTER, KEY_ESCAPE) via Input.parse_input_event().
Rischi
Doppio evento su Android (touch grezzo + mouse emulato): con emulate_mouse_from_touch = true53, toccare un pulsante produce un clic mouse gestito dal Button in _gui_input e un InputEventScreenTouch che arriva in _unhandled_input. Mitigazione: _is_point_blocked() intercetta e scarta il secondo evento sui Control registrati; verificare comunque sul dispositivo fisico Android 4.8.
Regressione nel gameplay principale: spostare TouchInputRouter in _unhandled_input() interessa anche ManiaPlayfield e TaikoPlayfield. Mitigazione: verificare negli smoke test che nessun nodo contenitore trasparente dell'HUD abbia mouse_filter = MOUSE_FILTER_STOP57.
3. Anteprima del chart con autoplay nel song select
Stato dell'arte
Nel panorama VSRG, osu! lazer gestisce la selezione brani riproducendo l'anteprima audio dal PreviewTime con sfocatura dello sfondo e carosello di carte beatmap, senza eseguire un playfield autoplay in tempo reale dentro il menu60. Client come Quaver, Etterna e Malody puntano su riepiloghi statici (metadati, rating, densità) e audio preview, riservando la simulazione visiva del chart agli editor (come Cascade per l'anteprima SV)62. Nota sulle fonti: le fonti consultate documentano il design del song select di osu! lazer61 e l'anteprima negli editor62, ma non riportano implementazioni pubbliche di mini-playfield autoplay live integrati nei song select di Quaver o Malody; ciò rende l'upgrade di ChartPreviewWidget un elemento distintivo di Ritmo4K su mobile.
Diagnosi applicata al nostro codice
ChartPreviewWidget in src/ui/ utilizza già un playfield in preview_mode aggiornato con set_time(), ma privo di esecuzione dei giudizi3. Di conseguenza le note oltrepassano inerti i recettori senza esplosioni, illuminazione o avanzamento della combo, risultando visivamente scollegate dall'audio di anteprima.
Proposta
Esistono due strade architetturali: istanziare un Ruleset completo (ManiaRuleset/TaikoRuleset + HitWindows + ScoreProcessor) pilotato da un AutoplayDriver, oppure introdurre un PreviewAutoplayController leggero in src/core/ (classe pura RefCounted) che avanza direttamente sugli oggetti del chart. La seconda opzione è superiore per il song select mobile: evita strutture superflue (calcolo score, finestre early/late, buffer di errore) e semplifica seek() e loop istantanei senza creare istanze o allocare memoria a ogni frame.
PreviewAutoplayController mantiene un indice cursore _next_idx: int e array tipizzati pre-allocati (_receptor_timers: PackedFloat32Array, _burst_timers: PackedFloat32Array, _holding_mask: int, _hit_flags: PackedByteArray allocato solo al cambio mappa). A ogni chiamata step(time_ms: float), il cursore avanza in O(1) ammortizzato: per ogni tap con time_ms <= now nasconde la nota, accende il recettore per 85 ms, avvia un hit-burst di 160 ms, incrementa combo e aggiorna il giudizio a "MAX" (pop 100 ms, fade-out 220 ms); per ogni LN accende la tenuta alla testa, emette "MAX" e rilascia alla coda incrementando la combo secondo la regola della modalità.
Sul salto a PreviewTime e al ritorno del loop audio, seek(preview_time_ms) riposiziona _next_idx con ricerca binaria O(log N), azzera i burst e imposta combo = 0 (preferibile a un valore cumulativo stimato prima di PreviewTime, perché rende leggibile la crescita della combo e pulisce visivamente ogni ciclo di loop). Eventuali LN già in corso esattamente su PreviewTime vengono individuate con una breve scansione nella finestra attiva e portate in stato holding.
Per contenere il frame time su Android durante lo scorrimento a inerzia della lista, SongSelectScreen applica un debounce di 150 ms: finché l'utente scorre, il widget resta in pausa mostrando lo sfondo statico; allo scadere del debounce carica il chart e riaggancia sync_time() al clock audio di MusicService. A livello di rendering si raccomanda il disegno diretto dentro un Control con clip_contents = true anziché un SubViewport: sulle GPU mobile tile-based (Mali/Adreno) un SubViewport continuo a 60–120 Hz aggiunge un render pass offscreen e memoria render-target dedicata ogni frame. Qualora in futuro servissero effetti separati, un SubViewport andrebbe limitato tramite render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE63.
Passi in Godot 4.8
Creare src/core/gameplay/preview_autoplay_controller.gd (class_name PreviewAutoplayController extends RefCounted) con stato a capacità fissa per 4K e Tamburo, metodi bind(chart: ChartData), seek(time_ms: float) e step(time_ms: float) a zero allocazioni.
Aggiornare ChartPreviewWidget (src/ui/song_select/chart_preview_widget.gd) esponendo bind_chart(chart: ChartData, preview_time_ms: float), sync_time(audio_time_ms: float) (con rilevamento automatico del wrap-around del loop quando audio_time_ms < _last_time_ms - 100.0) e set_preview_paused(paused: bool) collegato a visibility_changed55.
Disegnare direttamente nel _draw() del widget (con clip_contents = true) i recettori illuminati, gli anelli/sprite di lighting, l'etichetta "MAX" animata e il contatore combo usando GameTypography (Sezione 4) e stringa cachata.
Collegare SongSelectScreen al tempo effettivo di riproduzione di MusicService (Sezione 8) inserendo un timer riutilizzabile di debounce da 0.15 s sui cambi di selezione.
Test
Verificare il determinismo di PreviewAutoplayController eseguendo la stessa mappa con delta costante (60 Hz) e delta variabile (jitter 90–120 Hz): sequenza di colpi "MAX", combo finale e rilasci LN devono coincidere esattamente.
Verificare seek() su PreviewTime nel mezzo di una LN e dopo un loop multiplo: nessun recettore deve rimanere bloccato acceso e la combo deve ripartire in modo pulito da 0.
Eseguire 1.000 chiamate a step() in headless monitorando Performance.get_monitor(Performance.OBJECT_COUNT) tra l'iterazione 10 e la 1.000 per confermare zero allocazioni per frame.
Rischi
Scarto temporale sul seek di audio compresso MP3/OGG: il punto di ripresa di alcuni MP3 può discostarsi di 10–30 ms dal valore richiesto. Mitigazione: guidare sempre sync_time() dal tempo reale restituito da MusicService (get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) invece di un timer indipendente.
Micro-stutter caricando file chart grandi durante lo scroll: parsare un .osu/.ssc a ogni card attraversata causerebbe hitch. Mitigazione: avviare il parsing degli oggetti solo dopo il debounce di 150 ms e in background su WorkerThreadPool.
4. Font della combo (e numeri di gioco) più belli
Stato dell'arte
I numeri di gioco in stile mobile gaming richiedono peso marcato (ExtraBold/Black), cifre tabulari a larghezza fissa (tnum) per eliminare oscillazioni orizzontali durante gli stream veloci e nitidezza costante durante gli zoom di animazione. La tabella confronta i candidati open source più adatti tra le famiglie distribuite su Google Fonts / repository aperti:
Font
Licenza e verifica
Stile visivo
Supporto tnum (cifre tabulari)
Impiego consigliato in Ritmo4K
Rubik (Variable 300–900)
Uso commerciale libero senza attribuzione11 (verificare OFL.txt nel pacchetto8)
Geometrico con angoli smussati, leggibile e moderno11
Verificato (tnum riportato su FontAlternatives e CSSTypeStudio)11
Scelta primaria per Combo e giudizi (peso 800–900)
Barlow Condensed (9 pesi)
SIL OFL (verificare OFL.txt nel pacchetto8)
Condensato, sportivo/arcade, alto impatto verticale
Verificato (tnum riportato su Fontsource e CSSTypeStudio)10
Scelta primaria per Punteggio HUD e Classifica Live
Exo 2
SIL OFL (verificare OFL.txt8)
Geometrico futuristico/tech
Verificato (tnum integrato in google/fonts#1500)9
Alternativa sci-fi ad alto contrasto
Inter
SIL OFL (verificare OFL.txt8)
Neo-grotesque da interfaccia
Verificato (tnum riportato su Font Roulette)65
Testo UI secondario, accuratezza e millisecondi
Chakra Petch / Fredoka
SIL OFL 1.1 confermata66
Angolare mecha / Display arrotondato morbido
Non confermato nelle fonti consultate
Solo previa verifica runtime di tnum tramite Font.get_supported_feature_list()
Nota su candidati ulteriori: famiglie come JetBrains Mono, Oxanium, Outfit e Russo One sono spesso citate nel gaming, ma la disponibilità di tnum e la licenza puntuale dei file .ttf distribuiti non erano verificate nelle fonti raccolte67; vanno quindi controllate sul file scaricato prima di qualsiasi adozione, seguendo la raccomandazione ufficiale di Godot di verificare sempre la licenza di ogni font8.
In Godot 4.8, FontFile supporta il rendering MSDF (multichannel_signed_distance_field = true), che scala i numeri senza sgranare né ri-rasterizzare glifi a runtime12. La documentazione Godot impone due regole vincolanti: FontFile.msdf_pixel_range deve essere almeno il doppio del valore massimo di outline_size (il default 8 regge contorni fino a 4 px; per contorni spessi da 8 px occorre msdf_pixel_range = 20)12; inoltre FontVariation.variation_embolden non va mai usato insieme a MSDF, poiché i contorni ispessiti sinteticamente possono auto-intersecarsi e corrompere il campo di distanza14. Per font grandi si consiglia infine subpixel_positioning = Disabled e il preload dei glifi critici per evitare stuttering in partita13.
Diagnosi applicata al nostro codice
L'HUD attuale disegna la combo con draw_string() usando il font predefinito del tema (Open Sans SemiBold di default in Godot8)3, pensato per testi generici e privo di spessore display, contorno, ombra o cifre tabulari garantite. Manca inoltre un livello unificato che ceda automaticamente il passo alle cifre bitmap (combo-* / score-*) eventualmente incluse nelle skin .osk importate48.
Proposta
Si introduce un modulo tipografico centralizzato GameTypography (src/ui/theme/game_typography.gd) a due ruoli: Rubik Black (900) (o variabile con asse wght = 900) in MSDF (msdf_size = 64, msdf_pixel_range = 20) per combo e giudizi, e Barlow Condensed Bold (700) in MSDF (msdf_size = 48, msdf_pixel_range = 16) per punteggio HUD, accuratezza e Classifica Live. Entrambi vengono wrappati in una FontVariation con opentype_features = { ts.name_to_tag("tnum"): 1 }14, variation_embolden = 0.014 e, opzionalmente per la sola combo, una leggera inclinazione geometrica pulita variation_transform = Transform2D(1.0, -0.08, 0.0, 1.0, 0.0, 0.0)14.
L'alternativa di disegnare cifre procedurali in SDF puro (stile 7-segmenti o capsule) eliminerebbe i file .ttf, ma offrirebbe minore espressività e leggibilità ad alta velocità rispetto a un font geometrico professionale MSDF; rimane comunque possibile applicare un leggero shader canvas_item di gradiente verticale sopra i numeri MSDF. Per garantire coerenza con le skin .osk importate, SkinLoader e ManiaSkinSpec leggono ComboPrefix, ComboOverlap, ScorePrefix e ScoreOverlap dalla sezione [Fonts] di skin.ini48: se tutti i 10 glifi bitmap 0–9 esistono nell'atlas, l'HUD usa quelli; altrimenti ricade senza soluzione di continuità su GameTypography.
Per la leggibilità sopra il playfield, la combo viene disegnata in tre passaggi leggeri: ombra morbida (offset = Vector2(0, 4), Color(0, 0, 0, 0.45)), contorno spesso con draw_string_outline() (outline_size = 8, Color(0.06, 0.08, 0.14, 0.92)) e riempimento con colore a soglie (0–49 #F5F7FA, 50–99 #67E8F9, 100–249 #FCD34D, 250–499 #FB923C, 500+ #F472B6). A ogni colpo valido si innesca un pop di scala 1.0 → 1.28 → 1.0 in 120 ms con curva smorzata priva di overshoot (in linea con il profilo di animazione pulito di Godot 4.870); alla rottura di una combo >= 10, il valore spezzato cade di +18 px virando al rosso con fade-out in 240 ms. La stringa _cached_combo_str e la sua larghezza vengono ricalcolate solo quando combo != _cached_combo_int, azzerando le allocazioni nei frame intermedi.
Passi in Godot 4.8
Inserire i file .ttf verificati (e le rispettive licenze OFL.txt in assets/fonts/licenses/) dentro assets/fonts/.
Configurare i .import di ResourceImporterDynamicFont con multichannel_signed_distance_field = true, msdf_size = 64 (combo) e 48 (HUD), msdf_pixel_range = 20 (combo) e 16 (HUD), subpixel_positioning = 0, generate_mipmaps = false e preload del range ASCII 0x0020–0x007E12.
Implementare src/ui/theme/game_typography.gd costruendo le FontVariation con TextServerManager.get_primary_interface().name_to_tag("tnum"), eventuale asse wght in variation_opentype e variation_embolden = 0.014.
Aggiornare src/gameplay/hud.gd sostituendo il font di default con GameTypography.get_combo_font(), disegnando ombra + draw_string_outline() + draw_string() tramite draw_set_transform(), implementando il caching della stringa e il fallback automatico sugli sprite combo-0..9 delle skin .osk.
Test
Eseguire un test unitario che verifichi abs(font.get_string_size("1111", HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x - font.get_string_size("8888", HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x) <= 0.5 per confermare l'attivazione effettiva di tnum.
Asserire via script su tutte le risorse di GameTypography che msdf_pixel_range >= outline_size * 2 e variation_embolden == 0.012.
Acquisire golden render dell'HUD su combo 42, 188, 512 (soglie colore, allineamento e nitidezza del bordo) e su una skin .osk sintetica dotata di cifre bitmap combo-0..9.
Rischi
Artefatti MSDF su font variabili con contorni complessi: alcuni file variabili possono presentare auto-intersezioni su specifici pesi estremi. Mitigazione: ispezionare le cifre 0–9 a font_size = 96 con outline_size = 8 su Android fisico (Mali/Adreno) e, in caso di artefatti, sostituire il file variabile con lo statico Rubik-Black.ttf (o BarlowCondensed-ExtraBold.ttf).
Peso dei file font nell'APK: due font completi pesano indicativamente 300–500 KB, margine ampiamente gestibile su mobile; un eventuale subsetting Latin+Digits in build dovrà rispettare la clausola Reserved Font Name della licenza OFL.
5. Importare chart e pack di Etterna (StepMania)
Stato dell'arte
I formati .sm (StepMania 3.95/4) e .ssc (StepMania 5+ / Etterna) usano entrambi la sintassi testuale MSDfile (distinta dal rating MSD di Etterna), composta da direttive #TAG:DATI; e commenti //16. Mentre .sm condivide una sola tabella di timing e un solo file audio fra tutte le difficoltà della canzone, .ssc racchiude ogni difficoltà in un blocco #NOTEDATA:; e consente lo split timing (BPM, gimmick e persino audio differenti per singolo chart)15. Quando nella stessa cartella sono presenti entrambi i file, i client moderni danno priorità a .ssc72.
Tag
Sintassi tipica
Comportamento nel formato .sm / .ssc
#OFFSET
#OFFSET:0.009;
Offset in secondi del beat 0 rispetto all'audio: . Un valore positivo anticipa il chart (l'audio parte più tardi)18.
#BPMS
beat=bpm,...
Cambi di tempo. Nei vecchi .sm, BPM negativi o nulli venivano usati come warp15.
#STOPS / #FREEZES
beat=sec,...
Ferma lo scorrimento per sec secondi dopo che la nota su beat è stata colpita; stop negativi in .sm emulavano warp15.
#DELAYS (.ssc)
beat=sec,...
Ferma lo scorrimento per sec secondi prima che la nota su beat venga giudicata16.
#WARPS (.ssc)
beat=len_beats,...
Salta istantaneamente len_beats battiti (0 secondi trascorsi); gli oggetti in [beat, beat + len) non sono giudicabili15.
#SCROLLS (.ssc)
beat=mult,...
Moltiplicatore istantaneo della velocità visiva di scorrimento (senza alterare il tempo audio; ammette 0 e valori negativi)15.
#SPEEDS (.ssc)
beat=ratio=dur=unit
Rampa progressiva della velocità di scorrimento su dur battiti (unit=0) o secondi (unit=1)15.
#FAKES (.ssc)
beat=len_beats,...
Intervalli in cui le note sono puramente visive e non giudicabili76.
#TIMESIGNATURES / #TICKCOUNTS
beat=n=d / beat=ticks
Metriche (praticamente inutilizzate in StepMania) e checkpoint hold per modalità Pump (non usati in dance-single)16.
Nel blocco #NOTES di .sm sei campi separati da : definiscono StepsType, Description, Difficulty, Meter, RadarValues e NoteData (in .ssc sono tag dedicati dentro #NOTEDATA:;)16. Per il 4K si filtrano i chart dance-single. Il NoteData divide il brano in misure separate da ,, ciascuna lunga esattamente 4 beat e composta da  righe da 4 caratteri (tipicamente 4, 8, 12, 16, 24, 32, 48, 64 o 192, ma vanno accettati tutti gli ), per cui il beat della riga  nella misura  vale:
I codici di nota sono 0 (vuoto), 1 (tap), 2 (testa hold), 3 (coda hold/roll), 4 (testa roll), M (mina), F (fake), L (lift)16; nelle righe possono comparire indici di keysound (1[6]) o modificatori inline ({...}) che il parser deve scartare in modo pulito16.
Per convertire in modo robusto un beat in millisecondi senza deriva, si fondono tutti i beat critici di #BPMS, #STOPS, #DELAYS e #WARPS in una sequenza ordinata partendo da  e : in ogni nodo  si somma prima l'eventuale #DELAY (ottenendo il timestamp esatto di giudizio ), poi l'eventuale #STOP, e sull'intervallo  si aggiunge  se coperto da #WARP oppure 74. Nei file .sm legacy, eventuali BPM o stop negativi vanno normalizzati preventivamente in warp equivalenti secondo le regole StepMania 5, sommando correttamente stop e warp che cadono sulla medesima riga15.
Un aspetto cruciale dell'ecosistema StepMania/ITG è il bias storico di +9 ms18: moltissimi pack ITG aggiungono intenzionalmente +0.009 s a #OFFSET (anticipando le note di 9 ms rispetto alla forma d'onda audio per compensare il comportamento storico dei cabinati In The Groove), mentre altri pack adottano il paradigma "null" (0.000 s)18. Trattandosi di una convenzione del contenuto e non del motore19, nessun parser può inferirla con certezza dal solo simfile.
Per quanto riguarda Etterna nello specifico, quattro concetti meritano valutazione: ChartKey è un identificatore ottenuto tramite hash della sequenza di note e dei loro tempi che ignora i metadati testuali, permettendo di associare i punteggi allo stesso chart anche se spostato tra pack21; MSD (calcolato da MinaCalc, es. v527 in C++) stima un rating overall e 7 skillset (stream, jumpstream, handstream, stamina, jackspeed, chordjack, technical)20; le finestre Judge 4 standard sono Marvelous ±22,5 ms, Perfect ±45 ms, Great ±90 ms, Good ±135 ms, Bad/Boo ±180 ms21, mentre secondo le tabelle della comunità Etterna Judge 7 dimezza il Marvelous a ±11,25 ms (vicino al ±11,43 ms di osu!mania +HR) e allinea la Great alla Perfect di Judge 4 (±45 ms)84; infine Wife3 adotta un punteggio continuo basato sulla deviazione in millisecondi (da +2,0 fino a -5,5 punti sul miss secondo la documentazione comunitaria Wife387, aggiornato rispetto al -7,5 della specifica iniziale Wife/MSS documentata nel wiki datato Wife.md21), assegnando 0 punti agli hold completati e penalizzando i drop21. Nota di calibrazione: i coefficienti esatti della funzione erf C++ di Wife3 non figurano nelle fonti acquisite; il grafico seguente si limita quindi ai soli valori verificati.
Diagnosi applicata al nostro codice
Ritmo4K oggi supporta solo .osu, .osz e .osk, ma la separazione fra parser puro in src/core/, modello interno ChartData, cache binaria in BeatmapLibrary e offset per mappa in OffsetConfig facilita l'aggiunta di nuovi formati3. Occorre estendere il layer formati con un parser .sm/.ssc nativo, aggiungere un PackImporter per archivi gerarchici Pack/Song/ e introdurre il raggruppamento per pack nella libreria.
Proposta
Parser e mappatura sul modello interno: il parser (msd_lexer.gd, stepmania_timing.gd, stepmania_parser.gd) va scritto da zero in GDScript gestendo BOM UTF-8, normalizzazione \r\n/\r, commenti //, sequenze di escape MSDfile (\:, \;, \\), #OFFSET negativi o assenti, righe sporche e ricerca case-insensitive dei file audio/immagine su Android. Nel modello ChartData: tap (1) e hold (2–3) si mappano direttamente a tap e LN (chiudendo con warning eventuali hold orfani a fine file); i roll (4–3) vengono trattati come LN standard in v0.4 con metadato origin_kind = ROLL; le mine (M) vengono salvate in ChartData.mines ma disattivate per default (abilitabili da un modificatore dedicato per chi gioca pack ITG88); i fake (F e #FAKES) sono marcati non giudicabili e i lift (L) vengono ignorati con log. #SCROLLS e #SPEEDS si traducono in segmenti SV (clamping a >= 0.0 in v0.4, rimandando il reverse-scroll vero a versioni future15). #BACKGROUND fornisce sfondo/copertina (fallback su #BANNER o file *bg*/*bn*), mentre #SAMPLESTART (in secondi) imposta preview_time_ms. Per il bias ITG si applica fedelmente -OFFSET * 1000.0 ms18 offrendo un preset utente "Compensazione pack ITG (+9 ms)" per singolo pack o per formato .sm/.ssc, sempre sovrascrivibile dall'offset per mappa di OffsetConfig3.
Importazione Pack senza plugin nativi: PackImporter gestisce cartelle estratte e archivi .zip (strutture Pack/Song/*.ssc o Song/*.ssc) tramite ZIPReader integrato in Godot 4.8 (open(), get_files(), read_file(), close())17, con controllo anti Zip-Slip (blocco di .. e percorsi assoluti). Poiché Godot 4.8 non supporta nativamente .rar e .7z senza librerie native/GDExtension, questi formati vanno intercettati per estensione mostrando un messaggio esplicito («Formati .rar e .7z non supportati direttamente: estrai il pack in una cartella o usa un archivio .zip»), classificando una futura GDExtension libarchive come opzionale. BeatmapLibrary aggiunge pack_name per consentire il raggruppamento "Per Pack" nel song select.
Scelte su Etterna (originalità) e aspetti legali: ha senso introdurre in forma originale un hash canonico di contenuto (content_hash tramite HashingContext.HASH_SHA256 su note e delta temporali, ispirato al principio di indipendenza dai metadati del ChartKey21) e un modificatore originale "Precisione Stretta" (MAX ±12,0 ms, analogo nello spirito a J7/+HR85) senza mai esporre nomi come "Wife3", "J4" o "MSD" nell'interfaccia3. Non conviene invece riscrivere MinaCalc in GDScript in v0.4 per complessità e costo CPU su mobile (un eventuale wrapper GDExtension basato su minacalc-rs20 resta opzionale futuro); in v0.4 si mostrano #METER e densità NPS calcolata internamente. Sul piano legale, poiché i pack comunitari contengono di norma audio protetto da copyright, il flusso deve restare esclusivamente "bring your own files" (import di file scelti dall'utente, nessun downloader integrato). StepMania ed Etterna sono entrambi sotto licenza MIT89, ma per pulizia e conformità ai vincoli di originalità il parser di Ritmo4K va scritto interamente da zero sulle specifiche del formato, senza copiare codice C++ sorgente.
Passi in Godot 4.8
Implementare src/core/formats/msd_lexer.gd (tokenizzazione #TAG:VALUE;, strip BOM, gestione commenti // e escape) e src/core/formats/stepmania_timing.gd (mappa beat→ms con #BPMS, #STOPS, #DELAYS, #WARPS e normalizzazione BPM/stop negativi).
Implementare src/core/formats/stepmania_parser.gd producendo Array[ChartData] per ogni dance-single (priorità .ssc su .sm72, split timing, #SAMPLESTART, media e content_hash via HashingContext.HASH_SHA256).
Implementare src/runtime/pack_importer.gd con ZIPReader17 su WorkerThreadPool, scrivendo file per file su FileAccess in user://songs/<pack_name>/<song_folder>/ con sanitizzazione dei path e risoluzione case-insensitive su Android.
Estendere src/runtime/beatmap_library.gd per indicizzare .ssc/.sm, salvare pack_name e source_format e incrementare la versione della cache binaria.
Estendere OffsetConfig con pack_offsets_ms: Dictionary (chiave pack_name, valore float) per il preset +9 ms.
Test
Creare un corpus sintetico originale in tests/fixtures/stepmania/ coprendo: .sm a 120 BPM con misure da 4, 8, 12, 16, 24, 32, 48, 64 e 192 righe; .sm con #OFFSET positivo/negativo (+0.009 e -1.250), BOM UTF-8, \r\n, commenti inline, hold/roll/mine e keysound 1[0]; .ssc con split timing (#BPMS, #STOPS, #DELAYS, #WARPS differenti tra difficoltà); caso limite .sm con stop negativo e warp sulla stessa riga77.
Confrontare i millisecondi prodotti da stepmania_timing.gd contro un oracolo calcolato analiticamente con tolleranza <= 0.05 ms.
Verificare la resilienza su file malformati (tag non chiusi, misure vuote, hold senza 3) e testare il rifiuto di un archivio .zip contenente un percorso ../evil.txt in PackImporter.
Rischi
Pack .zip da centinaia di MB su Android: mantenere interi archivi in RAM provoca OOM. Mitigazione: estrazione sequenziale file-per-file in thread background scrivendo subito su disco e liberando il PackedByteArray a ogni iterazione.
Audio .flac o .m4a in vecchi pack: Godot carica nativamente .ogg, .mp3 e .wav, ma non .flac/.m4a. Mitigazione: intercettare estensioni non supportate in BeatmapLibrary marcando il brano con avviso non bloccante anziché fallire l'import del pack.
6. Menu della modalità pratica in verticale
Stato dell'arte
Le linee guida di ergonomia touch convergono su dimensioni minime rigorose per evitare errori di pressione: Material Design su Android raccomanda bersagli di almeno 48×48 dp e Apple HIG di almeno 44×44 pt, con una spaziatura di almeno 8 dp (preferibilmente 12–16 dp) tra controlli contigui24. Nei giochi mobile in orientamento orizzontale, i controlli di utilità e pratica vengono posizionati come una colonna verticale flottante lungo il bordo destro, centrata in altezza e collassabile in una linguetta compatta: questa scelta libera il bordo superiore (punteggio/accuratezza) e il bordo sinistro (classifica live), restando al contempo raggiungibile dal pollice destro senza interferire con le aree di gioco basse.
Diagnosi applicata al nostro codice
Il pannello Pratica attuale è una barra orizzontale in alto3 che sottrae visibilità alla parte alta del playfield (dove compaiono le note in arrivo) e si sovrapporrebbe all'HUD superiore e alla futura classifica. Inoltre richiede adattamento esplicito ai ritagli display (notch / punch-hole) e alle variazioni di aspect ratio da 4:3 a 21:9 sotto stretch/aspect = expand3.
Proposta
Su smartphone Android 20:9 in landscape (~400–440 dpi, lato corto ~360–412 dp), i 720 px virtuali di altezza equivalgono a circa 1,75–2,0 px virtuali per dp. Per garantire bersagli realmente ≥ 48 dp25, ogni controllo della barra pratica adotta una custom_minimum_size scalata dinamicamente con DisplayServer.screen_get_dpi()22 (px_per_dp = clamp(viewport_h / (screen_short_px / (dpi / 160.0)), 1.4, 2.2), con clamp finale del bersaglio a 72–96 px virtuali, target 84 px a 720p) e spaziatura verticale separation = 14 px (≈ 8 dp24).
Il pannello viene ancorato a Control.PRESET_CENTER_RIGHT49 con margine destro calcolato da DisplayServer.get_display_safe_area() (che in Godot 4.8 accetta il parametro opzionale screen23) convertito in coordinate viewport più 12 px di respiro. Espanso, il pannello è largo 132 px e raggruppa dall'alto in basso: maniglia di collasso (»/«), selettori Punto A e Punto B con timestamp mm:ss, controllo Velocità (- / 1.00× / + a step 0.05× tra 0.50× e 1.50×), toggle Ripeti A-B e pulsante primario Riparti da A. Collassato, si riduce a una linguetta di 52×84 px sul margine sicuro (stato iniziale automatico sui tablet 4:3 con aspect ratio < 1.55, dove la larghezza laterale è ristretta, con transizione fluida in 180 ms).
Per escludere ogni conflitto con le zone touch 4K e Tamburo, il PanelContainer del pannello viene registrato in TouchInputRouter.register_blocked_control() (Sezione 2): restringendo il container stesso al collasso, l'area bloccata si riduce automaticamente alla sola linguetta senza calcoli manuali di Rect2, e l'opzione "Comprimi durante la riproduzione" libera ulteriormente lo schermo mentre il brano scorre.
Passi in Godot 4.8
Ristrutturare src/gameplay/practice_panel.tscn e practice_panel.gd sostituendo HBoxContainer con un PanelContainer ancorato Control.PRESET_CENTER_RIGHT contenente un VBoxContainer (separation = 14)49.
Collegare _update_safe_area_layout() al segnale get_viewport().size_changed97, leggendo DisplayServer.get_display_safe_area()23 e DisplayServer.screen_get_dpi()22.
Impostare mouse_filter = Control.MOUSE_FILTER_STOP sul PanelContainer e sui pulsanti interni, e Control.MOUSE_FILTER_IGNORE sull'eventuale wrapper fullscreen49.
Registrare practice_panel in TouchInputRouter.register_blocked_control(practice_panel) e aggiornare la larghezza del container al toggle espanso/collassato.
Test
Eseguire test di layout su viewport simulati 960×720 (4:3), 1280×720 (16:9) e 1680×720 (21:9) con safe area simulata avente notch destro da 80 px: asserire che il pannello resti dentro la safe area e non si sovrapponga al ManiaPlayfield né alla fascia sinistra della Classifica Live.
Asserire che ogni BaseButton figlio soddisfi size.x >= 72.0 e size.y >= 72.0 a 720p con separazione >= 12.0 px.
Inviare InputEventScreenTouch sui pulsanti A/B e sulla linguetta verificando che TouchInputRouter non emetta colpi 4K o Tamburo.
Rischi
Spazio laterale ridotto su tablet 4:3 in modalità Tamburo o 4K larga: un pannello espanso fisso potrebbe sfiorare le corsie. Mitigazione: auto-collasso di default su aspect ratio < 1.55 e attenuazione modulate.a = 0.72 durante il playback attivo (ritorno a 1.0 al tocco o in pausa).
7. Classifica dei punteggi locali durante la partita
Stato dell'arte
I client desktop di riferimento mostrano durante la partita una classifica laterale di 5–6 righe in cui il giocatore risale le posizioni in tempo reale. Confrontare il punteggio live contro il punteggio finale dei record altrui è semplice ma lascia il giocatore fermo in fondo fino agli ultimi secondi del brano; il confronto al tempo t ("pacing live") ricostruito dai replay salvati offre invece un riscontro continuo e motivante lungo tutta la canzone.
Diagnosi applicata al nostro codice
Ritmo4K dispone già dell'archivio scores_index.json (JSON Lines con best_scores per mappa) e salva i replay compressi replays/<id>.r4k contenenti gli eventi della partita3, ma manca un modulo core che estragga le timeline di punteggio dai replay e un widget laterale leggero coordinato con il layout del gameplay.
Proposta
Dati esposti ed equità fra mod/rate: la classifica mostra una finestra scorrevole di 5 righe visibili (posizione #1 sempre visibile in testa se il giocatore è oltre la 5ª piazza, più i rivali immediatamente adiacenti e la riga live del giocatore evidenziata). Ogni card compatta (220–248 px × 44 px) espone rango, etichetta (PB / TU / data breve), punteggio in cifre tabulari MSDF (Sezione 4), accuratezza (98.4%) e badge compatti per mod/rate (1.2×, ST). Per garantire confronti equi, un'impostazione leaderboard_scope consente di scegliere fra "all_local" (tutti i record della mappa con badge mod/rate ben visibile) e "same_mods_rate" (solo partite con identici modificatori e velocità), usando in ogni caso la scala di ScoreProcessor3.
Pacing live al tempo t da replays/<id>.r4k: durante il caricamento della mappa su WorkerThreadPool, ReplayScoreTimelineBuilder legge al massimo i top 10 replay locali e compila per ciascuno una ScoreTimeline composta da tre PackedInt32Array (times_ms, scores, accuracies_x100) campionati ogni 500 ms. Su un brano di 3 minuti sono 360 campioni × 12 byte ≈ 4,3 KB per replay (~43 KB per 10 replay). In partita ogni rivale avanza un cursore intero _cursor in O(1) ammortizzato (calcolando il punteggio al tempo t con interpolazione lineare tra due campioni), a zero allocazioni heap e con impatto stimato < 0,05 ms/frame. Per eventuali punteggi privi di file .r4k leggibile si applica un fallback proporzionale (final_score * clamp(t / duration_ms, 0.0, 1.0)), oppure la modalità statica configurabile.
Posizionamento, animazioni zero-alloc e predisposizione online: il widget è ancorato a Control.PRESET_CENTER_LEFT49 con margine safe_area_left + 12 px (speculare al pannello Pratica a destra) e mouse_filter = Control.MOUSE_FILTER_IGNORE49 per non bloccare mai i tocchi di gioco. Si nasconde automaticamente in Modalità Pratica, si attenua in pausa ed è configurabile (LIVE_PACING / STATIC_FINAL / HIDDEN, con toggle Tab su PC). Le animazioni di sorpasso usano un unico nodo _draw() (o pool fisso di 6 slot) con aggiornamento della classifica a 10 Hz e interpolazione verticale indipendente dal refresh rate a 60/90/120 Hz (display_y = lerpf(display_y, target_y, 1.0 - exp(-14.0 * delta))), accompagnata da un bagliore di sorpasso di 400 ms al miglioramento di posizione. L'astrazione LeaderboardProvider in src/core/leaderboard/ (implementata in v0.4 solo da LocalLeaderboardProvider) predispone l'aggancio futuro di classifiche online senza toccare la UI.
Passi in Godot 4.8
Creare in src/core/leaderboard/ le classi pure RefCounted: leaderboard_entry.gd, score_timeline.gd (PackedInt32Array + sample_at(time_ms: int, cursor_hint: int)), leaderboard_provider.gd, local_leaderboard_provider.gd e live_leaderboard_state.gd (ordinamento e finestra scorrevole di 5 righe testabile headless).
Implementare src/gameplay/live_leaderboard_widget.gd (Control con mouse_filter = MOUSE_FILTER_IGNORE, ancoraggio sinistro con DisplayServer.get_display_safe_area()23, rendering in _draw() tramite GameTypography.get_hud_numeric_font() e cache delle stringhe formattate).
Integrare in gameplay_screen.gd (Wave 3) il caricamento asincrono delle timeline top 10 prima del countdown e il tick di aggiornamento stato a 10 Hz.
Test
Testare in src/core/leaderboard/ la costruzione di ScoreTimeline da un replay .r4k sintetico e il campionamento a t = 0, metà brano, fine brano e dopo on_seek().
Testare LiveLeaderboardState su 0, 1, 3 e 15 record locali, parità di punteggio, sorpasso da #12 a #1 e filtri same_mods_rate vs all_local.
Eseguire un benchmark headless di 2.000 aggiornamenti verificando 0 allocazioni di oggetti/nodi e tempo per tick < 0,1 ms.
Rischi
Decompressione lenta di molti .r4k all'avvio della mappa: decodificare decine di file sul main thread ritarderebbe il countdown. Mitigazione: limitare l'estrazione ai top 10 replay in WorkerThreadPool con timeout di 250 ms oltre il quale subentra il fallback proporzionale.
Spazio insufficiente a sinistra su tablet 4:3: Mitigazione: ridurre automaticamente la larghezza a 168 px (solo #Rank + Score) per aspect ratio < 1.55, o nascondere il widget se il margine sinistro libero dal playfield scende sotto 170 px.
8. "Continua" dell'hub trasformato in player musicale (widget stile app musicale)
Stato dell'arte
Nei client ritmici e nelle app musicali moderne la riproduzione di sottofondo è gestita da un servizio audio globale persistente ai cambi di scena, dotato di dissolvenze incrociate (crossfade)98. Su Android 12+ (API 31+) il sistema operativo gestisce nativamente l'attenuazione (fade-out) o il silenziamento quando un'altra app richiede l'Audio Focus o arriva una chiamata telefonica29. Al contrario, l'esposizione di controlli di sistema nella tendina notifiche/lockscreen (Android MediaSession29) e su Windows SMTC (System Media Transport Controls) richiede API native che Godot 4.8 non offre direttamente in GDScript senza plugin/GDExtension (come evidenziato anche dalla proposta aperta godotengine/godot-proposals#8582 sullo stato media esterno mobile28). Godot 4.8 espone invece nativamente le notifiche del ciclo di vita OS MainLoop.NOTIFICATION_APPLICATION_PAUSED (2015, Android/iOS), NOTIFICATION_APPLICATION_RESUMED e MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT (2017, desktop/mobile)26.
Diagnosi applicata al nostro codice
Nell'architettura attuale la card "Continua" dell'hub è un semplice collegamento al song select sull'ultima mappa giocata, mentre l'anteprima audio risiede localmente nella schermata di selezione3. Trasformare la card in un player musicale senza centralizzare l'audio genererebbe stacchi bruschi tra Hub e Song Select, sovrapposizioni sonore o conflitti con SongClock durante gameplay e calibrazione.
Proposta
Autoload MusicService (src/runtime/music_service.gd): gestisce due AudioStreamPlayer (_deck_a, _deck_b sul bus "Music") per eseguire crossfade fluidi interpolando linearmente il guadagno e convertendolo in dB (linear_to_db(clampf(gain, 0.0001, 1.0)))99. Una macchina a stati con priorità esplicita (GAMEPLAY = 3 > CALIBRATION_WIZARD = 2 > SONG_SELECT = 1 > HUB = 0) impedisce a schermate secondarie di interrompere il gameplay o il wizard: quando GAMEPLAY o CALIBRATION_WIZARD invoca acquire_exclusive(owner), MusicService sfuma a silenzio in 120 ms, salva playback_position_sec e cede l'audio a SongClock; al rilascio (release_exclusive(owner)) riprende dal punto esatto, rispettando un eventuale stato di pausa manuale dell'utente.
All'apertura dell'Hub, MusicService carica l'ultima mappa dalla cronologia locale (ultime 20 mappe uniche in scores_index.json, abilitando anche i pulsanti opzionali Precedente / Successivo) e la riproduce in loop completo (FULL_SONG). Toccando la card per aprire il Song Select sulla stessa mappa, MusicService rileva l'identità di map_id e prosegue senza alcuno stacco; selezionando invece un brano diverso nel Song Select, applica un crossfade di 280 ms verso il PreviewTime (PREVIEW_LOOP). In _notification(what), MusicService mette in pausa e salva la posizione su MainLoop.NOTIFICATION_APPLICATION_PAUSED26, riprende con fade-in di 200 ms su NOTIFICATION_APPLICATION_RESUMED (se non in pausa utente né in owner esclusivo), e rispetta NOTIFICATION_APPLICATION_FOCUS_OUT27 secondo la preferenza utente "pause_bg_music_on_unfocus". Android MediaSession e Windows SMTC vengono classificati come fase futura (plugin nativo opzionale), ma l'API di MusicService (metadata_changed, playback_state_changed, toggle_pause(), next_history(), prev_history()) nasce già predisposta per un bridge nativo.
UX del widget player nell'Hub: la card sfrutta lo sfondo della mappa oscurato da uno scrim scuro per leggibilità, con miniatura quadrata arrotondata a sinistra (max 256×256 px), blocco centrale con titolo (ellissi automatica), artista e badge "CONTINUA ›", pulsanti di trasporto a destra (Play/Pausa e opzionali Prev/Next ≥ 48 dp25 con mouse_filter = MOUSE_FILTER_STOP49 e label accessibili25) e una sottile barra di avanzamento sul bordo inferiore (aggiornata a 15–20 Hz). Toccare l'area principale della card apre il Song Select su quella mappa; toccare i controlli media agisce solo sulla riproduzione. Al primo avvio (cronologia vuota), la card mostra uno stato di benvenuto che apre il Song Select.
Passi in Godot 4.8
Creare src/runtime/music_service.gd e registrarlo negli autoload in project.godot (Wave 3) con due AudioStreamPlayer figli sul bus "Music".
Implementare _crossfade_to(stream, start_sec, fade_sec) guidato in _process(delta) (senza allocare Tween ad ogni cambio rapido di selezione) e gestire il loop controllando sia il segnale finished sia la posizione di playback rispetto alla durata del brano.
Gestire _notification(what) per MainLoop.NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED e NOTIFICATION_APPLICATION_FOCUS_OUT26.
Implementare src/ui/hub/music_player_card.tscn e music_player_card.gd collegati ai segnali di MusicService, mantenendo separato l'evento click della card dall'evento pressed dei pulsanti Play/Pausa/Prev/Next.
Rimuovere i player di anteprima duplicati in song_select_screen.gd e collegare main_hub.gd, gameplay_screen.gd e calibration_wizard.gd al solo MusicService.
Test
Testare la priorità di MusicService: una richiesta HUB durante GAMEPLAY deve essere ignorata; al rilascio di GAMEPLAY, la ripresa avviene solo se _user_paused == false.
Verificare che il passaggio HUB → SONG_SELECT sullo stesso map_id mantenga invariata la posizione di riproduzione senza riavvii.
Invocare _notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED) e RESUMED verificando pausa, salvataggio posizione e ripresa coerenti.
Eseguire test UI con Input.parse_input_event: il clic su Play/Pausa commuta la riproduzione senza emettere open_song_select_requested; il clic sull'area titolo/copertina emette open_song_select_requested(last_map_id).
Rischi
Decodifica bloccante di file audio lunghi al cambio selezione: caricare un file .ogg/.mp3 grande sul main thread può causare micro-stutter su Android di fascia media. Mitigazione: decodificare lo stream su WorkerThreadPool con contatore di generazione (_load_gen += 1) per scartare i caricamenti ormai obsoleti.
Consumo VRAM delle copertine nella cronologia: Mitigazione: ridimensionare le miniature a max 256×256 px e limitare la cache LRU a 5 immagini.
9. Organizzazione multi-agente del lavoro
L'implementazione della v0.4 è suddivisa in 8 stream di sviluppo (A–H) distribuiti in due ondate parallele (5 agenti in Wave 1 e 3 in Wave 2), preceduti da una Wave 0 di contratti e chiusi da uno stream I di integrazione in Wave 3 e dal QA Gate finale. Ogni agente opera in un git worktree dedicato con perimetro esclusivo di file; la serializzazione multi-linea degli oggetti nei file .tscn/.tres introdotta in Godot 4.8 riduce ulteriormente il rischio di conflitti testuali al merge70.
Contratti da concordare in Wave 0 (Orchestratore)
Prima di diramare i worktree della Wave 1, l'orchestratore committa su main gli stub staticamente tipizzati di 8 contratti condivisi:
AtlasEntry & ManiaSkinSpec (src/core/skin/): campi orig_size: Vector2i, trim_offset: Vector2i, is_empty: bool, note_body_style: int, width_for_note_height_scale: float, combo_prefix: String, combo_overlap: int.
TouchInputRouter (src/runtime/touch_input_router.gd): set_enabled(active: bool) -> void, register_blocked_control(ctrl: Control) -> void, unregister_blocked_control(ctrl: Control) -> void.
GameTypography (src/ui/theme/game_typography.gd): get_combo_font() -> Font, get_hud_numeric_font() -> Font, get_combo_color_for(combo: int) -> Color.
MusicService (src/runtime/music_service.gd): enum Owner { HUB, SONG_SELECT, CALIBRATION_WIZARD, GAMEPLAY }, metodi play_map(...), acquire_exclusive(owner), release_exclusive(owner), toggle_pause(), next_history(), prev_history(), get_playback_time_ms() -> float e segnali metadata_changed, playback_state_changed, track_looped.
PreviewAutoplayController (src/core/gameplay/preview_autoplay_controller.gd): bind(chart: ChartData), seek(time_ms: float), step(time_ms: float) e getter read-only di recettori, burst, combo e ultimo giudizio.
LeaderboardProvider (src/core/leaderboard/): LeaderboardEntry, ScoreTimeline e interfaccia fetch_entries(map_hash: String, filter: Dictionary) -> Array[LeaderboardEntry].
ChartData & BeatmapEntry (src/core/): campi pack_name: String, source_format: String, content_hash: String, mines: Array, default_offset_bias_ms: float.
Budget spaziale GameplayScreen: fascia sinistra (x <= 260 px) riservata a LiveLeaderboardWidget, fascia destra (x >= width - 160 px) riservata a PracticePanel, fascia centrale al playfield.
Piano degli stream, ondate e dipendenze
Stream
Ondata
Obiettivo
Perimetro esclusivo di file / cartelle
Dipendenze
Criteri di accettazione misurabili
Test da scrivere
A — LN & Atlas
Wave 1
Trim rect sicuro nell'atlas, NoteBodyStyle 0/1/2, LN SDF rastremate
src/core/skin/*, src/runtime/skin_loader.gd, src/gameplay/mania_playfield.gd, assets/shaders/mania_sdf.gdshader
Wave 0 (Contratto 1)
0 px di corpo LN fuori dal diametro delle teste circolari su skin importate e SDF; NoteBodyStyle 0/1/2 verificati
Unit compute_trimmed_dest_rect + 4 golden render LN
B — Wizard & Input
Wave 1
Fix blocco wizard, router su _unhandled_input, registro Control bloccanti
src/runtime/touch_input_router.gd, src/ui/calibration_wizard*
Wave 0 (Contratto 2)
100% pulsanti wizard cliccabili su PC e touch; 0 tap fantasma su Android; navigazione tastiera completa
test_calibration_wizard_input.gd con Input.parse_input_event
C — Font & HUD Combo
Wave 1
Font MSDF tnum (Rubik/Barlow), animazione combo pop/break, fallback skin
assets/fonts/*, src/ui/theme/game_typography.gd, src/gameplay/hud*
Wave 0 (Contratti 1, 3)
Scarto larghezza "1111" vs "8888" ≤ 0,5 px; msdf_pixel_range >= 2 × outline_size; 0 allocazioni/frame in _draw
Unit tnum/MSDF + golden render HUD + fallback .osk
D — Import .sm/.ssc & Pack
Wave 1
Parser .sm/.ssc da zero, PackImporter .zip, preset +9 ms, pack_name
src/core/formats/msd_lexer.gd, src/core/formats/stepmania_*, src/runtime/pack_importer.gd, src/runtime/beatmap_library.gd
Wave 0 (Contratto 7)
Timing beat→ms entro ≤ 0,05 ms dall'oracolo; .zip senza Zip-Slip; .rar/.7z gestiti con messaggio chiaro
Corpus sintetico .sm/.ssc + test PackImporter + test OffsetConfig
E — MusicService & Hub Player
Wave 1
Autoload MusicService crossfade + lifecycle OS; card player nell'Hub
src/runtime/music_service.gd, src/ui/hub/music_player_card*, src/ui/main_hub.gd
Wave 0 (Contratto 4)
Crossfade 280 ms pulito; continuità Hub→SongSelect sullo stesso brano; pausa su NOTIFICATION_APPLICATION_PAUSED
Unit priorità/lifecycle MusicService + UI click isolation test
F — Autoplay Preview
Wave 2
PreviewAutoplayController + upgrade ChartPreviewWidget con autoplay live
src/core/gameplay/preview_autoplay_controller.gd, src/ui/song_select/chart_preview_widget*, src/ui/song_select/song_select_screen.gd
Wave 1: A, C, E (opz. D per filtro pack)
Recettori, burst, combo e MAX sincronizzati a PreviewTime; 0 allocazioni/frame; frame time widget < 1,0 ms
Determinismo 60/120 Hz + test loop/seek + verifica zero-alloc
G — Pratica Verticale
Wave 2
Pannello pratica verticale destro, safe area 4.8, target ≥ 48 dp, collassabile
src/gameplay/practice_panel*
Wave 1: B
Target ≥ 72–84 px virtuali (≥ 48 dp), spaziatura ≥ 14 px; 0 overlap su 4:3/16:9/21:9 + notch; 0 leak touch
Test geometrico multi-aspect + test blocco TouchInputRouter
H — Classifica Live
Wave 2
ScoreTimeline da .r4k, LocalLeaderboardProvider, widget sinistro live
src/core/leaderboard/*, src/gameplay/live_leaderboard*
Wave 1: C; Wave 0 (Contratto 8)
Pacing al tempo t da top 10 .r4k in < 0,05 ms/frame; sorpassi fluidi 60/90/120 Hz; 0 allocazioni/frame
Unit ScoreTimeline/ranking + benchmark zero-alloc
I — Integrazione & Cablaggio
Wave 3
Cablaggio finale file condivisi (gameplay_screen, settings_screen, project.godot)
src/gameplay/gameplay_screen.gd, src/ui/settings_screen.gd, project.godot
Tutti gli stream A–H
Quality gate verde: tutti i test unitari (313 + nuovi), smoke test autoplay, golden render aggiornati
Suite completa CI + build Android APK
Prevenzione dei conflitti sui file condivisi
Nessun agente di Wave 1 o Wave 2 può modificare gameplay_screen.gd, settings_screen.gd o project.godot. Ogni stream consegna componenti autonomi corredati da una scena di test standalone e da un file INTEGRATION_NOTES.md nel proprio branch; tutte le nuove chiavi di configurazione (itg_offset_compensation_ms, leaderboard_mode, leaderboard_scope, pause_bg_music_on_unfocus, mines_enabled) vengono dichiarate con i rispettivi default nel modello configurazione già in Wave 0. Lo stream I (Wave 3) concentra il cablaggio finale sui file condivisi prima del quality gate.
Fase finale di QA (Checklist PC e Android)
Dopo il passaggio verde della suite CI (313+ test unitari, smoke test autoplay su tutte le mappe .osu/.sm/.ssc, golden render), verificare manualmente su PC e su Android (almeno un display 20:9 con notch e un 16:9/4:3):
LN e Skin: testare una skin .osk con note circolari, una a barre, una con NoteBodyStyle: 1 e la skin integrata SDF in downscroll e upscroll; verificare assenza di debordi laterali e oscuramento al rilascio anticipato.
Wizard di calibrazione: completare Fasi 0 → 1 → 2 → Salva con mouse, tastiera e touch Android; verificare selezione profili in Fase 0, pressione di "Indietro" durante i tap senza input fantasma e persistenza dell'offset salvato.
Anteprima autoplay nel Song Select: scorrere con inerzia una libreria mista .osu + .ssc a 60/90/120 Hz verificando fluidità, sincronizzazione al PreviewTime, illuminazione recettori, giudizio MAX, salita combo e reset al loop audio.
Tipografia e HUD: verificare nitidezza MSDF ad alta densità, stabilità orizzontale delle cifre, pop/rottura combo e override automatico con skin .osk dotata di combo-0..9.
Importazione .sm/.ssc e Pack: importare un pack .zip contenente .ssc (split timing, #STOPS, #WARPS, #SCROLLS) e .sm con bias +9 ms; verificare raggruppamento per pack, toggle del preset +9 ms e gestione pulita di un file .rar/.7z.
Pratica Verticale e Classifica Live: verificare posizionamento speculare (Classifica a sinistra, Pratica a destra), rispetto della safe area su notch, ergonomia dei bersagli ≥ 48 dp, collasso in linguetta, sorpassi animati al tempo t dai replay .r4k e scomparsa automatica della classifica in Modalità Pratica.
Player Musicale e Lifecycle Android: verificare loop dell'ultima mappa nell'Hub, isolamento click di Play/Pausa/Prev/Next rispetto a "Continua", continuità audio Hub→SongSelect sullo stesso brano, silenzio immediato in gameplay/wizard e pausa/ripresa pulita mettendo l'app in background o simulando una chiamata in arrivo.
Tabella delle costanti proposte
Dominio
Costante
Valore proposto
Fonte / Base tecnica
LN & Atlas
ATLAS_PADDING_PX
2 px (con estrusione bordo)
Best practice atlas mipmap / AtlasTexture Godot 4.84
LN & Atlas
DEFAULT_NOTE_BODY_STYLE
1 (tile da coda a testa)
Default osu!mania stable / Percy LN5
LN & Atlas
SDF_LN_BODY_WIDTH_RATIO
0.60 (60% diametro testa)
Proposta progettuale per teste circolari SDF
LN & Atlas
LN_HOLD_MODULATE / LN_DROPPED_MODULATE
(1.12, 1.12, 1.12, 1.0) / (0.45, 0.45, 0.45, 0.65)
Proposta progettuale (oscuramento ispirato a ppy/osu#2922342; valori C# esatti non presenti nelle fonti)
Anteprima Autoplay
PREVIEW_SCROLL_DEBOUNCE_MS
150 ms
Proposta progettuale per scroll a inerzia su mobile
Anteprima Autoplay
PREVIEW_RECEPTOR_FLASH_MS / BURST_MS
85 ms / 160 ms
Proposta progettuale per leggibilità 60–120 Hz
Anteprima Autoplay
PREVIEW_FRAME_BUDGET_MS
< 1,0 ms CPU
Budget frame 8,33 ms su target Android 120 Hz3
Tipografia MSDF
COMBO_MSDF_SIZE / HUD_MSDF_SIZE
64 / 48
Documentazione Godot ResourceImporterDynamicFont (msdf_size default 48)13
Tipografia MSDF
COMBO_OUTLINE_SIZE / COMBO_MSDF_PIXEL_RANGE
8 px / 20 (>= 2 × outline)
Vincolo esplicito Godot 4.8 FontFile.msdf_pixel_range12
Tipografia MSDF
COMBO_POP_SCALE_MAX / POP_DURATION_MS
1.28× / 120 ms
Proposta progettuale feedback percettivo mobile
Tipografia MSDF
COMBO_BREAK_ANIM_MS / MIN_BREAK_COMBO
240 ms / 10
Proposta progettuale UX
Tipografia MSDF
COMBO_COLOR_THRESHOLDS
50, 100, 250, 500
Proposta progettuale HUD mobile gaming
Etterna / StepMania
ITG_OFFSET_BIAS_MS
+9,0 ms (#OFFSET +0.009 s)
ITG Wiki "The 9ms Bias" / nine-or-null18
Etterna / StepMania
SM_J4_WINDOWS_MS (riferimento)
±22,5 / ±45 / ±90 / ±135 / ±180 ms
Etterna Wiki / StepMania Judge 421
Etterna / StepMania
SM_J7_MARV_MS / OSU_HR_MARV_MS (riferimento)
±11,25 ms / ±11,43 ms
Riferimenti comunitari Etterna J7 vs osu!mania +HR84
Etterna / StepMania
RITMO_STRICT_MAX_WINDOW_MS
±12,0 ms
Proposta originale Ritmo4K ("Precisione Stretta")
Etterna / StepMania
WIFE3_POINT_RANGE (riferimento)
[-5,5, +2,0] pt/nota
Comunità Etterna Wife387 (vs [-7,5, +2,0] in Wife/MSS iniziale21)
Pratica Verticale
MIN_TOUCH_TARGET_DP
48×48 dp (Android) / 44×44 pt (iOS)
Linee guida Material Design & Apple HIG24
Pratica Verticale
MIN_TOUCH_TARGET_VP_PX
72–96 px (target 84 px a 720p)
Proiezione 48 dp su viewport 1280×720 expand
Pratica Verticale
TOUCH_TARGET_SPACING_DP / VP_PX
≥ 8 dp / 14 px
Linee guida spaziatura Material Design24
Pratica Verticale
PRACTICE_PANEL_EXPANDED_W / COLLAPSED_W
132 px / 52 px
Proposta ergonomica landscape mobile
Pratica Verticale
PRACTICE_AUTO_COLLAPSE_ASPECT
< 1,55 (tablet 4:3)
Proposta responsive multi-aspect
Classifica Live
LEADERBOARD_VISIBLE_ROWS / POOL_SLOTS
5 visibili / 6 pre-allocati
Proposta zero-alloc per animazioni di sorpasso
Classifica Live
REPLAY_TIMELINE_STEP_MS / MAX_REPLAYS
500 ms / 10 replay locali
Budget RAM (~43 KB) e caricamento < 250 ms
Classifica Live
LEADERBOARD_SORT_HZ / LERP_LAMBDA
10 Hz / 14,0 s⁻¹
Proposta indipendente dal refresh rate (60/90/120 Hz)
Classifica Live
OVERTAKE_GLOW_MS
400 ms
Proposta feedback visivo sorpasso
MusicService & Hub
CROSSFADE_DURATION_MS
280 ms (120 ms verso Gameplay)
Proposta continuità audio senza tagli
MusicService & Hub
OS_RESUME_FADEIN_MS
200 ms
Proposta anti-pop su NOTIFICATION_APPLICATION_RESUMED
MusicService & Hub
MUSIC_HISTORY_CAPACITY / COVER_LRU_SIZE
20 tracce / 5 miniature (256×256)
Budget memoria mobile
Bibliografia
Documentazione Godot 4.8 e Issue/Proposte Engine
Godot Engine 4.8 Release Notes ("Putting all the pieces together!", 10 dicembre 2026): https://godotengine.org/releases/4.8/70
Godot Engine 4.8 Documentation — Upgrading from Godot 4.7 to Godot 4.8 (DisplayServer.get_display_safe_area, struttura build Android): https://docs.godotengine.org/en/4.8/tutorials/migrating/upgrading_to_godot_4.8.html1
Godot Engine Documentation — Using InputEvent (_input, _gui_input, _shortcut_input, _unhandled_input): https://docs.godotengine.org/en/stable/tutorials/inputs/inputevent.html6
Godot Engine Documentation — Control (mouse_filter, accept_event, grab_focus, preset anchors): https://docs.godotengine.org/en/stable/classes/class_control.html49
Godot Engine Documentation — CanvasItem (draw_texture_rect_region, make_canvas_position_local): https://docs.godotengine.org/en/4.8/classes/class_canvasitem.html e https://docs.godotengine.org/en/stable/classes/class_canvasitem.html43
Godot Engine Documentation — InputEventMouse (sistemi di coordinate Viewport vs CanvasLayer): https://docs.godotengine.org/en/stable/classes/class_inputeventmouse.html7
Godot Engine Documentation — Viewport (gui_get_hovered_control, set_input_as_handled, size_changed): https://docs.godotengine.org/en/stable/classes/class_viewport.html54
Godot Engine Documentation — AtlasTexture (region, margin, filter_clip): https://docs.godotengine.org/en/4.8/classes/class_atlastexture.html4
Godot Engine Documentation — TextureRect (limitazione STRETCH_TILE con AtlasTexture.margin): https://docs.godotengine.org/en/4.8/classes/class_texturerect.html45
Godot Engine Documentation — MultiMeshInstance2D & CanvasItem Shaders (INSTANCE_CUSTOM): https://docs.godotengine.org/en/stable/classes/class_multimeshinstance2d.html e https://docs.godotengine.org/it/stable/tutorials/shaders/shader_reference/canvas_item_shader.html46
Godot Engine Documentation — ResourceImporterDynamicFont, FontVariation, Using Fonts e Label (multichannel_signed_distance_field, msdf_pixel_range, opentype_features, avviso variation_embolden): https://docs.godotengine.org/en/4.4/classes/class_resourceimporterdynamicfont.html , https://docs.godotengine.org/en/4.8/classes/class_fontvariation.html , https://docs.godotengine.org/pt-br/4.x/classes/class_fontvariation.html , https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_fonts.html e https://docs.godotengine.org/en/4.8/classes/class_label.html8
Godot Engine Documentation — DisplayServer (get_display_safe_area, screen_get_dpi) e ZIPReader: https://docs.godotengine.org/en/stable/classes/class_displayserver.html e https://docs.godotengine.org/en/4.8/classes/class_zipreader.html17
Godot Engine Documentation — MainLoop (NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT): https://docs.godotengine.org/en/4.4/classes/class_mainloop.html26
Godot Engine Documentation — Using Viewports (SubViewport update modes): https://docs.godotengine.org/en/4.4/tutorials/rendering/viewports.html63
GitHub Issue godotengine/godot#10039 (storica, 2017 — _gui_input e mouse_filter con InputEventScreenTouch): https://github.com/godotengine/godot/issues/1003952
GitHub Proposal godotengine/godot-proposals#8582 (stato playback media esterno su piattaforme mobile): https://github.com/godotengine/godot-proposals/issues/858228
Skinning osu!mania e Sorgenti/Issue ppy/osu
Skinship — Mania Skinning Tutorial & skin.ini Guide (NoteBodyStyle, WidthForNoteHeightScale, allineamento centro testa/coda, Percy LN): https://skinship.xyz/tutorial/mania , https://skinship.xyz/wiki/mania e https://skinship.xyz/tutorial/skin_ini5
GitHub Issue ppy/osu#35502 (comportamento NoteBodyStyle 0/1/2 in stable vs lazer): https://github.com/ppy/osu/issues/3550238
GitHub Issue ppy/osu#22272 (stacking/z-order dei corpi e delle code LN in mania): https://github.com/ppy/osu/issues/2227239
GitHub Issue ppy/osu#26907 (WidthForNoteHeightScale tra stable e lazer): https://github.com/ppy/osu/issues/2690736
GitHub Issue ppy/osu#29223 (oscuramento/desaturazione LN e riciclo pool in lazer): https://github.com/ppy/osu/issues/2922342
GitHub Discussion ppy/osu#28373 (flip degli sprite in upscroll e versioni skin < 2.5): https://github.com/ppy/osu/discussions/2837341
Formati StepMania / Etterna, Timing, Wife3 e Licenze
StepMania Official Repository (MIT License): https://github.com/stepmania/stepmania90
Etterna Official Repository (MIT License): https://github.com/etternagame/etterna89
OutFox Wiki — .sm/.ssc Support & Tag Specification (#STOPS, #DELAYS, #TICKCOUNTS, #NOTES): https://outfox.wiki/dev/mode-support/sm-support16
ITG Wiki — Gimmicks (#BPMS, #STOPS, #WARPS, #SCROLLS, #SPEEDS, split timing .ssc): https://itgwiki.dominick.cc/en/packs-and-simfiles/gimmicks15
StepMania Timing Editor README (distinzione semantica #STOPS vs #DELAYS): https://ssc.ajworld.net/smte/README.html74
ITG Wiki — The 9ms Bias (#OFFSET e convenzione +9 ms): https://itgwiki.dominick.cc/en/packs-and-simfiles/the-9ms-bias18
telperion/nine-or-null (analisi e unificazione +9 ms vs null sync): https://github.com/telperion/nine-or-null80
StepMania 5.1 Changelog (somma stop + warp sulla stessa riga in NotesWriterSM e TimingData): https://www.stepmania.com/forums/general-questions/show/1189477
Etterna Wiki — Wife Scoring & ChartKey (Judge 4 windows 22,5/45/90/135/180 ms, principio di hash ChartKey): https://github.com/11brendon/etterna-wiki/blob/gh-pages/Wife.md21
minacalc-rs (riferimento architetturale MinaCalc v527 e 7 skillset MSD): https://github.com/Glubus/minacalc-rs20
Tipografia Open Source, UX Mobile e Audio Android
Fontsource — Barlow Condensed (tnum): https://fontsource.org/fonts/barlow-condensed/about10
FontAlternatives & CSSTypeStudio — Rubik (tnum, peso variabile 300–900): https://fontalternatives.com/fonts/rubik/ e https://www.csstypestudio.com/library/feature/tnum11
Google Fonts Issue google/fonts#1500 (supporto tnum su Exo 2): https://github.com/google/fonts/issues/15009
Font Roulette — Inter (tnum) e FontStyleLab (licenze OFL Chakra Petch / Fredoka): https://www.font-roulette.com/fonts/inter/ e https://www.fontstylelab.com/it/font-e-licenze65
Android Developers — Manage Audio Focus (AudioManager, MediaSession, comportamento Android 12+): https://developer.android.com/media/optimize/audio-focus29
Mobile Button Design & Touch Target Guidelines (Material Design 48×48 dp, Apple HIG 44×44 pt, spaziatura 8 dp): https://www.floow.design/blog/mobile-app-buttons-design e https://www.webenture.com/blog/touch-target-size-mobile-ux24
Bibliografia
Godot 4.8 Released: Features Trail3D and Texture Streaming, C#, https://note.com/happy_hornet506/n/n4675c94a2e3e?hl=en
Godot 4.8 – Putting all the pieces together! - SteamDB, https://steamdb.info/patchnotes/27297453/
PROMPT_DEEP_RESEARCH_V04.md
AtlasTexture — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_atlastexture.html
Tutorial | osu!mania Gameplay - skinship, https://skinship.xyz/tutorial/mania
Using InputEvent — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/tutorials/inputs/inputevent.html
InputEventMouse — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_inputeventmouse.html
Using Fonts — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_fonts.html
Update Exo-2 font with tnum to enable tabular-nums #1500 - GitHub, https://github.com/google/fonts/issues/1500
Barlow Condensed — Font Details & License | Fontsource, https://fontsource.org/fonts/barlow-condensed/about
Rubik Font Preview, https://fontalternatives.com/fonts/rubik/
Label — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_label.html
ResourceImporterDynamicFont - Godot Docs, https://docs.godotengine.org/en/4.4/classes/class_resourceimporterdynamicfont.html
FontVariation - Godot Docs, https://docs.godotengine.org/pt-br/4.x/classes/class_fontvariation.html
Gimmicks | ITG Wiki, https://itgwiki.dominick.cc/en/packs-and-simfiles/gimmicks
SM - Project Outfox Wiki, https://outfox.wiki/dev/mode-support/sm-support
ZIPReader — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_zipreader.html
The 9ms Bias | ITG Wiki, https://itgwiki.dominick.cc/en/packs-and-simfiles/the-9ms-bias
9ms offset still a thing? : r/Stepmania - Reddit, https://www.reddit.com/r/Stepmania/comments/kpqukx/9ms_offset_still_a_thing/
Glubus/minacalc-rs: Famous etterna msd calculator binded to rust, https://github.com/Glubus/minacalc-rs
Wife.md - 11brendon/etterna-wiki - GitHub, https://github.com/11brendon/etterna-wiki/blob/gh-pages/Wife.md
DisplayServer — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_displayserver.html
Upgrading from Godot 4.7 to Godot 4.8 - Godot Docs, https://docs.godotengine.org/en/4.8/tutorials/migrating/upgrading_to_godot_4.8.html
Touch Target Size: Mobile UX Guide (2026) - WebEnture, https://www.webenture.com/blog/touch-target-size-mobile-ux
Mobile Button Design: Sizes, States and Hierarchy Specs, https://www.floow.design/blog/mobile-app-buttons-design
MainLoop — Godot Engine (4.x) documentation in English, https://docs.godotengine.org/cs/stable/classes/class_mainloop.html
MainLoop — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_mainloop.html
Allow Mobile platforms to get external app media playback state #8582, https://github.com/godotengine/godot-proposals/issues/8582
Manage audio focus | Android media, https://developer.android.com/media/optimize/audio-focus
Understanding MediaSession and Audio Focus of Android, https://stackoverflow.com/questions/79355890/understanding-mediasession-and-audio-focus-of-android
All About osu!mania Skins｜れな - note, https://note.com/reina_vv/n/n63165c9a8a49?hl=en
Anyone know how to fix this stretched look on osu!mania? : r/OsuSkins, https://www.reddit.com/r/OsuSkins/comments/1e9zhmk/anyone_know_how_to_fix_this_stretched_look_on/
Skinnable Files List | Mania, https://skinship.xyz/wiki/mania
osu!mania - 나무위키, https://namu.wiki/w/osu!mania
osu!mania - NamuWiki, https://en.namu.wiki/w/osu!mania
"WidthForNoteHeightScale" Doesn't transfer over from stable mania, https://github.com/ppy/osu/issues/26907
osu!mania - ナムウィキ, https://ja.namu.wiki/w/osu!mania
NoteBodyStyle setting broken in mania · Issue #35502 - osu - GitHub, https://github.com/ppy/osu/issues/35502
Mania hold notes stack on top of other notes · Issue #22272 · ppy/osu, https://github.com/ppy/osu/issues/22272
How to make stage completely black : r/osumania - Reddit, https://www.reddit.com/r/osumania/comments/mzq8m0/how_to_make_stage_completely_black/
Up and Down arrows are not the right way (osu!lazer mania mode), https://github.com/ppy/osu/discussions/28373
mania greyed out long notes before being hit (rare) #29223 - GitHub, https://github.com/ppy/osu/issues/29223
CanvasItem — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_canvasitem.html
AtlasTexture — Godot Engine (3.0) documentation in English, https://docs.godotengine.org/en/3.0/classes/class_atlastexture.html
TextureRect — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_texturerect.html
MultiMeshInstance2D - Godot Docs, https://docs.godotengine.org/en/stable/classes/class_multimeshinstance2d.html
Shader CanvasItem — Godot Engine (4.x) documentazione in italiano, https://docs.godotengine.org/it/stable/tutorials/shaders/shader_reference/canvas_item_shader.html
skin.ini - Tutorial - skinship, https://skinship.xyz/tutorial/skin_ini
Control — Godot Engine (3.3) documentation in English, https://docs.godotengine.org/en/3.3/classes/class_control.html
Control — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_control.html
Overridable functions — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/tutorials/scripting/overridable_functions.html
Add handling of touch events in _gui_input_event #10039 - GitHub, https://github.com/godotengine/godot/issues/10039
Why ViewPort node does not have a mouse_filter property? : r/godot, https://www.reddit.com/r/godot/comments/17uaahw/why_viewport_node_does_not_have_a_mouse_filter/
Viewport — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_viewport.html
CanvasItem — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_canvasitem.html
Control — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_control.html
Godot: In a group of two ViewportContainers, only the second one, https://stackoverflow.com/questions/73208729/godot-in-a-group-of-two-viewportcontainers-only-the-second-one-receives-mouse
Using InputEvent — Godot Engine (3.2) documentation in English, https://docs.godotengine.org/en/3.2/tutorials/inputs/inputevent.html
Controllers, gamepads, and joysticks - Godot Docs, https://docs.godotengine.org/en/4.8/tutorials/inputs/controllers_gamepads_joysticks.html
Song Select scrolling and grouping · ppy osu - Lazer - GitHub, https://github.com/ppy/osu/discussions/27024
A Guide to osu!lazer｜Daphne - note, https://note.com/daphne922/n/ne6be026ba761?hl=en
cascade/README.md at master - GitHub, https://github.com/sheepexx/cascade/blob/master/README.md
Using Viewports — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/tutorials/rendering/viewports.html
Fonts with the OpenType feature tnum (Tabular numbers), https://www.csstypestudio.com/library/feature/tnum
Inter font pairings: fonts that go with Inter, https://www.font-roulette.com/fonts/inter/
Font e illustrazioni: licenze d'uso - FontStyleLab, https://www.fontstylelab.com/it/font-e-licenze
Font-variant-numeric for Google Fonts - Stack Overflow, https://stackoverflow.com/questions/54713764/font-variant-numeric-for-google-fonts
TextEdit — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_textedit.html
FontVariation — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_fontvariation.html
Godot 4.8 – Putting all the pieces together, https://godotengine.org/releases/4.8/
Stepmania format import and export · Issue #12 - GitHub, https://github.com/VortexCoyote/leraine-studio/issues/12
Difference between .sm and .ssc file types? : r/Stepmania - Reddit, https://www.reddit.com/r/Stepmania/comments/a1arfu/difference_between_sm_and_ssc_file_types/
Are there any good stepcharting guides out there? : r/Stepmania, https://www.reddit.com/r/Stepmania/comments/8vr0hd/are_there_any_good_stepcharting_guides_out_there/
StepMania 5 Tournament Edition - the spinal shark collective, https://ssc.ajworld.net/smte/README.html
What is the "S" symbol to the left of the banner? : r/Stepmania - Reddit, https://www.reddit.com/r/Stepmania/comments/5hgn42/what_is_the_s_symbol_to_the_left_of_the_banner/
For those who uses ArrowVortex, what are these and how do you, https://www.reddit.com/r/Stepmania/comments/87djh5/for_those_who_uses_arrowvortex_what_are_these_and/
How can I install Stepmania 3.95?, https://www.stepmania.com/forums/general-questions/show/11894
How can I install Stepmania 3.95?, https://stepmania.com/forums/general-questions/show/11894
stepmania:variants [wiki.raccoon.fun], https://wiki.raccoon.fun/stepmania:variants
+9ms or Null? a StepMania simfile unbiasing utility - telperion - GitHub, https://github.com/telperion/nine-or-null
etternagame/etterna v0.71.0 on GitHub - NewReleases.io, https://newreleases.io/project/github/etternagame/etterna/release/v0.71.0
Companella — osu!mania companion, https://www.erdbee.re/
EtternaOnline, https://etternaonline.com/users/Thejoker2903/scores/2666884
Death Waltz - AAAA (121 Marvelouses) - YouTube, https://www.youtube.com/watch?v=_VPWD1lPGfQ
What judge is comparable to osu!mania's judgement system? - Reddit, https://www.reddit.com/r/Etterna/comments/1xjd76c/what_judge_is_comparable_to_osumanias_judgement/
What is Judge 7 and how does it work? : r/Etterna - Reddit, https://www.reddit.com/r/Etterna/comments/11f4uvu/what_is_judge_7_and_how_does_it_work/
Can anyone tell me what this value is and how it's calculated? I, https://www.reddit.com/r/Etterna/comments/zzzw9g/can_anyone_tell_me_what_this_value_is_and_how_its/
How-To Guide - Ace Of Arrows Simfiles, http://aceofarrows.weebly.com/how-to-guide.html
etternagame/etterna: Advanced cross-platform rhythm game focused, https://github.com/etternagame/etterna
Heres a zip all you need for STEPMANIA!, https://www.stepmania.com/forums/stepmania-releases/show/21476
Etterna (rhythm game) - EverybodyWiki Bios & Wiki, https://en.everybodywiki.com/Etterna_(rhythm_game)
GitHub - stepmania/stepmania-site: StepMania's Website, forums, etc., https://github.com/stepmania/stepmania-site
Material Design Guidelines: A Practical Overview | InsideEdge, https://insideedge.club/roadmaps/ui-ux-design/phase-9-mobile-responsive-design/material-design-guidelines-overview
Design Affordances (Grade A) - Claude Skill - Skills Directory, https://www.skillsdirectory.com/skills/intense-visions-design-affordances
DisplayServer - 《Godot 游戏引擎v4.3 中文文档》 - 书栈网, https://www.bookstack.cn/read/godot-4.3-zh/aee179f056eb9314.md
Creating applications — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/tutorials/ui/creating_applications.html
Viewport — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_viewport.html
Audio Manager :: Godot 4 Recipes - KidsCanCode, https://kidscancode.org/godot_recipes/4.x/audio/audio_manager/index.html
Basic Audio Manager in Godot 4 - Tutorial - GoTut, https://www.gotut.net/basic-audio-manager-in-godot-4/
Node — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_node.html
AtlasTexture — Godot Engine (4.x) documentation in English, https://docs.godotengine.org/cs/4.x/classes/class_atlastexture.html
StepMania - GitHub, https://github.com/stepmania/stepmania