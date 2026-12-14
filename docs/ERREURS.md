# Registre des erreurs — Ottho Hermes Agents

## ERR-001 — Scripts en CRLF, bash cassé sur Linux (2026-11-17)
- **Symptôme** : `syntax error near unexpected token $'{\r'` sur `agent.sh` (tests sous WSL).
- **Cause racine** : fichiers modifiés par `pathlib.Path.write_text` sous Windows, qui traduit `\n` en `\r\n`.
- **Correctif** : conversion en LF, `.gitattributes` (`* text=auto eol=lf`), test `test_unix_line_endings`.
- **Preuve** : 19/19 tests sous Ubuntu WSL.
- **Du premier coup** : sous Windows, écrire en binaire (`write_bytes`) ou avec `newline="\n"`.

## ERR-002 — `agent.sh` introuvable depuis un chemin relatif (2026-11-17)
- **Symptôme** : `./lib/common.sh: No such file or directory`.
- **Cause racine** : `cd /` exécuté avant `readlink -f "$0"`.
- **Correctif** : sourcer `common.sh` puis `cd /`.
- **Preuve** : `bash plugins/agent-mail/kit/agent.sh version` OK sous WSL.

## ERR-003 — Réglages YAML cassés par une valeur (2026-11-17)
- **Symptôme** : `ScannerError` au chargement de `mail-agent.yaml` (chemin avec antislash, prénom avec apostrophe).
- **Cause racine** : valeurs insérées brutes entre guillemets dans le gabarit.
- **Correctif** : `render.py --yaml` écrit chaque valeur en chaîne JSON (valide en YAML) ; test avec `Jo D'Arc: "x" #1` et `C:\a\b`.

## ERR-004 — `hermes cron create --script` refuse un chemin absolu (2026-11-17)
- **Symptôme** : `Script path must be relative to /opt/data/profiles/<profil>/scripts/` (Hermes v0.22.2, banc réel).
- **Cause racine** : la doc publique montre `~/.hermes/scripts/…` ; Hermes exige le nom de fichier seul.
- **Correctif** : `--script review.py` / `--monitor-script monitor.py`.
- **Preuve** : `cron list` sur le banc montre `Monitor: monitor.py (agent runs only on output change)` et `Script: review.py`.

## ERR-005 — Nom de profil avec tiret accepté par le kit (2026-11-17)
- **Cause racine** : règle du kit plus large que la contrainte Hermes (minuscules et chiffres).
- **Correctif** : `valid_profile` = `^[a-z0-9]{1,31}$`, skills alignés.

