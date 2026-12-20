# Ritmo4K

Gioco ritmico sviluppato in GDScript con Godot 4.8. Scegli tra **4K**, con quattro colonne di note, e **Tamburo**, con colpi al centro e al bordo. Puoi iniziare dai brani inclusi o importare la tua libreria.

[Scarica ASTRA B per Windows x64](https://github.com/facsed/ritmo4k/releases/download/v0.8.0/Ritmo4K-ASTRA-B-Windows-x64.zip) · [Note della versione](https://github.com/facsed/ritmo4k/releases/tag/v0.8.0) · [Test automatici](https://github.com/facsed/ritmo4k/actions/workflows/tests.yml)

![Home di Ritmo4K con il lettore musicale](docs/screenshots/home.png)

## Prima partita su Windows

1. Scarica lo ZIP per Windows x64 ed estrai tutto in una nuova cartella.
2. Avvia `Ritmo4K.exe` lasciando `Ritmo4K.pck` nella stessa cartella. Il motore è incluso.
3. Premi **Gioca**, scegli il brano e seleziona la difficoltà sopra **Anteprima chart**. Premi di nuovo **Gioca** per iniziare.

| Modalità | Comandi predefiniti |
| --- | --- |
| 4K | D, F, J, K da sinistra a destra |
| Tamburo | D e K per il bordo, F e J per il centro |
| Pausa | Esc |

In **Impostazioni** puoi cambiare i tasti, calibrare audio e immagini e regolare le zone di tocco senza spostare la skin. Il pacchetto v0.8.0 è per Windows x64. Il touch è stato provato con input simulati su PC.

## Libreria e pratica

![Selezione del brano con copertine, difficoltà e grafico della densità](docs/screenshots/library.png)

- **Importa** mappe 4K e Tamburo in formato `.osu` o `.osz`, pack StepMania ed Etterna con file `.sm` o `.ssc` e skin `.osk`.
- **Esplora** i pack e i brani con due caroselli indipendenti. Nella lista, premi la freccia accanto al titolo per aprire le difficoltà. Tornando dalla Home ritrovi la selezione.
- **Allenati** con un segmento in loop, modifica il rate e personalizza la difficoltà. I tentativi in pratica e autoplay non entrano nello storico.
- **Rivedi i risultati** da Record locali. Puoi giocare senza accesso oppure attivare Guest per associare nickname e ora ai nuovi risultati sul dispositivo.

## Sviluppo

Per riprendere il lavoro consulta lo [stato del progetto](docs/PROJECT_STATE.md), il [piano FOUNDATION](docs/plans/FOUNDATION.md) e la [guida ai playtest](docs/TESTING.md).

Apri `project.godot` con Godot 4.8 stable e premi F5. Per i test su Windows, imposta il percorso del tuo eseguibile console in PowerShell e avvia lo script dalla radice del progetto.

```powershell
$env:RITMO_GODOT = 'C:\Godot\Godot_v4.8-stable_win64_console.exe'
.\scripts\run_tests.ps1
```

GitHub Actions esegue importazione, test unitari e smoke test sulle pull request verso `main` e dopo ogni push su `main`. I confronti grafici richiedono un ambiente con display e si eseguono in locale.

Per una modifica crea un branch da `main` aggiornato, ad esempio `git switch -c feature/nome-modifica`, poi apri una pull request verso `main`.

[Specifica](docs/SPEC.md) · [Architettura e contratti](docs/CONTRATTI.md) · [Guida allo sviluppo](CLAUDE.md) · [Asset e licenze](assets/resonance/README.md)
