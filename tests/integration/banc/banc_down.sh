#!/usr/bin/env bash
# Retire le banc de bout en bout : conteneurs de test, autorité du banc (hôte et cellule), redirection de Telegram.
# Le dossier /root/banc-agents (journaux, certificats de test) est gardé pour relecture.
#   CELL=hermes-organisation bash banc_down.sh
CELL="${CELL:-hermes-organisation}"
docker rm -f banc-imap banc-modele banc-telegram >/dev/null 2>&1 && echo "Conteneurs de test retirés"
sed -i '/api.telegram.org # banc-agents/d' /etc/hosts
if [ -f /usr/local/share/ca-certificates/banc-agents-ca.crt ]; then
  mv /usr/local/share/ca-certificates/banc-agents-ca.crt /root/banc-agents/ca-hote.retiree
  update-ca-certificates --fresh >/dev/null 2>&1 && echo "Autorité du banc retirée de l'hôte"
fi
docker exec "$CELL" sh -c 'f=/usr/local/share/ca-certificates/banc-agents-ca.crt; [ -f "$f" ] && mv "$f" /tmp/banc-agents-ca.retiree && update-ca-certificates --fresh >/dev/null 2>&1' \
  && echo "Autorité du banc retirée de $CELL"
