# Anti-recettes — Ottho Hermes Agents

## A-001 — Chemin absolu dans `cron create --script` (E-002)
- **Cause** : Hermes v0.22.2 n'accepte qu'un nom de fichier relatif à `<profil>/scripts/`.
- **Signe d'alerte** : `Script path must be relative to …`.
- **Alternative** : R-001.

## A-002 — Éditer des scripts avec `Path.write_text` sous Windows (ERR-001)
- **Cause** : traduction `\n` → `\r\n`, bash casse sur le VPS.
- **Signe d'alerte** : `$'\r'` dans une erreur bash.
- **Alternative** : `write_bytes`, ou l'outil d'édition ; test `test_unix_line_endings`.

## A-003 — Insérer `"\n"` via un heredoc Python dans un fichier Python (E-002)
- **Cause** : l'échappement est interprété par le script d'édition, un vrai saut de ligne coupe la chaîne.
- **Alternative** : outil d'édition direct, ou `print()` sur deux lignes.

## A-004 — Monitor-script qui garde un état (E-002)
- **Cause** : une sortie qui alterne CHANGE/NO_CHANGE change d'empreinte à chaque passage et réveille le modèle pour rien.
- **Alternative** : `watch.py --monitor` imprime seulement l'instantané et l'état de la collecte ; le diff est fait par Hermes.

## A-005 : Prouver un plugin Hermes par son seul chargement (E-006)
- **Cause** : sur Hermes v1.0.3, le plugin mail 1.0.0 se charge, s'enregistre et passe `hermes plugins validate`, mais chaque mail est refusé à l'admission (ERR-006) et ses outils sont cachés derrière la recherche d'outils (ERR-007).
- **Signe d'alerte** : « Classement : absent, l'agent n'a pas trié ce mail », `Native admission refused` dans les journaux, modèle qui ne reçoit que `tool_search`.
- **Alternative** : R-004, un vrai tour avec un faux modèle qui journalise les outils reçus.

## A-006 : Supposer que `platform_toolsets` borne les outils des extensions (E-006)
- **Cause** : Hermes 1.0 active par défaut le toolset d'une extension « inconnue » de la plateforme, même avec une liste explicite ; les extensions par défaut arrivent d'office à la création d'un profil (ERR-008).
- **Signe d'alerte** : `✓ enabled mobile_device` dans `hermes -p <profil> tools list --platform telegram`.
- **Alternative** : liste d'autorisation, refus global de tout le reste dans `agent.disabled_toolsets`, résultat relu (ADR-006).

## A-007 : Script de banc envoyé à bash sur l'entrée standard avec `ssh` dedans (E-006)
- **Cause** : `ssh` lit l'entrée standard et avale le reste du script (`sudo -u pc bash -s <<SH … SH` s'arrête après la première commande distante).
- **Alternative** : écrire le script dans un fichier et le lancer avec `bash fichier`, commandes distantes avec `</dev/null`.
