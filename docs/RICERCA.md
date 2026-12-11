Rapporto tecnico di ricerca e piano d'implementazione per Ritmo4K (Godot 4.8)
Questo rapporto definisce le cause radice dei problemi di sincronia e importazione skin di Ritmo4K (versione 0.2) e fornisce un piano esecutivo verificabile per Godot 4.8-stable (rilasciato il 10 dicembre 20261) in GDScript a tipizzazione statica, con target primario dispositivi Android di fascia media a 60/90/120 Hz e secondario PC3. Ogni raccomandazione rispetta l'architettura a tre livelli esistente (src/core/, src/runtime/, src/gameplay/, src/ui/), mantiene la logica pura testabile in modalità headless separata dai nodi e garantisce l'assenza di marchi, testi o asset di terze parti nell'interfaccia utente.
Sintesi esecutiva
Le tre azioni prioritarie per impatto immediato sull'esperienza di gioco sono marcate come [Priorità 1–3], seguite dagli altri sette interventi strutturali dell'iterazione:
[Priorità 1] Sostituire la logica asimmetrica di ClockSmoother con un PLL simmetrico con clipping di Huber: l'attuale combinazione tra correzione asimmetrica (10% avanti / 5% indietro) e scarto dei campioni decrescenti produce nelle simulazioni Monte Carlo un bias sistematico in anticipo di +4,5 ms fino a +10,1 ms negli scenari Android con race condition di mixing (e fino a +19,1 ms a 120 Hz con jitter σ = 20 ms)3.
[Priorità 2] Unificare calibration_wizard su SongClock e sui playfield reali (ManiaPlayfield/TaikoPlayfield): l'attuale wizard usa Time.get_ticks_usec() e Sfx.play("click") bypassando completamente SongClock e il player musicale, generando un offset strutturalmente incoerente rispetto al gameplay effettivo3.
[Priorità 3] Separare il modello di offset su tre livelli (dispositivo audio, display visivo, mappa locale) e correggere lead-in e AudioEffectPitchShift: le latenze hardware e del phase vocoder FFT (stimata in 32,0 ms a 48 kHz con FFT_SIZE_2048 di default, dimezzabile a 16,0 ms con FFT_SIZE_10244) scalano in tempo-brano col rate, mentre l'offset locale della mappa (incluso l'eventuale encoder delay MP3 LAME di 23,0–51,2 ms4) è invariante al rate; inoltre player.play(t + latenza) tronca l'attacco del brano e va sostituito con un lead-in negativo reale.
Adottare lo stimatore robusto MAD + Media troncata al 10% su 24 battiti (4 di aggancio scartati + 20 utili) nel nuovo wizard: nelle simulazioni con jitter umano medio di 14 ms e 10% di outlier abbatte l'errore RMSE da 8,14 ms (media aritmetica) e 4,21 ms (mediana pura) a 3,56 ms, attivando un avviso di ripetizione quando la deviazione MAD supera 18,0 ms4.
Mitigare la latenza OpenSL ES su Android e la quantizzazione dell'input: Godot 4 su Android ignora audio/driver/output_latency e si affida ancora a AudioDriverOpenSL (mentre l'integrazione Oboe/AAudio resta in fase di proposta/PR11); disattivare Input.use_accumulated_input in gameplay e abilitare input_devices/buffering/agile_event_flushing riduce la latenza di consegna degli eventi touch15.
Riscrivere la pipeline .osk con decodifica/packing/compressione su WorkerThreadPool, atlas 2048×2048 e cache binaria su disco: l'upload GPU (ImageTexture.create_from_image) deve restare sul thread principale perché da worker thread risulta 10×–30× più lento secondo i benchmark segnalati in godot#8679618; comprimere gli atlas in ETC2 o ASTC 4×4 taglia la VRAM del 75% (da 42,66 MB a 10,66 MB per due pagine con mipmap)4.
Normalizzare le code LN "Percy" (fino a 40.000 px) ritagliando i pixel trasparenti prima dell'upload GPU: un PNG 128×40.000 px viola il limite massimo Godot (16.384 px) e delle GPU mobile (4096–8192 px) occupando 19,53 MB di RAM grezza; conservare la sola fascia opaca con metadati di ritaglio mantiene la fedeltà visiva entro 2048 px4.
Ordinare _draw() per materiale/atlas sfruttando il batching 2D introdotto in Godot 4.6 e sbloccare i 120 Hz su Android 15+: Godot 4.6 ottimizza il Canvas 2D tramite vertex buffer (GH-112481)20, ma i cambi di texture/materiale interrompono il batching; su Android 15 occorre evitare il blocco predefinito a 60 FPS gestendo correttamente Swappy/Frame Rate API (GH-104179)22.
Elevare l'estetica procedurale con shader SDF a singolo passaggio e MultiMeshInstance2D senza 2D Glow post-process: garantisce antialiasing sub-pixel, glow analitico e hit burst su GPUParticles2D con impatto minimo sul fill-rate delle GPU tile-based (Mali/Adreno).
Sostituire il file monolitico scores.json con un indice leggero più file binari .r4k compressi ZSTD e adottare finestre attive O(1) su Packed*Array: elimina gli stalli di I/O all'avvio e fine brano senza introdurre i rischi di pause GC di C# né il peso di manutenzione di GDExtension.
1. Wizard visivo dell'offset (nuova schermata a schermo intero)
Stato dell'arte
I giochi ritmici consolidati affrontano la calibrazione combinando due approcci complementari: test motori basati sul tocco a tempo con il suono (tap-to-beat) e allineamento percettivo audio-video privo di input5. Il confronto tra i titoli di riferimento evidenzia sia le pratiche più efficaci sia gli anti-pattern da evitare:
Titolo
Meccanismo Audio
Meccanismo Visivo
Gestione statistica e UX
Limiti documentati
osu! lazer
Offset globale + suggerimento automatico locale a fine mappa dalla mediana degli scarti5
Nessuno slider visivo separato nativo
Usa i dati reali di gameplay del giocatore5
Inaffidabile per giocatori con alta varianza; applica un offset di piattaforma Windows (+15 ms)24
Etterna
SyncMachine (Calibrate Audio Syncs); il tema Til' Death oscura le note per forzare l'ascolto cieco26
Visual Delay separato; regolazione live in partita con F11/F12 (+Alt a passi di 1 ms)28
AutoSync scarta i dati se la deviazione standard del giocatore è eccessiva10
Interfaccia tecnica poco immediata per utenti mobile/casual
Quaver
Offset audio globale in ms29
Offset visivo separato in ms30
Slider con regolazione fine ±1 ms da tastiera30
Manca una procedura guidata che isoli le due componenti
Rhythm Doctor
Fase 2: tocco sul battito per calibrare l'input offset23
Fase 1: allineamento sincrono di impulso visivo e audio tramite slider senza tocco23
Disaccoppia la percezione A/V dal tempo di reazione motorio
Alcuni giocatori segnalano scostamenti residui nei livelli complessi31
Spin Rhythm XD
Fase 1: test solo audio
Fase 2: note visive senza audio; Fase 3: verifica combinata A+V con errore esatto in ms per nota
Chiude il ciclo con verifica diretta prima di salvare
La fase visiva pura dipende comunque dalla latenza d'input
Project SEKAI / Arcaea
Tap-test su metronomo (Arcaea: singolo offset audio ±2000 ms; SEKAI: passi da 0,1 ≈ 1,67 ms)9
Ritardo video-giudizio fisso senza controllo separato32
Flusso rapido su smartphone, pratico per cuffie Bluetooth32
Attivare o disattivare gli hitsound sposta drasticamente l'offset percepito (es. 0 ms vs 96 ms segnalati su iOS in Arcaea)33
beatmania IIDX / DJMAX
IIDX: audio fisso (gioco keysounded); DJMAX: output timing34
IIDX: draw offset in passi di 0,05 (0,83 ms; 1,0 = 16,67 ms) + Auto-adjust34
Indicatore FAST/SLOW continuo durante il gioco36
In DJMAX spostare l'output timing desincronizza i keysound dalla base musicale35
Deemo (anti-pattern)
Schermata audio separata con motore audio diverso dal gameplay
Schermata video separata senza indicazione chiara del segno
Obbliga a ripetere entrambe le schermate a ogni modifica
Impossibilità di offset negativi e incoerenza sistematica col gioco reale

Come formalizzato nell'analisi tecnica di Rhythm Quest, il ritardo totale percepito dal giocatore si scompone in tre grandezze fisiche distinte, tutte misurate in tempo reale (wall-clock): la latenza audio (L_a, buffering driver, mixing, DAC, trasmissione Bluetooth), la latenza di input (L_i, scan-rate touch/tastiera, debouncing, quantizzazione al frame rate) e la latenza di display (L_v, coda GPU, VSync, triple buffering/SurfaceFlinger, scanout del pannello)4.
Diagnosi applicata al codice di Ritmo4K
L'attuale schermata calibration_wizard replica l'anti-pattern strutturale di Deemo. In primo luogo, schedula click Sfx.play("click") usando Time.get_ticks_usec() più AudioServer.get_time_to_next_mix() + get_output_latency(), aggirando completamente SongClock, ClockSmoother e il player musicale: qualunque bias del filtro d'orologio o del pipeline musicale resta invisibile alla calibrazione. In secondo luogo, raccogliere 16 tocchi e scartarne 4 lascia solo N = 12 campioni stimati con la mediana pura, senza rigetto di outlier né controllo della varianza, esponendo gli utenti Bluetooth o meno esperti a stime rumorose di ±8–14 ms37. In terzo luogo, la fase visiva basata su un singolo impulso intermittente con formula visual_offset_ms = -mediana non riproduce il tracciamento ottico continuo (smooth pursuit) delle note in scorrimento e mescola la latenza d'input dentro l'offset visivo. Infine, l'assenza di profili per dispositivo audio obbliga a ricalibrare a ogni passaggio tra speaker e cuffie Bluetooth, dove L_a varia facilmente di 120–200 ms3.
Proposta
La nuova schermata a tutto schermo (CalibrationScreen) esegue una sequenza guidata in tre fasi interamente poggiata su SongClock, TouchInputRouter e il playfield reale (ManiaPlayfield o TaikoPlayfield, coerente con la modalità scelta dal giocatore). Il metronomo non usa più il pool Sfx, bensì una traccia audio continua lineare (AudioStreamWAV sintetizzato a 48 kHz a 120 BPM, periodo 500,0 ms, con accento ogni 4 battiti) riprodotta dallo stesso AudioStreamPlayer governato da SongClock.

L'ordine delle tre fasi separa fisicamente L_a, L_i e L_v senza sovrapposizioni ambigue5. Nella Fase 1 (Ascolto cieco, Audio + Input) il playfield è oscurato per rimuovere ogni interferenza visiva (come in Etterna Til' Death26) e gli hitsound restano spenti per impedire al giocatore di compensare inconsciamente il ritardo del suono del tocco33. Quando l'utente tocca sul battito percepito t_beat con audio_offset_ms = 0, il timestamp letto da SongClock vale:

