# Scorciatoie per il flusso completo del lab.
# Le due fasi restano comandi distinti perche' hanno cicli di vita diversi:
# le VM si creano una volta, la configurazione si ri-applica di continuo.

.PHONY: help tf-init tf-plan tf-apply ansible-check ansible-all lab-up

help:            ## Elenca i target disponibili
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

tf-init:         ## Inizializza OpenTofu (scarica il provider libvirt)
	cd terraform && tofu init

tf-plan:         ## Mostra cosa cambierebbe nell'infrastruttura (sola lettura)
	cd terraform && tofu plan

tf-apply:        ## FASE 1: crea/aggiorna le VM (solo sull'host che ospita libvirt)
	cd terraform && tofu apply

ansible-check:   ## Prova a vuoto della configurazione, senza modificare nulla
	./ansible/site.sh --check

ansible-all:     ## FASE 2: base -> AD -> stack applicativo -> firewall
	./ansible/site.sh

lab-up: tf-apply ansible-all   ## Dal nulla al lab funzionante (DC escluso: vedi README)
