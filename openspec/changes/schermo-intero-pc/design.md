# Design

## Context

`Settings` salva ogni sua variabile e avvisa con `changed(key)`. `Router` è un autoload sempre presente. `UiScreen` si riadatta già a `size_changed` e lo stretch è `canvas_items` con `expand`. La schermata di importazione apre la finestra di dialogo nativa del sistema. La partita va in pausa se il gioco perde il focus.

## Goals / Non-Goals

**Goals:** un solo punto che cambia la modalità della finestra; stato salvato, F11 e interruttore sempre concordi.

**Non-Goals:** cambiare vsync, limite di fotogrammi o offset.

## Decisions

- **`WINDOW_MODE_FULLSCREEN`, non `EXCLUSIVE_FULLSCREEN`.** Alt+Tab e i dialoghi nativi restano affidabili. L'esclusivo può ridurre la latenza, ma può oscurare lo schermo durante il passaggio. Si può valutare in seguito con misure sul PC.
- **`fullscreen: bool` in `Settings`, applicato da `Settings`** all'avvio e in `set_value`, come il dispositivo audio. Non agisce su mobile, in headless o con l'argomento `--foto`, che richiede una dimensione esatta.
- **Uscita verso la modalità precedente.** Se la finestra era ingrandita torna ingrandita, altrimenti normale.
- **F11 in `Router._input`.** Ignora gli eventi ripetuti, consuma quello valido e cede il tasto se è presente in `keys_mania`. Alternativa scartata: gestirlo in ogni schermata. Durante la riassegnazione dei tasti `SettingsScreen._input` riceve l'evento prima dell'autoload e lo consuma.
- **L'interruttore ascolta `Settings.changed`** e si aggiorna senza emettere un nuovo cambio.
- **Alt+Invio escluso**: nella libreria Invio avvia il brano.

## Risks / Trade-offs

- [Il passaggio fa perdere per un attimo il focus e mette in pausa la partita] → Prova su Windows. Se accade, si segnala al Director prima di modificare la pausa automatica.
- [Un fotogramma lungo durante il passaggio] → Il tempo delle note viene dall'audio assoluto, quindi non accumula ritardo.
- [Il contenitore cloud non verifica Windows] → Prova manuale su PC prima del rilascio.
