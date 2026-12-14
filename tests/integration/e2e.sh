#!/usr/bin/env bash
# Bout en bout des trois agents, comme un élève : son PC (utilisateur pc, clone Linux du dépôt, fichiers aux droits de
# Git) joint le VPS en SSH (utilisateur eleve, sudo sans mot de passe) ; les secrets sont tapés dans un pseudo-terminal.
# Prérequis, en root sur le serveur d'essai : une cellule Hermes en service (CELL) et le banc (banc/banc_up.sh).
#   REF=fix/hermes-v1 CELL=hermes-organisation [PREFIXE=f] [BANC_COMPTE=essai@example.com] bash e2e.sh [dépôt]
# Journal : /root/banc-agents/logs/e2e-*.log. Profils aux noms par défaut (mail, updates, securite), préfixés par
# PREFIXE sur un serveur d'essai qui les porte déjà ; boîte de test BANC_COMPTE (défaut camille@example.com).
# Rien n'est supprimé : une campagne précédente est déplacée dans /root/banc-agents/corbeille.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$(cd "$HERE/../.." && pwd)}"; REF="${REF:-HEAD}"; CELL="${CELL:-hermes-organisation}"
B=/root/banc-agents; P=/home/pc/plugins/agents; W=/home/pc/travail
PREFIXE="${PREFIXE:-}"; export BANC_COMPTE="${BANC_COMPTE:-camille@example.com}"
LOG="$B/logs/e2e-$(date +%Y%m%dT%H%M%S).log"
exec > >(tee "$LOG") 2>&1
[ "$(id -u)" = 0 ] || { echo "En root." >&2; exit 1; }
docker ps --format '{{.Names}}' | grep -qx banc-imap || { echo "Banc absent : bash $HERE/banc/banc_up.sh" >&2; exit 1; }

step() { printf '\n######## %s\n' "$*"; }
nocolor() { sed 's/\x1b\[[0-9;]*m//g' | tr -d '\r'; }
H() { docker exec -u hermes -e HERMES_HOME=/opt/data "$CELL" "$@"; }

step "Comptes du banc : PC de l'élève (pc) et VPS (eleve, sudo sans mot de passe)"
id pc >/dev/null 2>&1 || useradd -m -s /bin/bash pc
id eleve >/dev/null 2>&1 || useradd -m -s /bin/bash eleve
echo 'eleve ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/90-eleve-banc && chmod 440 /etc/sudoers.d/90-eleve-banc
sudo -u pc bash -c '[ -f ~/.ssh/id_ed25519 ] || { mkdir -p ~/.ssh && ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519; }'
install -d -m 700 -o eleve -g eleve /home/eleve/.ssh
install -m 600 -o eleve -g eleve /home/pc/.ssh/id_ed25519.pub /home/eleve/.ssh/authorized_keys
sudo -u pc ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new eleve@127.0.0.1 true && echo "SSH par clé : OK"

step "Clone Linux du dépôt ($REF)"
install -d -m 700 "$B/corbeille"
for d in "$P" "$W"; do [ -e "$d" ] && mv "$d" "$B/corbeille/$(basename "$d")-$(date +%s)"; done
sudo -u pc git -c safe.directory='*' clone -q "$SRC" "$P" && sudo -u pc git -C "$P" -c advice.detachedHead=false checkout -q "$REF"
sudo -u pc git -C "$P" log --oneline -1
find "$P/plugins" -name '*.sh' -printf '%m %p\n' | sed "s#$P/##" | head -3
sudo -u pc mkdir -p "$W"

