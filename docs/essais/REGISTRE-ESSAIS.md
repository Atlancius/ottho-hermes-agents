# Registre des essais — Ottho Hermes Agents

Append-only : la plus récente en haut. On ne supprime jamais une fiche ratée.

| ID | Date | Sortie | Verdict | Une ligne |
|---|---|---|---|---|
| E-008 | 2026-12-14 | conteneur Hostinger seul `hermes-agent-hstg`, profils `hupdates`, `hmail` | ✅ retenu (après correctif) | image `hvps-hermes-agent:latest` (v1.0.3, sans PyYAML) : installation refusée puis réussie avec ruamel.yaml, plugin mail chargé |
| E-007 | 2026-12-14 | banc `ottho-test-v1`, profils `fmail`, `fupdates`, `fsecurite` (et `mail`, `updates`, `securite`) | ✅ retenu (après correctifs) | 1.1.0 de bout en bout comme un élève : périmètre prouvé, collecte et veille, tri shadow puis live, étoile, brouillon, alertes reçues |
| E-006 | 2026-12-14 | banc `ottho-test-v1`, profils `diag*` | ❌ rejeté | kit 1.0.0 sur Hermes v1.0.3 : installations « OK », mais aucun mail trié, outils mail cachés, extensions par défaut actives, SOUL.md non écrit |
| E-005 | 2026-11-17 | `plugins/*/assets/cover.png` | ✅ retenu | 3 couvertures marketplace Codex, style des fiches Ottho existantes |
| E-004 | 2026-11-17 | banc `ottho-test`, profil `essaimail` | ⚠️ partiel | plugin chargé par la vraie gateway ; IMAP réel non testé (aucune boîte d'essai) |
| E-003 | 2026-11-17 | banc `ottho-test`, profil `essaisecurite` | ✅ retenu | installation réelle, instantané de posture complet, garde-fous de tous les profils lus |
| E-002 | 2026-11-17 | banc `ottho-test`, profil `essaiupdates` | ✅ retenu (après correctifs) | installation réelle, hook et moniteur vérifiés dans la cellule |
| E-001 | 2026-11-17 | `tests/test_kits.py` | ✅ retenu | 19 tests hors ligne, Windows et Ubuntu WSL |

---

## E-008 : Image Hostinger seule, comme un projet Docker Manager (2026-12-14)
- **Sortie** : sur le même banc, conteneur `hermes-agent-hstg` de `ghcr.io/hostinger/hvps-hermes-agent:latest` (Hermes v1.0.3, utilisateur `hermes` uid 10000, `HERMES_PYTHON=/opt/hermes/.venv/bin/python`), lancé seul avec ses variables du tableau de bord (générées, fichier 600), sans le kit Ottho Hermes VPS.
- **Intention** : prouver la cible « image Hostinger » annoncée, pas seulement la cellule d'Ottho Hermes VPS.
- **Résultat, 1re passe** (`49a8b38`) : `detect` trouve le conteneur ; `install` de l'agent mises à jour : `KO Python de Hermes introuvable dans la cible (aucun interpréteur avec le module yaml)` : l'image n'a que `ruamel.yaml` (ERR-017).
- **Résultat après correctif** (`cfdeb39`) : agent mises à jour : profil `hupdates` créé, `Outils actifs (telegram)` et `(cron)` dans la liste, SOUL.md, collecte, deux tâches, `Liste deny active`, hook de périmètre (2, 0, 2, 0), moniteur stable. Agent mail : profil `hmail` créé, `Outils actifs (telegram) : memory mail_agent`, plugin chargé avec le Python de l'image (`API Hermes manquante : aucune`, plateforme `mail_inbox`, 20 outils, réglages lus par ruamel.yaml), `Validation passed`, plateforme vue par la vraie gateway (`fatal`, `mail_agent_missing_configuration` : aucun accès saisi, attendu).
- **Non couvert** : tri de mail sur ce conteneur (il n'est pas sur le réseau du banc IMAP) ; installation native.
- **Verdict** : ✅ retenu (après correctif).

## E-007 : Version 1.1.0 de bout en bout sur Hermes v1.0.3 (2026-12-14)
- **Sortie** : banc `ottho-test-v1` (cellule `hermes-organisation`, Hermes v1.0.3) ; 1re passe (commit `90a2060`) : profils `mail`, `updates`, `securite`, boîte `camille@example.com` ; passe finale (commit `49a8b38`) : profils `fmail`, `fupdates`, `fsecurite`, boîte `essai@example.com` (`PREFIXE=f BANC_COMPTE=essai@example.com`).
- **Recette** : R-004. Python 3.14 (Windows) et 3.14.4 (Ubuntu 26.04.1), shellcheck 0.11.0, gitleaks 8.30.1, Claude Code 2.1.295, Dovecot 2.3 (Debian 12), faux modèle et faux Telegram sur le Python de l'image Hermes.
- **Résultat, passe finale** : clone Linux (scripts en 755, le reste en 644) ; `check` (`SUDO_OK PY_OK DOCKER_OK`, Ubuntu 26.04.1) et `upload` (1.1.0) pour les trois agents ; agents de veille : `Outils actifs (telegram)` et `(cron)` : `web file skills todo memory session_search clarify`, SOUL.md écrit, collecte et tâches créées, `Liste deny active : « cat .env » refusé par Hermes (user-deny)`, hook de périmètre (terminal 2, écriture `workspace/` 0, écriture `config.yaml` 2, lecture 0), moniteur stable, tâche de veille lancée (`Ran now: succeeded`, exécution `completed`, modèle appelé sans terminal ni outil d'extension : `memory patch read_file search_files skill_manage skill_view skills_list web_extract web_search write_file` + recherche d'outils). Agent mail : `Outils actifs (telegram) : memory mail_agent`, `(cli) : mail_agent`, `IMAP OK : 7 dossiers, IDLE oui`, `Pris en compte par la gateway sans relance : mail_inbox`, `Validation passed`, `folders` sans faux absents. Shadow : M1 trié (`clients`, réponse attendue), boîte inchangée, notification « mode shadow : rien n'a bougé » avec brouillon et alerte « Prospect principale ». Live : M2 laissé dans la réception avec étoile (`\Flagged`, `reply_keeps_inbox`), brouillon dans `INBOX.Drafts` (`X-Mail-Agent-Ref: M2`, `In-Reply-To` du mail), notification ; M3 newsletter rangée dans `INBOX.Newsletters`, sans réponse ni notification. Outils reçus par le modèle pendant un tour de mail : les 20 outils `mail_agent`, rien d'autre.
- **Ce qui n'allait pas (1re passe, corrigé ensuite)** : aucune notification (ERR-012) ; `folders` annonçait des dossiers absents (ERR-016). Passes ciblées : invite « /sethome » dans chaque notification (ERR-013), notification « non trié » avant le tour juste après une relance (ERR-014), nouveau code du plugin non chargé après `upload` puis `install` (ERR-015). Passage d'un élève de 1.0.0 à 1.1.0 prouvé : `Nouveau code du plugin : relance de la gateway`, puis M9 (aussitôt après la relance) et M10 `done`, notifiés avec tout leur contenu.
- **Restent en échec, par construction** : plateforme `telegram` de la gateway `fatal (telegram_auth_error)` et livraison des tâches planifiées (`delivery=NOT delivered`) : jeton factice, la gateway joint le vrai Telegram par DNS sur HTTPS. Non testés : vrai modèle (jugement réel), vraie boîte d'un fournisseur, vrai bot.
- **Verdict** : ✅ retenu (après correctifs). Recette R-004.

## E-006 : Kit 1.0.0 sur Hermes v1.0.3, diagnostic (2026-12-14)
- **Sortie** : distribution WSL `ottho-test-v1` (Ubuntu 26.04.1, Ottho Hermes VPS 1.4.1, cellule `hermes-organisation` en `nousresearch/hermes-agent:v1.0.3`, scénario sans domaine) ; profils `diagmail`, `diagmailb`, `diagupdates`, `diagsecu`.
- **Intention** : savoir ce que casse Hermes 1.0 avant de corriger, sur le chemin de l'élève : clone Linux de `main` (fichiers en 644), PC (`pc`) qui joint le VPS en SSH avec un compte sudo (`eleve`), secrets tapés dans un pseudo-terminal.
- **Recette** : banc de R-004 (Dovecot de test, faux modèle, faux Telegram), kit 1.0.0 (`c622db8`).
- **Résultat** : `check`, `upload`, `detect` et les trois `install` répondent `OK` ; `hermes plugins validate` passe avec deux avertissements (import privé `session_context_engaged`, `invisible_unicode`). Mais : (1) chaque mail est refusé (`Native admission refused: invalid_params (metadata)`), zéro appel au modèle, notification « l'agent n'a pas trié ce mail » (ERR-006) ; (2) une fois ce point corrigé à la main, le modèle ne reçoit que `tool_search`, `tool_describe`, `tool_call` (ERR-007) ; (3) `mobile_device` actif sur Telegram pour les trois agents, `connections` pour la veille (ERR-008) ; (4) SOUL.md de Hermes gardé sur un profil neuf (ERR-009) ; (5) `test` sans état des plateformes (ERR-010) ; (6) chaque secret redémarre la cellule entière alors que Hermes 1.0 relit le `.env` en 13 s (ADR-007).
- **Ce qui allait** : moniteur de veille (`--monitor-script`), hook de périmètre approuvé et sain (`hermes hooks doctor`), tâches planifiées, collecte, garde-fous `approvals`.
- **Verdict** : ❌ rejeté. Correctifs : 1.1.0 (E-007). Anti-recettes : A-005 à A-007.
## E-005 — Couvertures marketplace (2026-11-17)
- **Sortie** : `plugins/agent-{mail,updates,securite}/assets/cover.png` (1672x941) ; source maître et manifeste dans le dossier marketing du projet (`Projets/Ottho-Hermes-Agents-2026-11-17`).
- **Recette** : Codex `image_gen` via `codex exec` (abonnement ChatGPT), un job par image, 3 en parallèle ; références : couvertures Ottho Hermes VPS et Ottho Brain ; prompt = recette de la couverture Ottho Brain (argile 3D pastel, table en bois, fenêtre floue, aucun texte) + sujet propre à chaque agent (robot qui trie des enveloppes ; robot avec checklist et colis de mise à jour ; robot loupe et dôme bouclier).
- **Résultat** : 3 images retenues au premier essai, aucun texte ni logo parasite, style cohérent avec les fiches existantes.
- **Verdict** : ✅ retenu (recette R-003).

## E-004 — Agent mail sur Hermes réel (2026-11-17)
- **Sortie** : profil `essaimail` dans `hermes-equipes` (distro WSL `ottho-test`, kit Ottho Hermes VPS 1.0.0, Hermes v0.22.2).
- **Intention** : prouver que le plugin dérivé de l'agent de production (écrit pour v0.22.7) se charge sur la version des élèves.
- **Recette** : `bash tests/integration/wsl_run.sh <dépôt> mail run install --target docker:hermes-equipes --profile essaimail --owner Camille --imap-host imap.example.com` ; `tests/integration/plugin_load.py` dans la cellule ; `run restart` ; `run logs 400`.
- **Résultat** : `API Hermes manquante : aucune`, 20 outils et la plateforme `mail_inbox` enregistrés ; au démarrage, `✗ mail_inbox failed to connect (profile: essaimail)` (attendu : aucun accès IMAP saisi), les autres bots de la cellule continuent.
- **Ce qui n'allait pas** : connexion IMAP, IDLE, tri, brouillon et notification Telegram **non rejoués** : il faut une boîte et un bot d'essai.
- **Verdict** : ⚠️ partiel. **Suite** : E-005 avec une boîte d'essai (Hostinger ou Gmail mot de passe d'application) et un bot d'essai, en shadow puis live.

## E-003 — Agent sécurité sur Hermes réel (2026-11-17)
- **Recette** : `wsl_run.sh … securite run install --target docker:hermes-equipes --profile essaisecurite --owner Camille`, `run set ssh_known_sources=203.0.113.7,2001:db8:1::/48`, `run test`.
- **Résultat** : deux tâches créées (`veille-securite` en monitor-script, `revue-securite-lundi` en script), instantané : 5 conteneurs (Traefik signalé réseau hôte + socket Docker, attendu pour Traefik), ports 22/80/443, ufw actif, fail2ban `sshd`, SSH par clé, garde-fous `smart/deny` de 8 profils.
- **Ce qui n'allait pas** : disques Windows (`/mnt/c`) signalés presque pleins → `df -x 9p -x drvfs`.
- **Après l'essai** : tâches mises en pause et minuteries arrêtées (`tests/integration/pause_bench.sh`), profils conservés.

## E-002 — Agent mises à jour sur Hermes réel (2026-11-17)
- **Recette** : `tests/integration/wsl_updates.sh`, puis `run install --target docker:hermes-equipes --profile essaiupdates --owner Camille`, `run test`, `run status`, `tests/integration/check_profile.sh hermes-equipes essaiupdates`.
- **Première passe** : ❌ `cron create` refusé (ERR-004) ; ❌ `watch.py --monitor` en erreur de syntaxe (chaîne coupée par un `\n` réel inséré par un script d'édition).
- **Après correctifs** : ✅ tâches `etat-mises-a-jour` (monitor-script) et `bilan-mises-a-jour-lundi` (script) ; config : `approvals smart deny deny`, 41 motifs deny, hook fail-closed + allowlist ; hook : terminal → 2, écriture `workspace/` → 0, écriture `config.yaml` → 2, lecture → 0 ; `monitor.py` stable sur deux exécutions ; modèle hérité de la cellule.
- **Ce qui n'allait pas** : 89 mises à jour de sécurité sur le banc → listes bornées à 40/25 lignes avec total.

## E-001 — Tests hors ligne (2026-11-17)
- **Recette** : `python -m unittest discover -s tests` (Windows, Python 3.14) et sous Ubuntu WSL (Python 3.12).
- **Couverture** : synchronisation `shared/`, manifestes, frontmatter des skills et liens, syntaxe bash, compilation Python, fins de ligne, absence de données personnelles (noms, IP, adresses), hook de périmètre, cycle `watch.py` (premier instantané, NO_CHANGE, écart, alerte de collecte arrêtée une fois par jour), fusion `profile_apply.py`, rendu YAML sûr, plugin mail (marques dynamiques, procédure, mail hostile encadré, brouillon `X-Mail-Agent-Ref`, base de connaissances avec exclusions, notification, validation des réglages).
- **Résultat** : 19/19 sous Linux (2 tests POSIX sautés sous Windows).
