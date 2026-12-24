# Tasks

## 1. Impostazione

- [x] 1.1 Aggiungere `fullscreen` a `src/app/user_settings.gd` e applicarlo all'avvio e al cambio; verificare con test unitari predefinito, salvataggio e scelta pura della modalità (PC, mobile, headless, `--foto`, ritorno a finestra ingrandita)
- [x] 1.2 Registrare la chiave in `docs/CONTRATTI.md`; verificare che nome e predefinito coincidano col codice

## 2. Comandi

- [x] 2.1 Gestire F11 in `src/app/router.gd`; verificare con test a eventi sintetici pressione, ripetizione e F11 assegnato a una colonna
- [x] 2.2 Aggiungere l'interruttore in `src/ui/screens/settings_screen.gd`; verificare con un test che segua F11 e che non compaia su mobile
- [x] 2.3 Aggiornare README, `CHANGELOG.md` e `docs/GDD.md`; verificare che citino F11 e il predefinito in finestra

## 3. Verifica

- [ ] 3.1 Eseguire `bash scripts/run_tests.sh` con Godot 4.8 e `git diff --check`; verificare che import, unitari e smoke passino. Esito su Linux: import e smoke a posto, unitari 403 su 404; `test_decimali_e_rate` falliva già prima della modifica
- [ ] 3.2 Provare su PC Windows: F11 nei menu e in partita senza pausa, Alt+Tab, importazione, riavvio, secondo monitor; annotare gli esiti nel piano
