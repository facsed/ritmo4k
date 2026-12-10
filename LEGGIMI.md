# Ritmo4K — prototipo

Gioco ritmico a 4 colonne fatto con Godot 4.8 e GDScript. Legge le mappe
`.osu` di osu!mania a 4 tasti. Questo prototipo copre le fasi 0–4 del piano:
parser, Conductor, renderer, input e giudizi.

## Come si avvia

- **Giocare:** doppio clic su `gioca.bat`
- **Aprire l'editor:** doppio clic su `apri_editor.bat` (poi F5 per avviare)

Su PC i tasti sono **D F J K**, **Esc** mette in pausa, **+ / −** cambiano la
velocità. Sul telefono si toccano le colonne (multitouch).

In alto a sinistra ci sono il quadrato che lampeggia su ogni beat, il tempo
in ms e gli FPS: servono per i test della Fase 2 e 3.

## Le tue mappe

Copia la cartella di una mappa mania 4K (il `.osu` più il suo file audio)
dentro la cartella mostrata in fondo al menu. Su PC è:

`%APPDATA%\Godot\app_userdata\Ritmo4K\maps\`

I file `.osz` sono degli zip: rinominali in `.zip` ed estraili lì. Le mappe
che non sono mania a 4 tasti vengono scartate, con il motivo stampato
nell'output.

## Struttura

| File | Cosa fa | Fase |
|---|---|---|
| `scripts/nota.gd`, `scripts/mappa.gd` | Il "contratto": Nota e Mappa | 1 |
| `scripts/parser_osu.gd` | Legge il `.osu`, `verifica()` controlla le regole | 1 |
| `scripts/conductor.gd` | L'orologio del gioco, sincronizzato con l'audio | 2 |
| `scripts/renderer.gd` | Disegna colonne e note: `y = linea − (tempo − ora) × velocità` | 3 |
| `scripts/judge.gd` | Decide 300 / 100 / 50 / MISS | 4 |
| `scripts/punteggio.gd` | Punteggio, combo, accuracy, scarto medio | 4–5 |
| `scripts/gioco.gd` | Collega tutto e legge tastiera e tocchi | 4 |
| `scripts/menu.gd` | Elenco mappe, velocità, offset | 7 (minimo) |
| `scripts/globale.gd` | Impostazioni salvate e caricamento audio | 6 (minimo) |

## Strumenti per i test

Dalla cartella del progetto, in PowerShell:

```powershell
$godot = "$env:LOCALAPPDATA\RitmoTools\godot\Godot_v4.8-stable_win64_console.exe"

# Test del parser (tabella "File di prova" della Fase 1)
& $godot --headless --path . --script res://tools/test_parser.gd

# Rigenerare la mappa di prova con l'audio sintetizzato
& $godot --headless --path . --script res://tools/genera_mappa_test.gd

# Partita automatica perfetta: deve dare 100% e combo = numero di note
& $godot --path . -- --mappa=res://maps/test/prova_120bpm_normale.osu --autoplay --esci
```

## Cosa manca (fasi successive)

- Fase 5: giudizio sulla coda delle note lunghe (ora conta solo la testa;
  se rilasci troppo presto la combo si rompe).
- Fase 6: schermata di calibrazione dell'offset, finestre di giudizio più strette.
- Fase 7: menu vero, lettura diretta degli `.osz`, grafica, APK firmato in release.

## Strumenti installati

Tutto in `%LOCALAPPDATA%\RitmoTools`, senza permessi di amministratore:
Godot 4.8, JDK 17 (Temurin), Git portatile, Android SDK.
I template di esportazione Android sono in `%APPDATA%\Godot\export_templates\4.8.stable`.
