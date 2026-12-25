# Tasks

## 1. Contatore e orientamento

- [x] 1.1 Spostare il contatore in `Router` con le modalità spento, FPS e dettagli; verificare con la prova `mobile_options_probe` che resti in ogni schermata
- [x] 1.2 Aggiungere `menu_orientation` e `OrientationPolicy`; verificare con test unitari menu, partita e valori sconosciuti
- [x] 1.3 Aggiungere le opzioni nelle impostazioni; verificare che l'orientamento compaia solo su mobile

## 2. Importazione

- [x] 2.1 Aggiungere `ContentFile` e gli indirizzi `content://` alla coda; verificare con test nomi, tipo e copia
- [x] 2.2 Aggiungere «Sfoglia i file» su Android; aggiornare `CHANGELOG.md`, `docs/GDD.md` e `docs/CONTRATTI.md`

## 3. Verifica

- [ ] 3.1 Eseguire unitari, smoke, `openspec validate --strict` e `git diff --check`. Esito su Linux: tutto a posto tranne `test_decimali_e_rate`, che falliva già prima
- [x] 3.2 Provare su emulatore Android selettore, importazione, rotazione e contatore. Android 11 con OpenGL (il Vulkan emulato va in crash): scelti insieme `.osz`, `.osk` e `.txt`, importati i primi due e rifiutato il terzo; menu verticali, partita orizzontale, contatore in entrambi; Indietro corretto
- [ ] 3.3 Provare su telefono vero
