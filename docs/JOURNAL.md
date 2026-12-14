# Journal — Ottho Hermes Agents

## 2026-11-17 — Création des trois plugins (v1.0.0)

- Demande : « des plugins à partager sur Ottho Academy : un agent gestion de mail comme le mien, un agent update et security comme les miens. Les étudiants doivent pouvoir les installer et les déployer sur leur VPS en les configurant avec leur connexion et adaptés à leur architecture. »
- Sources : agents de production de l'auteur (dépôt privé, aucune donnée reprise) ; format et règles du plugin `ottho-hermes-vps` 1.3.0.
- Fait : dépôt `ottho-hermes-agents`, marketplace `ottho-agents`, plugins `agent-mail`, `agent-updates`, `agent-securite` (skills `installer`, `reglages` pour le mail, `statut`), kits serveur, socle `shared/`, tests, banc d'intégration. Décisions : `DECISIONS.md` (ADR-001 à 005). Erreurs : `ERREURS.md` (ERR-001 à 005). Essais : `essais/REGISTRE-ESSAIS.md` (E-001 à E-004).
- Preuves : 19/19 tests (Windows et Ubuntu WSL) ; installations réelles des trois agents sur le banc `ottho-test` (Hermes v0.22.2) ; plugin mail chargé par la vraie gateway.
- Reste : E-005 (boîte IMAP et bot d'essai réels), test d'une installation native, visuels de fiche (Codex `image_gen`), dépôt GitHub et fiches marketplace (accord de l'auteur), intégration éventuelle au parcours `ottho-hermes-vps`.
- Banc laissé en l'état : profils `essaiupdates`, `essaisecurite`, `essaimail` dans `hermes-equipes`, tâches en pause, minuteries `ottho-agent-*-collect` arrêtées, kits dans `/opt/ottho-agents/`, réglages dans `/etc/ottho-agents/`, travail dans `/root/essai-agents`.

## 2026-11-17 — Publication

- Dépôt public : https://github.com/Atlancius/ottho-hermes-agents (accord : dépôt public, étagère Formation IA Agent, visuels).
- Avant publication : liste de motifs privés sortie de Git (`tests/private-denylist.txt`, ignoré), docs assainies (aucune référence à l'infrastructure de production), gitleaks sans fuite.
- Vérifié : `claude plugin marketplace add Atlancius/ottho-hermes-agents` puis installation de `agent-securite@ottho-agents` (1.0.0, activé), puis retrait du plugin et de la marketplace sur le poste de l'auteur.
- Couvertures : E-005. Fiches marketplace créées en brouillon, publiées après accord de l'auteur : `plugin-agent-mail-hermes`, `plugin-agent-updates-hermes`, `plugin-agent-securite-hermes` (étagère Formation IA Agent).
- Reste : E-006, test de l'agent mail sur une vraie boîte IMAP et un bot d'essai ; installation native non testée.

## 2026-12-14 : version 1.1.0, compatibilité Hermes v1.0.x et tout hébergeur

- Demande : rendre les trois agents compatibles avec Hermes Agent v1.0.x (dernière : v1.0.3) et avec n'importe quel hébergeur, preuve de bout en bout sur le banc `ottho-test-v1`, puis porter dans la copie Academy. Branche `fix/hermes-v1` depuis `main`.
- Diagnostic (E-006), kit 1.0.0 déroulé comme un élève (clone Linux, PC en SSH vers un compte sudo) sur une cellule Ottho Hermes VPS 1.4.1 en v1.0.3 : installations « OK » mais agent mail mort (ERR-006, ERR-007), extensions par défaut de Hermes actives dans les trois agents (ERR-008), SOUL.md non écrit sur un profil neuf (ERR-009), `test` sans état des plateformes (ERR-010), import privé (ERR-011), redémarrage de toute la cellule à chaque secret.
- Fait : adaptateur mail sans `metadata`, outils mail présentés directement (ADR-008), liste d'autorisation des toolsets prouvée (ADR-006), secrets pris en compte sans redémarrage (ADR-007), `gateway_states`, `deny_check`, validation du plugin dans `test`, SOUL.md par profil, Python de Hermes trouvé sur toutes les images, `AI_ROUTER_API_KEY`, collecte sécurité sans les adresses de boucle locale, consignes de l'agent mises à jour sur les extras de Hermes, bits d'exécution. Version 1.1.0 partout.
- Trouvé par le banc de bout en bout (ADR-009, R-004) et corrigé : notifications impossibles sous la gateway multiplexée (ERR-012, ADR-010), invite « /sethome » à chaque mail (ERR-013), notification prématurée juste après une relance (ERR-014), code du plugin non rechargé après une mise à jour du kit (ERR-015), `folders` faux avec un préfixe `INBOX.` (ERR-016), images Hermes 1.0 sans PyYAML (ERR-017, conteneur Hostinger seul).
- Preuves : E-007 (passe finale : trois agents installés comme un élève, périmètre, liste deny, hook, collecte et tâche de veille, tri shadow puis live, étoile, brouillon, alertes reçues ; passage 1.0.0 vers 1.1.0), E-008 (image Hostinger seule). Tests : 31 hors ligne (Windows : 3 sautés, POSIX et ruamel.yaml absent ; Ubuntu 26.04 : 2 sautés, liste privée hors du clone et ruamel.yaml absent), shellcheck `-S warning` propre, `claude plugin validate --strict` vert (marketplace et trois plugins), gitleaks « no leaks found ».
- Banc laissé : profils `mail`, `updates`, `securite`, `fmail`, `fupdates`, `fsecurite`, `diag*` dans `hermes-organisation`, conteneur `hermes-agent-hstg` (profils `hupdates`, `hmail`), tâches en pause et minuteries de collecte arrêtées ; banc IMAP, faux modèle et faux Telegram retirés en fin de campagne (`banc_down.sh`).
- Reste : vrai bot Telegram, vraie boîte d'un fournisseur et vrai modèle sur un VPS d'essai ; installation native non testée ; publication (fusion de la PR) à l'accord de l'auteur.

## 2026-12-14 : relecture de la PR 1.1.0

- Relecture indépendante de `fix/hermes-v1` : shellcheck propre, `claude plugin validate --strict` vert (marketplace et trois plugins), gitleaks « no leaks found », versions 1.1.0 partout, aucun tiret cadratin ou demi-cadratin ajouté.
- Trouvé : 4 tests en échec sur Windows sans `PYTHONUTF8` (ERR-018), corrigé ; 31 tests OK (3 sautés).

## 2026-12-14 : publication de la version 1.1.0

- Accord de l'auteur (« Oui, fusionne ») : PR #1 fusionnée par squash sur `main` (`2290f10`).
- Vérifié après publication, dans des dossiers Claude Code et Codex vides : `marketplace add` puis installation des trois plugins depuis GitHub, tous en 1.1.0.
- Fiches marketplace Academy `plugin-agent-mail-hermes`, `plugin-agent-updates-hermes`, `plugin-agent-securite-hermes` : prérequis passés à « Hermes Agent v1.0 ou plus récent, chez n'importe quel hébergeur », avec la consigne pour un élève déjà équipé (mettre le plugin à jour puis relancer l'installateur, rejouable, rien n'est effacé).
- Reste : vrai bot Telegram, vraie boîte d'un fournisseur et vrai modèle sur un VPS d'essai ; installation native non testée.
