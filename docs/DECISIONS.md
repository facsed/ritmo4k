# Decisioni da preservare

| Scelta | Motivo e prova |
|---|---|
| Rate separato dallo scorrimento | Una diversa velocità di ascolto deve preservare la leggibilità. Controllare test_scroll_mapper e test_mania_ruleset |
| Input touch separato dal disegno | Cambiare hitbox non deve deformare LN e recettori. Verificare astra_b_touch e ln_compare |
| Identità per percorso | Audio e titoli possono coincidere. Separare gruppo, variante e brano del player. Verificare etterna_probe e skin_return_probe |
| Ordine dei tentativi indipendente dall'ora Guest | L'orologio manuale può arretrare. Verificare test_score_storage e ricostruzione dell'indice |
| Motore Windows firmato | Il template non firmato era stato bloccato. La firma copre il motore. Verificare separatamente il contenuto del PCK e l'hash della release |
