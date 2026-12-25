# Tasks

## 1. Correzioni

- [x] 1.1 Fondale in SubViewport e luci in una texture; verificare con confronto delle immagini. Libreria: draw call da 349 a 206, differenza media sotto 0,2 su 255
- [x] 1.2 `TouchTimes` e pressione lunga nel router; verificare con test unitari ed emulatore
- [x] 1.3 `DisplayRate`, `swappy_mode` e opzioni PC nascoste sul telefono; verificare la scelta della frequenza con test unitari
- [x] 1.4 «Usa comunque» nella calibrazione; verificare con test unitari
- [x] 1.5 Aggiornare `CHANGELOG.md`, `docs/GDD.md` e `docs/CONTRATTI.md`

## 2. Verifica

- [ ] 2.1 Unitari, smoke, `openspec validate --strict`, `git diff --check`. Esito su Linux: tutto a posto tranne `test_decimali_e_rate`, che falliva già prima
- [ ] 2.2 Telefono vero: frequenza oltre 60, fluidità della libreria, calibrazione, note lunghe con un dito. L'emulatore ha solo 60 Hz e niente Vulkan
