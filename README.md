# Branch `studio/openldap` — il percorso didattico verso Active Directory

> ⚠️ **Questo non è il progetto principale.** Il lab completo e funzionante — Active Directory
> con Samba, bastion host, firewall default-deny e stack applicativo — vive sul branch
> [`main`](../../tree/main). Questo branch è un **ramo di studio conservato di proposito**.

## Cos'è

Prima di implementare Active Directory, ho costruito un sistema di identità centralizzata con
**OpenLDAP + SSSD**. Non era una tappa obbligata: l'ho fatto perché AD non è un mondo nuovo da
imparare da zero, è **LDAP più altri strati sopra** (Kerberos per l'autenticazione, DNS con i
record SRV per la scoperta dei servizi, SMB per SYSVOL). Capire il livello sotto rende il
livello sopra leggibile invece che magico.

Questo branch è **l'ultimo commit in cui i ruoli LDAP erano ancora in piedi**: il commit
successivo su `main` li rimuove. Non è una ricostruzione a posteriori, è la fotografia del
progetto un istante prima di smontare quel layer.

## Cosa contiene in più rispetto a `main`

| | |
|---|---|
| `ansible/roles/ldap_server/` | OpenLDAP: schema, TLS, utenti e gruppi POSIX, segreti nel vault |
| `ansible/roles/ldap_client/` | SSSD in modalità LDAP, creazione dei gruppi POSIX sui client |
| `ansible/ldap.yml`, `avvio_ldap.sh` | playbook e wrapper del layer LDAP |
| `ansible/group_vars/ldap_servers/` | variabili e vault del gruppo |

I documenti di studio sono in [`ansible/docs/`](ansible/docs/) e restano anche su `main`:

- `percorso_ldap_riepilogo.md` — dalla teoria LDAP all'implementazione come codice
- `ldap-runbook.md` — i comandi eseguiti a mano sulle macchine, prima di automatizzarli
- `teoria_AD.md` — la teoria di AD costruita *a partire* dal modello LDAP già acquisito
- `pratica_AD_samba.md` — il runbook della sessione pratica su Samba AD-DC

## Perché il progetto è passato ad Active Directory

OpenLDAP da solo risolve **chi sei** (la directory), ma non **come lo dimostri** in modo
integrato: restava da mettere in piedi separatamente Kerberos, la scoperta dei servizi via DNS
e la gestione delle macchine come oggetti del dominio. Samba AD-DC fornisce quei pezzi già
montati insieme, ed è ciò che ha reso possibile il **single sign-on** che su `main` permette di
saltare dal bastion ai nodi senza ridigitare credenziali.

Il ramo LDAP non è quindi un tentativo fallito: è il gradino che ha reso comprensibile quello
dopo.

## Nota

Questo branch **non è mantenuto** e non è allineato a `main`: non contiene la fase Terraform
(`terraform/`), né il bastion, né il firewall. Va letto come documentazione di percorso, non
come codice da eseguire.
