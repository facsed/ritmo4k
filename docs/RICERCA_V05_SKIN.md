Ritmo4K 0.5: Specifiche Tecniche e Piano di Implementazione per la Fedeltà delle Skin 4K
Questo rapporto definisce le specifiche tecniche, le modifiche architetturali per Godot 4.8 (GDScript tipizzato, target PC e Android) e il piano operativo in tre passi per evolvere il renderer 4K di Ritmo4K dalla versione 0.4 alla riproduzione fedele delle skin .osk importate dall'utente1. Gli interventi risolvono in modo diretto i tre difetti segnalati — barra della vita non caricata dalla skin, combo disallineata e animata in modo difforme, unioni testa-corpo-coda e terminazioni piatte delle note lunghe — mantenendo il vincolo assoluto di non esporre nomi o asset di altri titoli nell'interfaccia del gioco1. Poiché alla specifica di partenza non è allegato alcun archivio .osk né file skin.ini concreto, l'analisi copre sistematicamente tutti gli archetipi reali di skin 4K (barre, cerchi, frecce, rombi e corpi Percy)1. Dove singole costanti numeriche interne o default non compaiono nei sorgenti e nei documenti di riferimento consultati, il rapporto li segnala esplicitamente come parametri da validare sui file C# indicati di ppy/osu o tramite la suite di calibrazione pixel-per-pixel.
Sintesi esecutiva
Le tre correzioni di massima priorità e i cinque requisiti complementari per Ritmo4K 0.5 sono raccolti nei punti seguenti.
Correzione prioritaria 1 — Geometria, stacking e supporto Percy per le Note Lunghe (LN): proiettare testa e coda (NoteH/NoteT) conservando il riquadro originale inclusivo dei margini trasparenti, disegnare corpi e code sotto le note successive come in osu! stable, supportare WidthForNoteHeightScale, applicare NoteFlipWhenUpsideDown solo per skin Version >= 2.5, gestire i corpi Percy fino a 40.000 px fuori dall'atlas da 2048 px e proteggere il renderer dalle LN di durata zero1.
Correzione prioritaria 2 — Caricamento completo della barra della vita (HP) dalla skin: importare scorebar-bg, scorebar-colour (statico o sequenza -0..n), scorebar-marker e scorebar-ki*, ruotando l'intero gruppo di 90° in senso antiorario sul lato destro dello stage 4K, gestendo fuori atlas gli overlay scorebar-bg@2x ad alta risoluzione (fino a 2732×1536 px) e fornendo una barra procedurale originale di Ritmo4K come fallback1.
Correzione prioritaria 3 — Modalità "Fedele alla skin" per Combo e Giudizi: sostituire l'animazione proprietaria della v0.4 (pop di scala marcato e rottura animata) con una resa fedele centrata orizzontalmente sullo stage alle quote ComboPosition e ScorePosition, rispettando i prefissi font e Overlap della skin e riservando le animazioni espressive alla modalità nativa Ritmo4K1.
Recettori e sincronizzazione al rilascio: rispettare ColumnLineWidth: 0 senza introdurre spaziature spurie fra colonne adiacenti, applicare KeyFlipWhenUpsideDown esclusivamente per skin >= 2.5 e mantenere KeyImage#D visibile per esattamente 80 ms dopo il rilascio fisico del tasto, allineandolo al picco di LightingN5.
Illuminazione e layering dello stage: impostare per LightingN fusione additiva, passo frame max(16,67 ms, 170 ms / N), fade-in di 80 ms, fade-out di 120 ms e disabilitazione sulle hold notes; applicare mania-stage-hint sull'intero playfield e trattare Colour# con alpha 0 come totalmente trasparente2.
Compatibilità GPU PC e Android: escludere dall'atlas 2048 px le texture oversize (corpi Percy da 40.000 px e scorebar-bg@2x), riducendo il consumo VRAM su dispositivi mobili tramite ritaglio analitico delle bande trasparenti superiori/inferiori e suddivisione in blocchi compatibili con i limiti texture mobile1.
Test di fedeltà oggettivo: introdurre 4 skin .osk sintetiche generate via script GDScript e una suite pixel-per-pixel con metriche MAE/soglia e mappe di differenza amplificate su screenshot di riferimento1.
Isolamento dell'interfaccia: nessun nome commerciale né risorsa di altri giochi entra nell'interfaccia o negli asset integrati di Ritmo4K; la compatibilità riguarda esclusivamente i pacchetti .osk importati dall'utente1.
1. Note lunghe: geometria esatta testa, corpo, coda ed elementi correlati
Il difetto segnalato sulle note lunghe — giunzioni incoerenti tra testa, corpo e coda su forme non rettangolari e terminazione della LN ridotta a un rettangolo piatto — nasce dall'interazione fra quattro regole del sistema legacy: il dimensionamento verticale controllato da WidthForNoteHeightScale, l'allineamento dei centri geometrici sui riquadri non ritagliati, gli archetipi costruttivi della coda (incluse le texture Percy) e l'ordine di disegno fra note consecutive1.
Regole di geometria, scala e stile del corpo
Ogni nota lunga 4K utilizza tre immagini per colonna: testa (NoteImage#H), corpo (NoteImage#L) e coda (NoteImage#T), con varianti di default per corsie standard (mania-note1*, mania-note2*) e corsia speciale (mania-noteS*)2. Secondo la guida comunitaria Skinship e le issue di ppy/osu, la larghezza di rendering di testa, corpo e coda coincide con ColumnWidth della colonna, mentre l'altezza di testa e coda è derivata dal rapporto d'aspetto della texture originale (comprensiva dei margini trasparenti) scalato rispetto a ColumnWidth oppure, quando presente e maggiore di zero, rispetto a WidthForNoteHeightScale2. L'omissione di WidthForNoteHeightScale in osu! lazer rendeva le note visibilmente più grandi e alte rispetto a osu! stable sulle skin con colonne larghe (problema documentato nella issue #24664 di ppy/osu e risolto nel PR #35050 del settembre 2025; la formula esatta di normalizzazione per aspect ratio va comunque verificata sul codice di LegacyNotePiece.cs aggiornato da tale PR)7.
La regola geometrica fondamentale per gli estremi del corpo è che i centri verticali della testa e della coda coincidono rispettivamente con l'inizio e la fine del corpo della LN2. Questa convenzione chiarisce immediatamente perché su skin con cerchi, frecce, rombi o code piccole e arrotondate la fine della LN appaia spesso "piatta" o sporca: quando la coda NoteT ha una sagoma curva o ridotta, il corpo rettangolare NoteL prosegue fino a metà altezza della coda e affiora oltre il contorno arrotondato con angoli piatti visibili3. Un'analisi comunitaria raccolta nella issue #22272 di ppy/osu classifica le skin legacy in quattro famiglie di terminazione: Bar end (testa e coda rettangolari simili, dove il taglio a metà coda resta nascosto), Tail end (coda sagomata disegnata sopra la fine del corpo, che maschera il corpo solo se sufficientemente opaca ed estesa), Non-overlapping tail end (coda con padding superiore trasparente così da terminare alla stessa quota del corpo senza invadere la nota successiva) e Percy / Cut LN3.
Nella tecnica Percy, descritta dalla guida comunitaria Skinship e discussa dai manutentori di ppy/osu (#20576, #35502), l'autore rende la coda NoteT completamente trasparente e incorpora il profilo finale direttamente nella parte superiore della texture del corpo NoteL, esportata a un'altezza estrema (tipicamente 40.000 px per coprire anche LN di vari secondi senza ripetizione), traslata leggermente verso il basso (non oltre la larghezza della nota per non falsare il timing di rilascio) e abbinata al valore predefinito NoteBodyStyle: 12. Come documentato nella issue #35502 di ppy/osu, i tre valori di NoteBodyStyle determinano il campionamento del corpo fra NoteH e NoteT: 0 stira verticalmente NoteL fra testa e coda; 1 (valore di default) ripete NoteL a partire dalla coda (NoteT) verso la testa (NoteH), impedendo il tiling di una texture Percy da 40.000 px finché la LN resta più corta della texture e accorciandone visivamente l'estremità superiore tramite la zona trasparente iniziale; 2 ripete NoteL dalla testa (NoteH) verso la coda (NoteT)6.
Ordine di disegno, stato di tenuta, ribaltamento ed edge case
Un fattore spesso sottovalutato nella fedeltà visiva è l'ordine di stacking (Z-order) fra oggetti consecutivi: in osu! stable i corpi e le code delle LN vengono disegnati sotto le note successive della stessa colonna, impedendo che una coda ampia copra la testa di una nota ravvicinata (in osu! lazer lo stacking inverso è segnalato come difetto aperto in #22272)3. All'interno della singola LN, il corpo va reso sotto testa e coda, così che la coda sagomata ricopra il bordo superiore del corpo. Inoltre occorre distinguere nettamente fra una coda assente (chiave o file non presenti nella skin, per cui verificare se la configurazione legacy applica il fallback a NoteH) e una coda intenzionalmente trasparente (file presente, spesso 1×1 px o interamente alpha=0, come nelle skin Percy), che non deve produrre alcun disegno né fallback1.
Durante la tenuta attiva (holding), osu! stable blocca ("freezes") la testa della LN sulla linea di giudizio (HitPosition, comportamento implementato in lazer tramite #9909) mentre il corpo si accorcia progressivamente dalla testa verso la coda in arrivo15. Con NoteBodyStyle: 1 il pattern del corpo resta ancorato alla coda e viene ritagliato alla quota della testa senza slittare verso l'alto; con NoteBodyStyle: 2 l'ancoraggio resta invece solidale alla testa6. Al rilascio anticipato o al miss la nota smette di restare bloccata e scorre oltre la quota con la tinta di stato mancato/rilasciato. Nota di calibrazione: i moltiplicatori RGBA esatti di scurimento/tinta applicati al corpo e alla testa in stato di rilascio anticipato o miss non sono riportati nei documenti consultati e vanno verificati in DrawableHoldNote.cs / LegacyBodyPiece.cs o tarati via confronto pixel-diff1.
Due regole ulteriori prevengono bug gravi su skin reali e mappe estreme. La prima è la soglia di versione 2.5 per il ribaltamento: NoteFlipWhenUpsideDown (e le sue varianti per colonna NoteFlipWhenUpsideDown#) è stata introdotta nella versione skin 2.520. Come chiarito dai manutentori di ppy/osu nella discussione #28373, per tutte le skin con Version < 2.5 gli sprite grezzi non vengono mai ribaltati in upscroll, nemmeno quando UpsideDown è attivo5. Nota di calibrazione: i valori di default esatti del ribaltamento coda (NoteT) fra downscroll e upscroll per Version >= 2.5, nonché l'eventuale sintassi estesa di chiavi specifiche per testa/corpo/coda, non sono documentati nei sorgenti consultati e vanno verificati direttamente in LegacyHoldNoteTailPiece.cs, LegacyNotePiece.cs (righe 69–81) e LegacyManiaSkinConfiguration.cs5. La seconda regola è la protezione dalle LN a lunghezza zero: come documentato in ppy/osu #27134 (commit 36005a5, release 2024.219.0), alcune mappe contengono LN di durata zero che mandavano in crash LegacyBodyPiece.Update()4; Ritmo4K deve saltare il disegno del corpo quando body_height <= 0.0 evitando divisioni per zero nelle UV.
Elementi correlati di stage e illuminazione
Dal codice sorgente di LegacyHitExplosion.cs (ppy/osu) e dalle issue correlate emergono regole numeriche precise per gli effetti di colonna. LightingN (immagine di default "lightingN", scala di default 1 o per colonna tramite LightingNWidth secondo la guida Skinship) ha origine centrale (Anchor.Centre), fusione additiva (BlendingParameters.Additive) e ancoraggio alla linea di impatto (BottomCentre in downscroll, TopCentre in upscroll), con ribaltamento verticale in upscroll2. Quando animata su N frame, la durata del singolo frame vale max(1000.0 / 60.0, 170.0 / N) ms; a ogni colpo l'animazione riparte dal frame 0 eseguendo un fade-in da zero di 80 ms seguito immediatamente da un fade-out di 120 ms13. LightingN è disabilitata per le hold notes (ppy/osu issue #9888, release 2020.820.0), che usano invece LightingL (scalabile per colonna via LightingLWidth) durante la tenuta2.
Per lo stage e le corsie, la guida comunitaria Skinship e la issue #9500 di ppy/osu precisano che mania-stage-light è stratificata sotto le note, tinta di bianco per default e modulata da ColourLight# (RGB, colonne numerate da 1)2; mania-stage-hint va applicata all'intero playfield e non suddivisa per singola colonna (#9971)15; Colour# usa formato RGBA 0–255 (colonne numerate da 1) e un alpha pari a 0 deve rendere la corsia completamente trasparente anziché opaca (#9945)2; KeysUnderNotes inverte lo Z-order fra recettori e note (#9983)15; ColumnLineWidth accetta Keys + 1 spessori (5 valori in 4K) e con valori 0 non deve lasciare alcuno spazio fra gli sprite delle colonne10. Le chiavi JudgementLine, LightPosition, ColourHold e ColourBreak sono presenti nello schema [Mania]21; nota di calibrazione: i valori di default esatti e il target visivo preciso di ColourHold e ColourBreak non sono dettagliati nei documenti consultati e vanno verificati in LegacyManiaSkinConfiguration.cs.
Modifiche richieste al codice di Ritmo4K v0.4
Per adeguare l'architettura descritta nella versione 0.41 occorrono sei interventi mirati in GDScript tipizzato:
Proiezione basata su original_size e crop_offset: l'atlas 0.4 memorizza già original_size e crop_offset1; sostituire il disegno diretto della regione ritagliata nel box colonna calcolando prima il rettangolo logico sull'intera original_size (scalata con ColumnWidth e WidthForNoteHeightScale) e traslando il rettangolo di destinazione di crop_offset * scale. Questo ripristina immediatamente l'allineamento di frecce, cerchi e rombi con padding trasparente asimmetrico.
Percorso fuori atlas per corpi LN giganti (Percy) compatibile PC e Android: in fase di import .osk, se NoteImage#L supera la soglia dell'atlas (2048 px) o un limite prudenziale mobile (es. 4096 px su GPU Android), non inserirla nell'atlas né scalarla distruttivamente. Scansionare via CPU le righe interamente trasparenti (alpha == 0) in cima e in fondo all'Image, salvare trim_top_px, trim_bottom_px e raw_height_px, e caricare in VRAM solo la fascia opaca (suddivisa in chunk verticali se ancora oltre il limite GPU). Nel rendering NoteBodyStyle: 1, sottrarre trim_top_px * scale_y dall'estremità superiore disegnata del corpo: una texture Percy da 40.000 px viene così riprodotta al singolo pixel con ingombro di memoria minimo anche su smartphone.
Passate di disegno fedeli a stable in ManiaPlayfield: ordinare le passate come: (a) sfondo stage e Colour#, (b) mania-stage-light, (c) mania-stage-hint su tutta la larghezza dello stage, (d) JudgementLine se abilitata, (e) recettori se KeysUnderNotes == 1, (f) corpi e code LN disegnati sotto le teste LN e le tap note successive, (g) recettori se KeysUnderNotes == 0, (h) LightingN / LightingL con CanvasItemMaterial additivo.
Separazione MISSING vs INTENTIONALLY_EMPTY in SkinFrame: distinguere una NoteImage#T assente dal file presente ma 1×1 / alpha=0, così da non attivare fallback indesiderati sulle skin Percy1.
Helper tipizzato should_flip_note(part: NotePart, col: int, is_upscroll: bool) -> bool: restituire sempre false quando skin_version < 2.55.
Guardia LN a durata zero: saltare il disegno del corpo se body_height <= 0.001 prima di calcolare il tiling4.
Test specifici per la Sezione 1
Impostare WidthForNoteHeightScale: 30 su colonne da 60 px e verificare che testa e coda occupino 60 px in larghezza mantenendo l'altezza proporzionale a 30 px7.
Caricare un corpo Percy 64×40000 px con 120 px superiori trasparenti, coda 1×1 trasparente e NoteBodyStyle: 1; verificare su PC e Android l'assenza di errori VRAM, l'assenza di tiling su una LN di 5 secondi e l'accorciamento esatto di 120 px scalati prima del centro coda2.
Testare una LN di durata 0 ms verificando l'assenza di crash o artefatti4.
Confrontare una skin a frecce in UpsideDown: 1 con Version: 2.1 (nessun flip) e con Version: 2.5 + NoteFlipWhenUpsideDown: 1 (flip attivo)5.
2. Recettori (KeyImage# / KeyImage#D) di forme varie
I recettori (KeyImage# a riposo, KeyImage#D premuto) definiscono il piano di lettura del giocatore e amplificano qualsiasi imprecisione di scala, ritaglio o temporizzazione non appena la skin si discosta da semplici tasti rettangolari (frecce ruotate per colonna, cerchi, rombi o immagini con margini trasparenti marcati)1.
Regole di scala, orientamento, spaziatura e persistenza al rilascio
Ogni recettore è dimensionato in larghezza sulla ColumnWidth della colonna corrispondente, mentre l'altezza deriva dal rapporto d'aspetto della texture originale comprensiva dei margini trasparenti1. La linea di impatto è controllata da HitPosition nel sistema di coordinate verticali virtuali di skin.ini (ad esempio HitPosition: 468 in configurazioni tipiche documentate nella ManiaSkinningGuide)23. Nota di calibrazione: la relazione numerica esatta fra ancoraggio inferiore/superiore di KeyImage# al bordo dello stage e lo spostamento di HitPosition non è esposta riga per riga nei sorgenti consultati e va verificata direttamente in LegacyKeyArea.cs di ppy/osu (poiché molte skin allineano la zona attiva del recettore a HitPosition tramite il padding inferiore trasparente dell'immagine stessa).
Tre regole specifiche governano la fedeltà dei recettori su forme varie e risoluzioni diverse:
Soglia versione 2.5 e frecce direzionali: le chiavi KeyFlipWhenUpsideDown e KeyFlipWhenUpsideDown# sono state introdotte nella versione 2.520. Per skin con Version < 2.5, i recettori non devono mai essere ribaltati in upscroll5: questo evita l'inversione accidentale delle frecce su/giù sulle skin progettate prima della 2.5 (caso reale documentato in ppy/osu #28373)5. Analogamente, nessuna rotazione automatica va applicata alle frecce: ciascuna colonna utilizza la propria immagine KeyImage0..3 già orientata dall'autore.
Zero gap con ColumnLineWidth: 0: quando ColumnLineWidth è impostato a zero per tutti i divisori, osu! stable non lascia alcun pixel di spazio fra recettori contigui, mentre in lazer un errore di arrotondamento introduceva uno stacco visibile di 2 px a 1440p (ppy/osu #22362)10.
Persistenza di 80 ms per KeyImage#D dopo il rilascio: nella issue #12131 di ppy/osu (risolta nel PR #12138, release 2021.323.0), i manutentori confermano che in osu! stable l'immagine premuta KeyImage#D non sparisce nell'istante del rilascio del tasto, ma resta visibile per esattamente 80 ms dopo il rilascio, sincronizzandosi con la durata di fade-in (80 ms) di LegacyHitExplosion (LightingN, che poi esegue un fade-out di 120 ms con passo frame max(1000/60, 170/N) ms)13.
Modifiche richieste al codice di Ritmo4K v0.4
Proiezione con original_size e crop_offset per KeyImage# e KeyImage#D: invece di stirare il rettangolo ritagliato nel box della colonna1, calcolare il rettangolo non ritagliato del recettore preservando l'aspect ratio originale sulla larghezza della colonna e applicare crop_offset * scale alla destinazione. In questo modo immagini visivamente più strette (come cerchi con bordo trasparente) restano allineate esattamente alle note che condividono gli stessi margini.
Timer visivo di rilascio da 80 ms (key_down_visual_timer): mantenere un PackedFloat32Array di 4 elementi in ManiaPlayfield; mentre il tasto è premuto renderizzare KeyImage#D, al rilascio impostare key_down_visual_timer[col] = 0.080 e mantenere KeyImage#D attivo finché il timer resta > 0.013.
Confini colonna condivisi senza gap sub-pixel: calcolare in ManiaLayout i bordi col_x_start[i] e col_x_end[i] in coordinate schermo continue; quando ColumnLineWidth[i] == 0, imporre col_x_start[i] = col_x_end[i - 1] dopo l'eventuale arrotondamento a pixel intero, eliminando fessure tra recettori su 1080p, 1440p e display Android ad alta densità10.
Helper should_flip_key(col: int, is_upscroll: bool) -> bool: applicare il controllo if skin_version < 2.5: return false, quindi risolvere la precedenza KeyFlipWhenUpsideDown# > KeyFlipWhenUpsideDown5.
Test specifici per la Sezione 2
Simulare un tap di 1 frame (16 ms) e verificare che KeyImage#D sia ancora disegnato a t = 79 ms dopo il rilascio e torni a KeyImage# a t = 81 ms, in coincidenza con l'inizio del fade-out di LightingN13.
Impostare ColumnLineWidth: 0,0,0,0,0 e verificare su 1080p, 1440p e schermo Android 2400×1080 l'assenza totale di gap o sovrapposizioni tra colonne contigue10.
Caricare una skin a frecce con Version: 2.1 in UpsideDown: 1 e verificare che nessuna freccia venga ribaltata verticalmente5.
3. Barra della vita (HP) dalla skin in 4K
Nella versione 0.4 di Ritmo4K l'HP viene gestito solo a livello logico senza caricare alcun elemento scorebar-* dalla skin1. Per ottenere la fedeltà attesa sulle skin 4K importate, occorre implementare sia la geometria verticale ruotata tipica della modalità mania sia i due stili storici di barra legacy, gestendo inoltre i file @2x sovradimensionati.
Elementi grafici, rotazione 4K e stili legacy
Il sistema HP legacy utilizza quattro gruppi di file: scorebar-bg.png (sfondo della barra, spesso esteso dai creatori fino a coprire l'intero schermo come maschera HUD)8, scorebar-colour.png oppure sequenza animata scorebar-colour-0.png .. scorebar-colour-n.png (barra di riempimento disegnata sopra scorebar-bg)8, scorebar-marker.png (indicatore della punta nello stile moderno)8 e le icone scorebar-ki.png, scorebar-kidanger.png, scorebar-kidanger2.png (indicatori di stato nello stile classico)1.
Come confermato dalle segnalazioni confermate da peppy nella issue #22362 di ppy/osu e dalle guide comunitarie di skinning mania, in modalità 4K la barra della vita non viene disegnata orizzontalmente in alto a sinistra, bensì ruotata di 90° in senso antiorario (-90°) e ancorata verticalmente lungo il lato destro dello stage (adiacente al bordo destro determinato da ColumnStart, ColumnWidth, ColumnSpacing, ColumnLineWidth e StageRight), così che il riempimento salga dal basso verso l'alto9. In osu! stable, inoltre, scorebar-bg si sovrappone all'hit error meter (ppy/osu #38075)26. Nota di calibrazione: elenchi comunitari riportano un offset standard di scorebar-colour pari a (0, 24) rispetto all'angolo superiore sinistro di scorebar-bg prima della rotazione25, ma le costanti esatte di scala verticale mania, l'offset orizzontale preciso rispetto a StageRight e le soglie HP percentuali per commutare scorebar-ki → scorebar-kidanger → scorebar-kidanger2 non sono presenti nei frammenti di codice consultati e vanno verificate in LegacyHealthDisplay.cs (nonché nella PR dedicata alla barra HP mania tracciata su ppy/osu #22362) o calibrate su screenshot di osu! stable10.
Un vincolo implementativo decisivo emerge da LegacyHealthDisplay.cs (righe 179–184) e dalla issue #10551 di ppy/osu8. Il sistema legacy seleziona automaticamente fra New Style (quando scorebar-marker è presente nella skin) e Classic / Ki Style (quando scorebar-marker manca e sono presenti scorebar-ki*)8. Entrambi gli stili devono supportare scorebar-colour animato (-0..n): la mancanza di supporto alle animazioni dentro LegacyNewStyleFill rendeva infatti invisibile la barra HP in diverse skin reali finché non è stata corretta nella release 2021.612.0 di lazer8. Per evitare distorsioni sui motivi grafici interni della barra, il riempimento progressivo in Ritmo4K va eseguito ritagliando la regione sorgente (draw_texture_rect_region con src_rect.size.x = tex_width * clampf(hp_ratio, 0.0, 1.0) prima della rotazione -90°) anziché schiacciando la scala della texture.
Infine, la stessa issue #10551 e la #7744 mostrano che numerose skin includono file scorebar-bg@2x di dimensioni molto elevate — ad esempio 2732×1532 o 2732×1536 px — usati come overlay HUD8. Tali asset non possono entrare nell'atlas 2048 px di Ritmo4K 0.4 e vanno caricati come ImageTexture standalone fuori atlas, applicando il fattore di scala 0.5 tipico delle risorse @2x.
Strategia di fallback e barra integrata originale Ritmo4K
Per coprire tutte le skin importate senza mai mescolare asset eterogenei, ManiaHealthBar dovrebbe operare su tre livelli di fallback: (1) Skin completa (scorebar-bg e scorebar-colour presenti) → rendering legacy ruotato -90° con scorebar-marker oppure scorebar-ki*8; (2) Skin parziale (solo scorebar-colour o solo scorebar-bg, frequente in skin minimaliste che nascondono lo sfondo28) → disegnare solo gli elementi forniti dalla skin; (3) Nessun elemento scorebar-* o skin integrata Ritmo4K → attivare una barra vettoriale/procedurale originale di Ritmo4K, verticale a destra dello stage per coerenza visiva, disegnata via draw_rect/shader con gradiente di stato (verde → ambra → rosso sotto soglia critica), priva di qualsiasi asset o riferimento esterno1.
Modifiche richieste al codice di Ritmo4K v0.4
Estensione del loader .osk: importare scorebar-bg, scorebar-colour (statico o sequenza -0..n), scorebar-marker, scorebar-ki, scorebar-kidanger e scorebar-kidanger2, gestendo suffissi @2x e allocazione fuori atlas quando max(w, h) > 10248.
Calcolo ancore in ManiaLayout: esporre health_bar_anchor: Vector2 sul lato destro dello stage (stage_right_x + stage_right_border_width, allineato alla base dello stage) e health_bar_scale: float proporzionale alla scala verticale del playfield, con offset di calibrazione configurabili in skin_legacy_defaults.tres.
Nuovo nodo tipizzato ManiaHealthBar: applicare draw_set_transform(health_bar_anchor, -PI * 0.5, Vector2(scale, scale))9, disegnare scorebar-bg, ritagliare orizzontalmente il frame corrente di scorebar-colour sul valore hp_display smussato, posizionare scorebar-marker (o scorebar-ki*) sulla punta del riempimento e ripristinare la trasformazione con draw_set_transform(Vector2.ZERO).
Test specifici per la Sezione 3
Verificare tre pacchetti .osk: (a) scorebar-colour-0..9 animato + scorebar-marker (new style), (b) scorebar-colour statico + scorebar-ki* (classic style), (c) nessun file scorebar-* (attivazione barra originale Ritmo4K)8.
Fissare l'HP a 0%, 25%, 50% e 100% verificando la crescita dal basso verso l'alto senza stiramento della texture e il tracciamento esatto del marker sulla sommità del riempimento9.
Testare su PC e Android una skin con scorebar-bg@2x da 2732×1536 px verificando assenza di errori atlas e proporzioni corrette8.
4. Combo e giudizi fedeli
L'utente ha rilevato che nella v0.4 la combo appare diversa per forma, posizione e animazione rispetto alla skin originale, più sobria e statica1. La causa principale è che Ritmo4K 0.4 applica invariabilmente la propria animazione (pop di scala al colpo e rottura animata) anche quando utilizza le cifre ComboPrefix/ScorePrefix della skin importata1.
Regole per la combo e i giudizi legacy in 4K
Come confermato nelle issue #10526 e #22362 di ppy/osu, in modalità mania la combo non viene collocata nell'angolo inferiore sinistro (posizione propria della modalità standard), ma è centrata orizzontalmente sullo stage delle 4 colonne e posizionata verticalmente alla quota ComboPosition definita nella sezione [Mania] di skin.ini10. Le cifre provengono dai prefissi tipografici della sezione [Fonts] (ComboPrefix / ScorePrefix) con spaziatura controllata da ComboOverlap / ScoreOverlap (valori positivi riducono la distanza sovrapponendo i glifi)1. Nota di calibrazione: la precedenza esatta in mania tra ComboPrefix e ScorePrefix, l'eventuale esistenza di override in [Mania], il fattore di scala predefinito dei glifi e l'eventuale applicazione di ColourHold/ColourBreak alla combo non compaiono nei sorgenti estratti e vanno verificati direttamente in LegacyManiaComboCounter.cs e LegacyManiaSkinConfiguration.cs di ppy/osu22.
Sul fronte dell'animazione, le discussioni #21180 e #28386 di ppy/osu confermano che l'implementazione legacy mira alla parità 1:1 con osu! stable, dove la combo ha una dinamica contenuta (priva del pop elastico marcato e della rottura teatrale della v0.4 di Ritmo4K) e si azzera rapidamente al miss1. Nota di calibrazione: l'ampiezza esatta della micro-scala/vibrazione al colpo, la durata in ms e la curva di sparizione al break non sono riportate nei documenti consultati e vanno estratte da LegacyManiaComboCounter.cs (o misurate su cattura a 60/120 fps di osu! stable) per popolare il profilo predefinito di Ritmo4K.
I sei giudizi mania (Hit0, Hit50, Hit100, Hit200, Hit300, Hit300g) sono anch'essi centrati orizzontalmente sullo stage, posizionati verticalmente alla quota ScorePosition (skin.ini [Mania], confermata nella issue #32172) e supportano sia percorsi personalizzati in [Mania] sia sequenze animate multi-frame (-0..n)1. Nota di calibrazione: la durata di permanenza, il fade-out, l'eventuale scala iniziale/finale e il frame rate predefinito di LegacyJudgementPiece.cs vanno estratti direttamente dal codice sorgente di ppy/osu prima di congelare i valori numerici finali del profilo fedele.
Modalità "Fedele alla skin" vs modalità "Ritmo4K"
Per preservare sia la fedeltà sulle skin importate sia l'identità estetica della skin nativa di Ritmo4K, si raccomanda di introdurre un enum tipizzato HudAnimMode abbinato a una risorsa SkinAnimProfile:
SKIN_FAITHFUL (predefinita per tutte le skin .osk importate): disattiva il pop elastico e la rottura animata della v0.4; applica fedelmente ComboPosition, ScorePosition, ComboOverlap/ScoreOverlap, il box originale dei glifi inclusi i margini trasparenti e le curve sobrie calibrate su LegacyManiaComboCounter / LegacyJudgementPiece1.
RITMO4K_NATIVE (predefinita per la skin integrata Ritmo4K, selezionabile come opzione utente): abilita le animazioni originali di Ritmo4K (pop di scala al colpo, rottura animata e feedback cromatici) e la barra HP nativa1.
Modifiche richieste al codice di Ritmo4K v0.4
Separazione del rendering in ManiaHudOverlay + SkinAnimProfile: rimuovere i tween hardcoded di scala e break dal path delle skin importate; esporre in SkinAnimProfile (Resource tipizzata) i parametri combo_pop_scale, combo_pop_duration_ms, combo_break_fade_ms, judgement_hold_ms, judgement_fade_ms e judgement_fps.
Calcolo esatto della centratura con Overlap: determinare la larghezza della stringa combo come sum(glyph_orig_w * scale) - overlap * scale * (len - 1) centrandola su stage_center_x alla quota ComboPosition10, nascondendo il contatore quando combo == 0 e mantenendo il fallback ordinato ComboPrefix → ScorePrefix → font nativo1.
Animazione multi-frame per Hit0..Hit300g: importare tutte le sequenze Hit*-0..n nel loader .osk, avanzare i frame sul clock di gameplay e riavviare al frame 0 ad ogni nuovo giudizio sostituendo il precedente senza sovrapposizioni1.
Test specifici per la Sezione 4
In modalità SKIN_FAITHFUL, verificare che i passaggi combo 9 → 10 e 99 → 100 mantengano il baricentro esattamente sul centro dello stage sia con ComboOverlap positivo sia negativo10.
Verificare che al miss (combo -> 0) la rottura animata della v0.4 resti disabilitata in SKIN_FAITHFUL e attiva in RITMO4K_NATIVE1.
Variare ComboPosition e ScorePosition in skin.ini verificando lo spostamento lineare dei due elementi senza alterarne la scala10.
5. Test di fedeltà: confronto pixel-per-pixel e skin sintetiche di prova
Per verificare le correzioni in modo ripetibile su PC e Android — e chiudere empiricamente ogni costante numerica non esposta nei sorgenti estratti — Ritmo4K 0.5 deve integrare una pipeline automatizzata di confronto visivo.
Pipeline pixel-per-pixel su screenshot di riferimento
La verifica confronta coppie (screenshot_riferimento.png, screenshot_ritmo4k.png) catturate alla stessa risoluzione deterministica (ad esempio 1920×1080 o 1280×720) su sfondo nero pieno (dim 100%) e a timestamp/HP congelati. Per escludere elementi HUD estranei (contatori FPS o barre di sistema), lo script ritaglia quattro regioni di interesse (ROI): ROI_STAGE (colonne, recettori, note, luci), ROI_HP (barra verticale a destra dello stage), ROI_COMBO (fascia intorno a ComboPosition) e ROI_JUDGE (fascia intorno a ScorePosition).
Su ciascuna ROI, lo script GDScript (operando su Image RGBA8) calcola metriche progettuali di accettazione proposte per Ritmo4K: MAE per canale con soglia target <= 1,5 (su scala 0–255, per assorbire lievi differenze di filtraggio bilineare/mipmap), percentuale di pixel oltre tolleranza (max(|ΔR|, |ΔG|, |ΔB|) > 8) con soglia <= 0,5% sulle geometrie statiche e <= 2,0% sugli effetti additivi/in movimento, errore di allineamento dei centroidi <= 1,0 px a 1080p sulle skin sintetiche, ed esportazione di una mappa diff amplificata (clamp(|ref - actual| * 8, 0, 255)) che evidenzia in magenta ogni spostamento anche di 1 px.
Matrice dei casi di test obbligatori
ID Caso
Scenario da catturare
Regola verificata
ROI primaria
T01_LN_SHORT_LONG
LN corta (100 ms) e LN lunga (1500 ms) in arrivo
Allineamento centri testa/coda, NoteBodyStyle 0/1/22
ROI_STAGE
T02_LN_HOLD_REL
LN tenuta al 50%, rilascio anticipato e miss
Freezing testa a HitPosition, accorciamento corpo, cambio tinta1
ROI_STAGE
T03_LN_ZERO
LN degenere di durata 0 ms
Assenza di crash o artefatti UV4
ROI_STAGE
T04_LN_SHAPES
Cerchi, frecce, rombi, barre con margini trasparenti asimmetrici
Conservazione original_size/crop_offset, Z-order LN sotto note successive1
ROI_STAGE
T05_LN_PERCY
Corpo 64×40000 px con cut trasparente superiore + coda 1×1 trasparente + NoteBodyStyle: 1
Percorso fuori atlas PC/Android, accorciamento senza tiling2
ROI_STAGE
T06_UPSCROLL_VER
Frecce in upscroll con Version: 2.1 vs Version: 2.5 (Flip=0 e Flip=1)
Barriera versione 2.5 per NoteFlipWhenUpsideDown e KeyFlipWhenUpsideDown5
ROI_STAGE
T07_RECEPTOR_TIMING
Rilascio tasto a t=0, 40, 79, 81, 200 ms
Persistenza 80 ms KeyImage#D, curva 80+120 ms LightingN13
ROI_STAGE
T08_COL_GAP
ColumnLineWidth: 0,0,0,0,0 a 1080p e 1440p
Zero pixel di gap fra recettori10
ROI_STAGE
T09_HP_STYLES
HP a 0%, 25%, 50%, 100% con scorebar-marker + colore animato e variante scorebar-ki*
Rotazione -90°, ritaglio UV progressivo, supporto animazione new-style, @2x8
ROI_HP
T10_COMBO_JUDGE
Combo 1, 42, 1234 + break; giudizi Hit300g..Hit0 multi-frame
Centratura stage, ComboPosition/ScorePosition, Overlap, modalità SKIN_FAITHFUL1
ROI_COMBO, ROI_JUDGE
Generatore di skin sintetiche di prova
Uno script tool GDScript (res://tools/gen_synthetic_skins.gd) genera 4 archivi .osk diagnostici per isolare ogni regola senza ambiguità estetiche:
synth_grid_geometry.osk: testa rossa e coda verde con croce bianca di 1 px esattamente al centro geometrico, corpo blu con bande graduate ogni 16 px (per verificare NoteBodyStyle 0/1/2) e cornice ciano di 1 px sui bordi dei recettori (per verificare zero gap con ColumnLineWidth: 0).
synth_shapes_padding.osk: frecce asimmetriche e cerchi con margini trasparenti sbilanciati (10% a sinistra, 30% a destra) per rivelare immediatamente errori di applicazione del crop_offset.
synth_percy_40k.osk: corpo 64×40000 px con 150 px trasparenti in testa, coda 1×1 trasparente, NoteBodyStyle: 1 e scorebar-bg@2x da 2732×1536 px con mirini agli angoli per collaudare i percorsi fuori atlas su PC e Android.
synth_v21_vs_v25.osk: due varianti identiche con frecce direzionali e UpsideDown: 1, distinte solo per Version: 2.1 contro Version: 2.5 + flag Flip.
Tabella delle chiavi skin.ini e degli elementi grafici coinvolti
La colonna Default / Tipo distingue esplicitamente i valori confermati dai sorgenti e dalla documentazione consultata dai default che vanno letti direttamente in LegacyManiaSkinConfiguration.cs di ppy/osu (indicati come Da verificare su sorgente).
Sezione / Asset
Chiave o File
Default / Tipo
Effetto e note di implementazione
[General]
Version
Numerico (es. 2.1, 2.5)
Soglia 2.5: per < 2.5, sprite note e recettori non si ribaltano mai in upscroll5.
[Fonts]
ComboPrefix, ScorePrefix
Prefisso percorso immagine
Prefissi per le cifre 0–9 di combo e punteggio1.
[Fonts]
ComboOverlap, ScoreOverlap
Intero (px) — Da verificare su sorgente
Sovrapposizione orizzontale fra cifre adiacenti1.
[Mania]
Keys
Intero (4 per 4K)
Seleziona la sezione valida per la modalità 4K1.
[Mania]
ColumnStart
Float — Da verificare su sorgente
Coordinata X iniziale dello stage 4K; concorre al posizionamento della barra HP a destra10.
[Mania]
ColumnWidth
Lista 4 float
Larghezza di ciascuna colonna; governa larghezza note e recettori2.
[Mania]
ColumnSpacing
Lista 3 float (es. 4,4,4)
Spaziatura fra colonne contigue18.
[Mania]
ColumnLineWidth
Lista 5 float (es. 0,0,0,0,2)
Spessore linee divisorie; 0 = zero gap fra sprite10.
[Mania]
WidthForNoteHeightScale
Float (0 = disattivo)
Se > 0, scala l'altezza delle note su questa larghezza invece di ColumnWidth2.
[Mania]
HitPosition
Float (es. 468) — Da verificare su sorgente
Quota verticale della linea di giudizio23.
[Mania]
LightPosition
Float — Da verificare su sorgente
Quota verticale di mania-stage-light21.
[Mania]
ComboPosition
Float — Da verificare su sorgente
Quota verticale della combo, centrata orizzontalmente sullo stage10.
[Mania]
ScorePosition
Float — Da verificare su sorgente
Quota verticale dei giudizi (Hit0..Hit300g), centrati sullo stage12.
[Mania]
JudgementLine
Bool (0/1) — Da verificare su sorgente
Mostra o nasconde la linea di giudizio orizzontale21.
[Mania]
KeysUnderNotes
Bool (0/1) — Da verificare su sorgente
Controlla se i recettori sono disegnati sotto o sopra le note15.
[Mania]
UpsideDown
Bool (0/1, 0 = downscroll)
Abilita lo scorrimento verso l'alto (upscroll)5.
[Mania]
NoteBodyStyle (e #)
0, 1 (default), 2
0 = stretch; 1 = tile coda→testa (richiesto da Percy); 2 = tile testa→coda2.
[Mania]
NoteFlipWhenUpsideDown (e #)
Bool (0/1), attivo da v2.5+
Ribaltamento verticale note in upscroll (ignorato se < 2.5; varianti per parte da verificare su sorgente)5.
[Mania]
KeyFlipWhenUpsideDown (e #)
Bool (0/1), attivo da v2.5+
Ribaltamento verticale recettori in upscroll (ignorato se < 2.5)5.
[Mania]
Colour# (1..4)
RGBA 0–255
Colore sfondo corsia; alpha 0 = completamente trasparente2.
[Mania]
ColourLight# (1..4)
RGB 0–255 (default bianco)
Tinta applicata a mania-stage-light (disegnata sotto le note)2.
[Mania]
ColourHold, ColourBreak
Colore — Da verificare su sorgente
Chiavi colore [Mania] per stati hold/break (target esatto e default da confermare in LegacyManiaSkinConfiguration.cs)21.
[Mania]
LightingNWidth, LightingLWidth
Lista 4 float
Scala per colonna di LightingN e LightingL2.
Asset Note
NoteImage#, #H, #L, #T
PNG (0..3)
Tap, testa LN, corpo LN (fino a 40.000 px Percy), coda LN (1×1 trasparente = non disegnare)1.
Asset Tasti
KeyImage#, KeyImage#D
PNG (0..3)
Recettore riposo / premuto (KeyImage#D persiste 80 ms dopo il rilascio)1.
Asset Stage
StageLeft/Right/Bottom/Hint/Light
PNG
Cornici stage; StageHint copre l'intero playfield15.
Asset Luci
LightingN, LightingL (-0..n)
PNG / animazione
Additivo; LightingN: frame max(16,67, 170/N) ms, fade-in 80 ms, fade-out 120 ms, disabilitato su LN2.
Asset Giudizi
Hit0, Hit50, Hit100, Hit200, Hit300, Hit300g
PNG / animazione
Giudizi alla quota ScorePosition1.
Asset HP
scorebar-bg, scorebar-colour(-0..n), scorebar-marker, scorebar-ki*
PNG / animazione (@2x fino a 2732×1536)
Barra HP ruotata -90° a destra dello stage; scorebar-marker seleziona new-style con supporto colore animato8.
Piano di implementazione in 3 passi ordinati per impatto
Il piano è calibrato per 1–2 agenti di programmazione su Godot 4.8 (GDScript tipizzato, PC e Android) in modo che ogni passo consegni funzionalità verificabili in autonomia.
Passo 1 — Geometria LN, recettori, Percy fuori atlas e timing input
Estendere SkinFrame e il loader .osk: aggiungere is_intentionally_empty: bool, metadati di trim verticale per corpi LN sovradimensionati (trim_top_px, trim_bottom_px, raw_height_px, chunk Texture2D fuori atlas per compatibilità mobile) e parsing di Version, WidthForNoteHeightScale, NoteFlipWhenUpsideDown*, KeyFlipWhenUpsideDown*, KeysUnderNotes, ColumnLineWidth, LightingNWidth, LightingLWidth e Colour# RGBA con a=0 trasparente1.
Aggiornare ManiaPlayfield con proiezione su original_size + crop_offset: applicare il posizionamento sul riquadro non ritagliato a NoteH, NoteT, NoteTap, KeyImage# e KeyImage#D, risolvendo le giunzioni su frecce, cerchi e rombi1.
Rifattorizzare il renderer LN: implementare NoteBodyStyle 0/1/2 con supporto Percy fuori atlas, guardia body_height <= 0.001 contro LN a durata zero, congelamento testa su HitPosition in tenuta, Z-order con corpi e code sotto le note successive, e barriera skin_version < 2.5 per i flip2.
Sincronizzare KeyImage#D, LightingN e stage: introdurre il timer da 0.080 s al rilascio di KeyImage#D, configurare LightingN additivo con passo max(16,67, 170/N) ms e curva 80+120 ms disabilitato sulle LN, estendere mania-stage-hint all'intero playfield e garantire zero gap con ColumnLineWidth == 010.
Passo 2 — Barra della vita (HP) dalla skin e Combo/Giudizi fedeli
Caricamento scorebar-* e componente ManiaHealthBar: importare scorebar-bg, scorebar-colour(-0..n), scorebar-marker e scorebar-ki* con supporto @2x e allocazione fuori atlas sopra 1024 px8. Disegnare il gruppo ruotato di -90° a destra dello stage con ritaglio UV progressivo della barra, selezione automatica new-style vs classic-style e barra vettoriale originale Ritmo4K come fallback1.
Modalità SKIN_FAITHFUL vs RITMO4K_NATIVE per Combo e Giudizi: introdurre SkinAnimProfile e ManiaHudOverlay, centrare la combo sullo stage a ComboPosition con Overlap esatto rimuovendo l'animazione pop/break proprietaria sulle skin importate, e supportare i giudizi multi-frame Hit0..Hit300g a ScorePosition1.
Allineamento delle costanti C# da verificare: prima di chiudere il passo 2, verificare direttamente nel repository ppy/osu i default e i parametri non presenti negli estratti (LegacyManiaComboCounter.cs, LegacyJudgementPiece.cs, LegacyKeyArea.cs, LegacyManiaSkinConfiguration.cs, LegacyHealthDisplay.cs) e registrarli in res://data/skin_legacy_defaults.tres.
Passo 3 — Skin sintetiche e suite pixel-per-pixel PC/Android
Tool gen_synthetic_skins.gd: generare automaticamente i 4 archivi .osk diagnostici (synth_grid_geometry, synth_shapes_padding, synth_percy_40k, synth_v21_vs_v25).
Runner deterministico SkinFidelityRunner.gd: eseguire i 10 casi T01..T10, catturare i frame tramite Viewport.get_texture().get_image(), calcolare MAE, percentuale pixel fuori soglia ed esportare diff_heatmap.png rispetto agli screenshot di riferimento forniti dall'utente.
Validazione su PC e Android: collaudare memoria texture, assenza di gap sub-pixel e tenuta del frame rate con skin Percy da 40.000 px e scorebar-bg@2x da 2732×1536 px2.
Bibliografia
ppy/osu — LegacyHitExplosion.cs (73 righe su master; FADE_IN_DURATION = 80, frameLength = Math.Max(1000 / 60.0, 170.0 / FrameCount), FadeInFromZero(80).Then().FadeOut(120) alle righe 75–76 nel commit 7034289): https://github.com/ppy/osu/blob/master/osu.Game.Rulesets.Mania/Skinning/Legacy/LegacyHitExplosion.cs13
ppy/osu — Issue #12131 (Key down images (KeyImageD) are not displayed for long enough, persistenza 80 ms dopo il rilascio, chiuso in #12138): https://github.com/ppy/osu/issues/1213113
ppy/osu — Issue #9888 (Disable LegacyHitExplosion for hold notes, release 2020.820.0): https://github.com/ppy/osu/issues/988816
ppy/osu — Issue #9500 (Colour# alpha 0 trasparente #9945, mania-stage-hint sull'intero playfield #9971, KeysUnderNotes #9983, hold note freezing #9909, ColumnLineWidth): https://github.com/ppy/osu/issues/950015
ppy/osu — Issue #27134 (crash in LegacyBodyPiece.Update() su hold notes a lunghezza zero, commit 36005a5): https://github.com/ppy/osu/issues/271344
ppy/osu — Issue #35502 (NoteBodyStyle 0/1/2, default 1, interazione NoteT/NoteL e Percy LN): https://github.com/ppy/osu/issues/355026
ppy/osu — Issue #22272 (stacking LN sotto le note successive in stable e 4 archetipi di terminazione coda): https://github.com/ppy/osu/issues/222723
ppy/osu — Issue #24664 (implementazione WidthForNoteHeightScale, chiuso in #35050): https://github.com/ppy/osu/issues/246647
ppy/osu — Discussion #20576 (tecnica Percy 40.000 px e riferimento a LegacyNotePiece.cs, righe 69–81 nel commit 9dadd39): https://github.com/ppy/osu/discussions/2057617
ppy/osu — Discussion #28373 (regola versione < 2.5 senza flip in upscroll, UpsideDown, KeyFlipWhenUpsideDown, NoteFlipWhenUpsideDown): https://github.com/ppy/osu/discussions/283735
ppy/osu — Issue #21090 (riferimento a osu.Game.Rulesets.Mania/Objects/Drawables/DrawableHoldNote.cs, riga 255): https://github.com/ppy/osu/issues/2109019
ppy/osu — Issue #10551 (riferimento a osu.Game/Skinning/LegacyHealthDisplay.cs, righe 179–184 nel commit 6bb52eb, LegacyNewStyleFill, scorebar-marker, scorebar-colour animato, scorebar-bg@2x 2732×1532/1536): https://github.com/ppy/osu/issues/105518
ppy/osu — Issue #22362 (barra HP verticale a destra dello stage in mania, combo centrata su ComboPosition, ColumnLineWidth: 0 senza gap): https://github.com/ppy/osu/issues/2236210
ppy/osu — Issue #38075 (layering di scorebar-bg rispetto all'hit error meter in stable): https://github.com/ppy/osu/issues/3807526
ppy/osu — Issue #10526 (posizionamento della combo mania centrata sullo stage): https://github.com/ppy/osu/issues/1052611
ppy/osu — Issue #29727 e #33956 (LegacyManiaComboCounter, ancoraggio e gestione conteggio): https://github.com/ppy/osu/issues/29727 e https://github.com/ppy/osu/issues/3395629
ppy/osu — Discussion #21180 e #28386 (parità 1:1 legacy combo counter e vibrazione): https://github.com/ppy/osu/discussions/21180 e https://github.com/ppy/osu/discussions/2838631
ppy/osu — Issue #32172 (ScorePosition in skin.ini): https://github.com/ppy/osu/issues/3217212
Skinship — Tutorial Mania (allineamento centri testa/coda LN, costruzione Percy 40.000 px, Colour#, ColourLight#, LightingNWidth/LightingLWidth): https://skinship.xyz/tutorial/mania2
Skinship — Riferimento skin.ini (introduzione versione 2.5 di KeyFlipWhenUpsideDown e NoteFlipWhenUpsideDown): https://skinship.xyz/wiki/ini?search=cursor20
Guida comunitaria barra HP mania (rotazione 90° antioraria): https://note.com/reina_vv/n/n63165c9a8a49?hl=en9
Elenco comunitario elementi skin osu! (scorebar-colour(-n).png, scorebar-ki.png): https://anoriqq.github.io/osu-skin-set-list-ja/25
ManiaSkinningGuide — Modifica recettori e HitPosition: https://github-wiki-see.page/m/ajcdev/ManiaSkinningGuide/wiki/Modifying-Receptors-or-Keys-in-Mania23
osu-wiki (indice Context7 chiavi skin.ini [Mania]): https://context7.com/ppy/osu-wiki21
Bibliografia
PROMPT_DEEP_RESEARCH_V05_SKIN.md
Tutorial | osu!mania Gameplay - skinship, https://skinship.xyz/tutorial/mania
Mania hold notes stack on top of other notes · Issue #22272 · ppy/osu, https://github.com/ppy/osu/issues/22272
Crash to desktop when playing mania map with non argon skin, https://github.com/ppy/osu/issues/27134
Up and Down arrows are not the right way (osu!lazer mania mode), https://github.com/ppy/osu/discussions/28373
NoteBodyStyle setting broken in mania · Issue #35502 - osu - GitHub, https://github.com/ppy/osu/issues/35502
Skinned osu!mania notes may appear larger than expected ... - GitHub, https://github.com/ppy/osu/issues/24664
HP bar doesn't show on some skins · Issue #10551 · ppy/osu - GitHub, https://github.com/ppy/osu/issues/10551
All About osu!mania Skins｜れな - note, https://note.com/reina_vv/n/n63165c9a8a49?hl=en
osu!mania legacy skins don't place elements in their correct ... - GitHub, https://github.com/ppy/osu/issues/22362
combo counter appears out of place in other rulesets #10526 - GitHub, https://github.com/ppy/osu/issues/10526
Incorrect display of the "Score Position" since the 2025.220.0 update, https://github.com/ppy/osu/issues/32172
Key down images (KeyImageD) are not displayed for long enough, https://github.com/ppy/osu/issues/12131
LegacyHitExplosion.cs - GitHub, https://github.com/ppy/osu/blob/master/osu.Game.Rulesets.Mania/Skinning/Legacy/LegacyHitExplosion.cs
Some mania skin.ini settings are not supported yet or are ... - GitHub, https://github.com/ppy/osu/issues/9500
Mania long note sliderticks should not display lightingN · Issue #9888, https://github.com/ppy/osu/issues/9888
Long note custom visual length adjustment for mania (percy ... - GitHub, https://github.com/ppy/osu/discussions/20576
How to make stage completely black : r/osumania - Reddit, https://www.reddit.com/r/osumania/comments/mzq8m0/how_to_make_stage_completely_black/
Hit objects may disappear in the osu!mania editor #21090 - GitHub, https://github.com/ppy/osu/issues/21090
Skinnable Files List | skin.ini - skinship, https://skinship.xyz/wiki/ini?search=cursor
osu! wiki (ppy/osu-wiki) | Context7, https://context7.com/ppy/osu-wiki
Index (osuSkinChecker v3.4 API), https://osuskinchecker.docs.roanh.dev/index-all.html
Modifying Receptors or Keys in Mania - ajcdev/ManiaSkinningGuide, https://github-wiki-see.page/m/ajcdev/ManiaSkinningGuide/wiki/Modifying-Receptors-or-Keys-in-Mania
scorebar-bg gets overlapped by numbers (layer bug) #7744 - GitHub, https://github.com/ppy/osu/issues/7744
Skin Set List, https://anoriqq.github.io/osu-skin-set-list-ja/
UnstableRateCounter is placed above than LegacyHealthDisplay by, https://github.com/ppy/osu/issues/38075
Issues · ppy/osu - GitHub, https://github.com/ppy/osu/labels/ruleset%2Fosu%21mania
Skin elements positioning and splitting #14048 - ppy osu - GitHub, https://github.com/ppy/osu/discussions/14048
mania combo counter up/downscroll logic is too smart for its own, https://github.com/ppy/osu/issues/33956
combo counter & longest combo counter miscount - ppy/osu - GitHub, https://github.com/ppy/osu/issues/29727
[Question/Idea] Combo counter animation #21180 - GitHub, https://github.com/ppy/osu/discussions/21180
mania LegacyComboCounter in skin editor #28386 - GitHub, https://github.com/ppy/osu/discussions/28386
FNF/alternative-files/skin.inis/Circle Fullsize/Skin.ini at ... - GitHub, https://github.com/Saltssaumure/fnf-osu-mania-skin/blob/master/alternative-files/skin.inis/Circle%20Fullsize/Skin.ini
Few things regarding Mania skin editing, Hit position/Judgement line, https://github.com/ppy/osu/discussions/18059