Lo scarto robusto stimato corrisponde direttamente a audio_offset_ms del profilo audio attivo, centrando i giudizi esattamente su 0 ms quando il giocatore segue la musica a orecchio. Nella Fase 2 (Allineamento visivo senza input) il playfield reale diventa visibile e fa scorrere note a 120 BPM sui battiti del metronomo, con audio_offset_ms già applicato. Il giocatore non tocca a tempo — rimuovendo L_i dall'equazione — ma regola uno slider (con pulsanti rapidi ±1 ms e ±10 ms) finché il passaggio della nota sulla linea di giudizio coincide percettivamente col click udito, ottenendo direttamente la differenza tra latenza video e audio (O_v = L_v - L_a). Un'opzione secondaria ("Preferisco toccare a vista senza audio", ispirata a Spin Rhythm XD) resta disponibile per chi trova difficile la regolazione a occhio, ricavando O_v per differenza rispetto alla Fase 1. Nella Fase 3 (Verifica live) il giocatore suona 16 note reali su ManiaPlayfield o TaikoPlayfield con barra errori attiva, scarto medio in ms mostrato in tempo reale, bottoni di ritocco fine ±1 ms e conferma di salvataggio sul profilo selezionato (Altoparlanti, Cuffie cablate, Bluetooth, Personalizzato, agganciato automaticamente a AudioServer.output_device su PC).
Per la statistica della Fase 1 sono stati confrontati quattro stimatori su 5.000 simulazioni Monte Carlo per combinazione di numerosità e jitter umano, includendo un 10% di tocchi outlier tra ±60 e ±150 ms37.

L'algoritmo da implementare in CalibrationStats (src/core/) acquisisce 24 battiti a 120 BPM (durata 12 s), scarta i primi 4 battiti di aggancio ritmico e associa ciascuno dei 20 tocchi successivi al battito più vicino nell'intervallo (-250 ms, +250 ms]. Sui campioni raccolti calcola la mediana m e la deviazione robusta σ_MAD = 1,4826 × mediana(|x_i - m|), rigettando come outlier ogni tocco oltre max(2,5 × σ_MAD, 15,0 ms)37. Sugli inlier rimanenti calcola la media troncata al 10% per coda e la semiampiezza dell'intervallo di confidenza al 95% via distribuzione t di Student. Se gli inlier scendono sotto 12, se σ_MAD supera 18,0 ms (soglia di jitter anomalo rilevata anche nei test community9) oppure se l'IC 95% supera ±10,0 ms, il wizard segnala l'instabilità e invita a ripetere la Fase 1 invece di salvare un offset fuorviante (principio adottato da Etterna). Per evitare confusione sui segni +/-5, tutti i controlli usano diciture direzionali esplicite ("Note prima" / "Note dopo" per il visivo; "Anticipa giudizio" / "Ritarda giudizio" per l'audio).
Passi d'implementazione in Godot 4.8
Creare src/core/calibration_stats.gd (RefCounted, logica pura): implementare compute_estimate(deltas_ms: PackedFloat64Array) -> CalibrationResult restituendo offset_ms, median_ms, mad_sigma_ms, ci95_half_width_ms, inlier_count, is_reliable e reason.
Creare src/runtime/calibration_track_generator.gd: sintetizzare in memoria un AudioStreamWAV mono 16-bit lineare a 48.000 Hz della durata di 60 secondi (120 battiti a 120 BPM, circa 5,76 MB PCM senza loop, così get_playback_position() non torna mai a zero durante una fase28), con impulso sinusoidale a 1200 Hz (inviluppo esponenziale 8 ms) sul battito 1 di ogni misura e 880 Hz sui battiti 2–4.
Aggiornare src/ui/calibration_wizard.gd per istanziare SongClock con la traccia generata e una Beatmap sintetica in memoria (note ogni 500 ms da 0 a 60.000 ms), tenendo muto il pool Sfx durante Fase 1 e Fase 2.
Montare ManiaPlayfield o TaikoPlayfield e TouchInputRouter a schermo intero: in Fase 1 oscurare il playfield (visible = false) leggendo song_clock.raw_time_ms() su qualsiasi corsia o tasto; in Fase 2 mostrare il playfield pilotato da song_clock.visual_time_ms() collegato a uno HSlider (-150..+150 ms, step 1 ms) e pulsanti ±1/±10 ms; in Fase 3 riattivare i giudizi e la barra errori.
Collegare il selettore di profilo audio al nuovo modello OffsetConfig (Sezione 2) e su PC pre-selezionare il profilo corrispondente a AudioServer.output_device.
Test e metriche
Test unitari headless (test_calibration_stats.gd): verificare che 20 campioni centrati su +45 ms contaminati da 4 outlier a +200 ms producano 45,0 ± 1,0 ms con is_reliable == true, mentre campioni uniformi su ±40 ms restituiscano is_reliable == false.
Test d'integrazione con clock sintetico: simulare L_a = 60 ms e L_i = 15 ms nel mock di SongClock e iniettare 24 tocchi ritardati di 75 ms; la Fase 1 deve stimare 75,0 ± 0,5 ms e la Fase 3 deve registrare errore medio 0,0 ± 0,5 ms.
Metrica di accettazione sul campo: su 5 esecuzioni consecutive dello stesso tester con cuffie cablate, la deviazione standard tra gli offset proposti deve rimanere ≤ 3,5 ms.
Rischi
Consumo RAM temporaneo del buffer lineare: una traccia mono 16-bit di 60 s a 48 kHz occupa 5,76 MB di RAM, un costo trascurabile anche su Android economici ma da liberare immediatamente all'uscita dalla schermata (queue_free() del player e rilascio del riferimento AudioStreamWAV).
Difficoltà percettiva nella Fase 2 per principianti: alcuni giocatori nuovi ai giochi ritmici trovano meno intuitivo regolare uno slider a vista senza toccare. L'opzione secondaria "Test a vista senza audio" e una breve animazione esplicativa ("Allinea il centro della nota alla linea nell'istante del click") mitigano il rischio.
2. Problemi di offset: diagnosi delle cause radice e soluzioni
Stato dell'arte
Nei motori general-purpose come Godot, AudioStreamPlayer.get_playback_position() non restituisce un tempo continuo ma avanza a gradini legati alla dimensione del blocco di mixing del driver audio (frames_mixed / sample_rate), un comportamento documentato fin da Godot 3.2.3 in godot#44871 e tuttora strutturale nell'architettura di mixing a blocchi di Godot 4.x36. La documentazione ufficiale raccomanda di compensare gli intervalli tra blocchi sommando AudioServer.get_time_since_last_mix() e sottraendo AudioServer.get_output_latency()41, ma questa lettura combinata è soggetta a jitter di scheduling e race condition asincrone tra thread audio e thread principale.
In osu! lazer, osu-framework affronta il problema disaccoppiando l'orologio di gioco tramite DecouplingFramedClock e InterpolatingFramedClock, che avanza sul clock di sistema e si riaggancia alla sorgente audio solo quando l'errore supera AllowableErrorMilliseconds43. Tuttavia, come emerso nell'issue ppy/osu#31843, la banda morta può "congelare" un drift accumulato fino a circa 32–33 ms dopo pause/riprese ripetute o irregolarità dei driver44. Per evitare sia il jitter grezzo sia il drift congelato della banda morta, la soluzione ingegneristicamente superiore è un filtro a media nulla senza banda morta, come un Phase-Locked Loop (PLL) simmetrico del secondo ordine con clipping di Huber oppure una mediana scorrevole abbinata a un filtro EMA/PI simmetrico.
Diagnosi applicata al codice di Ritmo4K (ordinata per probabilità e impatto)
1. Bias sistematico da guadagno asimmetrico e scarto dei campioni in ClockSmoother (Probabilità: Certa · Impatto: Alto, +4,5 a +19,1 ms simulati)
Il ClockSmoother attuale applica due meccanismi che cooperano nella stessa direzione dannosa: scarta ogni campione audio inferiore al precedente (s < last_sample) e corregge lo scarto residuo con guadagno doppio in avanti (10%) rispetto a indietro (5%). Analiticamente, già la sola asimmetria 2:1 su rumore gaussiano a media nulla N(0, σ²) raggiunge l'equilibrio stazionario con un bias positivo di +0,276 × σ37. Quando si aggiunge lo scarto dei campioni decrescenti si crea un vero effetto cricchetto: ogni picco positivo di rumore o race condition di mixing alza il pavimento di accettazione e fa buttare via i campioni reali successivi più bassi, con percentuali di scarto che nelle simulazioni raggiungono l'11,7%–31,9% su Android (e fino al 55,4% a 120 Hz con σ = 20 ms)37. Inoltre, leggere get_playback_position() e get_time_since_last_mix() in due chiamate non atomiche produce occasionali spike a dente di sega di ±B (dove B è il blocco di mixing, 15–42,7 ms), che il guadagno asimmetrico assorbe selettivamente verso l'anticipo37.

