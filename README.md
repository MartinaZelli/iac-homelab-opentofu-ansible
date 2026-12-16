# Homelab IaC — Active Directory, bastion host e stack applicativo

Un laboratorio **Infrastructure as Code** che costruisce da zero, in modo riproducibile, una
rete di macchine Linux con **autenticazione centralizzata** (Active Directory via Samba),
**accesso mediato da un bastion host**, **firewall default-deny** su ogni nodo e un'applicazione
web a tre livelli dietro un load balancer.

Il progetto è in **due fasi**, ed è questo il suo punto: `terraform/` fa *nascere* le macchine,
`ansible/` le fa *diventare* un'infrastruttura.

```mermaid
flowchart LR
    TF["<b>terraform/</b><br/>OpenTofu + libvirt"] -->|"7 VM vuote<br/>IP, MAC, rete, cloud-init"| ANS["<b>ansible/</b><br/>7 ruoli"]
    ANS -->|"dominio AD, join, SSO<br/>firewall, MySQL, menu, HAProxy"| OUT["infrastruttura<br/>funzionante"]
```

---

## L'architettura

Le frecce indicano **chi apre la connessione**, non il flusso dei dati: le risposte
viaggiano dentro la stessa connessione TCP e non sono disegnate. È la stessa logica del
firewall — `ufw` accetta i pacchetti di ritorno perché appartengono a una connessione già
`ESTABLISHED`, ed è per questo che al lab bastano regole in solo ingresso.

Tre flussi, tre tratti: sottile = accesso amministrativo (SSH), spesso = traffico
dell'applicazione, tratteggiato = interrogazioni al dominio.

```mermaid
flowchart LR
    PC["<b>Il tuo PC</b><br/><i>utente di dominio</i>"]
    B["<b>bastion</b> · .78<br/><i>unica porta SSH</i>"]
    LB["<b>menu-lb</b> · .75<br/>HAProxy"]
    APP["<b>menu-app</b> · .72<br/>menu backend + frontend / Docker"]
    DB["<b>menu-db</b> · .73<br/>MySQL / Docker"]
    DC["<b>dc1</b> · .77<br/>Samba AD-DC<br/><i>DNS + Kerberos</i>"]

    PC -->|"SSH · login AD"| B
    B -->|"SSH · SSO Kerberos"| LB
    B -->|SSH| APP
    B -->|SSH| DB
    B -->|SSH| DC

    PC ==>|"HTTP · porta frontend"| LB
    LB ==>|"HTTP · porta app"| APP
    APP ==>|"MySQL · 3306"| DB

    B -.-> DC
    LB -.-> DC
    APP -.-> DC
    DB -.-> DC

    linkStyle 5,6,7 stroke-width:3px
```

Da leggere così: **il bastion protegge l'accesso amministrativo, non il traffico
applicativo.** Per entrare in una macchina si passa da lì e solo da lì — il DC compreso.
Ma le pagine web le serve HAProxy, il cui frontend è aperto alla LAN: un browser ci arriva
diretto, senza toccare il bastion. Sono due piani di sicurezza diversi, e i nodi applicativi
restano comunque murati (`menu-app` accetta connessioni solo dal load balancer, `menu-db`
solo da app e lb).

Le frecce tratteggiate vanno **verso** il DC, non da esso: sono i nodi che interrogano il
dominio per risolvere i nomi e ottenere i ticket Kerberos. Il DC sta in ascolto — le sue
porte AD sono le uniche aperte all'intera LAN.

Le quattro idee che tengono insieme il lab:

- **Il bastion è l'unica porta d'ingresso.** I nodi interni *e il Domain Controller* accettano
  SSH **solo** dal bastion: `ufw` in default-deny su ogni host. L'accesso diretto va in timeout.
- **Identità per persona, non chiavi condivise.** Si entra come `mzelli@ad.lab.home`, account
  di dominio del gruppo `devops`, non con una chiave anonima che chiunque potrebbe copiare.
- **Single sign-on Kerberos.** Dal bastion si salta ai nodi senza ridigitare credenziali: il
  ticket viaggia con l'utente (`GSSAPIDelegateCredentials`).
- **Privilegio minimo sulle porte.** MySQL è esposto ai soli nodi app e lb; la porta
  dell'applicazione al solo load balancer; le porte AD alla sola LAN.

> Nel lab la rete è piatta: l'isolamento lo fa il **firewall su ogni host**, non la
> segmentazione. In produzione si aggiungerebbero subnet/VLAN come seconda barriera.

---

## Le due fasi

| | [`terraform/`](terraform/) — provisioning | [`ansible/`](ansible/) — configurazione |
|---|---|---|
| **Strumento** | OpenTofu + provider `dmacvicar/libvirt` | Ansible (7 ruoli) |
| **Produce** | 7 VM su KVM: disco, rete bridge, MAC fissi, cloud-init | dominio AD, join dei nodi, SSO, firewall, stack app |
| **Idea centrale** | la **rete è derivata dal ruolo**: un membro AD riceve il DNS del DC, un non-membro i DNS pubblici | ogni ruolo possiede **una sola** fonte di verità per il suo tipo di regola |
| **Quando gira** | una volta, alla nascita delle macchine | in continuo, a ogni cambio di configurazione |
| **Dettagli** | [terraform/README.md](terraform/README.md) | [ansible/README.md](ansible/README.md) |

