# Décisions (ADR) — Ottho Hermes Agents

## ADR-001 — Un dépôt, une marketplace `ottho-agents`, trois plugins (2026-11-17)

- **Contexte** : trois agents à partager sur la marketplace Ottho Academy, à côté du plugin `ottho-hermes-vps` (marketplace `ottho`).
- **Décision** : un dépôt, marketplace `ottho-agents`, plugins `agent-mail`, `agent-updates`, `agent-securite`, chacun autonome (une fiche marketplace par agent). Les fichiers communs vivent dans `shared/` et sont recopiés par `scripts/sync_shared.py` ; un test échoue si une copie diverge.
- **Écartées** : un seul plugin à trois agents (une seule fiche, installation de tout pour un seul besoin) ; ajout dans `ottho-hermes-vps` (alourdit le parcours d'installation, cycle de version commun) ; nom de marketplace `ottho` (collision avec celle d'Ottho Hermes VPS chez l'élève).

## ADR-002 — Agents de veille sans root : collecte hôte en lecture seule (2026-11-17)

- **Contexte** : en production chez l'auteur, les agents de veille disposent d'un canal root dont chaque commande est validée par un humain. Les règles d'Ottho Hermes VPS interdisent tout root aux agents des élèves.
- **Décision** : un collecteur root (`collect.py`, bibliothèque standard, timer systemd) dépose un instantané stable dans le profil ; l'agent n'a ni terminal ni root (toolsets coupés + hook `ottho_perimeter.py` fail-closed), il propose les commandes que l'élève tape.
- **Écartées** : reproduire ce canal root (surface d'attaque, complexité, contraire aux règles du kit élève) ; donner `docker`/`sudo` à l'agent (inacceptable).
- **Conséquence** : seule action d'écriture de la collecte : `apt-get update` (cache), désactivable (`set apt_refresh=non`).

## ADR-003 — Mode moniteur natif de Hermes, repli script + [SILENT] (2026-11-17)

- **Contexte** : vérifié sur Hermes v0.22.2 : `cron create` accepte `--monitor-script` (le modèle n'est pas appelé si la sortie est identique) et `--script` n'accepte qu'un nom de fichier relatif à `<profil>/scripts/`.
- **Décision** : veille = `--monitor-script monitor.py` (sortie stable : état de la collecte + instantané) ; revue hebdomadaire = `--script review.py`. Repli automatique `--script watch.py` (écart calculé par le kit, `NO_CHANGE` → `[SILENT]`) si `--monitor-script` est absent de l'aide.
- **Écartées** : `--script` seul partout (le modèle tourne à chaque échéance, coût) ; `--no-agent` (plus d'analyse).

## ADR-004 — Agent mail générique dérivé de l'agent mail de production (2026-11-17)

- **Décision** : même plugin (IMAP IDLE, une session par mail, outils liés au mail de la session, jamais d'envoi), rendu générique : marques et registres définis dans `mail-agent.yaml`, propriétaire nommé, serveur IMAP au choix, relais de transfert configurables, base de connaissances = dossier Markdown copié dans le profil (`knowledge-sync`) avec exclusion `private: true`, faits dictés (`owner_fact_*`). Noms : plateforme `mail_inbox`, toolset `mail_agent`, en-tête `X-Mail-Agent-Ref`, variables `MAIL_AGENT_*`.
- **Écartées** : montage d'un coffre Obsidian en volume (exige de modifier le compose de la cellule) ; OAuth Google/Microsoft (hors périmètre v1).

## ADR-005 — Cible détectée, jamais supposée (2026-11-17)

- **Décision** : `agent.sh detect` liste les conteneurs qui contiennent `hermes` et les installations natives (`~/.hermes`) ; l'élève choisit `docker:<conteneur>` ou `native:<utilisateur>`. Le profil est créé par `hermes profile create` (modèle hérité de la cellule) ou complété s'il existe ; rien n'est effacé, chaque fichier remplacé est sauvegardé dans `/var/backups/ottho-agents/`.
- **Écartée** : imposer la topologie Ottho Hermes VPS (exclurait les images Hostinger et les installations maison).

## ADR-006 : Périmètre des outils en liste d'autorisation (Hermes 1.0, 2026-12-14)

- **Contexte** : Hermes 1.0 installe d'office les extensions par défaut du catalogue dans chaque profil créé (sur le banc : `google`, `hermes-mobile-app-connector`, `qqbot`, `weixin`) et active leurs toolsets sur toutes les plateformes, même quand `platform_toolsets` est fixé (règle `_enabled_plugin_toolsets` : une extension est active par défaut tant qu'elle n'est pas « connue » de la plateforme). Le toolset `mobile_device` était actif dans la conversation Telegram des trois agents, et le nouveau toolset intégré `connections` actif pour les agents de veille (ERR-008).
- **Décision** : chaque agent a sa liste d'autorisation (mail : `mail_agent memory` ; veille : `web file skills todo memory session_search clarify`). À l'installation, le kit lit tous les toolsets présents (`hermes -p <profil> tools list --platform …`, intégrés et extensions), ajoute à `agent.disabled_toolsets` tout ce qui sort de la liste (refus global, appliqué en dernier par Hermes), puis relit les toolsets actifs : `install` échoue si l'un sort du périmètre, `test` le signale. Une mise à jour de Hermes qui ajoute une extension se corrige en relançant `install`.
- **Écartées** : compléter la liste fixe de refus (une prochaine extension par défaut passerait) ; désactiver ou retirer les extensions par défaut du profil (couvre les extensions, pas les nouveaux toolsets intégrés comme `connections`, et touche à ce que l'élève a pu installer) ; `known_plugin_toolsets` (sémantique interne de Hermes, une extension inconnue reste active).

## ADR-007 : Secrets pris en compte sans redémarrer la cellule (Hermes 1.0, 2026-12-14)

- **Contexte** : le kit 1.0.0 redémarrait le conteneur entier après chaque secret (`docker restart`), ce qui coupe tous les agents de la cellule et relance l'entrée de l'image. Hermes 1.0 relit le `.env` d'un profil et relance la seule plateforme concernée (prouvé sur le banc : `mail_inbox` passe de `fatal` à `connected` en 13 s, même processus gateway).
- **Décision** : après un secret, le kit attend 60 s que la plateforme soit `connected` dans `gateway_state.json`. Si la gateway n'a pas relu le `.env` (plateforme absente ou encore « configuration manquante »), relance douce du seul processus gateway (`hermes gateway restart` dans le conteneur), `docker restart` en dernier recours. Un refus du serveur (jeton ou mot de passe refusé) s'affiche tel quel, sans relance inutile. `test` et `status` lisent aussi `gateway_state.json` : `hermes -p <profil> gateway status` d'une gateway multiplexée n'affiche plus les plateformes du profil.
- **Écartées** : garder `docker restart` (coupe les autres agents, relance l'entrée de l'image Hostinger) ; ne jamais relancer (un Hermes plus ancien ne relit pas le `.env`).
- **Conséquence** : plus rien ne recharge le code du plugin mail après une mise à jour du kit ; `install` relance la gateway quand ce code change (ERR-015).

## ADR-008 : Outils de l'agent mail présentés directement au modèle (Hermes 1.0, 2026-12-14)

- **Contexte** : Hermes 1.0 place par défaut les outils d'une extension derrière la recherche d'outils (`tool_search`, `tool_describe`, `tool_call`). Le modèle de l'agent mail ne recevait que ces trois outils (ERR-007) alors que sa procédure nomme `mail_triage`, `mail_save_draft`, `mail_notify`.
- **Décision** : `tools.tool_search.enabled: off` dans le profil mail (20 outils, tous utiles à chaque tour). Les agents de veille gardent le réglage de Hermes (leurs outils sont intégrés).
- **Écartée** : réécrire la procédure pour passer par `tool_call` (tours plus longs, plus d'erreurs de modèle, aucun gain pour 20 outils).

## ADR-009 : Banc de bout en bout sans compte réel (2026-12-14)

- **Contexte** : la preuve de l'agent mail exige une boîte IMAP, un modèle et Telegram ; aucun compte réel ni coût n'est permis sur le banc.
- **Décision** : `tests/integration/banc/` : serveur Dovecot de test (TLS, préfixe `INBOX.` et séparateur `.` comme un hébergeur mutualisé), faux fournisseur de modèle compatible OpenAI (réponses scriptées, journal des outils reçus), faux serveur de l'API Bot Telegram (journal de `sendMessage`), alias du réseau Docker de la cellule et autorité de certification du banc, retirés par `banc_down.sh`. `e2e.sh` déroule le parcours de l'élève : clone Linux du dépôt, PC qui joint le VPS en SSH (compte sudo), secrets tapés dans un pseudo-terminal.
- **Limites** : la plateforme Telegram de la gateway cherche les adresses de Telegram par DNS sur HTTPS et joint le vrai service : avec un jeton factice elle reste `fatal (telegram_auth_error)` ; seules les notifications de l'agent mail (envoyées par le plugin) arrivent au faux Telegram. Le jugement réel d'un modèle n'est pas testé (réponses scriptées).

## ADR-010 : Le plugin mail lit ses secrets et sa configuration dans son propre profil (2026-12-14)

- **Contexte** : sous la gateway multiplexée de Hermes 1.0, la portée de secrets d'une plateforme est figée à son démarrage (jeton Telegram enregistré ensuite invisible) et certains rappels tournent hors du contexte du profil, où `get_hermes_home()` et l'environnement désignent le profil par défaut, qui peut porter le bot d'un autre agent (ERR-012, ERR-014).
- **Décision** : le plugin installé dans `<profil>/plugins/mail-agent/` prend ce profil comme maison ; ses propres variables (`MAIL_AGENT_*`, `TELEGRAM_*`) sont lues d'abord dans le `.env` de ce profil (format écrit par le kit), puis par `get_scoped_secret`.
- **Écartées** : relancer la gateway après chaque secret (coupe les autres agents) ; déclarer le jeton Telegram comme variable requise de `mail_inbox` (la plateforme ne démarrerait plus sans bot, alors que le tri peut tourner sans) ; garder `get_scoped_secret` seul (un rappel hors portée lirait l'environnement du profil par défaut).
