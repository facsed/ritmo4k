# Proposal

## Why

Su Android non si può importare nulla: l'app cerca in Download, che il sistema non le lascia leggere, e manca un selettore. I menu sono sempre orizzontali e il contatore delle prestazioni compare solo in partita.

## What Changes

- Su Android «Sfoglia i file» apre il selettore del sistema: si naviga fra le cartelle e si scelgono più file.
- «Orientamento dei menu» in Impostazioni → Gioco, su telefono e tablet. Predefinito orizzontale.
- «Mostra prestazioni» (No, FPS, Dettagli) vale nei menu e in partita, su PC e mobile. Sostituisce l'interruttore precedente e ne conserva la scelta.
- Correzione trovata in prova: su Android Indietro chiudeva il gioco, perché `quit_on_go_back` era rimasto attivo.
- Fuori perimetro: iOS, importazione di intere cartelle su Android, immagine del profilo Guest.

Richiesta diretta del Director, comprensiva di APK finale: vale come approvazione ad applicare.

## Capabilities

### New Capabilities
- `importazione-android`: scelta dei file con il selettore del sistema.
- `orientamento-menu`: orientamento delle schermate fuori dalla partita.
- `contatore-prestazioni`: FPS e dettagli sopra ogni schermata.

### Modified Capabilities

Nessuna.

## Impact

- `src/runtime/content_file.gd` (nuovo), `src/runtime/import_queue.gd`, `src/ui/screens/import_screen.gd`.
- `src/app/orientation_policy.gd` (nuovo), `src/app/router.gd`, `src/app/user_settings.gd`, `src/gameplay/gameplay_screen.gd`.
- `src/ui/perf_overlay.gd`, `src/ui/screens/settings_screen.gd`.
- Nessun permesso Android nuovo. Core, giudizi e temporizzazione non cambiano.