### Le macchine

| Ruolo | hostname | IP | Note |
|---|---|---|---|
| Domain Controller | `dc1` | .77 | Samba AD-DC: DNS + Kerberos di tutto il dominio |
| Bastion | `bastion` | .78 | porta d'ingresso unica |
| Load balancer | `menu-lb` | .75 | HAProxy nativo |
| App | `menu-app` | .72 | menu in Docker (backend FastAPI + frontend nginx) |
| Database | `menu-db` | .73 | MySQL in Docker |
| App #2 | `menu-app-2` | .74 | parcheggiata (RAM) — il backend HAProxy la include in automatico |

---

## Quickstart

```bash
# FASE 1 — le macchine (sulla macchina che ospita libvirt)
cd terraform && tofu init && tofu apply

# FASE 2 — il Domain Controller, da solo e per primo: tutto il resto dipende da lui
cd .. && ansible-playbook -i ansible/inventory.yml ansible/dc.yml

# cancello di verifica: il DC risponde a DNS e Kerberos?
host -t SRV _kerberos._udp.ad.lab.home 192.168.1.77
kinit mzelli@AD.LAB.HOME && klist

# FASE 2 — tutto il resto, in ordine: base -> AD -> stack -> firewall
./ansible/site.sh
```

L'ordine non è arbitrario: i nodi devono essere IPv4-only per risolvere il DC, il join
richiede DNS e Kerberos già attivi, e **il firewall si chiude per ultimo**, a servizi già su.
Il perché di ogni passo è in [ansible/README.md](ansible/README.md).

Uso quotidiano:

```bash
ssh bastion-ad             # login sul bastion come utente di dominio
ssh menu-app.ad.lab.home   # salto SSO al nodo, senza credenziali
```

---

## Scelte tecniche non ovvie

Le decisioni che hanno richiesto di capire *perché*, non solo *come*:

- **`dc.yml` è fuori da `site.yml`, di proposito.** `site.yml` è la routine che si rilancia
  spesso; il ruolo `domain_controller` su un DC già vivo lo **ri-provisiona**, creando un
  dominio nuovo (SID e chiavi Kerberos nuovi) che invalida il join di tutti i nodi. Cicli di
  vita diversi → comandi diversi.
- **Le VM nascono IPv4-only.** Il router annuncia via IPv6 Router Advertisement dei DNS spuri
  che `systemd-resolved` a volte preferisce al DC, rompendo la risoluzione del dominio.
  `dhcp6: false` **non** ferma gli RA e `disable_ipv6` via sysctl è inefficace (systemd-networkd
  riaccende l'IPv6). La cura è al layer netplan: `accept-ra: false` + `link-local: []`, sia nel
  cloud-init (VM nuove) sia nel ruolo `base_system` (VM già vive).
- **ProxyJump dichiarato nell'inventory.** Ansible raggiunge i nodi interni *saltando dal
  bastion*, esattamente come una persona: è il prerequisito per poter chiudere l'SSH diretto
  senza tagliarsi fuori da soli.
- **`StrictHostKeyChecking=accept-new`, non `no`.** Accetta gli host nuovi ma **rifiuta** se la
  chiave di un host noto cambia — la protezione MITM resta. Il caso legittimo (VM ricreata) si
  gestisce con il playbook `reset_host_keys.yml`.
- **Cornice e servizi separati nel firewall.** Il ruolo `firewall` possiede la cornice
  (default-deny, SSH dal bastion) e il *meccanismo* per aprire porte; le porte dello stack
  restano accanto al servizio che le usa; quelle del DC sono un *dato* nei `group_vars`.
  Nessuna sovrapposizione, una sola fonte di verità per tipo di regola.
- **OpenTofu invece di Terraform.** Fork open-source nato dal cambio di licenza di HashiCorp.
  I file restano `.tf` e il linguaggio è lo stesso; cambia il binario (`tofu`).

---

## Macchina di controllo e hypervisor

Oggi i comandi `tofu` vanno lanciati **sulla macchina che ospita libvirt**: `qemu:///system`
è un socket Unix locale, quindi altrove lo state non corrisponderebbe a nulla. Ansible invece
raggiunge le VM via SSH e può girare da qualsiasi macchina della LAN.

Evoluzione naturale del progetto: un URI libvirt remoto
(`qemu+ssh://utente@hypervisor/system`) per separare davvero il ruolo di *macchina di
controllo* da quello di *hypervisor*, come si farebbe in un ambiente reale.

---

## Percorso di studio

Prima di arrivare ad Active Directory, il progetto è passato per **OpenLDAP + SSSD**: un ramo
didattico costruito per capire il modello LDAP (DN, schema, `posixAccount`, TLS) che sta
*sotto* ad AD — perché AD non è un mondo nuovo, è LDAP più Kerberos, DNS e SMB.

Quel lavoro non è stato buttato: vive sul branch **[`studio/openldap`](../../tree/studio/openldap)**,
che è l'ultimo commit in cui i ruoli `ldap_server` e `ldap_client` erano ancora in piedi. Il
branch `main` resta quello dell'architettura finale e funzionante.

I documenti di studio (teoria AD, runbook Samba, appunti LDAP) sono in
[ansible/docs/](ansible/docs/).

---

*Lab a scopo di studio, rete locale, interamente software open-source.*
