# Fonctions communes aux kits des agents Ottho (copie identique dans chaque plugin, source : shared/kit/lib/common.sh).
# Une « cible » est l'installation Hermes où vit le profil de l'agent :
#   docker : un conteneur Hermes (cellule Ottho Hermes VPS, image Hostinger, conteneur maison) ;
#   native : Hermes installé directement sur le serveur, pour un utilisateur Linux.
# Réglages de l'élève : /etc/ottho-agents/<agent>.json (aucun secret dedans).
# shellcheck shell=bash

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENT="$(cat "$KIT/AGENT")"
CONF_DIR=/etc/ottho-agents
CONF="$CONF_DIR/$AGENT.json"
BACKUPS=/var/backups/ottho-agents

c_ok()   { printf '  \033[32mOK\033[0m %s\n' "$*"; }
c_info() { printf '  .. %s\n' "$*"; }
c_warn() { printf '  \033[33m!!\033[0m %s\n' "$*" >&2; }
fail()   { printf '  \033[31mKO\033[0m %s\n' "$*" >&2; exit 1; }
need_root() { [ "$(id -u)" = 0 ] || fail "À lancer en root (sudo)."; }
need_tty()  { [ -t 0 ] || fail "Commande à taper toi-même dans un terminal (saisie masquée) : ssh -t <serveur> sudo $KIT/agent.sh …"; }

conf_get() { # clé -> valeur (vide si absente)
  [ -f "$CONF" ] || { echo ""; return; }
  python3 -c 'import json,sys; v=json.load(open(sys.argv[1])).get(sys.argv[2]); print("" if v is None else v)' "$CONF" "$1"
}

conf_set() { # clé=valeur… (fusion, fichier 600)
  install -d -m 700 "$CONF_DIR"
  python3 - "$CONF" "$@" <<'PY'
import json, os, sys
path = sys.argv[1]
data = json.load(open(path)) if os.path.exists(path) else {}
for pair in sys.argv[2:]:
    k, _, v = pair.partition("=")
    data[k] = v
tmp = path + ".tmp"
fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(fd, (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode()); os.close(fd)
os.replace(tmp, path)
PY
}

need_conf() {
  [ -f "$CONF" ] && [ -n "$(conf_get kind)" ] && [ -n "$(conf_get profile)" ] \
    || fail "Agent pas encore installé : lance d'abord « agent.sh install --target … --profile … »."
  KIND="$(conf_get kind)"; CONTAINER="$(conf_get container)"; HUSER="$(conf_get user)"
  HROOT="$(conf_get home)"; PROFILE="$(conf_get profile)"; PHOME="$HROOT/profiles/$PROFILE"
  T_PY="$(t_python_find)"
}

valid_profile() { [[ "$1" =~ ^[a-z0-9]{1,31}$ ]] && [ "$1" != default ]; }  # contrainte Hermes

# --- exécution dans la cible ------------------------------------------------------------------------------
native_path() { local h; h="$(getent passwd "$HUSER" | cut -d: -f6)"; echo "$h/.local/bin:$h/.hermes/bin:/usr/local/bin:/usr/bin:/bin"; }
t_exec() { # commande… (sortie standard)
  if [ "$KIND" = docker ]; then docker exec -u "$HUSER" -e HERMES_HOME="$HROOT" "$CONTAINER" "$@"
  else sudo -u "$HUSER" -H env HERMES_HOME="$HROOT" PATH="$(native_path)" "$@"; fi
}
t_exec_i() { # commande… (avec entrée standard)
  if [ "$KIND" = docker ]; then docker exec -i -u "$HUSER" -e HERMES_HOME="$HROOT" "$CONTAINER" "$@"
  else sudo -u "$HUSER" -H env HERMES_HOME="$HROOT" PATH="$(native_path)" "$@"; fi
}
t_hermes() { t_exec hermes -p "$PROFILE" "$@"; }

t_python_find() { # interpréteur Python de Hermes (celui qui lit le YAML et a les modules gateway)
  # Candidats : HERMES_PYTHON (images Docker 1.0), venv de l'image officielle, cible du lanceur « hermes » quand
  # c'est un script shell (image 1.0 : REAL=/opt/hermes/.venv/bin/hermes), puis l'en-tête #! du lanceur
  # (installation native). Le premier qui importe PyYAML ou ruamel.yaml gagne (les images Hermes 1.0, officielle
  # et Hostinger, ne livrent que ruamel.yaml).
  local bin cand real
  bin="$(t_exec sh -c 'command -v hermes' 2>/dev/null || true)"
  [ -n "$bin" ] || fail "Commande hermes introuvable dans la cible."
  real="$(t_exec sh -c 'sed -n "s/^REAL=//p" "$1" 2>/dev/null | head -1' _ "$bin" 2>/dev/null || true)"
  for cand in "$(t_exec sh -c 'printf %s "${HERMES_PYTHON:-}"' 2>/dev/null || true)" /opt/hermes/.venv/bin/python \
      "${real:+$(dirname "$real")/python}" \
      "$(t_exec head -1 "$(t_exec readlink -f "$bin" 2>/dev/null || echo "$bin")" 2>/dev/null | sed -n 's/^#!\s*//p' | awk '{print $1}' || true)"; do
    case "$cand" in */python*) ;; *) continue ;; esac
    t_exec "$cand" -c "$YAML_PROBE" >/dev/null 2>&1 && { echo "$cand"; return; }
  done
  t_exec python3 -c "$YAML_PROBE" >/dev/null 2>&1 && { echo python3; return; }
  fail "Python de Hermes introuvable dans la cible (aucun interpréteur avec PyYAML ou ruamel.yaml)."
}
YAML_PROBE='import importlib.util as u, sys; sys.exit(0 if u.find_spec("yaml") or u.find_spec("ruamel") else 1)'
t_python() { [ -n "${T_PY:-}" ] && echo "$T_PY" || t_python_find; }

