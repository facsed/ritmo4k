# Design

## Context

Android 15 fa partire i giochi a 60 Hz (godot#104179). Swappy legge la frequenza solo quando nasce la swapchain e da lì richiede quella. Godot consegna i tocchi a inizio frame, senza la loro ora. Il driver OpenSL ES dichiara latenza 0.

## Goals / Non-Goals

**Goals:** togliere i blocchi noti senza plugin né modifiche al motore, con lo stesso aspetto.
**Non-Goals:** compensare da soli la latenza audio del telefono, che cambia da modello a modello: resta alla calibrazione.

## Decisions

- `Surface.setFrameRate()` tramite `AndroidRuntime`, poi si reimposta il vsync per ricreare la swapchain, perché Swappy legga la frequenza nuova. Provato e annullato: Swappy spento con cadenza calcolata da noi (build 6 e 7). Sul Nothing Phone 3 il p99 in partita è salito da 14,8 a 24–30 ms.
- `GameThread` alza la priorità del thread del gioco e usa `PerformanceHintManager`. Sul telefono la logica di un fotogramma arriva a 31 ms, sul PC di prova ne dura 0,3: probabilmente il thread aspetta il processore (ipotesi; la conferma la dà «CPU» nel contatore).
- `OnTouchListener` sulla vista di Godot, attivo solo con il router presente. Alternativa scartata: un plugin Kotlin, che richiede la build Gradle.
- Movimenti della home nel vertex shader su una griglia 64 × 36 con le coordinate interpolate. Alternativa scartata: animare a metà frequenza, che a 120 Hz si vede e alterna fotogrammi pesanti e leggeri.
- Sul telefono la tavola legge un livello intero delle immagini: un quarto dei dati, differenza non visibile.
- Carosello con una sola grandezza: il quadrato centrale ai pixel veri dello schermo, precaricato attorno al centro e tenuto in memoria (48 MB sul telefono). Prima si scorreva con miniature da 288 pixel ingrandite a 680.
- Livelli della home tenuti in memoria fra una visita e l'altra; l'entrata dei comandi aspetta tre fotogrammi regolari.
- Ascolto: media circolare dei tocchi sul periodo di 500 ms, poi lettura fra −100 e +400 ms. Alternativa scartata: metronomo più lento, che rende il test più lungo e i tocchi meno precisi.
- `FramePacer` torna, ma con Swappy acceso: nelle build 6 e 7 era stato provato solo con Swappy spento. Cambia solo il disegno, al massimo di un periodo.
- Misure del 26/12 sulla b10: il thread non aspetta un core libero (p99 0,36 ms), quindi l'ipotesi sopra non è confermata. Gira spesso su un core lento, con le frequenze limitate dal servizio energetico di Qualcomm. Al gestore dei suggerimenti si dichiara ora il tempo di processore dell'intero fotogramma. `setPreferPowerEfficiency(false)` non si usa: la documentazione lo descrive solo come consenso al risparmio, che il gioco non dà mai.
- `FramePacer` prendeva un avvio in ritardo per un fotogramma saltato e muoveva le note di due passi, poi di uno. Ora i passi seguono la durata media dei fotogrammi.
- Attese nella logica: `get_time_since_last_mix()` prende il blocco del mixer, che il correttore del tono tiene per tutta la trasformata. La lettura sta in un thread; la misura porta il suo istante, quindi il filtro non cambia. Alternativa scartata: leggere più di rado, che riduce le attese ma non le toglie.
- Contesa su cpu7 (misure b12): Swappy lega `Filter0` all'ultimo core nel suo codice, senza opzioni, e Android ci porta anche il mixer. Da Godot si può agire solo sulle priorità: `Filter0` riceve quella del mixer. Se il mixer è in tempo reale non basta, e resta da preparare in anticipo la correzione del tono.
- Tagli audio (misure b13): `_buffer_callback` usa `try_lock` e, se il blocco è preso, manda 23 ms di silenzio senza segnalare underrun. Il lettore guarda la posizione, che si legge senza blocco, e chiama `get_time_since_last_mix()` una volta per giro, a mixer fermo. Alternativa scartata: ricavare l'istante del mix solo dai cambi di posizione, che sposterebbe gli offset già calibrati.
- Offset su Android: `AudioDriverOpenSL` chiede `SL_IID_EFFECTSEND`, che in `AudioPlayer_to_android.cpp` esclude il percorso veloce; senza altri flag Android sceglie la coda lunga per la musica. `get_output_latency()` vale 0, quindi tutto il ritardo finiva nell'offset manuale. Si misura con un `AudioTrack` muto sullo stesso percorso (campioni consegnati meno `getTimestamp`) più i due blocchi di OpenSL. Alternativa scartata: `AudioTrack.getLatency()`, nascosta. Limite: il mixer riempie a gruppi, quindi può restare uno scarto fisso di qualche decina di ms, che toglie il pulsante dei Risultati. Anche gli hitsound arrivano con quel ritardo: per ridurlo servirebbe un motore modificato.
- Se un aggancio non riesce si torna al comportamento precedente.

## Risks / Trade-offs

- [Android può rifiutare la frequenza con risparmio energetico o telefono caldo] → si smette dopo dieci prove e si riprova al ritorno nell'app.
- [Pipeline sempre attiva: fino a un frame in più fra disegno e schermo] → è costante e la copre l'offset visivo.
- [L'ora vera anticipa i colpi rispetto a prima] → chi aveva già calibrato sul telefono deve rifarlo.