2. Incoerenza strutturale tra calibration_wizard e SongClock (Probabilità: Certa · Impatto: Alto)
Poiché la calibrazione attuale non transita né da ClockSmoother né dal decoder musicale, l'offset misurato dal wizard non include il bias di anticipo introdotto da ClockSmoother né eventuali differenze tra il percorso WAV breve (Sfx) e lo streaming MP3/OGG. Unificare entrambi i percorsi su SongClock (Sezione 1) elimina alla radice questa discrepanza.
3. Driver OpenSL ES su Android, get_output_latency() inaffidabile e buffer WASAPI (Probabilità: Alta · Impatto: Critico su Android)
Su Android, Godot 4 utilizza AudioDriverOpenSL (platform/android/audio_driver_opensl.cpp)14 e la documentazione ufficiale avverte che audio/driver/output_latency (oggi impostata a 15 ms in Ritmo4K) è ignorata su Android11. La migrazione a Google Oboe / AAudio (godot-proposals#2358, #8797, #8815, #12908, PR #86776 e draft PR #90013) non ha ancora sostituito il driver predefinito in produzione11. Sviluppatori sul tracker e sul forum Godot segnalano ritardi reali tra 240 ms e oltre 500 ms su diversi telefoni Android (ad esempio Motorola e40 con Android 11) quando OpenSL non accede al percorso Fast Track Android, a fronte di un AudioServer.get_output_latency() che riporta 0 o valori sottostimati11. Anche su Windows in WASAPI condiviso, driver OEM come Realtek HD Audio con "audio enhancements" attivi possono aggiungere 20–50 ms non riflessi nel valore riportato dal motore47. Ne consegue che get_output_latency() va usato solo come base iniziale e ogni scarto residuo deve essere assorbito dal profilo dispositivo calibrato sul motore reale.
4. Ritardo dell'encoder MP3 LAME/Xing e convenzioni delle mappe .osu (Probabilità: Alta · Impatto: Medio-Alto, 23,0–51,2 ms)
Godot decodifica gli MP3 tramite minimp3 (AudioStreamMP3)50. Un file MP3 codificato con LAME introduce 576 campioni di encoder delay più 528–529 campioni di ritardo del banco filtri MDCT, per un totale di 1.105 campioni (25,06 ms a 44,1 kHz; 23,02 ms a 48 kHz)4. Se inoltre il decoder chiama l'API a basso livello mp3dec_decode_frame anziché l'API gapless minimp3_ex (mp3dec_ex_open), il frame di intestazione VBR Xing/LAME (1.152 campioni) viene emesso come audio invece di essere saltato, portando lo slittamento complessivo a 2.257 campioni (51,18 ms a 44,1 kHz; 47,02 ms a 48 kHz), come verificato al singolo campione in FastLED#4129 e documentato in lieff/minimp3#634.
Nota sulla verifica del sorgente Godot 4.8: le fonti consultate non contengono il listato corrente di modules/minimp3/audio_stream_mp3.cpp in Godot 4.8 per confermare a priori se il motore invochi mp3dec_ex con skip del tag Xing o il decodificatore frame-by-frame grezzo. L'agente di programmazione deve eseguire il test a impulso MP3 definito più sotto prima di fissare la costante mp3_global_correction_ms. Sul piano della compatibilità con le mappe, osu! stable (BASS) ha conservato parte del ritardo storico per non rompere le mappe classificate54, mentre osu! lazer applica +15 ms su Windows (ridotti da +24 ms in ppy/osu#24625) e 0 ms su macOS: separare un offset configurabile per formato MP3 dall'offset locale per mappa garantisce coerenza tra mappe .mp3, .ogg e .wav.
5. Errori su rate ≠ 1, AudioEffectPitchShift (latenza FFT) e lead-in player.play(t + latenza) (Probabilità: Alta · Impatto: Medio-Alto)
Tre aspetti dell'attuale gestione playback degradano la sincronia soprattutto con i mod di velocità. Primo, chiamare player.play(t + latenza) tronca i primi millisecondi della traccia (fino a 150–250 ms su Android/Bluetooth) e interpreta il parametro in secondi-brano anziché secondi reali quando rate ≠ 1: va sostituito da un lead-in negativo gestito dal clock di sistema che avvia player.play(0.0) senza seek in avanti. Secondo, AudioEffectPitchShift usa di default FFT_SIZE_2048 e oversampling = 46: secondo la formula standard del phase vocoder FFT fft_size × (1 - 1/oversampling), la latenza algoritmica è di 1.536 campioni (32,00 ms a 48 kHz, fino a 42,67 ms considerando l'intera finestra FFT, scendendo a 16,00 ms con FFT_SIZE_1024 e 8,00 ms con FFT_SIZE_512)2. Questa latenza va verificata con un test a impulso sul bus Music, scalata per rate nella conversione a tempo-brano, e soprattutto eliminata disabilitando l'effetto tramite AudioServer.set_bus_effect_enabled() ogni volta che rate == 1.0 o il mod lascia variare il pitch naturalmente. Terzo, gli offset fisici del dispositivo (device_audio_offset_ms, visual_offset_ms) avvengono nel tempo reale e vanno moltiplicati per rate, mentre l'offset locale della mappa (beatmap_offset_ms) è espresso in tempo-brano e non va mai moltiplicato per rate.
6. Quantizzazione dell'input al frame rate (Probabilità: Certa · Impatto: Medio, +4,2 a +8,3 ms medi)
Godot 4 non espone ancora i timestamp hardware OS su InputEvent (godot-proposals#552 aperta55). Con Input.use_accumulated_input = true (default) gli eventi simili vengono accumulati e consegnati a fine frame15. Un tocco distribuito uniformemente nel frame [0, T_frame] subisce un ritardo medio T/2 e una deviazione standard T/√1237: a 60 Hz (16,67 ms) +8,33 ms medi e ±4,81 ms di jitter; a 90 Hz (11,11 ms) +5,56 ms medi e ±3,21 ms; a 120 Hz (8,33 ms) +4,17 ms medi e ±2,41 ms37. Disabilitare Input.use_accumulated_input in gameplay e attivare input_devices/buffering/agile_event_flushing = true (che su Android svuota il buffer eventi a ogni passo di fisica16) riduce la latenza di consegna; la componente media T/2 è poi assorbita automaticamente dalla Fase 1 del wizard.
7. Latenza di display: VSync, triple buffering e SurfaceFlinger (Probabilità: Certa · Impatto: Medio, 21–58 ms)
Su Android il VSync è forzato dal sistema e la coda di presentazione di SurfaceFlinger (tipicamente 2–3 frame più metà scanout) porta la latenza video stimata a 41,7–58,3 ms a 60 Hz, 27,8–38,9 ms a 90 Hz e 20,8–29,2 ms a 120 Hz, rispetto a 12,5–33,3 ms con VSync a doppio buffer su PC37. Su PC, il renderer Mobile/Vulkan supporta VSync a doppio buffer57 e VSYNC_MAILBOX (Fast Sync58). Poiché l'attuale formula t_visivo = t - visual_offset_ms * rate ritarda invece di anticipare quando l'offset è positivo, conviene invertire il segno rendendolo coerente con la latenza fisica del display: un display lento richiede di disegnare le note in anticipo (t_visivo = t_judge + visual_offset_ms * rate).

8. Modello dati gerarchico degli offset
Per separare le responsabilità di calibrazione senza sovrascritture reciproche, occorre un modello persistente OffsetConfig a tre livelli:
Livello
Chiave di persistenza
Dominio temporale
Scalato per rate?
Scopo
Profilo Audio Dispositivo
profile_id (speaker, wired, bluetooth, o nome device OS)
Tempo reale (ms)
Sì
Compensa driver audio, DAC, Bluetooth e latenza media di input
Offset Visivo Display
refresh_rate_hz (60, 90, 120)
Tempo reale (ms)
Sì
Compensa coda di presentazione VSync / SurfaceFlinger rispetto all'audio
Offset Locale Mappa
beatmap_md5 (+ eventuale mp3_global_correction_ms)
Tempo brano (ms)
No
Compensa timing della mappa .osu e ritardo specifico del formato MP3
Proposta: HuberPllClockSmoother e nuovo SongClock
Sostituire ClockSmoother con un PLL simmetrico del secondo ordine con clipping di Huber (HuberPllClockSmoother, logica pura in src/core/). I campioni audio grezzi non vengono mai scartati se decrescenti: la monotonicità viene applicata solo in uscita sul valore filtrato, mentre il clipping simmetrico a ±12,0 ms impedisce agli spike di race condition (±21–42 ms) di trascinare l'orologio. Nelle simulazioni Android OpenSL 120 Hz (B = 21,33 ms, jitter = 8 ms), questo filtro abbatte il bias da +6,37 ms a -0,08 ms e l'errore p99 da 11,54 ms a 3,17 ms37:
class_name HuberPllClockSmoother
extends RefCounted

const KP: float = 0.03
const KI: float = 0.0003
const HUBER_DELTA_MS: float = 12.0
const HARD_RESYNC_MS: float = 100.0
const MAX_RATE_CORR: float = 0.002 # +/- 2000 ppm drift quarzo

var _est_ms: float = 0.0
var _rate_corr: float = 0.0
var _last_sys_usec: int = 0
var _last_output_ms: float = -INF
var _initialized: bool = false

func reset(start_ms: float, sys_usec: int) -> void:
	_est_ms = start_ms
	_rate_corr = 0.0
	_last_sys_usec = sys_usec
	_last_output_ms = start_ms
	_initialized = true

func update_audio_sample(raw_audio_ms: float, rate: float, sys_usec: int) -> void:
	if not _initialized:
		reset(raw_audio_ms, sys_usec)
		return
	var dt_ms: float = float(sys_usec - _last_sys_usec) * 0.001
	_last_sys_usec = sys_usec
	if dt_ms > 0.0:
		_est_ms += dt_ms * rate * (1.0 + _rate_corr)

	var err: float = raw_audio_ms - _est_ms
	if absf(err) > HARD_RESYNC_MS * maxf(rate, 1.0):
		_est_ms = raw_audio_ms
		_rate_corr = 0.0
	else:
		var clipped: float = clampf(err, -HUBER_DELTA_MS, HUBER_DELTA_MS)
		_est_ms += KP * clipped
		_rate_corr = clampf(_rate_corr + KI * clipped * 0.001, -MAX_RATE_CORR, MAX_RATE_CORR)

func time_at(sys_usec: int, rate: float) -> float:
	if not _initialized:
		return 0.0
	var dt_ms: float = maxf(0.0, float(sys_usec - _last_sys_usec) * 0.001)
	var predicted: float = _est_ms + dt_ms * rate * (1.0 + _rate_corr)
	if predicted < _last_output_ms:
		predicted = _last_output_ms
	_last_output_ms = predicted
	return predicted
Passi d'implementazione in Godot 4.8
Creare src/core/clock_smoother.gd con HuberPllClockSmoother e collegarlo in src/runtime/song_clock.gd.
Rimuovere player.play(t + latenza) introducendo uno stato LEAD_IN su Time.get_ticks_usec() finché t_song < 0.0; al raggiungimento di t_song >= -output_latency_ms * rate, chiamare player.play(0.0) e iniziare l'invio dei campioni audio al PLL dopo 2 frame di assestamento.
Configurare AudioEffectPitchShift sul bus Music con fft_size = AudioEffectPitchShift.FFT_SIZE_1024 e oversampling = 4 (latenza stimata 16,0 ms a 48 kHz2), chiamando AudioServer.set_bus_effect_enabled(music_bus, pitch_idx, false) quando is_equal_approx(rate, 1.0) o con pitch non bloccato.
Applicare in SongClock le due formule di tempo disaccoppiate:
In project.godot impostare input_devices/buffering/agile_event_flushing = true16; in src/runtime/touch_input_router.gd impostare Input.use_accumulated_input = false all'ingresso in gameplay e ripristinarlo a true nei menu36.
Aggiungere un pannello diagnostico ClockDiagnostics (ring buffer di 30 secondi esportabile in CSV con sys_usec, playback_pos, time_since_last_mix, output_latency, pll_est_ms, rate_corr, err_ms) per misurare il drift su dispositivi reali.
Test e metriche
Test sintetico headless (test_clock_smoother.gd): alimentare HuberPllClockSmoother per 3.600 tick (60 e 120 Hz) con rumore σ = 10 ms, spike ±25 ms (probabilità 10%) e drift quarzo +500 ppm; verificare |mean_bias| < 0,5 ms, p99_err < 4,0 ms, monotonicità stretta in uscita e aggancio del drift entro 5 s.
Test a impulso MP3 e PitchShift: generare un impulso singolo a esattamente t = 1,000 s in WAV, codificarlo in MP3 (LAME CBR e VBR con tag Xing), decodificarlo in Godot 4.8 tramite AudioStreamMP3.load_from_file() su AudioEffectCapture e misurare il campione di picco rispetto all'atteso (rilevando esattamente se Godot 4.8 salta o emette i 1.152 campioni Xing e i 1.105 campioni LAME8). Ripetere il test con AudioEffectPitchShift attivo per confermare al millisecondo la latenza FFT effettiva del bus.
Test loopback hardware Android/PC: registrare con un microfono esterno click a 120 BPM e tocco fisico sullo schermo nella Fase 3 del wizard verificando uno scarto mediano entro ±5 ms.
Rischi
Cambio dispositivo audio durante la partita (es. disconnessione Bluetooth): provoca uno sbalzo improvviso di 150–200 ms. Monitorare AudioServer.get_output_latency() (e AudioServer.output_device su PC) ogni 0,5 s; se varia oltre 10 ms, mettere in pausa automatica o segnalare il cambio profilo.
Overhead di agile_event_flushing: se si alza physics/common/physics_ticks_per_second a 120 Hz su schermi 60 Hz per svuotare più spesso la coda touch Android17, assicurarsi che nessun nodo UI o gameplay usi _physics_process42.
3. Importazione skin .osk: fedeltà visiva e pipeline efficiente
Stato dell'arte
Le skin legacy in formato skin.ini v2.7 / latest definiscono tutta la geometria in uno spazio logico verticale di 480 px (originariamente 640×480; scalato nel viewport di Ritmo4K a 720 px tramite il fattore esatto 720 / 480 = 1,5×), dove gli sprite @2x possiedono scala intrinseca 0,5× rispetto alle unità logiche. Per quanto riguarda Godot 4.8, il limite massimo hardware/motore per una ImageTexture è 16384×16384 px19, mentre molte GPU mobile di fascia media si fermano a 4096 o 8192 px. Sul fronte concorrenza, tutte le operazioni su Image (load_from_file, get_used_rect, blit_rect, generate_mipmaps, compress) possono girare in parallelo su WorkerThreadPool61, ma l'upload GPU tramite ImageTexture.create_from_image() da thread secondari è soggetto a forti penalizzazioni prestazionali (10×–30× più lento secondo i benchmark riportati in godot#86796, oltre ai caveat sulla thread-safety di RenderingServer discussi nella community18; sebbene alcune fonti la indichino come sicura64, eseguirla sul thread principale in modo time-sliced è sia più sicuro sia nettamente più veloce).
Nota sulla completezza delle fonti ppy/osu: i dettagli delle skin osu!taiko (dimensioni @2x, tinting moltiplicativo forzato della base vs overlay non tintato, specchiatura del tamburo, fallback campioni taiko-, differenze di allineamento tra versioni skin.ini) sono documentati direttamente nelle guide e nelle issue ppy/osu consultate65. Per LegacyManiaSkinConfiguration.cs e LegacyHoldNoteBodyPiece.cs erano invece accessibili solo estratti parziali69: i valori predefiniti v2.7 riportati in tabella (come ColumnStart: 136, HitPosition: 402, LightPosition: 413, ScorePosition: 325, ComboPosition: 111) riflettono la specifica storica v2.7 consolidata e vanno ricontrollati dall'agente contro i sorgenti di ppy/osu prima di congelare gli screenshot golden di regressione.
Diagnosi applicata al codice di Ritmo4K
L'attuale SkinLoader decodifica ogni PNG in modo sincrono sul thread principale con Image.load_from_file e crea decine di ImageTexture separate non compresse, prive di atlas, mipmap e cache su disco. Questo causa blocchi di 1–4 secondi all'avvio o cambio skin su Android, quadruplica la VRAM occupata rispetto ai formati compressi37, spezza il batching 2D a ogni sprite71 e produce aliasing in movimento sugli sprite @2x. Inoltre il caricamento del solo fotogramma -0 lascia statici lighting, hit burst e note animate, mentre l'assenza di regole esatte per WidthForNoteHeightScale, NoteBodyStyle, KeysUnderNotes, UpsideDown, LightPosition e per il rendering bistrato di Tamburo fa apparire le skin importate visivamente difformi dall'originale3. Infine, lo scaler "Percy" interviene sul thread principale dopo aver già allocato in RAM l'intero PNG fino a 40.000 px37.
Proposta: specifica di rendering skin (4K e Tamburo)
Regole comuni ([General], [Colours], animazioni e fallback)
La chiave Version in [General] accetta valori da 1.0 a 2.7 e latest (equivalente a 2.7), governando i default di HitPosition e l'allineamento di taiko-bar-left / taiko-drum-*66. La ricerca dei file nell'archivio estratto è case-insensitive: per gli elementi animabili (lightingN, lightingL, mania-hit*, NoteImage*) si cerca prima la sequenza nome-0@2x.png, nome-1@2x.png, … (o nome-0.png, … se -0@2x manca), fermandosi al primo indice assente; in mancanza di -0, si ripiega su nome@2x.png e poi nome.png. La catena di fallback procede dalla chiave esplicita in skin.ini al nome convenzionale legacy (es. mania-note1, mania-note2) fino al rendering procedurale nativo di Ritmo4K (senza mai includere asset esterni nel pacchetto).
Il framerate delle animazioni usa AnimationFramerate di [General] per hit burst e note (se -1 o assente, distribuisce i fotogrammi su 1000 ms o 60 FPS per le note) e LightFramePerSecond di [Mania] per LightingN/LightingL (default 60 FPS). I burst di giudizio vengono riprodotti una sola volta con fade-out finale, mentre LightingL cicla in loop finché la nota lunga è premuta. La sezione [Colours] fornisce i colori globali (es. combinazioni e menu), mentre [Mania] definisce i colori specifici del playfield 4K (Colour1..4 per lo sfondo delle colonne, ColourColumnLine per i divisori, ColourLight1..4 per StageLight, ColourJudgementLine per la linea di giudizio e ColourHold per il tinting/bagliore associato alle note lunghe tenute premute).
Specifica osu!mania 4K ([Mania] con Keys: 4)
Tutte le coordinate sono in spazio logico 0..480 (moltiplicate per 1,5 verso il viewport 720p):
Parametro skin.ini
Default 4K (v2.7)
Semantica, scala e ancoraggio
ColumnStart
136
Ascissa X sinistra della colonna 0 in coordinate 480p (opzione utente "Centra playfield" che preserva le larghezze relative)
ColumnWidth
30,30,30,30
Larghezza logica (480p) delle 4 colonne (w_i)
ColumnSpacing
0,0,0
Spazio trasparente (480p) tra colonna i e colonna i+1 (K-1 valori)
ColumnLineWidth
2,2,2,2,2
Spessore in px (480p) delle K+1 linee verticali colorate con ColourColumnLine
HitPosition
402 (clamp 240..480)
Quota Y (480p) della linea di giudizio; in UpsideDown: 1 diventa 480 - HitPosition
LightPosition
413
Quota Y (480p) di ancoraggio dell'effetto StageLight
ScorePosition / ComboPosition
325 / 111
Quote Y (480p) del centro del giudizio (Hit0..Hit300g) e del contatore combo
WidthForNoteHeightScale
0 (usa w_i)
Se > 0, l'altezza delle note è calcolata usando target_w = WidthForNoteHeightScale invece di ColumnWidth[i], preservando la larghezza = ColumnWidth[i]
KeysUnderNotes
0 (false)
0: i tasti (KeyImage) coprono le note nella fascia bassa; 1: le note passano sopra i tasti
UpsideDown
0 (false)
0 = downscroll; 1 = upscroll (ribaltamento verticale di tasti e teste/code LN se FlipWhenUpsideDown è attivo, default 1)
JudgementLine
1
Se 1 e manca StageHint, disegna una linea orizzontale di 1 px in ColourJudgementLine a HitPosition
NoteBodyStyle
1 (v2.7) / 0 (legacy)
0 = Stretch verticale di NoteImage#L; 1 = Cascade from top (ripetizione piastrellata ancorata in alto); 2 = Cascade from bottom (ancorata in basso)

L'ordine di disegno (Z-order) e gli ancoraggi 4K procedono rigorosamente dal fondo al primo piano secondo questa tabella:
Livello Z
Elemento
Ancora / Origine (Downscroll)
Regola di scala e colore
1
Sfondo colonne e divisori
TopLeft per colonna
Riempimento Colour1..4 (RGBA) e linee ColumnLineWidth[0..4] in ColourColumnLine
2
StageLeft / StageRight / StageBottom
TopRight su bordo sx / TopLeft su bordo dx / BottomCentre
StageLeft/Right stirati sull'intera altezza 480p
3
StageLight (mania-stage-light)
BottomCentre a LightPosition (TopCentre in upscroll)
Larghezza = ColumnWidth[i], tinta ColourLight1..4, blend additivo
4
StageHint (mania-stage-hint)
Centre a HitPosition
Larghezza = larghezza totale dello stage
5
Tasti (KeyImage0..3 / D) se KeysUnderNotes == 1
BottomCentre su y = 480 (TopCentre su y = 0 in upscroll)
Larghezza forzata a ColumnWidth[i], altezza proporzionale
6
Corpo LN (NoteImage0L..3L) e Coda LN (NoteImage0T..3T)
Corpo dal bordo superiore testa al tempo rilascio; coda al tempo rilascio
Tiling secondo NoteBodyStyle (0/1/2); per skin "Percy", la lunghezza logica del corpo viene ridotta della fascia trasparente misurata; eventuale accento ColourHold
7
Note singole (NoteImage0..3) e Teste LN (NoteImage0H..3H)
BottomCentre sulla Y del tempo nota (TopCentre in upscroll)
Larghezza = ColumnWidth[i]; altezza = tex_h × (scale_w / tex_w) con scale_w = WidthForNoteHeightScale > 0 ? WidthForNoteHeightScale : ColumnWidth[i]
8
Tasti (KeyImage) se KeysUnderNotes == 0
Come livello 5
Disegnati sopra le note in transito
9
LightingN / LightingL
Centre su (centro_colonna_i, HitPosition)
Blend additivo, animazione a LightFramePerSecond
10
Giudizi (Hit0..Hit300g) e Combo
Centre su ScorePosition e ComboPosition
Centrati orizzontalmente sullo stage; animazione one-shot
Specifica osu!taiko (Modalità Tamburo)
Nella modalità Tamburo, taiko-bar-right.png costituisce la corsia di scorrimento stirata orizzontalmente fino al bordo destro e viene sovrapposta da taiko-bar-right-glow.png durante il Kiai Time, mentre le stanghette di misura utilizzano taiko-barline.png66. A sinistra, taiko-bar-left.png fornisce lo sfondo fisso del tamburo su cui si accendono taiko-drum-inner.png (Don) e taiko-drum-outer.png (Kat), entrambi disegnati come metà sinistra con taglio sul bordo destro e specchiati orizzontalmente per il lato destro, con offset di allineamento governato da skin.ini Version66.
Le note taikohitcircle.png e taikobigcircle.png (riferimento 236×236 px @2x) ricevono un tinting moltiplicativo forzato (rosso Don, blu Kat66), mentre i rispettivi overlay (taikohitcircleoverlay.png e taikobigcircleoverlay.png) vengono sovrapposti senza alcun tinting. I rulli combinano taikohitcircle in testa, taiko-roll-middle.png (2×256 px @2x, stirato in larghezza) come corpo e taiko-roll-end.png (128×256 px @2x, metà destra con taglio a sinistra) in coda, entrambi tintati dal giallo al rosso, con eventuali tick da sliderscorepoint.png. Nella risoluzione dei campioni audio di una skin .osk in modalità Tamburo, bisogna sempre cercare prima i file con prefisso taiko- e ripiegare sui nomi generici solo se l'intero set taiko- è assente65, evitando inoltre di mescolare elementi standard e taiko quando taiko-glow o altri sprite risultano parziali73.
Proposta: pipeline di importazione efficiente in Godot 4.8
Per azzerare i freeze e contenere l'impronta di memoria su dispositivi Android di fascia media, la nuova pipeline compila ogni .osk in background in pagine atlas compresse e cachate su disco.

La compilazione si articola in cinque stadi: (1) estrazione e indicizzazione asincrona via ZIPReader su WorkerThreadPool verso user://skins/<skin_id>/; (2) decodifica PNG parallela e normalizzazione Percy su WorkerThreadPool.add_group_task()62, dove ogni sprite con altezza > 2048 (o qualsiasi NoteImage#L/#T) viene ispezionato con Image.get_used_rect(), ritagliato alla sola fascia opaca img.get_region(used) (ridimensionata a max_h = 2048 con Image.INTERPOLATE_LANCZOS solo se la regione opaca stessa eccede 2048 px) e corredato nel manifest dei parametri opaque_ratio e top_pad_px per replicare il taglio Percy3; (3) bin-packing MaxRects separato per modalità (pagine 2048×2048 px con padding estruso di 2 px sui bordi per prevenire bleeding bilineare/mipmap, tenendo separate le pagine 4K e Tamburo per il caricamento pigro); (4) mipmap, compressione e cache su disco (user://skin_cache/<skin_id>_v1/), generando mipmap contro lo shimmering delle note @2x in movimento e comprimendo in background con Image.COMPRESS_ASTC (ASTC_FORMAT_4x4) su Android Mobile o Image.COMPRESS_ETC2 su Compatibility (con opzione utente "Alta fedeltà non compressa" per dispositivi con ampia RAM, in linea con il caveat ufficiale Godot sugli artefatti VRAM in 2D74), salvando PortableCompressedTexture2D o risorse .res compresse con ResourceSaver.FLAG_COMPRESS77; (5) upload GPU sul thread principale (1–2 immagini atlas caricate in < 5 ms, aggirando il collo di bottiglia multi-thread di godot#86796) con cache LRU di massimo 1–2 skin in VRAM (< 48 MB tetto massimo). Si noti che il nuovo mipmap texture streaming sperimentale introdotto in Godot 4.878 si applica alle texture importate nell'editor (ResourceImporterStreamedTexture81), non agli archivi .osk estratti a runtime in user://.
Passi d'implementazione in Godot 4.8
Creare src/core/skin_spec.gd e src/core/atlas_packer.gd (logica pura headless): parser skin.ini v2.7 completo (tutte le chiavi 4K/Tamburo e [Colours]), calcolo delle trasformazioni 480p→720p e packer MaxRects 2048×2048 con estrusione bordi di 2 px.
Rifattorizzare src/runtime/skin_loader.gd introducendo import_osk_async(osk_path: String) su WorkerThreadPool.add_group_task(), salvataggio cache binaria in user://skin_cache/<hash>/ (invalidata su cambio schema o timestamp/hash cartella) e indicizzazione di tutti i fotogrammi -0..-n.
Aggiornare ManiaPlayfield e TaikoPlayfield per disegnare dall'atlas con draw_texture_rect_region(atlas_tex, dst_rect, src_rect, modulate) senza allocare oggetti AtlasTexture a runtime, implementando NoteBodyStyle 0/1/2, KeysUnderNotes, UpsideDown, WidthForNoteHeightScale, animazioni multi-frame e il rendering Taiko bistrato69.
Test e metriche (Piano di test di fedeltà)
Suite di 6 skin sintetiche procedurali (zero asset esterni): (a) barra 4K v2.7 con @2x misti a SD; (b) cerchi 4K con WidthForNoteHeightScale; (c) UpsideDown: 1 + KeysUnderNotes: 1 + NoteBodyStyle: 1 e 2; (d) stress test Percy 128×40000 px (39.500 px trasparenti + 500 px opachi) verificando assenza di OOM e altezza texture ≤ 2048 px; (e) animazioni lightingN-0..7@2x e mania-hit300g-0..11; (f) skin Taiko completa (overlay non tintato, specchiatura tamburo, rullo giallo→rosso).
Confronto visivo automatico: renderizzare un fotogramma deterministico (t = 2500 ms in autoplay) in un SubViewport 1280×720 e confrontarlo con i golden tramite Image.compute_image_metrics(ref_img, false)75 (target PSNR ≥ 40 dB).
Metriche target: prima importazione asincrona di 80 PNG @2x < 1,2 s su Android medio (zero frame > 16 ms); riapertura da cache < 120 ms; VRAM per skin < 24 MB.
Rischi
Lentezza dell'encoder ASTC/ETC2 su CPU mobile economiche: comprimere atlas 2048×2048 sul telefono può richiedere 2–5 s alla prima importazione. Eseguire sempre la compressione su WorkerThreadPool con barra di progresso, oppure salvare immediatamente in PortableCompressedTexture2D lossless e ottimizzare in ASTC/ETC2 in background.
Lieve sfocatura ASTC/ETC2 su linee da 1 px: disegnare JudgementLine e separatori sottili tramite draw_rect procedurale e non scendere sotto ASTC 4×4 (8 bpp)4.
4. Piano di ottimizzazione della grafica
Stato dell'arte
Il rendering 2D in Godot 4 è cambiato radicalmente rispetto alle versioni 3.x e 4.0–4.4. Mentre la documentazione di Godot 3.5 descriveva il vecchio batcher GLES e quella di Godot 4.4 segnalava ancora l'assenza del batching 2D su Vulkan41, Godot 4.5 ha risolto l'esplosione di draw call delle ombre dei testi (GH-103464)82 e Godot 4.6 ha riscritto il Canvas 2D utilizzando vertex buffer (GH-112481), abilitando l'accorpamento automatico di primitive e rettangoli testurizzati contigui con lo stesso materiale/texture20. Resta invece una limitazione documentata in Godot 4.6/4.7 (GH-117312): chiamate ripetute a draw_mesh() in _draw() non vengono accorpate (1 draw call ciascuna), mentre draw_multimesh() collassa tutte le istanze in una singola draw call44.
Per la scelta del backend su Android, la documentazione ufficiale Godot sottolinea che il renderer Compatibility (OpenGL ES 3) garantisce la massima compatibilità hardware e spesso ottime prestazioni per giochi 2D privi di feature 3D avanzate84. Il renderer Mobile (Vulkan) offre tuttavia il Render Graph (introdotta in 4.4 con ~10% di frame time in meno e 60–80% meno barriere secondo la presentazione di Clay John a Vulkanised 202485), lo shader baker (Godot 4.5+)37, la compressione ASTC ad alta qualità74 e il VSync a doppio buffer58, pur avendo mostrato sporadici cali su alcune GPU Mali entry-level (GH-104194)21. Sul fronte refresh rate, godot#104179 documenta che Android 15 limita di default tutti i giochi a 60 FPS anche su schermi a 120 Hz se non viene negoziato il refresh rate tramite Frame Rate API / Swappy; inoltre su Android non è possibile disattivare il VSync e limitare Engine.max_fps = 60 su un pannello a 120 Hz introduce stutter percepibile22.
Diagnosi applicata al codice di Ritmo4K
L'approccio attuale di disegnare ManiaPlayfield e TaikoPlayfield in _draw() senza creare un nodo per nota è già ottimale. Le criticità effettive sono quattro: (1) l'uso di ImageTexture individuali alternate durante il ciclo note spezza continuamente il batching 2D di Godot 4.6+; (2) la mancanza di gestione esplicita del refresh rate nativo blocca il gioco a 60 Hz su molti dispositivi Android 15; (3) le primitive vettoriali pure (cerchi/anelli Tamburo e rettangoli flat) generano estetica piatta e triangoli CPU ripetuti a ogni frame; (4) strati semitrasparenti sovrapposti rischiano di aumentare inutilmente l'overdraw sulle GPU tile-based.
Proposta
In modalità skin .osk, conviene mantenere _draw() con queue_redraw() ordinando rigorosamente le chiamate in passate contigue per stato grafico sull'atlas unico (sfondo/linee → stage → code/corpi LN → note/teste → tasti) e spostando lighting e hit burst in un nodo figlio EffectsLayer con CanvasItemMaterial (BLEND_MODE_ADD), mantenendo l'intero playfield entro 6–10 draw call. In modalità procedurale (senza skin), sostituire i disegni vettoriali ripetitivi con un MultiMeshInstance2D (o draw_multimesh) aggiornato in blocco tramite RenderingServer.multimesh_set_buffer() da un PackedFloat32Array preallocato57 e abbinato a uno shader SDF canvas_item.
Per ottenere un'estetica procedurale "premium" priva di asset esterni, lo shader SDF legge tipo nota, colore, energia Kiai e stato hold da INSTANCE_CUSTOM, calcola rettangoli arrotondati (4K) o cerchi concentrici con bordo lucido (Tamburo) usando fwidth(d) per antialiasing sub-pixel, e genera un glow analitico direttamente sul quad leggermente espanso (+16 px) in passata additiva, evitando il pesante WorldEnvironment 2D Glow (che richiede HDR 2D e multipli render target). Il feedback di colpo si completa con un singolo GPUParticles2D attivato via emit_particle() (zero allocazioni CPU), un motion trail analitico proporzionale allo scroll speed dentro lo stesso quad SDF e un parametro globale RenderingServer.global_shader_parameter_set(&"beat_pulse", val) condiviso tra sfondo, corsie e recettori.
Sul fronte renderer e 120 Hz, conviene mantenere Mobile (Vulkan) come predefinito ma creare un preset benchmark parallelo in Compatibility (GLES3) da validare su GPU Mali di fascia bassa21. Su Android, lasciare application/run/max_fps = 0 (oppure allinearlo al valore di DisplayServer.screen_get_refresh_rate() se il fix Android 15 di Godot 4.8 usa max_fps per pilotare Swappy22, senza mai bloccarlo a 60 su schermi 120 Hz86) e verificare il manifest Gradle per l'opt-out dal cap 60 FPS di Android 15. Su PC, esporre DisplayServer.VSYNC_MAILBOX (Fast Sync), VSYNC_ENABLED e VSYNC_DISABLED con cap FPS selezionabile. Poiché rendering/scaling_3d/* non influisce sul 2D, per proteggere il fill-rate su schermi QHD+ basta mantenere il viewport 1280×720 (canvas_items), confinare eventuali sfondi shader complessi in un SubViewport 640×360 upscalato linearmente e contenere l'overdraw a ≤ 2×.
Passi d'implementazione in Godot 4.8
Aggiornare project.godot: display/window/vsync/vsync_mode = 1, application/run/max_fps = 0 (con override runtime PC via DisplayServer.window_set_vsync_mode() e Engine.max_fps), rendering/textures/vram_compression/import_etc2_astc = true80, e registrare gli shader_globals beat_pulse e kiai_amount.
Creare src/gameplay/shaders/procedural_note_sdf.gdshader e procedural_drum_sdf.gdshader con SDF, antialiasing fwidth e glow analitico su INSTANCE_CUSTOM.
Separare ManiaPlayfield e TaikoPlayfield in nodo base (atlas o MultiMeshInstance2D) + figlio EffectsLayer (BLEND_MODE_ADD + GPUParticles2D).
Implementare src/ui/perf_overlay.gd leggendo RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME, RENDERING_INFO_VIDEO_MEM_USED e il frame time p99 su finestra mobile di 300 frame.
Test e metriche
Profilazione: usare i pannelli View Information e View Frametime del viewport 2D introdotti in Godot 4.830, il Profiler/Visual Profiler dell'editor e Android GPU Inspector (AGI) su hardware reale in autoplay ad alta densità (≥ 18 note/s con LN e Kiai).
Metriche obiettivo su Android fascia media: a 120 Hz frame time medio ≤ 5,0 ms e p99 ≤ 7,5 ms (budget 8,33 ms); a 60 Hz medio ≤ 8,0 ms e p99 ≤ 12,0 ms (budget 16,67 ms); jitter inter-frame < 1,2 ms std; ≤ 15 draw call complessive per playfield + HUD.
Rischi
Shader compilation stutter al primo utilizzo: eseguire un warm-up esplicito (1 frame nascosto di tutti i materiali/shader di gameplay durante lo splash screen) e abilitare lo shader baker di Godot 4.5+.
Differenze di fwidth() su driver GLES3 datati: validare sempre gli shader SDF sia su Mobile/Vulkan sia su Compatibility/GLES3.
5. Revisione per l'ottimizzazione generale del gioco
Stato dell'arte
Nei giochi ritmici in GDScript 2.0 gli stutter improvvisi nascono quasi sempre da allocazioni sul frame, iterazioni O(N) su array non indicizzati, I/O sincrono su file JSON voluminosi e manipolazioni del SceneTree (nonostante Godot 4.8 abbia accelerato di 220× la rimozione massiva di nodi figli secondo i report di rilascio — da 3,13 s a 14 µs su 16.000 nodi78 — evitare la creazione di nodi in gameplay resta imprescindibile). Benchmark reali su Godot 4.6 confermano che strutturare gli stati ad alta frequenza in PackedFloat32Array paralleli (Structure of Arrays) e non abusare di _physics_process per logica non fisica garantisce stabilità a 120 FPS anche su hardware modesto5.
Diagnosi applicata al codice di Ritmo4K
Cinque aree rappresentano i punti caldi principali nella versione 0.2. Primo, salvare tutti gli eventi di colpo di ogni partita dentro un unico scores.json fa crescere il file a decine di megabyte dopo poche centinaia di partite, introducendo stalli di serializzazione su flash mobile a fine brano e rischi di corruzione. Secondo, scorrere l'intera lista note della mappa in _process()/_draw() invece di una finestra attiva spreca 1–3 ms/frame di CPU GDScript. Terzo, riformattare le stringhe di HUD (punteggio, combo, accuratezza) a ogni frame anche senza variazioni genera allocazioni inutili e ricalcolo del layout font. Quarto, l'avvio della libreria con centinaia di mappe può rallentare se la scansione legge interamente le sezioni [HitObjects] o ricalcola i profili di densità. Quinto, strutture non tipizzate (Array/Dictionary generici) o segnali emessi ad alta frequenza aggiungono overhead evitabile.
Proposta
Checklist hot-path in GDScript (zero allocazioni in gameplay)
Finestre attive O(1) ammortizzato su Structure of Arrays: ordinare le note al caricamento in PackedFloat64Array (tempi e posizioni ScrollMapper) e PackedByteArray (colonna/tipo/stato), mantenendo due cursori interi first_active_idx e last_visible_idx aggiornati monotonicamente (con ricerca binaria bsearch solo al seek in pratica A-B).
Guardie dirty-flag sull'HUD: aggiornare Label.text solo quando cambiano i valori interi (_last_score, _last_combo, _last_acc_bp).
Preallocazione e rimozione _physics_process: preallocare i PackedFloat32Array di disegno e i pool effetti prima dell'inizio brano; disabilitare _physics_process su playfield, HUD e SongClock5.
Tipizzazione statica rigorosa: sostituire qualsiasi Array/Dictionary non tipizzato negli hot-path con Array[T] o Packed*Array evitando segnali per-frame.
Scomposizione di scores.json e avvio rapido della libreria
Sostituire scores.json con uno storage atomico (scrittura su .tmp + DirAccess.rename_absolute) in due parti: un indice compatto user://scores_index.json (~180 byte per partita, < 1 MB anche con 5.000 punteggi) e un file binario compresso per singola partita user://replays/<score_id>.r4k aperto con FileAccess.open_compressed(..., FileAccess.COMPRESSION_ZSTD) contenente header e PackedInt16Array/PackedByteArray degli scarti (~3–5 KB per 2.000 note, caricato su richiesta solo aprendo lo scatter risultati), accompagnato da una migrazione automatica in background che conserva scores.json.bak. Per la libreria mappe (BeatmapLibrary), la scansione incrementale confronta (path, modified_time, size) ed esegue su WorkerThreadPool un parse_header_only() che salta [HitObjects] fino alla selezione effettiva, sfruttando per il filtro istantaneo la nuova API di fuzzy search introdotta in Godot 4.887 e cachando il vettore compatto (128 byte) di ChartDensityCalculator.
Confini di convenienza per GDExtension (C++) e C#
Ambito
Scelta consigliata
Motivazione
Ruleset, SongClock, ScrollMapper, AtlasPacker, UI, _draw()
GDScript statico
Con finestre attive SoA il costo resta < 0,5 ms/frame; C# introduce pause GC rischiose su mobile e complica la build Android, mentre C++ aggiunge manutenzione NDK senza guadagno visibile sul frame time.
Auto-rilevamento profilo audio Android (Bluetooth/cuffie/speaker) e Surface.setFrameRate()
Plugin Android Kotlin (< 150 righe)
Espone AudioDeviceCallback e il controllo refresh rate Android 15 senza complessità C++/GDExtension.
Driver audio Oboe/AAudio o timestamp nativi AInputEvent
GDExtension C++ — solo se strettamente necessario
Da valutare in un'iterazione futura solo se i test sul campo dopo HuberPllClockSmoother e wizard unificato evidenziassero ancora latenze OpenSL > 150 ms o jitter inaccettabili11.

In ordine di priorità: eseguire subito la scomposizione di scores.json, le finestre attive SoA, i dirty-flag HUD e il parsing header-only; programmare dopo il fuzzy search Godot 4.8 e il piccolo plugin Kotlin Android; evitare ora riscritture in C#/C++ o threading del rendering.
Passi d'implementazione in Godot 4.8
Creare src/runtime/score_storage.gd implementando scores_index.json + user://replays/<id>.r4k (ZSTD) con scrittura atomica e migrazione asincrona da scores.json.
Aggiungere finestre attive (get_visible_range(t_start_ms, t_end_ms) -> Vector2i) e on_seek(new_time_ms) in src/core/mania_ruleset.gd, src/core/taiko_ruleset.gd e src/gameplay/scroll_mapper.gd.
Applicare dirty-flag su src/gameplay/hud.gd e audit allocazioni su ManiaPlayfield / TaikoPlayfield.
Separare parse_header_only() da parse_full() in src/core/osu_parser.gd e integrarlo nella scansione incrementale di src/runtime/beatmap_library.gd.
Test e metriche
Benchmark storage (1.000 partite × 1.500 note): caricamento indice all'avvio < 30 ms; salvataggio fine partita < 5 ms.
Benchmark libreria (500 mappe .osu): avvio a caldo da cache < 150 ms; import incrementale di 5 nuove mappe < 80 ms in background senza stutter > 16 ms.
Audit runtime autoplay: Performance.OBJECT_ORPHAN_NODE_COUNT == 0 e tempo CPU _process + _draw < 1,5 ms su PC / < 3,5 ms su Android medio.
Rischi
Perdita dati durante la migrazione di scores.json: scrivere e validare integralmente i nuovi file prima di rinominare il vecchio file in scores.json.bak (mantenuto per almeno una release).
Desincronizzazione dei cursori di finestra attiva in pratica A-B: collegare obbligatoriamente on_seek() al segnale di seek di SongClock e coprirlo con unit test dedicati su salti avanti/indietro ripetuti.
Piano d'implementazione multi-agentico (struttura a Wave)
Il piano è organizzato in 4 ondate (Wave) con proprietà esclusiva dei file (file ownership) per ciascuno stream parallelo, in modo da consentire l'esecuzione concorrente su branch o worktree isolati senza conflitti di merge. I punti strutturalmente sensibili sono isolati a monte: project.godot viene modificato una sola volta dall'orchestratore in Wave 0, mentre ManiaPlayfield e TaikoPlayfield vengono rifattorizzati in un unico passaggio coerente in Wave 2 invece di subire tre interventi sovrapposti.
Wave e Stream (Ruolo)
Dipendenze
File in proprietà esclusiva
Obiettivo operativo
Criteri di accettazione misurabili
Wave 0 — Orchestratore (Spike, contratti e configurazione)
Nessuna (gate bloccante per Wave 1)
project.godot, tests/spike_mp3_fft.gd (nuovo), file di contratto/stub interfacce
Misurare empiricamente su Godot 4.8 il ritardo effettivo di AudioStreamMP3 (Xing + LAME) e la latenza reale di AudioEffectPitchShift (FFT_SIZE_1024); applicare in un unico commit tutte le impostazioni in project.godot (agile_event_flushing, import_etc2_astc, VSync/FPS, shader_globals); congelare le firme pubbliche di SongClock, OffsetConfig, SkinSpec/atlas e get_visible_range().
Valori reali di latenza MP3 e FFT misurati e fissati; project.godot bloccato per le Wave successive; interfacce/stub approvati; 167 test esistenti verdi.
Wave 1 — Stream A: Agente Audio & Clock (parallelo)
Wave 0
src/core/clock_smoother.gd (nuovo), src/runtime/song_clock.gd, src/runtime/touch_input_router.gd, src/runtime/audio_loader.gd, src/ui/settings*, tests/test_clock_smoother.gd (nuovo)
Sostituire ClockSmoother con HuberPllClockSmoother; introdurre lead-in negativo al posto di player.play(t + latenza); configurare AudioEffectPitchShift (FFT_SIZE_1024 con bypass a rate = 1,0); implementare OffsetConfig a 3 livelli; disabilitare Input.use_accumulated_input in gameplay; aggiungere ClockDiagnostics.
Bias simulato Android 120 Hz inferiore a 0,5 ms (p99 inferiore a 4,0 ms); monotonicità stretta; pitch shift disabilitato a rate = 1,0; offset mappa invariante a rate = 1,5; test_clock_smoother.gd verde.
Wave 1 — Stream B: Agente Calibrazione Core (parallelo)
Wave 0
src/core/calibration_stats.gd (nuovo), src/runtime/calibration_track_generator.gd (nuovo), tests/test_calibration_stats.gd (nuovo)
Implementare lo stimatore robusto MAD + Media troncata al 10% (24 battiti totali, 4 di riscaldamento, 20 utili, IC 95% t-Student, controllo affidabilità) e il generatore in memoria AudioStreamWAV mono 16-bit 48 kHz (60 s a 120 BPM) con rilascio esplicito della memoria.
20 campioni su +45 ms con 4 outlier a +200 ms stimati entro 45,0 +/- 1,0 ms (is_reliable == true); campioni uniformi su +/- 40 ms marcati is_reliable == false; traccia WAV priva di loop e artefatti.
Wave 1 — Stream C: Agente Pipeline Skin .osk (parallelo)
Wave 0
src/core/skin_spec.gd (nuovo), src/core/atlas_packer.gd (nuovo), src/runtime/skin_loader.gd, tests/test_skin_pipeline.gd (nuovo)
Implementare parser skin.ini v2.7 completo (4K e Tamburo, [Colours], animazioni -0..-n, fallback), normalizzazione Percy pre-upload (get_used_rect e limite 2048 px), bin-packing MaxRects 2048x2048 (padding 2 px) su WorkerThreadPool, mipmap/compressione ASTC 4x4 o ETC2 e cache binaria su disco con upload GPU sul thread principale.
Import asincrono di 80 PNG @2x sotto 1,2 s senza frame sopra 16 ms; load da cache sotto 120 ms; coda Percy 128x40.000 px importata senza OOM con altezza texture entro 2048 px; VRAM per skin sotto 24 MB.
Wave 1 — Stream D: Agente Storage, Libreria & Core SoA (parallelo)
Wave 0
src/runtime/score_storage.gd (nuovo), src/core/osu_parser.gd, src/runtime/beatmap_library.gd, src/core/mania_ruleset.gd, src/core/taiko_ruleset.gd, tests/test_storage_library.gd (nuovo)
Scomporre scores.json in scores_index.json + file .r4k compressi ZSTD con scrittura atomica e migrazione sicura (scores.json.bak); separare parse_header_only() e scansione incrementale con fuzzy search Godot 4.8 in BeatmapLibrary; introdurre finestre attive SoA (get_visible_range, on_seek) nei ruleset.
Cold start con 500 mappe e 1.000 punteggi sotto 200 ms; salvataggio fine partita sotto 5 ms; seek A-B verificato da unit test senza desincronizzazione dei cursori.
Wave 2 — Stream E: Agente Rendering Playfield & Shader (parallelo)
Merge completo Wave 1 (Stream A, C, D)
src/gameplay/mania_playfield.gd, src/gameplay/taiko_playfield.gd, src/gameplay/scroll_mapper.gd, src/gameplay/hud.gd, src/gameplay/shaders/* (nuovi)
Refactor unificato dei playfield integrando SongClock (tempo visivo), finestre attive SoA, rendering fedele da atlas (NoteBodyStyle 0/1/2, KeysUnderNotes, UpsideDown, WidthForNoteHeightScale, animazioni multi-frame, Taiko bistrato), passate ordinate + EffectsLayer additivo, modalità procedurale SDF su MultiMeshInstance2D + GPUParticles2D, warm-up shader e dirty-flag su hud.gd.
Playfield + HUD entro 15 draw call in autoplay; p99 frame time entro 7,5 ms a 120 Hz (entro 12,0 ms a 60 Hz) su Android medio; zero allocazioni per frame negli hot-path e zero shader stutter in partita.
Wave 2 — Stream F: Agente Wizard UI & Telemetria (parallelo)
Merge Wave 1 (Stream A, B) + contratti playfield di Wave 0
src/ui/calibration_wizard.gd, src/ui/perf_overlay.gd (nuovo)
Costruire la schermata a tutto schermo CalibrationScreen in 3 fasi (Ascolto cieco, Allineamento visivo senza input con opzione tap-a-vista, Verifica live con barra errori e profili dispositivo) collegata a SongClock, CalibrationStats e ai playfield reali; implementare PerfOverlay tramite RenderingServer.get_rendering_info().
Wizard eseguito al 100% su SongClock; test sintetico con latenza 75 ms stima 75,0 +/- 0,5 ms; profili Altoparlanti/Cuffie/Bluetooth indipendenti e persistenti; avviso affidabilità attivo sopra 18,0 ms MAD.
Wave 3 — Agente QA, Integrazione & Benchmark (chiusura)
Merge completo Wave 2 (Stream E, F)
tests/test_skin_fidelity.gd (nuovo), tests/test_e2e_calibration.gd (nuovo), report benchmark Mobile vs Compatibility
Eseguire la suite completa (167 test originali + nuovi test di Wave 1–2); validare le 6 skin sintetiche golden via SubViewport + Image.compute_image_metrics(); eseguire smoke test autoplay e verifica OBJECT_ORPHAN_NODE_COUNT == 0; profilare Android 60/120 Hz (Mobile vs Compatibility su Mali) ed eseguire test loopback microfonico.
100% test verdi; PSNR almeno 40 dB sulle 6 skin golden; deviazione standard su 5 run cablate del wizard entro 3,5 ms; scarto mediano loopback entro +/- 5 ms; CPU script gameplay sotto 3,5 ms su Android medio.
Regole di coordinamento e handoff tra agenti
Isolamento per branch/worktree: ogni stream all'interno della stessa Wave lavora su un worktree Git dedicato e non può modificare file al di fuori della propria colonna di file ownership. Eventuali modifiche trasversali richieste durante l'implementazione passano dall'orchestratore al termine della Wave.
Gate di sincronizzazione tra Wave: nessuna Wave successiva parte prima che l'orchestratore abbia eseguito il merge di tutti gli stream della Wave precedente e verificato il passaggio completo della suite headless (godot --headless) senza errori di tipizzazione statica.
Unico pass sui playfield: in Wave 2 lo Stream F (calibration_wizard.gd) si aggancia esclusivamente alle API pubbliche di ManiaPlayfield e TaikoPlayfield congelate in Wave 0, evitando sovrapposizioni con lo Stream E.
Estensione opzionale post-Wave 3: il piccolo plugin Android Kotlin (< 150 righe) per il rilevamento automatico dei dispositivi audio (AudioDeviceCallback) e l'eventuale negoziazione esplicita di Surface.setFrameRate() su Android 15 resta un task autonomo opzionale pianificabile dopo il superamento dei benchmark di Wave 3.
Tabella delle costanti e dei valori numerici proposti
Parametro / Costante
Valore proposto
Unità
Ambito
Fonte / Giustificazione
HuberPllClockSmoother.KP
0,03
adim.
SongClock
Simulazione Monte Carlo Android OpenSL 60/120 Hz (bias < 0,2 ms, p99 < 3,4 ms)37
HuberPllClockSmoother.KI
0,0003
s⁻¹
SongClock
Aggancio drift quarzo senza oscillazioni di fase37
HuberPllClockSmoother.HUBER_DELTA_MS
12,0
ms
SongClock
Clamping simmetrico degli spike di race condition ±21–42 ms37
HuberPllClockSmoother.HARD_RESYNC_MS
100,0
ms
SongClock
Riaggancio immediato su seek o pausa/ripresa prolungata37
HuberPllClockSmoother.MAX_RATE_CORR
0,002 (±2000 ppm)
adim.
SongClock
Assorbe derive di quarzo senza distorsioni udibili di velocità37
CalibrationStats battiti totali / scartati
24 / 4 (20 utili)
battiti
Wizard Fase 1
Ginocchio RMSE (3,56 ms a σ = 14 ms) in 12 s a 120 BPM37
CalibrationStats soglia outlier MAD
max(2,5 × 1,4826 × MAD, 15,0)
ms
Wizard Fase 1
Rigetto robusto outlier ±60–150 ms preservando gli inlier37
CalibrationStats trim media inlier
10% per coda
%
Wizard Fase 1
Supera mediana pura e trim 20% in RMSE su tutti i profili jitter37
CalibrationStats soglia ripetizione test
MAD_sigma > 18,0 o CI95 > 10,0 o inlier < 12
ms / conteggio
Wizard Fase 1
Soglia jitter sano ±4–10 ms, anomalo > ±18 ms9
AudioEffectPitchShift.fft_size
FFT_SIZE_1024 (oversampling = 4)
campioni
Bus Music
Latenza stimata 16,00 ms a 48 kHz (vs 32,00 ms con default 2048; da confermare via impulse test)2
Latenza MP3 LAME attesa (senza / con Xing)
25,06 / 51,18 (@44,1 kHz); 23,02 / 47,02 (@48 kHz)
ms
Diagnostica MP3
1.105 campioni (enc+MDCT) o 2.257 campioni (+frame Xing 1.152)37
Quantizzazione input media (60 / 90 / 120 Hz)
8,33 / 5,56 / 4,17
ms
Input
Modello uniforme [0, T_frame] in assenza di timestamp OS4
Latenza display Android SurfaceFlinger (60 / 120 Hz)
41,7–58,3 / 20,8–29,2
ms
Display
Stima 2,5–3,5 frame inclusa coda compositor + metà scanout37
Dimensione pagina Atlas Skin
2048 × 2048 (padding 2 px)
px
SkinLoader
Compatibilità universale GPU mobile (limite Godot 16.384 px)
Altezza massima texture Percy dopo trim
2048
px
SkinLoader
Evita OOM da PNG 128×40.000 (19,53 MB grezzi)37
Formato compressione VRAM mobile
ASTC 4×4 (Mobile) / ETC2 RGBA8 (Compat)
8 bpp
SkinLoader
Riduce VRAM da 42,66 MB a 10,66 MB (-75%) su 2 atlas con mipmap4
Spazio coordinate logiche skin.ini
480 px altezza (S_vp = 1,5× su 720p)
px
SkinSpec
Standard osu! legacy v2.7; @2x scala 0,5×
Dimensioni riferimento Taiko @2x
Note 236×236, Roll mid 2×256, Roll end 128×256
px
TaikoPlayfield
Specifica skinning osu!taiko v2.7
Budget prestazioni gameplay Android
≤ 7,5 ms p99 (120 Hz) · ≤ 15 draw call
ms / count
Rendering 2D
Margine di sicurezza sul frame budget 8,33 ms37
Bibliografia
Godot Engine 4.8-stable — Release & Archive (10 dicembre 2026): https://godotengine.org/download/archive/, https://godotengine.org/releases/4.8/ e https://app2top.com/news/the-release-of-godot-4-8-has-taken-place-299977.html1
Godot 4 Documentation — Sync the gameplay with audio and music: https://docs.godotengine.org/en/latest/tutorials/audio/sync_with_audio.html40
Godot 4 Documentation — AudioEffectPitchShift: https://docs.godotengine.org/en/stable/classes/class_audioeffectpitchshift.html
Godot 4 Documentation — Input, use_accumulated_input e agile_event_flushing: https://docs.godotengine.org/en/stable/classes/class_input.html e https://docs.godotengine.org/it/stable/classes/class_projectsettings.html15
Godot 4 Documentation — Image, ImageTexture e Importing images (ETC2/ASTC): https://docs.godotengine.org/en/4.4/classes/class_imagetexture.html, https://docs.godotengine.org/en/stable/classes/class_image.html e https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html19
Godot 4 Documentation — Renderers (Forward+, Mobile, Compatibility) & MultiMesh: https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html e https://docs.godotengine.org/en/4.4/tutorials/performance/using_multimesh.html83
Godot 4 Documentation — Texture Streaming (4.8) e Thread-safe APIs: https://docs.godotengine.org/en/4.8/tutorials/rendering/texture_streaming.html e https://docs.godotengine.org/en/4.4/tutorials/performance/thread_safe_apis.html61
Godot GitHub Issues, Proposals & Vulkanised Talk:
Oboe/AAudio Android Proposal (#2358): https://github.com/godotengine/godot-proposals/issues/235812
Android Audio Latency (#85442 & Forum 2026): https://github.com/godotengine/godot/issues/85442 e https://forum.godotengine.org/t/audio-latency-on-android-devices/13470411
get_playback_position() granularity (Godot 3.2.3, architettura di mixing valida anche in 4.x, #44871): https://github.com/godotengine/godot/issues/4487136
InputEvent OS timestamps (godot-proposals#552): https://github.com/godotengine/godot-proposals/issues/55255
ImageTexture.create_from_image slow on threads (#86796): https://github.com/godotengine/godot/issues/86796
FPS locked to 60 on Android 15 120 Hz (#104179): https://github.com/godotengine/godot/issues/104179
2D Canvas Vertex Buffer Optimization 4.6 (#104194 / PR #112481) & draw_mesh batching (#117312): https://github.com/godotengine/godot/issues/104194 e https://github.com/godotengine/godot/issues/11731221
Vulkanised 2024 — Godot Render Graph (Clay John): https://vulkan.org/user/pages/09.events/vulkanised-2024/vulkanised-2024-clay-john-godot.pdf8
minimp3 & Ritardo Encoder MP3 LAME/Xing:
lieff/minimp3 Repository & Issue #63: https://github.com/lieff/minimp3 e https://github.com/lieff/minimp3/issues/6351
Analisi campione-per-campione Xing + LAME encoder delay (2257 campioni): https://github.com/FastLED/FastLED/issues/4129
osu! / ppy/osu, Skinning & Calibrazione Giochi Ritmici:
ppy/osu Platform Audio Offset (#24625) e InterpolatingFramedClock drift (#31843): https://github.com/ppy/osu/issues/24625 e https://github.com/ppy/osu/issues/3184325
ppy/osu Taiko Legacy Skin Transformer (#19436, #8609) e Guida Skinning Taiko: https://github.com/ppy/osu/issues/19436, https://github.com/ppy/osu/issues/8609 e https://skinship.xyz/tutorial/taiko65
Rhythm Quest Devlog #10 — Latency Calibration (Audio vs Visual vs Input): https://ddrkirbyisq.medium.com/rhythm-quest-devlog-10-latency-calibration-fb6f1a56395c
Etterna SyncMachine, beatmania IIDX Visual Offset e Arcaea Device Offsets: https://community.etternaonline.com/t/dashdashs-offset-routine/367, https://iidx.org/beginner/option2, https://arcaea.fandom.com/wiki/Device_Offsets e https://keymap.io/rhythm-game-offset-test/9
Bibliografia
Godot download archive - Godot Engine, https://godotengine.org/download/archive/
Godot Engine: version 4.8 released - PlayingTux, https://playingtux.com/en/articles/2026/12/godot-48-released/
whasda.md
unknown_url
Which game has the best system for calibrating audio latency?, https://www.reddit.com/r/rhythmgames/comments/1lnsm7z/which_game_has_the_best_system_for_calibrating/
AudioEffectPitchShift — Godot Engine (stable) documentation in, https://docs.godotengine.org/en/stable/classes/class_audioeffectpitchshift.html
Help us calculate AudioPitchShifter latency - Engine Features, https://devforum.roblox.com/t/help-us-calculate-audiopitchshifter-latency/4253705
fix(mp3): decoder emits the Xing/LAME header frame and encoder, https://github.com/FastLED/FastLED/issues/4129
Rhythm Game Offset Test — Live FAST/LATE Calibrator, https://keymap.io/rhythm-game-offset-test/
How do I get the offset to set? When I try it says "deviation too high, https://www.reddit.com/r/Etterna/comments/1e2entw/how_do_i_get_the_offset_to_set_when_i_try_it_says/
Audio latency on android devices - Help - Godot Forum, https://forum.godotengine.org/t/audio-latency-on-android-devices/134704
Replace the current audio driver with Oboe on Android #2358 - GitHub, https://github.com/godotengine/godot-proposals/issues/2358
Audio output is floor-truncated to 16 bits without dither, including on, https://github.com/godotengine/godot/issues/124104
Audio and input drivers – Godot wiki | Factory, https://factory.com/open-source-wikis/godot?page=drivers%2Faudio-and-input.md
Input — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_input.html
ProjectSettings — Godot Engine (4.x) documentazione in italiano, https://docs.godotengine.org/it/stable/classes/class_projectsettings.html
Processing diagram (game loop) · Issue #9305 - godot-docs - GitHub, https://github.com/godotengine/godot-docs/issues/9305
Threaded function is unusual slow under some conditions #86796, https://github.com/godotengine/godot/issues/86796
ImageTexture — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_imagetexture.html
Godot 4.6 Rendering Deep Dive: SSR Rewrite, Lightmapper, https://www.strayspark.studio/blog/godot-46-rendering-deep-dive-ssr-lightmapper-performance
Performance regression in 4.4 on Android after introducing batching, https://github.com/godotengine/godot/issues/104194
FPS is locked to 60 on Android 15, even with a 120 Hz display, https://github.com/godotengine/godot/issues/104179
Rhythm Quest Devlog 10 — Latency Calibration - Medium, https://ddrkirbyisq.medium.com/rhythm-quest-devlog-10-latency-calibration-fb6f1a56395c
osu/osu.Game/OsuGame.cs at master · ppy/osu · GitHub, https://github.com/ppy/osu/blob/master/osu.Game/OsuGame.cs
Timing: Reassess "platform specific" audio offset #24625 - GitHub, https://github.com/ppy/osu/issues/24625
DashDash's Offset Routine - Tutorials - EtternaOnline Community, https://community.etternaonline.com/t/dashdashs-offset-routine/367
[Etterna] Let's get started with Etterna｜ - note, https://note.com/536967/n/na351b38f99c4?hl=en
AudioStreamWAV — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/classes/class_audiostreamwav.html
How do I reset my offset settings? :: Quaver General Discussions, https://steamcommunity.com/app/980610/discussions/0/4328601356343523186/
Godot 4.8 – Putting all the pieces together, https://godotengine.org/releases/4.8/
How to more accurately calibrate your input offset - Steam Community, https://steamcommunity.com/sharedfiles/filedetails/?id=2716696968
Device Offsets - Arcaea Wiki - Fandom, https://arcaea.fandom.com/wiki/Device_Offsets
How to offset? : r/arcaea - Reddit, https://www.reddit.com/r/arcaea/comments/18wjajs/how_to_offset/
Advanced Options Menu | beatmania IIDX guide [iidx.org], https://iidx.org/beginner/option2
Audio offset :: DJMAX RESPECT V General Discussions, https://steamcommunity.com/app/960170/discussions/0/2569816251291785690/
AudioStreamPlayer.get_playback_position() updating very slowly, https://github.com/godotengine/godot/issues/44871
Godot 4.7: Stable Release Date, HDR & Key Features - Ziva, https://ziva.sh/blogs/godot-4-7
How to use offset? : r/osugame - Reddit, https://www.reddit.com/r/osugame/comments/1fr83iu/how_to_use_offset/
I need help as a newbie - Game Support - EtternaOnline Community, https://community.etternaonline.com/t/i-need-help-as-a-newbie/2962
Sync the gameplay with audio and music - Godot Docs, https://docs.godotengine.org/en/latest/tutorials/audio/sync_with_audio.html
Optimization using batching - Godot Docs, https://docs.godotengine.org/ru/3.5/tutorials/performance/batching.html
four Godot 4 patterns that improved performance on my survivors-like., https://www.reddit.com/r/godot/comments/1ssmrmj/from_12fps_to_a_120fps_floor_four_godot_4/
Audio offset drift on some hardware configurations #31843 - GitHub, https://github.com/ppy/osu/issues/31843
CanvasItem.draw_mesh breaks 2d batching #117312 - godot - GitHub, https://github.com/godotengine/godot/issues/117312
Significant audio delay on some Android devices - Godot Forum, https://forum.godotengine.org/t/significant-audio-delay-on-some-android-devices/92
Significant audio delay on games exported to mobile #85442 - GitHub, https://github.com/godotengine/godot/issues/85442
[Guide] Low Latency Audio (<10ms) on Windows (Stock is ~50ms), https://www.reddit.com/r/osugame/comments/1vu3ajm/guide_low_latency_audio_10ms_on_windows_stock_is/
[PSA] Figured out how to completely eliminate sound delay ... - Reddit, https://www.reddit.com/r/osugame/comments/4eagd4/psa_figured_out_how_to_completely_eliminate_sound/
The REAL 0ms latency settings in osu! (what they don't tell you), https://www.reddit.com/r/osugame/comments/6wurk1/the_real_0ms_latency_settings_in_osu_what_they/
AudioStreamMP3 — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_audiostreammp3.html
GitHub - lieff/minimp3: Minimalistic MP3 decoder single header library, https://github.com/lieff/minimp3
Why osu! hitsounds feel late or wrong: partial sample sets, MP3, https://dev.to/zentaolabs/why-osu-hitsounds-feel-late-or-wrong-partial-sample-sets-mp3-padding-and-0-byte-files-2j68
How to remove extra delay samples? · Issue #63 · lieff/minimp3, https://github.com/lieff/minimp3/issues/63
Audio desync between osu! and Audio Files · Issue #686 - GitHub, https://github.com/ppy/osu-stable-issues/issues/686
Add OS time to InputEvent (input timestamp) · Issue #552 - GitHub, https://github.com/godotengine/godot-proposals/issues/552
Using InputEvent — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/tutorials/inputs/inputevent.html
Fixing jitter, stutter and input lag - Godot Docs, https://docs.godotengine.org/fr/4.3/tutorials/rendering/jitter_stutter.html
osu! (stable & lazer) latency analysis [60/144/240/360hz ... - Reddit, https://www.reddit.com/r/osugame/comments/13j8jyz/osu_stable_lazer_latency_analysis_60144240360hz/
How do I enable VSYNC in gdscript? - Archive - Godot Forum, https://forum.godotengine.org/t/how-do-i-enable-vsync-in-gdscript/1236
ProjectSettings — Документація до Godot Engine (4.x) українською, https://docs.godotengine.org/uk/stable/classes/class_projectsettings.html
Thread-safe APIs — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/tutorials/performance/thread_safe_apis.html
WorkerThreadPool — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_workerthreadpool.html
Multithreading and Rendering - Help - Godot Forum, https://forum.godotengine.org/t/multithreading-and-rendering/146453
[Feature] Runtime ResourceLoader/ResourceSaver for ... - GitHub, https://github.com/TruelyMostWanted/truelymostwanted-godot-engine/issues/101
Wrong taiko hitsound samples loaded when using legacy skins, https://github.com/ppy/osu/issues/19436
Tutorial | osu!taiko Gameplay - skinship, https://skinship.xyz/tutorial/taiko
Taiko skinning is getting progressively more broken #377 - GitHub, https://github.com/ppy/osu-stable-issues/issues/377
taiko drum inner and outer is not placed properly #8609 - GitHub, https://github.com/ppy/osu/issues/8609
Long note custom visual length adjustment for mania (percy ... - GitHub, https://github.com/ppy/osu/discussions/20576
osu! wiki (ppy/osu-wiki) | Context7, https://context7.com/ppy/osu-wiki
GPU optimization — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/tutorials/performance/gpu_optimization.html
The taiko drum inner and outer don't line up with the taiko bar left, https://www.reddit.com/r/OsuSkins/comments/srrzzc/the_taiko_drum_inner_and_outer_dont_line_up_with/
r/OsuSkins on Reddit: My osu!taiko skin started using both standard, https://www.reddit.com/r/OsuSkins/comments/1nn4cvh/my_osutaiko_skin_started_using_both_standard_and/
Importing images — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html
Image — Godot Engine (4.4) documentation in English, https://docs.godotengine.org/en/4.4/classes/class_image.html
ResourceImporterTexture - Godot Docs, https://docs.godotengine.org/en/stable/classes/class_resourceimportertexture.html
Image — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_image.html
The release of Godot 4.8 has taken place | App2top, https://app2top.com/news/the-release-of-godot-4-8-has-taken-place-299977.html
Dev snapshot: Godot 4.8 dev 5, https://godotengine.org/article/dev-snapshot-godot-4-8-dev-5/
Texture streaming — Godot Engine (4.8) documentation in English, https://docs.godotengine.org/en/4.8/tutorials/rendering/texture_streaming.html
ResourceImporterStreamedTextu, https://docs.godotengine.org/en/stable/classes/class_resourceimporterstreamedtexture.html
Godot 4.5: Performance Fix Tested! Does It Deliver? - Reddit, https://www.reddit.com/r/godot/comments/1lfi0en/godot_45_performance_fix_tested_does_it_deliver/
Optimization using MultiMeshes - Godot Docs, https://docs.godotengine.org/en/4.4/tutorials/performance/using_multimesh.html
Overview of renderers - Godot Docs, https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html
Godot: Using Vulkan in an Open Source Game Engine, https://vulkan.org/user/pages/09.events/vulkanised-2024/vulkanised-2024-clay-john-godot.pdf
Android (Godot): Why FPS limit ≠ display refresh rate on 120 Hz, https://forum.godotengine.org/t/android-godot-why-fps-limit-display-refresh-rate-on-120-hz-devices-terraria-mobile-legends-example/132320/4
DisplayServer — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_displayserver.html
Input — Godot Engine (stable) documentation in English, https://docs.godotengine.org/en/stable/classes/class_input.html