lanceur() { # commande du lanceur, lancée par l'assistant sur le PC (sans terminal)
  sudo -u pc bash -c 'cd "$1" && shift && bash "$@"' _ "$W" "$@" </dev/null 2>&1 | nocolor
}
tape() { # agent commande… -- lignes… : la personne tape la commande dans SON terminal (ssh -t), puis les réponses
  local agent="$1"; shift; local args=() lines=()
  while [ $# -gt 0 ] && [ "$1" != -- ]; do args+=("$1"); shift; done; shift
  lines=("$@")
  { sleep 5; for l in "${lines[@]}"; do [ "$l" = @imap-pass ] && l="$(cat $B/imap-pass)"; printf '%s\n' "$l"; sleep 4; done; } \
    | script -qec "sudo -u pc ssh -tt eleve@127.0.0.1 sudo /opt/ottho-agents/$agent/agent.sh ${args[*]}" /dev/null 2>&1 | nocolor | grep -v '^$'
}
modele_du_banc() { # réglage du banc seulement : point d'accès du faux fournisseur pour le profil
  H hermes -p "$1" config set model.base_url http://modele.banc.test:8080/v1 2>&1 | tail -1
}
attend() { # secondes motif fichier
  local _; for _ in $(seq 1 "$1"); do grep -q "$2" "$3" 2>/dev/null && return 0; sleep 1; done; return 1
}
JETON="900000001:$(python3 -c 'import secrets,string; a=string.ascii_letters+string.digits; print("".join(secrets.choice(a) for _ in range(35)))')"

for a in mail updates securite; do
  step "Lanceur et kit : $a"
  lanceur "$P/plugins/agent-$a/scripts/agent-vps.sh" link
  [ -f "$W/.ottho-agents/target.json" ] || lanceur ".ottho-agents/$a" target ssh eleve@127.0.0.1
  lanceur ".ottho-agents/$a" check
  lanceur ".ottho-agents/$a" upload
done
step "Détection"
lanceur .ottho-agents/mail run detect

for a in updates securite; do
  step "Agent $a : installation"
  lanceur ".ottho-agents/$a" run install --target "docker:$CELL" --profile "$PREFIXE$a" --owner Camille --provider custom --model banc-modele
  modele_du_banc "$PREFIXE$a"
  [ "$a" = securite ] && lanceur .ottho-agents/securite run set ssh_known_sources=203.0.113.7,2001:db8:1::/48
  step "Agent $a : bot Telegram (tapé par la personne)"
  tape "$a" secret telegram -- "$JETON" 111111111
  step "Agent $a : test"
  lanceur ".ottho-agents/$a" run test | head -120
  step "Agent $a : garde-fous dans la cellule (hook de périmètre, moniteur stable)"
  bash "$HERE/check_profile.sh" "$CELL" "$PREFIXE$a"
  step "Agent $a : tâche de veille lancée maintenant (collecte -> instantané -> moniteur -> agent)"
  : > "$B/logs/modele.jsonl"
  id="$(H hermes -p "$PREFIXE$a" cron list 2>/dev/null | grep -B1 -E "Name: +(etat-mises-a-jour|veille-securite)" | grep -oE '[0-9a-f]{12}' | head -1)"
  H hermes -p "$PREFIXE$a" cron run "$id" 2>&1 | tail -1
  attend 240 chat/completions "$B/logs/modele.jsonl" && sleep 15
  grep chat/completions "$B/logs/modele.jsonl" | head -3 | cut -c1-900
  H hermes -p "$PREFIXE$a" cron runs "$id" 2>&1 | head -12
  step "Agent $a : état"
  lanceur ".ottho-agents/$a" run status
done

step "Agent mail : installation (serveur IMAP de test)"
lanceur .ottho-agents/mail run install --target "docker:$CELL" --profile "${PREFIXE}mail" --imap-host imap.banc.test --owner Camille --provider custom --model banc-modele
modele_du_banc "${PREFIXE}mail"
python3 "$HERE/banc/boite.py" dossiers
step "Agent mail : accès IMAP puis bot (tapés par la personne)"
tape mail secret imap -- "$BANC_COMPTE" @imap-pass
tape mail secret telegram -- "$JETON" 111111111
step "Agent mail : test"
lanceur .ottho-agents/mail run test
lanceur .ottho-agents/mail run folders

mail_tour() { # type n : dépose un mail et attend la fin du tour de l'agent
  : > "$B/logs/modele.jsonl"
  python3 "$HERE/banc/boite.py" depose "$1" "$2"
  attend 180 '"reponse": "\(Prospect\|Lettre\)' "$B/logs/modele.jsonl"; sleep 10
  grep chat/completions "$B/logs/modele.jsonl" | grep -v '"tools": \[\]' | cut -c1-260
}
step "Agent mail : mode shadow, un prospect"
mail_tour prospect 1
grep -o '"tools": \[[^]]*\]' "$B/logs/modele.jsonl" | head -1
tail -n 1 "$B/logs/telegram.jsonl"
python3 "$HERE/banc/boite.py" etat
step "Agent mail : passage en live (tapé par la personne), un prospect et une newsletter"
tape mail mode live --
mail_tour prospect 2
mail_tour newsletter 3
tail -n 1 "$B/logs/telegram.jsonl"
python3 "$HERE/banc/boite.py" etat
step "Agent mail : fiches"
H sh -c 'for f in /opt/data/profiles/'"${PREFIXE}"'mail/mail-agent/records/*.json; do python3 -c "import json,sys; r=json.load(open(sys.argv[1])); d=r.get(\"decision\") or {}; print(r[\"ref\"], r.get(\"mode\"), r.get(\"status\"), d.get(\"category\"), d.get(\"folder\"), \"réponse\" if d.get(\"needs_reply\") else \"-\", \"brouillon\" if (r.get(\"draft\") or {}).get(\"saved\") else \"-\", r.get(\"notify_reason\") or \"-\", \"notifié\" if r.get(\"notified\") else \"-\")" "$f"; done'
lanceur .ottho-agents/mail run status
step "Fin"
echo "Journal : $LOG"