t_write() { # chemin mode < contenu : écrit atomiquement dans la cible, propriétaire = utilisateur Hermes
  local path="$1" mode="${2:-600}"
  t_exec_i sh -c 'set -e; d=$(dirname "$1"); mkdir -p "$d"; t="$1.ottho-tmp"; umask 077; cat > "$t"; chmod "$2" "$t"; mv "$t" "$1"' _ "$path" "$mode"
}

t_backup() { # chemin : copie horodatée sur l'hôte avant modification (jamais de suppression)
  local path="$1" stamp dest
  t_exec test -f "$path" 2>/dev/null || return 0
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"; dest="$BACKUPS/$AGENT/$stamp"
  install -d -m 700 "$dest"
  t_exec cat "$path" > "$dest/$(basename "$path")"
  chmod 600 "$dest/$(basename "$path")"
}

gateway_states() { # plateformes du profil vues par sa gateway : « plateforme état [code : message] », une par ligne
  # Hermes 1.0 : une gateway multiplexée sert tous les profils d'une installation (clés « <profil>:<plateforme> »
  # dans $HERMES_HOME/gateway_state.json) ; une gateway propre au profil écrit son propre gateway_state.json.
  { t_exec cat "$HROOT/gateway_state.json" 2>/dev/null || true; printf '\n\x1e\n'
    t_exec cat "$PHOME/gateway_state.json" 2>/dev/null || true; } \
    | python3 -c '
import json, re, sys
profile = sys.argv[1]
rows = {}
for n, part in enumerate(sys.stdin.read().split("\x1e")):
    try:
        data = json.loads(part)
    except ValueError:
        continue
    for key, val in (data.get("platforms") or {}).items():
        if key.startswith(profile + ":"):
            name = key.split(":", 1)[1]
        elif n == 1 and ":" not in key:
            name = key
        else:
            continue
        if not isinstance(val, dict):
            continue
        state, err = val.get("state") or "?", val.get("error_code") or ""
        msg = re.sub(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "[adresse]", str(val.get("error_message") or ""))
        rows[name] = name + " " + state + (" [" + err + " : " + msg[:160] + "]" if err else "")
print("\n".join(rows[k] for k in sorted(rows)))' "$PROFILE" || true
}

wait_platforms() { # secondes plateforme… : attend que chaque plateforme du profil soit « connected » (0) ou rend 1
  local limit="$1" i states p ok; shift
  for i in $(seq 0 5 "$limit"); do
    states="$(gateway_states)"; ok=1
    for p in "$@"; do grep -q "^$p connected" <<<"$states" || ok=0; done
    [ "$ok" = 1 ] && return 0
    [ "$i" -lt "$limit" ] && sleep 5
  done
  return 1
}

gw_run_id() { # identité du processus gateway en service (pid + date de démarrage), vide si inconnue
  t_exec sh -c 'grep -oE "\"(pid|start_time)\": *[0-9]+" "$1" 2>/dev/null | tr -d " \n"' _ "$HROOT/gateway_state.json" 2>/dev/null || true
}

