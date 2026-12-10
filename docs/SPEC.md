Specifiche Tecniche, Architetturali e UX per un Client Mobile Godot 4 di osu!mania 4K e osu!taiko
Per trasformare il tuo prototipo attuale (parser .osk e rendering base 4K privo di interfaccia) in un client mobile competitivo paragonabile a Malody V — con parità meccanica 1:1 rispetto a osu!mania 4K e osu!taiko, più una chart preview scorribile con barra di lunghezza e intensità note stile Etterna — occorre colmare quattro divari strutturali prima di costruire le schermate: il disaccoppiamento totale tra logica di gioco pura e nodi Godot (indispensabile per il testing headless multi-agente), la fedeltà matematica alle finestre di giudizio e ai sistemi di punteggio/salute di osu!, l'ingegneria mobile specifica per Godot 4 su Android/iOS (sincronizzazione audio compensata, multitouch raw a bassa latenza, rendering 120 Hz senza allocazioni) e un sistema UI procedurale scalabile privo di asset grafici complessi. Questo documento è strutturato direttamente come specifica tecnica di riferimento (docs/SPEC.md) e manuale operativo pronto per avviare un flusso multi-agente con Claude Code in quattro iterazioni controllate tramite git worktrees e test automatici.
Due limiti tecnici condizionano fin da subito le scelte progettuali. Primo, secondo discussioni sul forum ufficiale Godot e su Reddit, Godot 4 non include ancora un driver nativo AAudio/Oboe in release stabile su Android (esiste una PR in bozza) e AudioServer.get_output_latency() può restituire valori imprecisi o nulli su alcuni dispositivi, oltre a non rilevare mai il ritardo introdotto da cuffie Bluetooth1: un wizard di calibrazione audio/visiva integrato è quindi obbligatorio. Secondo, alcune costanti interne di osu! non risultano esplicitate integralmente nella documentazione pubblica secondaria esaminata — in particolare i coefficienti numerici HitPunishment per tutti i giudizi di Mania ScoreV1, la formula base per singola nota di Taiko ScoreV1, la finestra temporale in millisecondi del doppio input nei Finisher, gli hit richiesti negli Swell per OD e le maschere binarie esatte di hitSound/type nel formato .osu v14; nei punti segnalati, l'agente Core dovrà verificare tali costanti direttamente contro il codice sorgente open-source di riferimento (ppy/osu).
Parità Meccanica e Regole di Gioco: osu!mania 4K e osu!taiko
La fedeltà percepita da un giocatore esperto di rhythm game dipende da quattro sottosistemi: finestre temporali di giudizio (Hit Windows), regole di lock e note lunghe, calcolo della velocità di scorrimento e sistema di punteggio/salute.
Finestre Temporali di Giudizio (Hit Windows) e Scaling con OD
Sia osu!mania sia osu!taiko derivano le proprie finestre dall'attributo OverallDifficulty (OD, da 0 a 10), ma adottano curve, granularità e regole di arrotondamento differenti6. In osu!stable, il controllo di inclusione in Mania usa la disuguaglianza hit_error <= round(hit_window) (allargando la finestra fino a +0,5 ms per lato), mentre in Taiko usa hit_error < round(hit_window) (restringendola fino a -0,5 ms per lato)7. Inoltre, in Mania stable il giudizio massimo (MAX / 320) resta fisso a ±16,5 ms indipendentemente dall'OD, laddove in osu!lazer anche la finestra MAX si restringe al crescere dell'OD6.

L'interazione dei modificatori sulle finestre introduce una divergenza chiave che il ruleset deve implementare separatamente per le due modalità6. Secondo analisi della community su osu!stable, in Mania i mod EZ e HR agiscono direttamente sulle finestre calcolate tramite moltiplicatori fissi (× 7/5 e × 5/7, inclusa la finestra MAX), mentre i rate mod come DT scalano le finestre insieme alla velocità per mantenere costante la precisione percepita dal giocatore (con un piccolo scarto legacy di 1/6 di ms riportato in DT stable)6. In Taiko, invece, EZ e HR trasformano il valore di OD, mentre DT e HT non alterano l'OD ma accorciano o allargano del 33% le finestre in tempo reale7.

Modalità
Giudizio
Formula Base (± ms)
Effetto EZ
Effetto HR
Effetto DT / HT
osu!mania
MAX (320)
16 (+0,5 stable)6
Tutte le finestre × 7/5 (+0,5 ms)10
Tutte le finestre × 5/7 (+0,5 ms), incluso MAX6
Finestre scalate col rate per mantenere invariata la precisione reale9
osu!mania
300 / 200 / 100 / 50
64 - 3×OD / 97 - 3×OD / 127 - 3×OD / 151 - 3×OD (+0,5 stable)6
× 7/5 (+0,5 ms)10
× 5/7 (+0,5 ms)10
Scalate col rate (quirk legacy -1/6 ms in DT stable opzionale)6
osu!taiko
Great (300)
50 - 3×OD (-0,5 stable)7
Dimezza OD (OD × 0,5)7
Moltiplica OD × 1,4 (cap a 10)7
DT: -33% (× 2/3 in tempo reale); HT: +33% (× 4/3)7
osu!taiko
Ok (100)
120 - 8×OD (OD ≤ 5) / 110 - 6×OD (OD ≥ 5)7
Dimezza OD7
OD × 1,4 (cap a 10)7
DT: × 2/3; HT: × 4/37
osu!taiko
Miss
135 - 8×OD (OD ≤ 5) / 120 - 5×OD (OD ≥ 5)7
Dimezza OD7
OD × 1,4 (cap a 10)7
DT: × 2/3; HT: × 4/37
Meccaniche Specifiche di osu!mania 4K
Per ottenere una replica fedele su 4K occorrono quattro comportamenti rigorosi oltre al semplice tap su corsia7. Il primo riguarda le Hold Notes (Long Notes / LN), che si comportano diversamente tra le due generazioni di osu!: in ScoreV1 (osu!stable) una LN assegna un unico giudizio combinando gli errori temporali di pressione (testa) e rilascio (coda), con il vincolo che il giudizio finale non può superare quello ottenuto sulla testa14; in ScoreV2 / osu!lazer testa e coda producono invece due giudizi separati, con finestre di rilascio ampliate di 1,5×, combo break al rilascio anticipato e tetto massimo di giudizio a 50 sulla coda in caso di ri-presa o testa mancata8. È opportuno esporre un selettore di ruleset (Classic / ScoreV1 vs Lazer / ScoreV2) nelle impostazioni.
Il secondo comportamento è il Note Lock per colonna: ogni pressione viene instradata alla nota cronologicamente più vecchia ancora colpibile in quella corsia; una nota smette di accettare input appena inizia la successiva, e colpire una nota successiva manda in Miss le note precedenti rimaste in attesa7. Premere una corsia vuota al di fuori della finestra di early miss non spezza la combo8.
Il terzo è lo Scroll Speed standardizzato su scala da 1 a 40, mantenuto costante al variare del rate del brano quando è attivo il blocco velocità8. Secondo la formula documentata dalla community di osu!mania per convertire la velocità nello spazio verticale canonico di 480 px (dove HitPosition è la coordinata della linea di giudizio), il tempo di visibilità di una nota sullo schermo è16:

Il motore deve supportare nativamente i cambi di velocità (SV) dei green timing points, offrendo al contempo un mod stile Malody (Const) per disattivarli durante l'allenamento8. Infine, la gestione della salute (HP) in osu!mania disabilita completamente il drain passivo: solo gli esiti sugli hit object modificano la barra, con lenta rigenerazione mentre si mantengono premute le Hold Notes13. Va evitata l'anomalia segnalata su osu!lazer (issue #25648) in cui a HP ≥ 10 riemergeva un lento drain passivo18.
Meccaniche Specifiche di osu!taiko
osu!taiko opera su una singola corsia orizzontale (scorrimento destra → sinistra verso il recettore circolare accanto al tamburo) con dinamiche del tutto proprie19. Le note rosse (Don) richiedono l'input centrale, mentre le blu (Kat) richiedono l'input sul bordo; colpire il colore sbagliato, oppure premere rosso e blu contemporaneamente, registra un Miss, laddove i colpi a vuoto su corsia libera non spezzano la combo13. Le note grandi (Big Notes / Finishers) raddoppiano i punti se colpite simultaneamente con entrambi i tasti dello stesso colore, assegnando invece punteggio singolo con un solo tasto20.
I due oggetti speciali richiedono regole dedicate. I Drumroll (slider gialli con tick bianchi sliderscorepoint) in ScoreV1 possono essere ignorati senza penalità di combo o salute, ma ogni tick colpito conferisce 300 punti fissi; in ScoreV2 richiedono invece almeno un colpo per evitare il miss13. Sull'effetto dei drumroll sulla barra HP le fonti divergono: le FAQ ufficiali di osu! indicano che non recuperano salute13, mentre guide della community riferiscono un recupero minimo sui tick bianchi21 — un dettaglio da verificare direttamente in TaikoHealthProcessor.cs. Gli Swell (Denden / Spinner) richiedono un numero prefissato di colpi alternati Don/Kat entro la loro durata: non incrementano la combo né la salute, assegnano 300 punti fissi a colpo e un bonus Great da nota grande al completamento13. Per impedire exploit tramite accordi simultanei, va replicata la regola di osu!stable documentata nell'issue #24780 di ppy/osu: massimo un tick per frame e un cooldown punitivo di 30 ms se il giocatore preme due volte lo stesso colore senza alternare24.
Un aspetto critico su smartphone riguarda la Scroll Velocity (SV) e l'Aspect Ratio. Secondo analisi della community basate sullo spazio di riferimento 800×600, la velocità base con SliderMultiplier = 1,4 è 245 px/beat (175 × 1,4), modulata dal fattore SV dei green timing points (-100 / beatLength)25. Poiché la distanza dal bordo sinistro al recettore resta fissa a 165 px, la lunghezza della corsia cresce con il rapporto d'aspetto r secondo 600 × r - 165 (635 px su 4:3, 901 px su 16:9)25: sugli smartphone moderni ultra-wide (19,5:9 o 20:9) questo estende la corsia e altera drasticamente la lettura rispetto al desktop. L'app deve quindi offrire un'impostazione "Taiko Aspect Ratio Lock" (4:3, 16:9, Full Width) oltre a un moltiplicatore di scroll personalizzabile.
Per la salute (Norma 50%), osu!taiko disabilita il drain passivo: la barra inizia vuota (0%) e per superare la mappa occorre chiudere con almeno il 50% di riempimento, dove i Great contribuiscono sensibilmente più degli Ok (analogamente all'ispirazione arcade di Taiko no Tatsujin, in cui un Full Combo di soli Ok può comunque fallire la norma)20. Infine, dai feedback competitivi su osu!lazer (discussioni #37599 e #25026) emergono tre toggle molto richiesti dai giocatori esperti da includere fin da subito: (a) Snap hit animations to drum center (evita misreading su stream densi) rispetto alla posizione reale del colpo; (b) Legacy Finisher Hitsounds (suono forte riprodotto solo sulle Big Notes, evitando il disturbo di finisher involontari durante stream veloci monocolore); (c) Hide Hit Animations with HUD e corretto fade-in temporale degli Swell28.
Sistema di Scoring, Accuracy e Modificatori
Le due modalità gestiscono punteggio e moltiplicatori in modo profondamente asimmetrico12. In osu!mania ScoreV1, l'unica modalità osu! dotata di tetto a 1.000.000 punti già in ScoreV1, il punteggio di ogni nota si ripartisce equamente tra BaseScore e BonusScore, governato da un accumulatore Bonus limitato nell'intervallo [0, 100] (valore iniziale 100)32:



Ogni MAX (r300) incrementa il Bonus di +2, ogni 300 di +1, i giudizi 200, 100 e 50 lo riducono e un Miss lo azzera33. L'accuratezza di Mania ScoreV1 equipara MAX e 300 (peso 300), mentre ScoreV2 assegna peso 305 a MAX e 300 a 300 (in osu!lazer il peso del giudizio Perfect/Great è stato ulteriormente raffinato rispetto a ScoreV2 classico, come discusso in ppy/osu #22413)30:

In osu!lazer, ManiaScoreProcessor calcola lo score standardizzato su 1.000.000 tramite 500000 × Accuracy × comboProgress + 500000 × Accuracy^5 × accuracyProgress + bonusPortion31. In osu!taiko ScoreV1, invece, il punteggio per nota cresce a scaglioni ogni 10 di combo fino al limite di 100 combo (azzerandosi al break), raddoppia sulle Big Notes colpite a due dita, dimezza sugli Ok e riceve un +20% durante il Kiai Time (Go-Go Time), con celebrazioni di combo ogni 50 colpi13. I gradi di Taiko seguono: SS = 100%, S > 95% (almeno 90% Great), A > 90% (almeno 80% Great), B > 80% (almeno 70% Great)13.

Oltre ai mod standard (EZ, NF, HT, HR, DT/NC, HD, FL, SD, PF, Auto)12, la suite per un client stile Malody V ed Etterna deve integrare i modificatori specifici di osu!mania e allenamento: Fade In (FI) (copertura progressiva dall'alto dal 20% fino al 70% a 500x combo39), Mirror (MR) (inversione colonne 0↔3 e 1↔2), Random (RD) (permutazione casuale delle corsie40), Hold Off (HO) (trasforma tutte le LN in note singole41), Invert (IN) (con soglia minima di durata LN a 1/12 o 1/8 di beat per evitare note impossibili42) e Custom Rate continuo — prendendo spunto sia da osu!lazer (1,01x–2,00x) sia da Etterna (fino a 0,70x e oltre), si propone un intervallo unificato 0,50x–2,00x a passi di 0,05x (o 0,01x in modalità avanzata)43.
Checklist di verifica su ppy/osu per Agent A (Core): prima di chiudere i test unitari, estrarre direttamente dal repository ufficiale ppy/osu (classi ManiaScoreProcessor.cs, TaikoScoreProcessor.cs, TaikoHealthProcessor.cs, Swell.cs, DrawableHit.cs, LegacyBeatmapDecoder.cs) le seguenti costanti non completamente esplicitate nella documentazione estratta: (1) valori HitValue, HitBonusValue, HitBonus e HitPunishment per i giudizi 200, 100 e 50 in Mania ScoreV1; (2) punteggio base per nota e incremento per decina di combo in Taiko ScoreV1, oltre all'eventuale contributo HP dei tick di Drumroll; (3) finestra temporale in ms per il secondo colpo nei Finisher Taiko; (4) numero esatto di hit richiesti in uno Swell in funzione di durata e OD; (5) maschere binarie esatte di type e hitSound in .osu v14.
Pipeline File: Parser .osu v14 e Skinning Completo .osk / skin.ini
Il prototipo esistente possiede già un parser .osk e un player 4K basilare; occorre estendere la pipeline affinché sia tollerante ai file reali della community, supporti entrambe le modalità e indicizzi centinaia di mappe su mobile senza bloccare il thread principale.
Estensione del Parser .osu v14 e Gestore Archivi .osz
Un pacchetto .osz è un archivio ZIP contenente audio, sfondi, hitsound e uno o più file testuali .osu (formato standard v14, mantenendo compatibilità tollerante per versioni precedenti e per l'export v128 di osu!lazer)19. Il parser deve popolare una classe dati pura BeatmapData coprendo tutte le sezioni canoniche:

Sezione .osu
Campi Essenziali
Regole di Interpretazione (4K Mania & Taiko)
[General]
AudioFilename, PreviewTime, Mode
Mode: 3 = Mania (filtrare CircleSize == 4 per 4K nativo), Mode: 1 = Taiko nativo48. (Mode: 0 opzionale per future conversioni automatiche).
[Metadata]
Title, TitleUnicode, Artist, ArtistUnicode, Creator, Version, Tags, BeatmapID, BeatmapSetID
Indicizzati in cache locale JSON/SQLite per ricerca istantanea su Song Select senza rileggere i .osu.
[Difficulty]
HPDrainRate, CircleSize, OverallDifficulty, SliderMultiplier, SliderTickRate
In Mania CircleSize indica il numero di colonne (4)48. In Taiko SliderMultiplier e SliderTickRate controllano velocità e tick dei Drumroll26.
[Events]
Background image e break periods
Percorso immagine di sfondo (banner e gameplay dim) e intervalli di pausa51.
[TimingPoints]
time,beatLength,meter,sampleSet,sampleIndex,volume,uninherited,effects
Punto rosso (uninherited == 1): beatLength > 0 in ms/beat (BPM = 60000 / beatLength), genera le barline in base a meter8. Punto verde (uninherited == 0): beatLength < 0 produce SV = -100,0 / beatLength (senza clamp arbitrari alti, poiché le mappe SV estreme usano valori come -1000027). Flag Kiai Time in effects8.
[HitObjects]
x,y,time,type,hitSound,objectParams,hitSample
Mania 4K: x nell'intervallo 0..512 mappato sulle 4 colonne54; bit 7 (128) identifica una Hold Note con endTime in objectParams54. Taiko: Don vs Kat e Big/Finisher derivano dai flag hitSound, mentre Drumroll (durata length / (SliderMultiplier × 100 × SV) × beatLength × repeats) e Swell derivano da type19.
Per evitare tempi di caricamento lunghi su smartphone, BeatmapLibrary deve scansionare in background tramite WorkerThreadPool solo le intestazioni ([General], [Metadata], [Difficulty]) e calcolare una sola volta le statistiche leggere (durata, BPM dominante, conteggio note, vettore di densità) salvandole in una cache locale (user://library_cache.json o SQLite), riservando il parsing integrale di [HitObjects] alla selezione effettiva della mappa.
Motore Skin .osk / skin.ini v2.7 (Incluso Supporto Percy LN e Taiko)
L'importatore .osk (ZIP estratto in user://skins/<skin_name>/) deve implementare lo standard skin.ini v2.757 con risoluzione case-insensitive dei nomi file (indispensabile su Android/Linux a differenza di Windows) e catena di fallback @2x (asset@2x.png → asset.png → skin nativa di default)57.
Per la sezione [Mania] (Keys: 4), il SkinLoader deve applicare la geometria dello stage (ColumnStart, ColumnWidth per ciascuna colonna, ColumnSpacing, ColumnLineWidth, ColourColumnLine, HitPosition da 0 a 500 con default 402, ScorePosition, ComboPosition, UpsideDown, KeysUnderNotes, JudgementLine)58 e risolvere gli asset per corsia (NoteImage0..3 con suffissi H, L, T, KeyImage0..3 e D, LightingNWidth, LightingLWidth, Hit0..Hit300g)58. Una criticità specifica del mobile riguarda le Percy / Cut LN: molte skin 4K usano NoteBodyStyle (0 = stretch, 1 = tile coda→testa, 2 = tile testa→coda) con texture del corpo LN lunghe fino a 40.000 px dotate di una fascia trasparente superiore per accorciare visivamente la coda65. Poiché le GPU mobile impongono limiti rigidi sulla dimensione massima delle texture, il SkinLoader deve ispezionare l'Image prima di caricarla in VRAM: qualora l'altezza superi una soglia sicura (es. 4096 px), calcolare la frazione trasparente di taglio, ridimensionare o ritagliare in sicurezza la texture preservando il rapporto visivo e affiancare nelle impostazioni uno slider nativo "LN Visual Cut (ms)" utilizzabile con qualsiasi skin.
Per osu!taiko, il SkinLoader deve gestire tutti i componenti canonici descritti dallo standard v2.7: taiko-bar-left.png, taiko-bar-right.png, taiko-bar-right-glow.png (Kiai Time), taiko-drum-inner.png e taiko-drum-outer.png (specchiati sinistra/destra), taiko-barline.png, taikohitcircle.png e taikobigcircle.png (236×236 @2x con tintura moltiplicativa forzata rossa/blu applicata solo alla base, mai ai rispettivi overlay), taiko-roll-middle.png (2×256 scalato lungo il drumroll), taiko-roll-end.png (128×256) e sliderscorepoint.png57.
Song Select Avanzato: Chart Preview Scorribile e Grafico Intensità Stile Etterna
La funzione centrale che distingue l'app nella ricerca brani è una preview live della chart scorribile accoppiata a una barra di lunghezza e densità note modellata sul ChartPreviewer e sul ChordDensityGraph di Etterna67.
Algoritmo del Chord / Note Density Graph (CDG)
Il modulo ChartDensityCalculator (classe RefCounted pura, priva di dipendenze grafiche) trasforma gli HitObject in una struttura leggera ChartDensityData suddividendo l'intervallo utile della mappa (first_note_time → last_note_end_time) in un numero fisso di colonne uniforme (come specifica di progetto mobile, 120–200 bucket offrono alta leggibilità su schermo orizzontale senza aliasing). Per osu!mania 4K, in ogni finestra temporale Δt (scalata dinamicamente dividendo i tempi per playback_rate quando cambia il Rate67), gli onset simultanei vengono raggruppati per dimensione dell'accordo — 1 = Single/Stream, 2 = Jump, 3 = Hand, 4 = Quad — rendendo ogni colonna un istogramma impilato la cui altezza esprime gli NPS (Note Per Second) e i cui strati cromatici distinguono a colpo d'occhio uno stream da un chordjack. Per osu!taiko, l'altezza codifica gli NPS locali e il colore evidenzia la frequenza dei cambi colore Don/Kat (fattore primario di difficoltà di lettura in Taiko oltre alla stamina69), sovrapponendo bande dorate per il Kiai Time e marcatori dedicati alla base per Drumroll e Swell.
Live Chart Previewer, Audio Scrubbing e Prevenzione dei Bug Storici
L'analisi dei ticket di sviluppo storici di Etterna (issue #368 e changelog v0.75.0) mette in guardia contro cinque difetti ricorrenti che la nostra implementazione Godot deve prevenire strutturalmente67:
Riuso diretto del Playfield Renderer: il ChartPreviewWidget incapsula lo stesso renderer 4K o Taiko in modalità read-only dentro un Control con clip_contents = true (o SubViewport), guidato da una variabile preview_time_ms sincronizzata all'AudioStreamPlayer di anteprima.
Scrubbing tattile bidirezionale con tooltip: trascinare il dito lungo il ChordDensityGraph aggiorna istantaneamente la playhead e le note nel mini-playfield (anche a brano in pausa) ed esegue audio_player.seek(t) con debounce di 30–50 ms durante il drag per prevenire scricchiolii audio. Sopra il punto di tocco compare un tooltip dinamico con Timestamp (mm:ss), NPS locale e BPM corrente68.
Fallback su PreviewTime anomali: nei file .osu con PreviewTime negativo o successivo all'ultima nota, il sistema deve posizionarsi automaticamente al 40% della durata (o sul picco di densità) anziché bloccare il previewer67.
Ricalcolo leggero al cambio Rate: variare il rate scala soltanto l'asse temporale e gli NPS mostrati (NPS_eff = NPS_base × rate) senza riparsare la mappa67.
Prevenzione memory leak e flickering: una cache LRU in memoria (proposta: ultime 15 mappe) con token di cancellazione asincrona evita accumuli di stream audio e sfarfallii del grafico durante lo scorrimento rapido della lista brani67.

Ingegneria Mobile Godot 4: Audio Sync, Rate Mods, Multitouch e 120 Hz
In un rhythm game mobile la precisione percepita dipende dal ciclo input → giudizio → feedback al millisecondo. In Godot 4 su Android e iOS servono quattro soluzioni ingegneristiche mirate.
Sincronizzazione Audio e Compensazione della Latenza Android
Poiché Godot miscela l'audio a blocchi discreti, leggere soltanto AudioStreamPlayer.get_playback_position() restituisce un tempo a gradini disallineato rispetto agli altoparlanti71. La formula raccomandata dalla documentazione ufficiale di Godot combina la posizione di riproduzione con il tempo trascorso dall'ultimo mix e la latenza d'uscita71:

A causa della concorrenza tra thread audio e thread di gioco, occorre applicare un guardiano monotonico: se il campione letto risulta minore del frame precedente, viene scartato a favore dell'avanzamento interpolato finché il clock hardware non lo supera71. La documentazione Godot evidenzia anche l'alternativa basata sul clock di sistema (Time.get_ticks_usec() compensato all'avvio con get_time_to_next_mix() + get_output_latency()) per brani di pochi minuti a velocità fissa71, ma il clock ibrido ancorato allo stream gestisce più naturalmente pause, seek e cambi di rate.
Poiché su Android il valore riportato da get_output_latency() può risultare nullo o inaffidabile e qualsiasi dispositivo Bluetooth aggiunge una latenza opaca al motore1, il sottosistema audio deve includere tre contromisure pratiche:
Wizard di Calibrazione integrato (Audio + Visual Offset): schermata dedicata con un click metronomico ogni 0,5 s e impulso visivo sincronizzato; il giocatore esegue circa 16 tap, l'algoritmo scarta i primi 4 (assestamento) e salva la mediana degli errori in millisecondi in ConfigFile, offrendo offset audio globale, offset visivo separato e aggiustamento rapido per singola mappa1.
Precaricamento hitsound e warm-up: tutti i suoni di percussione (Don, Kat, Clap, keysound Mania) vanno precaricati in RAM con silenzio iniziale rimosso (trimmed), gestiti tramite pool con max_polyphony configurato, riproducendo un suono silenzioso all'avvio dell'app per risvegliare il percorso audio Android ed evitare lag sul primo tocco4.
Tuning conservativo del buffer: allineare il mix_rate al valore nativo più diffuso sui dispositivi mobili (es. 48 kHz per limitare il resampling CPU) e consentire all'utente di regolare la latenza del buffer di uscita a piccoli passi testando sia dispositivi recenti sia telefoni economici4.
Rate Mods (DT / HT / Custom Rate) e Compromesso Pitch-Shift
In Godot 4 AudioStreamPlayer.pitch_scale varia simultaneamente velocità e intonazione75, comportamento ideale e a latenza zero per Nightcore e Daycore75. Per emulare Double Time, Half Time o Custom Rate preservando il pitch, la soluzione supportata nativamente in Godot 4 instrada la musica su un AudioBus dedicato con AudioEffectPitchShift impostato all'inverso della velocità (effect.pitch_scale = 1.0 / player.pitch_scale)77.
Poiché AudioEffectPitchShift elabora l'audio tramite FFT (fft_size da 256 a 4096 campioni, oversampling default 4), introduce latenza aggiuntiva, maggior carico CPU e possibili artefatti (warbling o smearing) sui transienti percussivi75. Conviene quindi esporre un toggle "Mantieni Pitch su Rate Mod": disattivato di default per garantire la minima latenza su ogni dispositivo, attivabile a scelta con FFT_SIZE_1024 come compromesso tra stabilità timbrica e ritardo, compensando l'offset FFT sul clock di gioco.
Ergonomia Touch Stile Malody V e Gestione Multitouch Raw
Le recensioni dei giocatori di Malody e osu!lazer su mobile mettono in luce due punti dolenti ricorrenti: in 4K le dita (specialmente gli anulari) tendono a colpire più in alto rispetto alla grafica dei tasti mancando la hitbox17, mentre in Taiko la mancanza di layout alternativi penalizza chi non usa il tamburo classico80.
Per risolverli alla radice, il gioco deve evitare i nodi Button (incompatibili col multitouch simultaneo) e superare i limiti di ancoraggio di TouchScreenButton83, adottando un TouchInputRouter che intercetta direttamente InputEventScreenTouch (e opzionalmente InputEventScreenDrag) in _input(event) tracciando una mappa finger_index -> active_action84. Questo approccio impedisce la perdita di input su accordi a 4 dita o Finisher simultanei87, lega il rilascio di ogni Hold Note allo stesso dito che l'ha iniziata84 e registra il timestamp Time.get_ticks_usec() all'istante esatto dell'evento prima del frame grafico8. L'interfaccia deve sempre rispettare DisplayServer.get_display_safe_area() per notch, punch-hole e gesture di sistema17.

Modalità
Preset e Layout Touch Richiesti
Personalizzazione Ergonomica
osu!mania 4K
Landscape 4-Finger (tablet/telefono orizzontale) e Portrait Thumb/4-Finger (verticale compatto)88.
Hitbox estesa verticalmente di default (60–100% della corsia) per evitare miss con gli anulari17; editor drag & resize in-game di posizione, larghezza colonne e margine inferiore stile Malody V17.
osu!taiko — 4-Key
Tre preset standard di osu!lazer mobile: KDDK (Kat-Don-Don-Kat), DDKK (Don a sinistra, Kat a destra) e KKDD (Kat a sinistra, Don a destra)80.
Larghezza e altezza delle 4 fasce touch regolabili nella metà inferiore dello schermo, con feedback visivo istantaneo sul tap4.
osu!taiko — Touch Drum
Tamburo tattile nella metà inferiore (stile Taiko no Tatsujin mobile): area interna divisa sinistra/destra per i Don, corona esterna divisa sinistra/destra per i Kat82.
Raggio interno/esterno personalizzabile e possibilità di usare l'intera area esterna dello schermo come rim (Kat) per ridurre gli errori di mira ad alta velocità.
Rendering a 120 Hz, Object Pooling e Practice Mode
Per mantenere frame time costanti a 90/120 Hz su smartphone e tablet (livello già raggiunto da Malody su iPad Pro17), nessuna nota o effetto deve essere istanziato o distrutto a runtime con instantiate() / queue_free(). Tutti gli oggetti ricorrenti (note 4K, componenti LN, cerchi Don/Kat, barline, pop-up di giudizio) devono provenire da un Object Pool pre-allocato al caricamento della mappa, dotato di metodo reset() esplicito per prevenire stati residui89. Per minimizzare le draw call GPU durante stream ad alta densità, i playfield dovrebbero ricorrere a MultiMeshInstance2D o al disegno batched in _draw()90. Va inoltre inclusa una Practice Mode ispirata a Malody V con selezione di sezione in loop (A–B), velocità variabile e Autoplay senza salvataggio del punteggio37.
Direzione Artistica, Sistema UI/UX e Specifiche Stilistiche
Poiché l'applicativo attuale non dispone ancora di grafica, la strategia più rapida e coerente per un team di agenti Claude Code consiste nell'adottare un design system procedurale e modulare in Godot 4 (Theme globale + StyleBoxFlat + shader 2D leggeri). Ciò elimina il collo di bottiglia degli asset illustrati a mano, assicura nitidezza perfetta su ogni densità di pixel e permette di modificare l'intera estetica intervenendo su un unico file di tema.
Identità Visiva Proposta: "Cyber-Tactile Arcade Minimalist"
La direzione stilistica combina la pulizia geometrica di osu!lazer, la compattezza tattile di Malody V e la vocazione analitica di Etterna. La palette poggia su superfici scure OLED-friendly per esaltare il contrasto cromatico delle corsie 4K e delle note Don/Kat:
Token UI
Valore Hex
Utilizzo Specifico
bg_canvas
#0B0E14
Sfondo base schermate (con sfondo mappa sfocato e oscurato dal 65% all'85% di dim configurabile)
surface_card
#141923
Card lista brani, pannelli laterali, drawer impostazioni (corner_radius = 12 px, bordo 1 px #252E42)
surface_elevated
#1C2333
Card selezionata, modali, controlli secondari, tooltip floating dello scrubbing
accent_mania
#00D4FF
Accento primario modalità osu!mania 4K, playhead di preview, badge 4K
accent_taiko_don
#FF4757
Accento Don (Rosso), badge modalità Taiko, indicatori Miss/Errore
accent_taiko_kat
#2E86DE
Accento Kat (Blu), pulsanti secondari di conferma
accent_gold
#FFC312
Giudizio MAX/SS, glow Kiai Time, barra Norma Taiko raggiunta (≥50%)
text_primary / text_muted
#F1F5F9 / #94A3B8
Tipografia geometrica sans-serif (Inter o Noto Sans) abbinata a font monospace (JetBrains Mono) per score, BPM e UR
Architettura delle Schermate e Componenti HUD
L'interfaccia si articola in cinque schermate snelle ottimizzate per l'uso con i pollici:
Main Hub: quattro macro-ingressi immediati (Play, Import .osz/.osk, Skin & Touch Layout, Audio Calibration & Settings) più il collegamento rapido all'ultima mappa giocata.
Song Select: layout bipartito (come definito nel wireframe precedente) con ricerca testuale istantanea (titolo, artista, mapper, tag), filtri modalità (All, 4K Mania, Taiko), ordinamento (Titolo, BPM, Durata, NPS), Chart Preview Live + Chord Density Graph scorribile, drawer a comparsa per Mods (con badge moltiplicatore aggiornato in tempo reale) e controllo Rate (0,50x–2,00x).
Gameplay HUD (completamente disattivabile o skinnabile): in alto a sinistra la barra HP — con una tacca dorata nitida sul 50% Norma in Taiko, superando la scarsa leggibilità della skin default di osu!20 — e in alto a destra punteggio monospace, accuratezza percentuale e anello circolare di avanzamento brano13. Nella fascia inferiore centrale opera una Hit Error Bar (UR Meter) stile osu!/Etterna con tick colorati degli ultimi colpi (early a sinistra, late a destra) e indicatore EWMA della media mobile74. Il menu di pausa offre Resume con conto alla rovescia di 2 secondi per riposizionare le dita8, Retry, Quick Offset ±5 ms, Scroll Speed ±1 e Quit.
Evaluation / Results Screen (stile Etterna + osu!): a sinistra il Grade gigante (SS/S/A/B/C/D, con variante argento quando si usano HD o FI36), Score, Accuracy, Max Combo e badge Mod/Rate; a destra le barre di distribuzione dei giudizi, un Offset Scatter Plot temporale con le bande di tolleranza delle finestre di giudizio, l'Unstable Rate (deviazione_standard_ms × 10)11 e il Mean Offset (ms) accompagnato dal tasto rapido "Applica errore medio all'offset della mappa"74.
Skin di Default Integrata: skin nativa minimale e leggibile (note 4K ad alto contrasto con schema simmetrico 1-2-2-159 e tamburo vettoriale nitido per Taiko) come fallback universale in assenza di .osk.
Piano di Orchestrazione Multi-Agente per Claude Code
Completare il progetto in poche iterazioni tramite Claude Code multi-agente richiede un'architettura modellata sui punti di forza degli agenti di coding: file modulari contenuti, contratti di interfaccia congelati, separazione netta tra logica e file .tscn e una suite di test automatici eseguibile in modalità headless92. Un approccio emergente nella community Claude Code + Godot combina regole condivise persistenti (CLAUDE.md), isolamento tramite git worktrees, revisione incrociata da parte di un agente separato e playtest umano prima di ogni merge94.
La Regola d'Oro Architetturale per Godot + Multi-Agente
Gli agenti AI rifattorizzano con altissima affidabilità GDScript fortemente tipizzato, ma rischiano regressioni quando editano file .tscn monolitici o dipendono da verifiche visive manuali92. Il codebase va quindi organizzato in tre strati a dipendenza unidirezionale:
Livello 1 — Core Logic Pura (res://src/core/): parser (.osu, .osz, skin.ini), ruleset (ManiaRuleset, TaikoRuleset), HitWindows, ScoreProcessor, HealthProcessor, ModSystem e ChartDensityCalculator ereditano esclusivamente da RefCounted o Resource, senza alcun riferimento a Node, SceneTree o AudioServer. Ciò abilita test unitari deterministici che girano in millisecondi via CLI headless92.
Livello 2 — Runtime & Mobile Adapters (res://src/runtime/): SongClock, TouchInputRouter, AudioPoolManager, SkinLoader, BeatmapLibrary (con WorkerThreadPool).
Livello 3 — Presentation & UI (res://src/scenes/ e res://src/ui/): playfield 4K e Taiko, ChartDensityGraph (Control con _draw()), ChartPreviewWidget e schermate costruite tramite script modulari + Theme condiviso (eventualmente affiancate da un Godot MCP server per ispezionare e manipolare .tscn/.tres direttamente dall'editor)95.

Configurazione di CLAUDE.md e Ripartizione dei Worktree
Crea nella radice del repository un file CLAUDE.md conciso (sotto le 150 righe) che fissi le invarianti di progetto94: la versione esatta di Godot 4.x, l'obbligo di tipizzazione statica in GDScript su variabili e firme di funzione, la convenzione unica dei timestamp interni in millisecondi, la regola di proprietà esclusiva dei file (nessun agente tocca cartelle altrui né altera i modelli condivisi in res://src/core/models/ senza approvazione dell'Orchestrator), l'uso di scene .tscn minimali cablate via script e l'obbligo di accompagnare ogni fix con un test di regressione94.

Agente
Worktree / Branch
Perimetro di Proprietà
Output Chiave e Contratti
Orchestrator
main
CLAUDE.md, docs/SPEC.md, src/core/models/*
Congela BeatmapData, HitObjectData, TimingPointData, SkinConfig, PlayResult, ChartDensityData e il bus eventi; gestisce i merge.
Agent A (Core & Rulesets)
wt-core (feat/core-rulesets)
src/core/parsers/*, src/core/rulesets/*, src/core/analysis/*
Parser .osu v14 (4K + Taiko), .osz extractor, ManiaHitWindows, TaikoHitWindows, ManiaScoreProcessor (V1/V2), TaikoScoreProcessor, HealthProcessor, ModSystem, ChartDensityCalculator.
Agent B (Gameplay, Skins & Mobile)
wt-gameplay (feat/gameplay-mobile)
src/runtime/*, src/gameplay/*
SkinLoader (.osk + skin.ini v2.7 + Percy LN safe-scaler + Taiko), SongClock ibrido, TouchInputRouter (4K hitbox custom + Taiko 4 preset), ManiaPlayfield e TaikoPlayfield con object pooling, HitErrorBar, Practice Mode.
Agent C (UI, Song Select & Preview)
wt-ui (feat/ui-preview)
src/ui/*, assets/themes/*
main_theme.tres procedurale (StyleBoxFlat), SongSelectScreen, ChartDensityGraph interattivo, ChartPreviewWidget, Mod/Rate Drawer, ResultsScreen con Offset Scatter Plot, CalibrationWizard.
Agent D (QA & Code Review)
wt-qa (feat/qa-suite)
tests/*, scripts/run_tests.sh
Revisione incrociata indipendente94, suite headless GUT/GdUnit497, rilevamento orphan nodes97, controllo dipendenze tra layer.
Pipeline di Testing Headless per il Quality Gate
Per consentire a Claude Code di validare automaticamente ogni modifica in pochi secondi senza finestra grafica, predisponi uno script scripts/run_tests.sh eseguibile prima di ogni commit o merge92. Il primo passo obbligatorio in qualsiasi worktree appena creato è godot --headless --path . --import: Godot salva l'indice dei class_name nella cartella .godot/ (esclusa dal controllo versione), senza la quale sia GUT sia GdUnit4 falliscono nel trovare le classi del progetto93.

Opzione Runner Headless
Comando CLI Principale
Vantaggi e Accortezze Operative
Zero-Dependency Scene (avvio rapido)
godot --headless --path . res://tests/verify_logic.tscn
Nessun addon richiesto; carica correttamente gli Autoload ed esce con exit code 0/192. Ideale nell'Iterazione 1 prima di installare un framework completo.
GUT (Godot Unit Test)
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit -gexit
Report JUnit XML, filtri per script/test (-gselect), gestione autofree() per evitare nodi orfani93.
GdUnit4
Runner CLI con flag --ignoreHeadlessMode
Asserzioni fluenti, mocking, fuzzing e rilevamento dettagliato di orphan nodes (auto_free())93. Richiede --ignoreHeadlessMode perché la simulazione input UI viene scartata senza display: testare quindi il TouchInputRouter iniettando direttamente oggetti InputEventScreenTouch nei metodi logici93.
In tutte le suite occorre evitare sleep legati al wall-clock (iniettando invece timestamp sintetici in millisecondi) e fissare sempre il seed del RandomNumberGenerator nei test del mod Random per eliminare la flakiness93.
Roadmap Operativa in 4 Iterazioni
Per minimizzare i rifacimenti e integrare gradualmente il codice esistente, esegui quattro iterazioni sequenziali chiudendo le ultime tre con un playtest manuale su smartphone reale94:
Iterazione 1 — Fondamenta, Migrazione e Contratti (Orchestrator + Agent D): sposta il parser .osk e il player 4K esistenti nella struttura a 3 livelli, congela i modelli RefCounted in src/core/models/, genera CLAUDE.md e docs/SPEC.md e verifica che scripts/run_tests.sh esegua correttamente import + smoke test headless.
Iterazione 2 — Core Engine Completo e Skin Loader (Agent A + Agent B in parallelo): completa il parser .osu v14 (4K + Taiko), .osz importer, cache libreria asincrona, regole complete di Mania e Taiko (verificando le 5 costanti segnalate contro ppy/osu), Scoring V1/V2, Health, ModSystem, ChartDensityCalculator e SkinLoader (.osk + skin.ini v2.7 + safe-scaler Percy LN). Criterio di uscita: suite unit test verde al 100% su 4 mappe di riferimento (4K stream, 4K LN densa, Taiko con Finisher/Drumroll/Swell, mappa con cambi BPM/SV/Kiai) e caricamento pulito di skin .osk complesse.
Iterazione 3 — Gameplay Mobile 120 Hz, Audio Sync e Touch (Agent B + Agent C in parallelo): rifattorizza il player 4K con object pooling, implementa TaikoPlayfield, SongClock ibrido, AudioPoolManager (con Rate Mods e toggle PitchShift), TouchInputRouter (4K hitbox custom + 4 preset Taiko), HitErrorBar, Theme procedurale e CalibrationWizard. Criterio di uscita: export mobile di prova validato su telefono reale per 120 FPS stabili, zero tap persi su accordi a 4 dita e allineamento audio/visivo post-calibrazione.
Iterazione 4 — Song Select, Preview Etterna, Results e Polish (Agent C + Agent D): assembla SongSelectScreen con ChartDensityGraph scorribile e ChartPreviewWidget sincronizzato all'audio, il Mod/Rate Drawer, la ResultsScreen con Offset Scatter Plot e calcolo UR, la Practice Mode (loop A–B) e il Main Hub. Criterio di uscita: zero memory leak scorrendo 50 mappe consecutive in preview, tutti i test di regressione verdi, export release testato con altoparlante, cuffie cablate e cuffie Bluetooth4.
Prompt Iniziale Pronto per Avviare l'Orchestrator di Claude Code
Salva questo report in docs/SPEC.md nella radice del tuo repository Godot e avvia la prima sessione di Claude Code con il prompt seguente:
"Leggi integralmente docs/SPEC.md ed esplora il codice esistente nel repository (parser .osk e player 4K primitivo). Prima di scrivere qualsiasi codice di gioco, esegui l'Iterazione 1: (1) proponi la mappatura di migrazione dei file esistenti nella struttura a 3 livelli (src/core, src/runtime, src/ui), (2) genera CLAUDE.md con tipizzazione statica obbligatoria, perimetro di file ownership per 4 agenti e convenzioni sui timestamp in millisecondi, (3) crea i contratti RefCounted in src/core/models/ e lo script di test headless scripts/run_tests.sh. Fermati e mostrami il piano dettagliato dei task file per Agent A, Agent B, Agent C e Agent D prima di aprire i git worktrees."
Bibliografia
Godot 4 Rhythm Game Latency? Calibrate by Ear With a Metronome, https://bgm.cotorano.com/blog/godot-4-rhythm-game-output-latency-metronome/
Audio latency on android devices - Help - Godot Forum, https://forum.godotengine.org/t/audio-latency-on-android-devices/134704
Why audio driver in Android shows as "Android", instead of AAudio, https://www.reddit.com/r/godot/comments/1scj5ca/why_audio_driver_in_android_shows_as_android/
Godot 4 Android Audio Lag? Settings Help Only Up to a Point, https://bgm.cotorano.com/blog/godot-4-android-audio-latency-settings/
Rhythm game has a 165 ms delay running on mobile - Godot Forum, https://forum.godotengine.org/t/rhythm-game-has-a-165-ms-delay-running-on-mobile/133858
What are the osu!mania judgment times? : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/1hw3kzb/what_are_the_osumania_judgment_times/
Beatmap / Overall difficulty · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Beatmap/Overall_difficulty
sheepexx/cascade: A web & desktop all-in-one, tool-rich VSRG Editor, https://github.com/sheepexx/cascade
Unstable Rate shouldn't be converted in osu!mania #30698 - GitHub, https://github.com/ppy/osu/discussions/30698
Difficulty Settings Table with all values calculated and with Mods (for, https://www.reddit.com/r/osugame/comments/6phntt/difficulty_settings_table_with_all_values/
Unstable Rate shouldn't be converted in osu!mania #30828 - GitHub, https://github.com/ppy/osu/issues/30828
osu! mods explained: what HD, HR, DT and FL do to your score and, https://trackmyosu.com/guides/osu-mods-explained
osu-wiki/wiki/FAQ/en.md at master - GitHub, https://github.com/ppy/osu-wiki/blob/master/wiki/FAQ/en.md
Hold notes system?? : r/osumania - Reddit, https://www.reddit.com/r/osumania/comments/t7vgvp/hold_notes_system/
Fix scoring incongruities between Stable, Lazer + Classic Mod and, https://github.com/ppy/osu/discussions/39059
osu!mania to beatmania iidx scroll speed : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/9or8dr/osumania_to_beatmania_iidx_scroll_speed/
Malody - App Store - Apple, https://apps.apple.com/us/app/malody/id989630809
A very slow passive health drain is present in osu!mania #25648, https://github.com/ppy/osu/issues/25648
What Is osu! taiko? Dons, Kats & Beatmaps Explained | DanceGAI, https://dancegai.com/what-is-osu-taiko
How to play - One Loaf Learning Centre, https://oneloaflearning.com/website/chloe/HowToPlay.html
Taiko beginner guide (Learning it, not getting dizzy, etc) : r/osugame, https://www.reddit.com/r/osugame/comments/abub26/taiko_beginner_guide_learning_it_not_getting/
Advanced Rules - Taiko Time, https://taikotime.blogspot.com/2010/08/advanced-rules.html
osu!taiko: How the heck do I hit big note drum rolls? - Reddit, https://www.reddit.com/r/osugame/comments/1ky83bs/osutaiko_how_the_heck_do_i_hit_big_note_drum_rolls/
Swells in osu!taiko are cheeseable by binding don and kat to same, https://github.com/ppy/osu/issues/24780
Scroll Speed in osu!taiko (and comparison with AR) - Reddit, https://www.reddit.com/user/barrysir/comments/14wbiyt/scroll_speed_in_osutaiko_and_comparison_with_ar/
How to calculate the end of a slider (in ms), from the osu file - Reddit, https://www.reddit.com/r/osugame/comments/v4xdgl/how_to_calculate_the_end_of_a_slider_in_ms_from/
A question about taiko's SV conversion #22734 - ppy osu - GitHub, https://github.com/ppy/osu/discussions/22734
osu!taiko on Lazer general feedback #37599 - GitHub, https://github.com/ppy/osu/discussions/37599
osu!taiko "strong" hit sounds don't play unless hitting correctly #25026, https://github.com/ppy/osu/discussions/25026
What is the formula of the accuracy in osu!mania on earth? #22413, https://github.com/ppy/osu/discussions/22413
osu!lazer scoring formula is different from osu! wiki #28203 - GitHub, https://github.com/ppy/osu/discussions/28203
Gameplay / Score · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Score
Does combo affect the score in osu!mania ? : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/3tegxi/does_combo_affect_the_score_in_osumania/
osu!mania score system? : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/t28e0d/osumania_score_system/
Feature Request: "Reverse Score Mode" for osu!mania (Start from, https://github.com/ppy/osu/discussions/34388
Game modifier / Hidden (mod) · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Game_modifier/Hidden
Game modifier / Auto (mod) · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Game_modifier/Auto
Game modifier / Sudden Death (mod) · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Game_modifier/Sudden_Death
Game modifier / Fade In (lazer mod) · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Game_modifier/Fade_In_%28lazer%29
Game modifier / Random (mod) · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Game_modifier/Random
Game modifier / Hold Off (mod) · wiki | M1PPosu - [beta], https://m1pposu.dev/wiki/en/Gameplay/Game_modifier/Hold_Off
osu!mania: Invert mod feedback and suggestions #22845 - GitHub, https://github.com/ppy/osu/discussions/22845
DanOverlay — osu!mania & Etterna 4K/7K Dan Estimation Overlay, https://github.com/acarranzao1a-png/Dan-Overlay/blob/main/README.md
why don't people like lazer : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/1c60ae7/why_dont_people_like_lazer/
Etterna, https://etternaonline.com/
OsuParsers/docs/BeatmapDocumentation.md at master - GitHub, https://github.com/mrflashstudio/OsuParsers/blob/master/docs/BeatmapDocumentation.md
Export beatmap to v14 file format #18066 - ppy osu - GitHub, https://github.com/ppy/osu/discussions/18066
osu! - Wikipedia, https://it.wikipedia.org/wiki/Osu!
osu!TIPS - Notepad - atwiki（アットウィキ）, https://w.atwiki.jp/eg-memo/pages/287.html
Ranked convert map with low SV not converting correctly in taiko, https://github.com/ppy/osu/issues/17143
Beatmap format specification · ppy osu · Discussion #12976 - GitHub, https://github.com/ppy/osu/discussions/12976
hitobject-file-samples.osu - GitHub, https://github.com/ppy/osu/blob/master/osu.Game.Tests/Resources/hitobject-file-samples.osu
Mis-aligned beat bar in mania mode · Issue #6215 · ppy/osu - GitHub, https://github.com/ppy/osu/issues/6215
Understanding .osu File Format | PDF | Boolean Data Type - Scribd, https://www.scribd.com/document/370277448/Ayuda-Wiki-Osu-File-Formats
Malody Catch Editor — 谱面架构/ 格式/ 插件/ 外置关联文件参考文档, https://github.com/ChuanYuanNotBoat/Catch_Chart_Editor/blob/main/docs/ARCHITECTURE_FORMAT_REFERENCE.md
Is there a way to get the slider length manually? : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/zz63ut/is_there_a_way_to_get_the_slider_length_manually/
Tutorial | osu!taiko Gameplay - skinship, https://skinship.xyz/tutorial/taiko
Tutorial | osu!mania Gameplay - skinship, https://skinship.xyz/tutorial/mania
All About osu!mania Skins｜れな - note, https://note.com/reina_vv/n/n63165c9a8a49?hl=en
How can I change my osu!mania receptor/notes to use spacing in, https://www.reddit.com/r/OsuSkins/comments/uaipdr/how_can_i_change_my_osumania_receptornotes_to_use/
osu!mania - NamuWiki, https://en.namu.wiki/w/osu!mania
【密技】OSU!各類小技巧/快捷鍵 - 哈啦區, https://forum.gamer.com.tw/C.php?bsn=18601&snA=6889
ぱんだ庫: osu!mania 特殊なスキン設定 - Blogger, http://kopandagraph.blogspot.com/2016/11/osumania.html
Настройка элементов мании в skin.ini под себя | osu!mania CIS, https://vk.ru/topic-82715202_31601190
Mania hold notes stack on top of other notes · Issue #22272 · ppy/osu, https://github.com/ppy/osu/issues/22272
NoteBodyStyle setting broken in mania · Issue #35502 - osu - GitHub, https://github.com/ppy/osu/issues/35502
Chart Previewer & Chord Density Graph Bugs #368 - etterna - GitHub, https://github.com/etternagame/etterna/issues/368
etternagame/etterna v0.71.0 on GitHub - NewReleases.io, https://newreleases.io/project/github/etternagame/etterna/release/v0.71.0
osu! game modes compared: standard, taiko, catch and mania, https://trackmyosu.com/guides/osu-game-modes-compared
etterna/.changelog/Release_0-75-0.md at master · etternagame, https://github.com/etternagame/etterna/blob/master/.changelog/Release_0-75-0.md
Sync the gameplay with audio and music - Godot Docs, https://docs.godotengine.org/en/stable/tutorials/audio/sync_with_audio.html
AudioServer — Godot Engine (4.0) documentation in English, https://docs.godotengine.org/en/4.0/classes/class_audioserver.html
AudioServer — Godot Engine (4.5) documentation in English, https://docs.godotengine.org/en/4.5/classes/class_audioserver.html
[Etterna] Let's get started with Etterna｜ - note, https://note.com/536967/n/na351b38f99c4?hl=en
Godot 4 pitch_scale: Slow Audio and Pitch Together, Tween It, https://bgm.cotorano.com/blog/godot-4-pitch-scale-slow-motion-speed-up/
Fix "Pitch_Shift" on AudioStreamPlayer Nodes · Issue #15490 - GitHub, https://github.com/godotengine/godot-proposals/issues/15490
Speed up music without changing pitch? : r/godot - Reddit, https://www.reddit.com/r/godot/comments/g463tb/speed_up_music_without_changing_pitch/
AudioEffectPitchShift — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_audioeffectpitchshift.html
Add an AudioStreamPlayer property to adjust playback speed, https://github.com/godotengine/godot-proposals/issues/10574
Osu Lazer Android Taiko DDKK : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/1g6hu3d/osu_lazer_android_taiko_ddkk/
New Taiko Control Scheme for Android? #30149 - GitHub, https://github.com/ppy/osu/discussions/30149
Are there touchscreen (Touch Drum) controls for osu!taiko ... - Reddit, https://www.reddit.com/r/osugame/comments/t559bw/are_there_touchscreen_touch_drum_controls_for/
TouchScreenButton — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_touchscreenbutton.html
Using my phone as a keypad to play osu! : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/17vscls/using_my_phone_as_a_keypad_to_play_osu/
InputEventScreenTouch - Godot Docs, https://docs.godotengine.org/en/4.4/classes/class_inputeventscreentouch.html
Using InputEvent — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/tutorials/inputs/inputevent.html
Phone screen eating taps in mania (osu!lazer) : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/1jtfup1/phone_screen_eating_taps_in_mania_osulazer/
Malody - Grokipedia, https://grokipedia.com/page/malody
Object pooling vs instantiate in Godot 4 — when it actually matters, https://dev.to/saltmire/object-pooling-vs-instantiate-in-godot-4-when-it-actually-matters-h9k
MultiMeshInstance2D — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_multimeshinstance2d.html
When is the 300 hit window? - osu - Arqade - Stack Exchange, https://gaming.stackexchange.com/questions/326828/when-is-the-300-hit-window
godot-testing · Claude Code skill, https://skills.pub/en/skills/affaan-m-ecc-godot-testing-2
godot-testing Agent Skill — Instructions, source and install | Dokki, https://dokki.one/skills/affaan-m/ECC/skills/godot-testing
A Quality-Gated Multi-Agent Workflow for Building a Godot Game, https://www.reddit.com/r/ClaudeWorkflows/comments/1ydypw2/workflow_a_qualitygated_multiagent_workflow_for/
How to automate playtesting in Godot: simulated input, bots, MCP, https://ziva.sh/blogs/godot-automated-playtesting
Agent Tools - Godot Asset Library, https://godotengine.org/asset-library/asset/5070
GitHub - godot-gdunit-labs/gdUnit4: Embedded unit testing, https://github.com/godot-gdunit-labs/gdUnit4
How to run Godot unit tests from the command line with GUT and, https://www.openredsoftware.com/blog/run-godot-unit-tests-command-line/
GdUnit4 - Unit Testing Framework - Godot Asset Store, https://store.godotengine.org/asset/mikeschulze/gdunit4-unit-testing-framework/
