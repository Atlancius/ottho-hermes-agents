#!/usr/bin/env bash
# Banc de bout en bout des agents, sur un serveur d'essai où une cellule Hermes tourne déjà (en root).
# Aucun compte réel, aucune clé, aucun coût :
#   banc-imap      serveur IMAP Dovecot de test (TLS, préfixe INBOX., comme un hébergeur mutualisé), alias imap.banc.test
#   banc-modele    faux fournisseur de modèle compatible OpenAI (réponses scriptées), alias modele.banc.test:8080
#   banc-telegram  faux serveur de l'API Bot Telegram (journalise sendMessage), alias api.telegram.org dans le réseau
#                  de la cellule, et 127.0.0.1:443 pour l'hôte (contrôle du jeton par « secret telegram »)
# L'autorité de certification du banc est ajoutée à la cellule (couche du conteneur, perdue s'il est recréé) et à
# l'hôte ; banc_down.sh retire tout. Boîtes camille@, essai@ et academie@example.com, mot de passe généré dans /root/banc-agents/imap-pass (600), jamais affiché.
#   CELL=hermes-organisation bash banc_up.sh
set -eu
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
B=/root/banc-agents
CELL="${CELL:-hermes-organisation}"
NET="$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{println $k}}{{end}}' "$CELL" | grep -v '^$' | grep -v cockpit | head -1)"
[ -n "$NET" ] || { echo "Réseau de la cellule $CELL introuvable" >&2; exit 1; }
install -d -m 700 "$B" "$B/tls" "$B/logs" "$B/imap"
cp "$HERE/faux_modele.py" "$HERE/faux_telegram.py" "$HERE/dovecot.conf" "$HERE/Dockerfile.imap" "$B/"
cd "$B/tls"
if [ ! -f ca.crt ]; then
  printf 'basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n' > ca.ext
  openssl req -new -newkey rsa:2048 -nodes -keyout ca.key -out ca.csr -subj "/CN=Banc agents CA" 2>/dev/null
  openssl x509 -req -in ca.csr -signkey ca.key -out ca.crt -days 30 -extfile ca.ext 2>/dev/null
fi
for n in imap.banc.test api.telegram.org; do
  [ -f "$n.crt" ] && continue
  printf 'subjectAltName=DNS:%s\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid:always\n' "$n" > "$n.ext"
  openssl req -new -newkey rsa:2048 -nodes -keyout "$n.key" -out "$n.csr" -subj "/CN=$n" 2>/dev/null
  openssl x509 -req -in "$n.csr" -CA ca.crt -CAkey ca.key -CAcreateserial -out "$n.crt" -days 30 -extfile "$n.ext" 2>/dev/null
done
chmod 644 ./*.crt ./*.key
[ -f "$B/imap-pass" ] || { python3 -c 'import secrets; print(secrets.token_urlsafe(18))' > "$B/imap-pass"; chmod 600 "$B/imap-pass"; }
# Trois boîtes de test (même mot de passe) : une par campagne, pour que deux agents ne trient jamais la même boîte.
for compte in camille@example.com essai@example.com academie@example.com; do printf '%s:{PLAIN}%s\n' "$compte" "$(cat "$B/imap-pass")"; done > "$B/imap/users"
chmod 644 "$B/imap/users"
docker build -q -t banc-imap:1 -f "$B/Dockerfile.imap" "$B" >/dev/null
IMG="$(docker inspect -f '{{.Config.Image}}' "$CELL")"   # Python de l'image Hermes : rien à télécharger
docker rm -f banc-imap banc-modele banc-telegram >/dev/null 2>&1 || true
docker run -d --name banc-imap --restart unless-stopped --network "$NET" --network-alias imap.banc.test -p 127.0.0.1:19993:993 \
  -v "$B/tls/imap.banc.test.crt:/etc/dovecot/tls/imap.crt:ro" -v "$B/tls/imap.banc.test.key:/etc/dovecot/tls/imap.key:ro" \
  -v "$B/imap/users:/etc/dovecot/users:ro" banc-imap:1 >/dev/null
docker run -d --name banc-modele --restart unless-stopped --network "$NET" --network-alias modele.banc.test -v "$B:/banc" \
  --entrypoint /usr/local/bin/python3 "$IMG" /banc/faux_modele.py /banc/logs/modele.jsonl 8080 >/dev/null
docker run -d --name banc-telegram --restart unless-stopped --network "$NET" --network-alias api.telegram.org -p 127.0.0.1:443:443 \
  -v "$B:/banc" --entrypoint /usr/local/bin/python3 "$IMG" /banc/faux_telegram.py /banc/logs/telegram.jsonl \
  /banc/tls/api.telegram.org.crt /banc/tls/api.telegram.org.key >/dev/null
docker cp "$B/tls/ca.crt" "$CELL:/usr/local/share/ca-certificates/banc-agents-ca.crt"
docker exec "$CELL" update-ca-certificates >/dev/null 2>&1 && echo "Autorité du banc reconnue dans $CELL"
cp "$B/tls/ca.crt" /usr/local/share/ca-certificates/banc-agents-ca.crt && update-ca-certificates >/dev/null 2>&1 && echo "Autorité du banc reconnue sur l'hôte"
grep -q 'api.telegram.org # banc-agents' /etc/hosts || echo '127.0.0.1 api.telegram.org # banc-agents' >> /etc/hosts
sleep 3
docker ps --filter name=banc- --format '{{.Names}} {{.Status}}'
docker exec "$CELL" python3 -c 'import ssl,socket; c=ssl.create_default_context(); s=c.wrap_socket(socket.create_connection(("imap.banc.test",993),10),server_hostname="imap.banc.test"); print("IMAP de test joint depuis la cellule :", s.version())'
docker exec "$CELL" python3 -c 'import urllib.request,json; print("Telegram simulé joint depuis la cellule :", json.load(urllib.request.urlopen("https://api.telegram.org/bot1:x/getMe",timeout=10))["ok"])'
docker exec "$CELL" python3 -c 'import urllib.request; urllib.request.urlopen("http://modele.banc.test:8080/v1/models",timeout=10); print("Modèle simulé joint depuis la cellule")'
