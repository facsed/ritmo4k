# Ritmo4K

Gioco ritmico per PC e telefono fatto con **Godot 4.8** e GDScript, con due modalità:
**4K** (quattro colonne) e **Tamburo** (centro e bordo). Legge mappe `.osu`/`.osz` e skin `.osk`;
grafica e suoni sono originali e generati da codice.

Stato: prototipo (versione 0.2), provato su Windows. Il codice per il touch e Android è incluso.

- Istruzioni d'uso e per avviarlo: [LEGGIMI.md](LEGGIMI.md)
- Specifica di progetto: [docs/SPEC.md](docs/SPEC.md)
- Architettura, contratti tra i moduli: [docs/CONTRATTI.md](docs/CONTRATTI.md), regole per chi sviluppa: [CLAUDE.md](CLAUDE.md)

## Avvio rapido (sviluppo)
1. Apri la cartella con Godot 4.8 (o usa `apri_editor.bat` se hai la cartella `strumenti` accanto).
2. Test: `powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1`
3. Eseguibile Windows: `powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1` → `build\windows\`

Le cartelle `build/` e `.godot/` e le chiavi di firma non sono nel repository.
