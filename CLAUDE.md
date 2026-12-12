# Ritmo4K — regole per gli agenti

Gioco ritmico per mobile (Android/iOS) e PC in **Godot 4.8 + GDScript**: modalità **4K** (colonne)
e **Tamburo** (corsia orizzontale centro/bordo), compatibile con file `.osu`, `.osz`, `.osk`.
Specifica completa: `docs/SPEC.md`. Contratti e proprietà dei file: `docs/CONTRATTI.md` (leggilo prima di iniziare).

## Invarianti
- Godot **4.8-stable**. Eseguibile: `..\strumenti\godot\Godot_v4.8-stable_win64_console.exe`
  (dai worktree in `C:\Users\xokol\claudio\wt\*`: `C:\Users\xokol\claudio\strumenti\godot\...`).
- **Tipizzazione statica obbligatoria**: ogni variabile, parametro e valore di ritorno ha un tipo
  (`var x: int`, `func f(a: float) -> void`). `:=` solo quando il tipo è ovvio dal costruttore.
- **Tempi interni in millisecondi** (`float` o `int`), nella scala della MAPPA (rate 1.0).
  Il rate lo applicano solo SongClock (avanzamento) e HitWindows (ampiezza finestre).
  Gli scarti negli `HitEvent` sono già divisi per il rate.
- **Commenti e testi dell'interfaccia in italiano**; nomi di classi/metodi in inglese.
  Codice leggibile: i proprietari del progetto stanno imparando, commenta il *perché*.
- **Tre livelli a dipendenza unidirezionale**:
  1. `src/core/` — logica pura: solo `RefCounted`/`Resource`. Vietati `Node`, `SceneTree`,
     `AudioServer`, `Input`, autoload. Testabile con `tests/run_tests.gd`.
  2. `src/runtime/` — adattatori (audio, touch, skin, libreria). Può usare core.
  3. `src/gameplay/`, `src/ui/` — presentazione. Può usare runtime e core.
  `src/app/` contiene gli autoload condivisi (Settings, Game, Router) e la palette sta in `src/ui/theme/palette.gd`.
- **Scene `.tscn` minimali**: un nodo radice con script; i figli si creano da codice.
- Nessun `instantiate()`/`queue_free()` per note o effetti durante la partita: pool o `_draw()`.
- Ogni fix porta con sé un test di regressione in `tests/unit/` (o nello smoke test).
- **Proprietà dei file**: tocca solo le cartelle del tuo perimetro (docs/CONTRATTI.md).
  Modelli in `src/core/models/`, autoload in `src/app/`, `project.godot`, `CLAUDE.md`, `docs/`:
  solo l'Orchestrator. Se ti serve un cambio lì, scrivilo nel rapporto finale.
- **Originalità**: niente nomi, loghi, grafica, suoni o testi di altri giochi (in particolare osu!,
  Malody, Etterna, Taiko no Tatsujin) nell'interfaccia o negli asset. Le meccaniche e i formati
  di file sono compatibili, ma grafica e suoni sono procedurali e originali.
  Nell'interfaccia si dice "4K" e "Tamburo", "centro"/"bordo", e si usano i nomi italiani delle mod.
- Niente download di addon o asset senza chiederlo all'Orchestrator.

## Quality gate (prima di ogni commit)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1
```
Il gate include anche il golden render dei playfield (solo con una finestra disponibile; si salta da solo
in headless, o con `-NoGolden` / `RITMO_NO_GOLDEN=1`).
Primo passo in un worktree nuovo: `godot --headless --path . --import` (lo fa già lo script).
Test unitari: `tests/unit/**/test_*.gd` che estendono `TestCase` (`tests/framework/test_case.gd`).
Niente sleep a orologio nei test: timestamp sintetici in ms; seed fisso per RANDOM.

## Git
Git portatile: `C:\Users\xokol\claudio\strumenti\git\cmd\git.exe` (non è nel PATH).
Un commit per passo logico, messaggi in italiano. Non fare merge su `main`: lo fa l'Orchestrator.
