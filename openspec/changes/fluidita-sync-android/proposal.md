# Proposal

## Why

Prova del Director su Nothing Phone 3: menu a 30–50 FPS, tetto di 60 con lo schermo a 120 Hz, partita fuori sincrono e calibrazione guidata sempre rifiutata per tocchi irregolari.

## What Changes

- Il gioco chiede ad Android la frequenza più alta dello schermo e fa rileggere la frequenza al frame pacing di Godot.
- `swappy_mode=0`: un frame lungo non fa più scendere tutto a 30 FPS.
- Il cielo dei menu si calcola una volta sola; sul telefono la tavola della home si calcola alla sua risoluzione; le luci usano una texture sola. Aspetto invariato.
- I colpi valgono all'istante vero del tocco e non a quello in cui Godot lo consegna.
- Una pressione lunga di Android non spezza più la nota lunga tenuta.
- Nella calibrazione, con almeno 12 tocchi validi, la stima incerta si può usare a scelta. Soglie invariate.
- Sul telefono spariscono «Sincronia verticale» e «Limite di fotogrammi», che non avevano effetto.

Richiesta diretta del Director, che vuole l'APK con le correzioni.

## Capabilities

### New Capabilities
- `frequenza-schermo`: frequenza più alta su Android.
- `ora-dei-tocchi`: istante e continuità dei tocchi.
- `fondale-menu`: costo del fondale.

### Modified Capabilities

Nessuna.

## Impact

- `src/app/display_rate.gd` e `src/runtime/touch_times.gd` (nuovi), `src/app/router.gd`, `src/runtime/touch_input_router.gd`, `src/runtime/song_clock.gd`.
- `src/ui/widgets/hub_backdrop.gd`, `src/ui/logic/home_composition.gd`, calibrazione, impostazioni, `project.godot`.
