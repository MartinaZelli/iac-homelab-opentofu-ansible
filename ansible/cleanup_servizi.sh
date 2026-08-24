#!/bin/bash
set -euo pipefail

# Rende lo script indipendente dalla directory da cui viene lanciato: tutto
# (ansible.cfg, .env, i playbook) e' relativo a QUESTA directory. Serve perche'
# Ansible NON risale le directory padre alla ricerca di ansible.cfg: lo cerca
# solo in $ANSIBLE_CONFIG, nella CWD, in ~/ e in /etc/ansible/.
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 1. Verifica che i file necessari esistano
if [ ! -f .env ]; then
    echo "Errore: file .env non trovato!"
    exit 1
fi

# 2. Esporta le variabili dal file .env
# Usiamo -a per esportare automaticamente le variabili caricate
set -a
source .env
set +a

# 3. Lancio di Ansible puntando al playbook di cleanup
# Usiamo il flag --diff per vedere esattamente cosa viene rimosso
echo "Avvio la procedura di cleanup..."
ansible-playbook --private-key "$PRIVATE_KEY_PATH" cleanup_servizi.yml "$@"