## ERR-006 : Hermes 1.0 refuse chaque mail, aucun tri (2026-12-14)
- **Symptôme** : kit 1.0.0 sur Hermes v1.0.3 (banc `ottho-test-v1`), un mail de test arrive : aucun appel au modèle, notification « Classement : absent, l'agent n'a pas trié ce mail », note de l'agent « Hermes refused this message (invalid_params) ». Journal : `Native admission refused: invalid_params (metadata) platform=mail_inbox chat=mail:M1 message=M1`.
- **Cause racine** : Hermes 1.0 ferme le contrat des `metadata` d'un événement d'adaptateur (`gateway/session_envelope.py`, `_native_metadata` : seules les clés de l'adaptateur WhatsApp passent). L'adaptateur passait `metadata={"mail_agent_ref": ref}` (`plugins/agent-mail/kit/plugin/adapter.py`, `_dispatch`, kit 1.0.0).
- **Correctif** : plus de `metadata` ; la référence est relue dans `source.chat_id` (`mail:<ref>`) ou `message_id`, deux champs que l'enveloppe garde (`_ref_of`). Garde : `on_processing_start` n'écrit plus un mail déjà réglé.
- **Preuve** : même banc, tour complet `mail_triage`, `mail_save_draft`, `mail_notify` puis note finale (journal du faux modèle), notification reçue par le faux Telegram ; test `test_no_adapter_metadata`.
- **Du premier coup** : un adaptateur ne transporte rien hors des champs publics de `MessageEvent` ; à chaque version majeure de Hermes, rejouer un vrai tour de bout en bout, pas seulement le chargement du plugin.

## ERR-007 : outils du plugin mail cachés derrière la recherche d'outils (2026-12-14)
- **Symptôme** : après ERR-006, le tour tourne mais le modèle ne reçoit que `tool_search`, `tool_describe`, `tool_call` (journal du faux modèle) ; aucun `mail_triage` visible.
- **Cause racine** : Hermes 1.0 diffère par défaut tout outil d'extension (`tools/deferral.py`, `is_deferrable_tool_name`) dès que `tools.tool_search.enabled` vaut `auto`.
- **Correctif** : `tools.tool_search.enabled: off` dans le profil mail (`profile_apply.py`, clé `tool_search` ; ADR-008).
- **Preuve** : requête suivante du modèle avec les 20 outils `mail_agent`, et seulement eux.

## ERR-008 : outils d'extensions par défaut actifs dans les agents (2026-12-14)
- **Symptôme** : `hermes -p diagsecu tools list --platform telegram` : `✓ enabled mobile_device` et `✓ enabled connections` ; agent mail : `mobile_device` actif sur Telegram malgré `platform_toolsets.telegram: [mail_agent, memory]`.
- **Cause racine** : `hermes profile create` installe d'office les extensions par défaut (`plugins/` du profil : `google`, `hermes-mobile-app-connector`, `qqbot`, `weixin`) et Hermes active leurs toolsets par défaut ; `connections` est un toolset intégré nouveau, absent de la liste de refus du kit.
- **Correctif** : liste d'autorisation par agent, refus global de tout le reste, preuve relue (ADR-006).
- **Preuve** : `Outils actifs (telegram)` et `(cron)` du banc limités à la liste ; test `test_toolset_allowlist`.

## ERR-009 : SOUL.md de l'agent non écrit sur un profil neuf (2026-12-14)
- **Symptôme** : `!! SOUL.md modifié à la main : conservé` à l'installation sur un profil tout juste créé ; le profil garde le SOUL.md par défaut de Hermes (« You are Hermes Agent, built by Nous Research… »).
- **Cause racine** : Hermes 1.0 écrit un SOUL.md par défaut à la création du profil, et l'empreinte retenue par le kit (`soul_sha`) valait pour l'agent, pas pour le profil : une réinstallation sous un autre nom de profil prenait le SOUL.md de Hermes pour une retouche.
- **Correctif** : profil créé par le kit dans la même installation : SOUL.md toujours écrit ; empreinte rattachée au profil (`soul_profile`), reprise d'une configuration 1.0.0 sans perdre une vraie retouche (`soul_migrate`).

## ERR-010 : `test` ne montrait plus l'état des plateformes (2026-12-14)
- **Symptôme** : `hermes -p <profil> gateway status` répond « Gateway is running via the default-profile multiplexer » sans aucune plateforme du profil.
- **Cause racine** : Hermes 1.0 sert tous les profils d'une installation par une seule gateway multiplexée ; l'état par plateforme est dans `$HERMES_HOME/gateway_state.json`, clés `<profil>:<plateforme>`.
- **Correctif** : `gateway_states` lit ce fichier (et celui du profil s'il a sa propre gateway), messages d'erreur masqués.

## ERR-011 : import privé signalé par `hermes plugins validate` (2026-12-14)
- **Symptôme** : `private core imports … tools.py:46 gateway.session_context.session_context_engaged` et `security scan caution: invisible_unicode (mailparse.py:18)`.
- **Cause racine** : fonction hors de l'API publiée de Hermes 1.0 (`hermes_cli/data/plugin_api.json`), importée dans le même `from … import` que `get_session_env` : si elle disparaît, tous les outils sont refusés. Caractères invisibles littéraux dans l'expression régulière qui les retire.
- **Correctif** : seul `get_session_env` est importé, l'autre fonction est lue en option ; expression écrite en échappements (même classe de caractères, vérifiée).
- **Preuve** : `hermes plugins validate` sans avertissement d'import privé ni de caractère invisible ; tests `test_only_published_hermes_imports`, `test_no_invisible_unicode`.

## ERR-012 : notifications de l'agent mail impossibles après `secret telegram` (2026-12-14)
- **Symptôme** : première campagne E-007, tri, étoile et brouillon justes, mais aucune notification ; journal : `[mail-agent] notification impossible : TELEGRAM_BOT_TOKEN ou chat du propriétaire absent`, alors que `status` montre `TELEGRAM_BOT_TOKEN oui`.
- **Cause racine** : Hermes 1.0 fige la portée de secrets d'une plateforme à son démarrage et ne relance que la plateforme dont les variables changent ; le jeton Telegram, enregistré après la boîte (ordre du parcours), restait hors de la portée de la plateforme `mail_inbox`. Le kit 1.0.0 le masquait en redémarrant le conteneur à chaque secret.
- **Correctif** : le plugin lit d'abord ses propres variables (`MAIL_AGENT_*`, `TELEGRAM_*`) dans le `.env` de son profil (`settings._profile_env_value`), puis la portée de Hermes.
- **Preuve** : M9 et M10 (E-007) notifiés avec le classement, le brouillon et l'alerte ; test `test_secret_from_profile_env_first`.

## ERR-013 : « No home channel is set for Mail_Inbox » dans chaque notification (2026-12-14)
- **Symptôme** : notification « Classement : absent », note « 📬 No home channel is set for Mail_Inbox… Type /sethome ».
- **Cause racine** : Hermes 1.0 envoie cette invite à chaque nouvelle session d'une plateforme sans canal d'accueil (`gateway/run_turn_prepare.py`) ; chaque mail ouvre une session. L'invite arrivait par `send()` comme une réponse de l'agent.
- **Correctif** : `MAIL_INBOX_HOME_CHANNEL=owner` posé par `install` ; ce que Hermes y livre part chez le propriétaire sur Telegram.

## ERR-014 : notification « non trié » envoyée avant le tour, juste après une relance (2026-12-14)
- **Symptôme** : mail déposé juste après une relance de la gateway : notification « l'agent n'a pas trié ce mail » à 16:30:06, puis le tri, le brouillon et l'alerte à 16:30:19 ; la fiche finit `triaged`, sans vraie notification.
- **Cause racine** : la gateway accepte le tour et le fait tourner un peu plus tard ; le gestionnaire rend la main sans réponse et Hermes appelle `on_processing_complete(SUCCESS)` avant l'agent. Après le tour, la fin livrée par `send()` tourne hors du contexte du profil : `get_hermes_home()` y nomme le profil par défaut.
- **Correctif** : sans décision ni réponse de l'agent, le mail reste en cours ; la réponse finale de l'agent (`send`) ou le chien de garde le règle. Le plugin prend son propre profil comme maison (`<profil>/plugins/mail-agent/`).
- **Preuve** : M9, déposé aussitôt après la relance de la gateway par `install` : `done`, notifié avec tout le contenu ; tests `test_deferred_turn_notifies_after_the_agent`, `test_home_is_the_profile_holding_the_plugin`.

## ERR-015 : mise à jour du kit sans effet sur l'agent mail (2026-12-14)
- **Symptôme** : `upload` puis `install` d'un kit corrigé : le nouveau code est sur le disque, l'ancien tourne toujours.
- **Cause racine** : la gateway garde le plugin en mémoire ; sans redémarrage du conteneur à chaque secret, plus rien ne le recharge.
- **Correctif** : `install` compare le code du plugin avant et après la copie et relance la gateway seulement s'il a changé.
- **Preuve** : passage 1.0.0 vers 1.1.0 sur le banc : `Nouveau code du plugin : relance de la gateway`, puis tours et notifications du nouveau code.

## ERR-016 : `folders` annonçait absents des dossiers présents (2026-12-14)
- **Symptôme** : serveur à préfixe `INBOX.` (hébergeur mutualisé, comme le Dovecot du banc) : « Dossiers des catégories absents du serveur : … Clients et prospects, … Newsletters » alors que `INBOX.Clients et prospects` existe et que le tri y range bien.
- **Cause racine** : comparaison des noms complets dans `lib/mail_probe.py`, quand le tri utilise `Mailbox.resolve_folder` (nom court, préfixe, séparateur).
- **Correctif** : même résolution que le tri. Défaut antérieur à Hermes 1.0, trouvé par le banc.

## ERR-017 : installation impossible sur un conteneur Hostinger seul (2026-12-14)
- **Symptôme** : conteneur de l'image `ghcr.io/hostinger/hvps-hermes-agent:latest` (Hermes v1.0.3) lancé comme un projet Docker Manager : `detect` le trouve, puis `install` répond `KO Python de Hermes introuvable dans la cible (aucun interpréteur avec le module yaml)`.
- **Cause racine** : les images Hermes 1.0 (officielle et Hostinger) ne livrent que `ruamel.yaml` ; PyYAML n'existe que dans l'image de cellule d'Ottho Hermes VPS, qui l'ajoute. Le kit (et le plugin mail, la sonde IMAP, la collecte sécurité) supposait PyYAML : le banc sur une cellule Ottho le masquait.
- **Correctif** : PyYAML s'il est là, sinon `ruamel.yaml` (chargeur et écriture sûrs) partout ; le Python de Hermes est choisi s'il a l'un des deux.
- **Preuve** : E-008 (installation de l'agent mises à jour et chargement du plugin mail dans le conteneur Hostinger) ; test `test_ruamel_only_like_hermes_images` (sauté si ruamel.yaml est absent du poste).
- **Du premier coup** : prouver chaque cible annoncée (cellule, image Hostinger seule, image officielle), pas seulement la cellule du plugin voisin.

## ERR-018 : 4 tests hors ligne en échec sur un Windows sans mode UTF-8 (2026-12-14)
- **Symptôme** : `python -m unittest discover -s tests` sur Windows : `FAILED (failures=4)` (`test_config_validation`, `test_markers`, `test_cycle`, `test_stale_alert_once_a_day`), sorties lues en `instantan�`, `'VALIDE' not found in ''`. Vert seulement avec `PYTHONUTF8=1` posé à la main.
- **Cause racine** : `run_py` forçait l'UTF-8 chez l'enfant (`PYTHONUTF8=1`) mais lisait sa sortie avec l'encodage local du parent (cp1252 sur Windows).
- **Correctif** : `encoding="utf-8"` dans `run_py` (`tests/test_kits.py`).
- **Preuve** : 31 tests, OK (3 sautés), lancés sur Windows sans `PYTHONUTF8`, à la relecture de la PR.
- **Du premier coup** : lancer les tests exactement comme le README l'écrit, dans un shell sans variable posée.