t_restart_gateway() { # relance de la gateway de la cible, puis attente du nouveau processus sorti de « starting » (60 s au plus)
  local before; before="$(gw_run_id)"
  if [ "$KIND" = docker ]; then
    # Relance du seul processus gateway dans le conteneur (Hermes 1.0) ; à défaut, relance du conteneur.
    if t_exec hermes gateway restart >/dev/null 2>&1; then c_info "Gateway Hermes de $CONTAINER relancée…"
    else
      c_info "Redémarrage du conteneur $CONTAINER (gateway Hermes)…"
      docker restart "$CONTAINER" >/dev/null
    fi
    local i; for i in $(seq 1 60); do
      [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null)" = true ] && break
      sleep 3
    done
  else
    if t_hermes gateway restart >/dev/null 2>&1; then c_info "Gateway du profil $PROFILE relancée…"
    else c_warn "Relance la gateway toi-même : sudo -u $HUSER -H hermes -p $PROFILE gateway restart (ou ton service systemd Hermes)"; return 0; fi
  fi
  local n now; for n in $(seq 1 12); do
    sleep 5
    now="$(gw_run_id)"
    [ -n "$now" ] && [ "$now" != "$before" ] \
      && ! t_exec sh -c 'grep -q "\"gateway_state\": *\"starting\"" "$1" 2>/dev/null' _ "$HROOT/gateway_state.json" \
      && { c_ok "Gateway Hermes relancée"; return 0; }
  done
  c_warn "Gateway lente à redémarrer : relance « status » dans une minute (ou « logs 80 »)"
}

t_reload() { # plateforme… : après un changement du .env du profil. Hermes 1.0 relit le .env et relance la seule
  # plateforme concernée, sans toucher aux autres agents ; sinon (Hermes plus ancien, ou plateforme toujours en
  # échec), relance de la gateway. Affiche ensuite l'état réel de chaque plateforme.
  local stale p
  if wait_platforms 60 "$@"; then
    c_ok "Pris en compte par la gateway sans relance : $*"
  else
    # Relance seulement si la gateway n'a pas relu le .env (plateforme absente ou encore « configuration
    # manquante ») ; un refus du serveur (jeton ou mot de passe refusé) s'affiche tel quel.
    stale=0
    for p in "$@"; do
      gateway_states | grep "^$p " | grep -qv "missing" || stale=1
    done
    if [ "$stale" = 1 ]; then t_restart_gateway; wait_platforms 90 "$@" || true; fi
  fi
  local line
  for p in "$@"; do
    line="$(gateway_states | grep "^$p " || echo "$p état inconnu (gateway arrêtée ?)")"
    case "$line" in "$p connected"*) c_ok "Plateforme $line" ;; *) c_warn "Plateforme $line" ;; esac
  done
}

# --- détection ------------------------------------------------------------------------------------------
detect_targets() { # une ligne JSON par installation Hermes trouvée
  if command -v docker >/dev/null 2>&1; then
    docker ps --format '{{.Names}}' | while read -r c; do
      v="$(docker exec "$c" sh -c 'command -v hermes >/dev/null && hermes --version 2>/dev/null | head -1' 2>/dev/null || true)"
      [ -n "$v" ] || continue
      home="$(docker exec "$c" sh -c 'echo "${HERMES_HOME:-}"' 2>/dev/null)"
      [ -n "$home" ] || { docker exec "$c" test -d /opt/data && home=/opt/data; }
      user="$(docker exec "$c" sh -c "stat -c %U '${home:-/opt/data}' 2>/dev/null" || true)"
      profiles="$(docker exec "$c" sh -c "ls '${home:-/opt/data}/profiles' 2>/dev/null | tr '\n' ' '" || true)"
      python3 -c 'import json,sys; print(json.dumps({"kind":"docker","container":sys.argv[1],"version":sys.argv[2],"home":sys.argv[3],"user":sys.argv[4],"profiles":sys.argv[5].split()}, ensure_ascii=False))' \
        "$c" "$v" "${home:-?}" "${user:-?}" "$profiles"
    done
  fi
  getent passwd | awk -F: '$3==0 || $3>=1000 {print $1":"$6}' | while IFS=: read -r u h; do
    [ -d "$h/.hermes" ] || continue
    v="$(sudo -u "$u" -H bash -lc 'hermes --version 2>/dev/null | head -1' 2>/dev/null || true)"
    [ -n "$v" ] || continue
    profiles="$(ls "$h/.hermes/profiles" 2>/dev/null | tr '\n' ' ')"
    python3 -c 'import json,sys; print(json.dumps({"kind":"native","user":sys.argv[1],"version":sys.argv[2],"home":sys.argv[3],"profiles":sys.argv[4].split()}, ensure_ascii=False))' \
      "$u" "$v" "$h/.hermes" "$profiles"
  done
}

