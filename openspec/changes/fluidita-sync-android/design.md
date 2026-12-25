# Design

## Context

Android 15 fa partire i giochi a 60 Hz (godot#104179). Swappy legge la frequenza solo quando nasce la swapchain e da lì richiede quella. Godot consegna i tocchi a inizio frame, senza la loro ora. Il driver OpenSL ES dichiara latenza 0.

## Goals / Non-Goals

**Goals:** togliere i blocchi noti senza plugin né modifiche al motore, con lo stesso aspetto.
**Non-Goals:** compensare da soli la latenza audio del telefono, che cambia da modello a modello: resta alla calibrazione.

## Decisions

- `Surface.setFrameRate()` tramite `AndroidRuntime`, con Swappy spento. La prima versione lo teneva acceso: con 7 ms di GPU su 8,3 Swappy aspetta un ciclo intero a ogni minimo ritardo (ipotesi dal sorgente, da confermare sul telefono). La regolarità del disegno la dà `FramePacer`.
- `OnTouchListener` sulla vista di Godot, attivo solo con il router presente. Alternativa scartata: un plugin Kotlin, che richiede la build Gradle.
- Movimenti della home nel vertex shader su una griglia 64 × 36 con le coordinate interpolate. Alternativa scartata: animare a metà frequenza, che a 120 Hz si vede e alterna fotogrammi pesanti e leggeri.
- Sul telefono la tavola legge un livello intero delle immagini: un quarto dei dati, differenza non visibile.
- Se un aggancio non riesce si torna al comportamento precedente.

## Risks / Trade-offs

- [Android può rifiutare la frequenza con risparmio energetico o telefono caldo] → si smette dopo dieci prove e si riprova al ritorno nell'app.
- [Pipeline sempre attiva: fino a un frame in più fra disegno e schermo] → è costante e la copre l'offset visivo.
- [L'ora vera anticipa i colpi rispetto a prima] → chi aveva già calibrato sul telefono deve rifarlo.
