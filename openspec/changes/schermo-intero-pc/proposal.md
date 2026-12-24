# Proposal

## Why

Su PC il gioco parte in una finestra 1280×720 e nessun comando porta allo schermo intero. Il giocatore può solo ingrandire la finestra, che conserva la barra del titolo.

## What Changes

- Interruttore «Schermo intero (F11)» in Impostazioni → Gioco → Grafica, solo su PC.
- Tasto F11 per passare da finestra a schermo intero in ogni schermata, partita compresa.
- La scelta viene salvata e riapplicata all'avvio. Il predefinito resta la finestra.
- Fuori perimetro: scelta di risoluzione e monitor, schermo intero esclusivo, Alt+Invio, Android.

## Capabilities

### New Capabilities
- `schermo-intero`: passaggio tra finestra e schermo intero su PC, con memoria della scelta.

### Modified Capabilities

Nessuna.

## Impact

- `src/app/user_settings.gd`: chiave `fullscreen` e applicazione alla finestra.
- `src/app/router.gd`: tasto F11 globale.
- `src/ui/screens/settings_screen.gd`: interruttore.
- Test unitari, README, CHANGELOG, `docs/GDD.md` e `docs/CONTRATTI.md`.
- Nessuna dipendenza nuova. Core, giudizi e temporizzazione non cambiano.