# --- installation commune d'un profil --------------------------------------------------------------------
parse_target() { # docker:<conteneur> | native:<utilisateur> -> KIND CONTAINER HUSER HROOT
  local spec="$1"
  case "$spec" in
    docker:*)
      KIND=docker; CONTAINER="${spec#docker:}"
      docker inspect "$CONTAINER" >/dev/null 2>&1 || fail "Conteneur introuvable : $CONTAINER"
      docker exec "$CONTAINER" sh -c 'command -v hermes' >/dev/null 2>&1 || fail "Pas de Hermes dans $CONTAINER"
      HROOT="$(docker exec "$CONTAINER" sh -c 'echo "${HERMES_HOME:-}"')"; [ -n "$HROOT" ] || HROOT=/opt/data
      HUSER="$(docker exec "$CONTAINER" stat -c %U "$HROOT")" ;;
    native:*)
      KIND=native; CONTAINER=""; HUSER="${spec#native:}"
      local h; h="$(getent passwd "$HUSER" | cut -d: -f6)"; [ -n "$h" ] || fail "Utilisateur inconnu : $HUSER"
      HROOT="$h/.hermes"; [ -d "$HROOT" ] || fail "Aucune installation Hermes dans $HROOT"
      sudo -u "$HUSER" -H bash -lc 'command -v hermes' >/dev/null || fail "Commande hermes absente pour $HUSER" ;;
    *) fail "Cible attendue : docker:<conteneur> ou native:<utilisateur> (voir « agent.sh detect »)" ;;
  esac
  T_PY="$(t_python_find)"
}

ensure_profile() { # profil description
  PHOME="$HROOT/profiles/$PROFILE"; PROFILE_NEW=0
  if t_exec test -d "$PHOME"; then
    c_ok "Profil $PROFILE déjà présent : il est complété, rien n'est effacé"
  else
    # Hermes 1.0 : la création passe par la gateway en service et installe d'office les extensions par défaut
    # du catalogue ; leurs outils sont coupés plus loin (lock_toolsets).
    t_exec hermes profile create "$PROFILE" --no-alias --description "$2" >/dev/null \
      || fail "Création du profil $PROFILE impossible (hermes profile create)"
    PROFILE_NEW=1
    c_ok "Profil $PROFILE créé"
  fi
}

soul_migrate() { # avant d'enregistrer un nouveau profil : rattache l'empreinte SOUL.md d'un kit 1.0.0 à son profil
  if [ -n "$(conf_get soul_sha)" ] && [ -z "$(conf_get soul_profile)" ] && [ -n "$(conf_get profile)" ]; then
    conf_set "soul_profile=$(conf_get profile)"
  fi
}

apply_profile() { # fichier JSON de spécification (voir lib/profile_apply.py)
  local spec="$1" py
  t_backup "$PHOME/config.yaml"
  py="$(t_python)"
  t_exec_i "$py" - "$(cat "$spec")" < "$KIT/lib/profile_apply.py" || fail "Application des réglages du profil en échec"
}

install_soul() { # gabarit -> SOUL.md (conservé s'il a été modifié à la main depuis la dernière installation)
  # L'empreinte retenue vaut pour un seul profil (soul_profile) : un profil neuf reçoit toujours le SOUL.md de
  # l'agent, même si Hermes 1.0 y a déjà écrit son SOUL.md par défaut à la création.
  local tpl="$1" want want_sha cur_sha last_sha
  want="$(python3 "$KIT/lib/render.py" "$tpl" "$CONF")"
  want_sha="$(printf '%s' "$want" | sha256sum | cut -c1-16)"
  cur_sha="$(t_exec cat "$PHOME/SOUL.md" 2>/dev/null | sha256sum | cut -c1-16)"
  last_sha="$(conf_get soul_sha)"
  [ "$(conf_get soul_profile)" = "$PROFILE" ] || last_sha=""
  if [ "$cur_sha" = "$want_sha" ]; then conf_set "soul_sha=$want_sha" "soul_profile=$PROFILE"; return 0; fi
  if [ "${PROFILE_NEW:-0}" = 1 ] || [ -z "$last_sha" ] || [ "$cur_sha" = "$last_sha" ] || [ "${FORCE_SOUL:-0}" = 1 ] \
      || ! t_exec test -s "$PHOME/SOUL.md"; then
    t_backup "$PHOME/SOUL.md"
    printf '%s' "$want" | t_write "$PHOME/SOUL.md" 644
    conf_set "soul_sha=$want_sha" "soul_profile=$PROFILE"
    c_ok "SOUL.md écrit"
  else
    c_warn "SOUL.md modifié à la main : conservé (--force-soul pour le remplacer, une copie est gardée dans $BACKUPS)"
  fi
}

