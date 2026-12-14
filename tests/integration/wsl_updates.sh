#!/usr/bin/env bash
# Banc d'essai : premiers pas de l'agent mises à jour en mode « local » (en root sur le serveur d'essai).
set -u
SRC="$1"
mkdir -p /root/essai-agents && cd /root/essai-agents || exit 1
bash "$SRC/plugins/agent-updates/scripts/agent-vps.sh" link
bash "$SRC/plugins/agent-updates/scripts/agent-vps.sh" target local
bash .ottho-agents/updates check
bash .ottho-agents/updates upload
bash .ottho-agents/updates run detect