secret_set() { # VARIABLE (valeur sur stdin, jamais en argument) -> .env du profil
  local py; py="$(t_python)"
  t_backup "$PHOME/.env"
  t_exec_i "$py" -c '
import os, re, sys
name, path = sys.argv[1], sys.argv[2]
value = sys.stdin.readline().rstrip("\r\n")
if not value:
    sys.exit("saisie vide : rien n a change")
if "\x27" not in value:
    quoted = "\x27" + value + "\x27"
elif "${" not in value:
    quoted = "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
else:
    sys.exit("valeur contenant a la fois une apostrophe et ${ : choisis-en une autre")
lines = open(path).read().splitlines() if os.path.exists(path) else []
lines = [l for l in lines if not re.match(re.escape(name) + r"=", l)] + [name + "=" + quoted]
fd = os.open(path + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(fd, ("\n".join(lines) + "\n").encode()); os.close(fd)
os.replace(path + ".tmp", path)
' "$1" "$PHOME/.env"
}

secret_present() { # VARIABLE -> oui/non (jamais la valeur)
  t_exec sh -c 'grep -q "^$1=..*" "$2" 2>/dev/null && echo oui || echo non' _ "$1" "$PHOME/.env"
}

ask_hidden() { # invite -> REPLY_SECRET
  local a
  printf '%s : ' "$1" >/dev/tty; IFS= read -rs a </dev/tty; printf '\n' >/dev/tty
  [ -n "$a" ] || fail "Saisie vide : rien n'a été modifié."
  REPLY_SECRET="$a"
}

telegram_secret() { # jeton du bot + identifiants autorisés -> .env du profil
  need_tty
  echo "Bot Telegram de l'agent : crée-le avec @BotFather (/newbot), puis colle ici la ligne complète du jeton."
  ask_hidden "Jeton du bot (ne s'affiche pas)"
  local tok="$REPLY_SECRET"; REPLY_SECRET=""
  [[ "$tok" =~ ^[0-9]{6,12}:[A-Za-z0-9_-]{30,}$ ]] || fail "Format attendu : <chiffres>:<35 caractères> (la ligne donnée par @BotFather)."
  local me; me="$(printf 'url = "https://api.telegram.org/bot%s/getMe"\n' "$tok" | curl -sS --max-time 15 -K - 2>/dev/null || true)"
  python3 -c 'import json,sys; d=json.loads(sys.argv[1] or "{}"); sys.exit(0 if d.get("ok") else 1)' "$me" \
    || fail "Telegram ne reconnaît pas ce jeton (révoqué ou mal copié)."
  local uname; uname="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["result"]["username"])' "$me")"
  printf 'Ton identifiant Telegram numérique (demande-le à @userinfobot ; plusieurs : séparés par des virgules) : ' >/dev/tty
  local ids; IFS= read -r ids </dev/tty
  [[ "$ids" =~ ^[0-9]{4,15}(,[0-9]{4,15})*$ ]] || fail "Identifiant(s) invalide(s) : uniquement des chiffres, séparés par des virgules."
  printf '%s\n' "$tok" | secret_set TELEGRAM_BOT_TOKEN
  printf '%s\n' "$ids" | secret_set TELEGRAM_ALLOWED_USERS
  printf '%s\n' "${ids%%,*}" | secret_set TELEGRAM_HOME_CHANNEL
  tok=""
  c_ok "Bot @$uname enregistré ; seuls $ids peuvent lui parler"
  t_reload telegram
}

model_secret() { # VARIABLE de clé de fournisseur
  need_tty
  local var="${1:?variable attendue, ex. OPENROUTER_API_KEY}"
  [[ "$var" =~ ^[A-Z][A-Z0-9_]{2,40}$ ]] || fail "Nom de variable invalide : $var"
  # Hostinger AI Router : depuis Hermes 1.0, seul AI_ROUTER_API_KEY est lu dans le .env d'un profil.
  if [ "$var" = NEXOS_API_KEY ]; then var=AI_ROUTER_API_KEY; c_info "NEXOS_API_KEY est enregistrée sous AI_ROUTER_API_KEY (nom lu par Hermes 1.0)"; fi
  ask_hidden "Valeur de $var (ne s'affiche pas)"
  printf '%s\n' "$REPLY_SECRET" | secret_set "$var"; REPLY_SECRET=""
  c_ok "$var enregistrée dans le .env du profil $PROFILE"
  t_restart_gateway
}

model_login() { # fournisseur OAuth (ex. openai-codex)
  need_tty
  local prov="${1:?fournisseur attendu, ex. openai-codex}"
  if [ "$KIND" = docker ]; then docker exec -it -u "$HUSER" -e HERMES_HOME="$HROOT" "$CONTAINER" hermes -p "$PROFILE" auth add "$prov" --type oauth --no-browser
  else sudo -u "$HUSER" -H env HERMES_HOME="$HROOT" PATH="$(native_path)" hermes -p "$PROFILE" auth add "$prov" --type oauth --no-browser; fi
}

# --- périmètre des outils (Hermes 1.0) -------------------------------------------------------------------------
# Hermes 1.0 installe d'office les extensions par défaut du catalogue dans chaque profil créé (ex. Hermes Mobile,
# toolset mobile_device) et active leurs toolsets sur toutes les plateformes, même avec platform_toolsets fixé.
# Le kit raisonne donc en liste d'autorisation : tout toolset présent hors liste va dans agent.disabled_toolsets
# (refus global, appliqué en dernier par Hermes), puis le résultat est relu et prouvé.
toolsets_of() { # plateforme -> « nom état » par toolset (intégrés et extensions), lus dans « hermes tools list »
  t_hermes tools list --platform "$1" 2>/dev/null \
    | LC_ALL=C sed -n -E 's/^[[:space:]]*(✓|✗)[[:space:]]+(enabled|disabled)[[:space:]]+([A-Za-z0-9_.:-]+).*/\3 \2/p' || true
}

toolsets_outside() { # « autorisés » plateforme… -> toolsets présents hors liste, un par ligne
  local allowed=" $1 " p name; shift
  for p in "$@"; do toolsets_of "$p"; done | while read -r name _; do
    case "$allowed" in *" $name "*) ;; *) echo "$name" ;; esac
  done | sort -u
}

perimeter_check() { # « autorisés » plateforme… : affiche les toolsets actifs ; code 1 si l'un sort du périmètre
  local allowed=" $1 " p on name out bad=0; shift
  for p in "$@"; do
    on="$(toolsets_of "$p" | awk '$2 == "enabled" {print $1}' | tr '\n' ' ')"
    if [ -z "$on" ]; then c_warn "Outils actifs ($p) illisibles : hermes -p $PROFILE tools list --platform $p"; continue; fi
    out=""
    for name in $on; do case "$allowed" in *" $name "*) ;; *) out+=" $name" ;; esac; done
    if [ -n "$out" ]; then c_warn "Outils hors périmètre actifs ($p) :$out"; bad=1
    else c_ok "Outils actifs ($p) : ${on% }"; fi
  done
  return "$bad"
}

deny_check() { # preuve que la liste deny du kit est appliquée : Hermes refuse la lecture du .env du profil
  local out
  out="$(t_hermes approvals test -- cat "$PHOME/.env" 2>&1 || true)"
  if grep -q "user-deny" <<<"$out"; then c_ok "Liste deny active : « cat .env » refusé par Hermes (user-deny)"
  else c_warn "Liste deny non prouvée : hermes -p $PROFILE approvals test -- cat $PHOME/.env"; fi
}

t_logs() { # N : dernières lignes du journal de la cible, adresses mail et jetons masqués
  local n="${1:-120}"
  [[ "$n" =~ ^[0-9]{1,4}$ ]] || n=120
  {
    if [ "$KIND" = docker ]; then docker logs --tail "$n" "$CONTAINER" 2>&1
    else journalctl --no-pager -n "$n" -o cat _UID="$(id -u "$HUSER")" 2>/dev/null || echo "journal indisponible pour $HUSER"; fi
  } | sed -E \
      -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/[adresse]/g' \
      -e 's/[0-9]{6,12}:[A-Za-z0-9_-]{30,}/[jeton]/g' \
      -e 's/(sk|key|token|bearer|password)([-_ =:"]+)[A-Za-z0-9._-]{12,}/\1\2[masqué]/Ig'
}
