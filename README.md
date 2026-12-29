# Homelab-Starter

Eigene Cloud für zu Hause: Fotos, Dateien und ein gemeinsamer Login, ohne offene Ports am Router.

| Dienst | Wofür | Links |
|---|---|---|
| **Cloudflare Tunnel** | Macht Dienste unter deiner Domain erreichbar | [Dashboard](https://dash.cloudflare.com) · [Anleitung](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/get-started/create-remote-tunnel/) |
| **Tailscale** | Privates VPN zu deinem Server, für Verwaltung und grosse Uploads | [Website](https://tailscale.com) · [Download](https://tailscale.com/download) · [Preise](https://tailscale.com/pricing) |
| **Authentik** | Ein Login für alle Dienste | [Website](https://goauthentik.io) · [Installation](https://docs.goauthentik.io/install-config/install/docker-compose/) |
| **Immich** | Fotos und Videos, Alternative zu Google Photos | [Website](https://immich.app) · [Installation](https://docs.immich.app/install/docker-compose) · [Apps](https://immich.app/download) |
| **Nextcloud** | Dateien, Kalender, Kontakte | [Website](https://nextcloud.com) · [Handbuch](https://docs.nextcloud.com/server/latest/admin_manual/) · [Apps](https://nextcloud.com/install/) |

```text
Browser unterwegs ──► Cloudflare ──► Tunnel ──┬─► Authentik   login.deine-domain.ch
                                              ├─► Nextcloud   cloud.deine-domain.ch
                                              └─► Immich      fotos.deine-domain.ch

Deine Geräte ───────► Tailscale ─────────────────► Server direkt
```

## Was du brauchst

- Einen Rechner, der durchläuft, mit Ubuntu oder Debian. Empfehlung: 8 GB RAM und eine SSD, dazu genug Platz für deine Fotos.
- Eine eigene Domain, zum Beispiel `deine-domain.ch`.
- Ein kostenloses Konto bei Cloudflare und eines bei Tailscale.

In den Befehlen unten ersetzt du `deine-domain.ch` durch deine Domain und `SERVER` durch die IP-Adresse des Servers.

## Einrichten

Du musst nicht alles auf einmal machen. Nach Schritt 4 läuft bereits Immich im Heimnetz.

### 1. Docker installieren

Nach der [offiziellen Anleitung](https://docs.docker.com/engine/install/). Zum Testen:

```bash
sudo docker run --rm hello-world
```

Damit die Befehle unten ohne `sudo` gehen, einmal ausführen und danach neu anmelden:

```bash
sudo usermod -aG docker $USER
```

### 2. Repo holen und vorbereiten

```bash
git clone https://github.com/choli41/homelab-starter.git
cd homelab-starter
./setup.sh deine-domain.ch
```

Das Skript lädt die offiziellen Compose-Dateien von Authentik und Immich herunter und legt pro Dienst eine `.env` mit zufälligen Passwörtern an. Es startet noch nichts.

### 3. Tailscale

Direkt auf dem Server installieren:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

Den angezeigten Link öffnen und anmelden. Danach Tailscale auch auf Handy und Laptop installieren, mit demselben Konto. `tailscale ip -4` zeigt die Adresse, unter der du den Server von überall erreichst.

### 4. Immich

```bash
cd immich && docker compose up -d && cd ..
```

`http://SERVER:2283` öffnen und das erste Konto anlegen. **Dieses Konto wird Administrator, also unbedingt vor Schritt 6 erledigen.**

### 5. Authentik und Nextcloud

```bash
cd authentik && docker compose up -d && cd ..
cd nextcloud && docker compose up -d && cd ..
```

- **Authentik:** Nach ein paar Minuten `http://SERVER:9000` öffnen und das Passwort für `akadmin` setzen, **ebenfalls vor Schritt 6**. Richte danach in deinen Benutzereinstellungen einen zweiten Faktor ein.
- **Nextcloud** richtet sich selbst ein und ist ab Schritt 6 unter der Domain erreichbar. Benutzername und Passwort stehen in `nextcloud/.env`.

### 6. Cloudflare Tunnel

1. Die Domain im [Cloudflare-Dashboard](https://dash.cloudflare.com) hinzufügen und beim Registrar die Nameserver auf die von Cloudflare umstellen.
2. Unter **Networking > Tunnels** einen Tunnel erstellen. Im angezeigten Installationsbefehl steht ein langer Token. Nur diesen Token in `cloudflared/.env` hinter `TUNNEL_TOKEN=` eintragen, den Befehl selbst nicht ausführen.
3. Den Tunnel starten:

   ```bash
   cd cloudflared && docker compose up -d && cd ..
   ```

4. Im Tunnel unter **Routes > Add route > Published application** drei Einträge anlegen:

   | Adresse | Service URL |
   |---|---|
   | `login.deine-domain.ch` | `http://authentik:9000` |
   | `cloud.deine-domain.ch` | `http://nextcloud:80` |
   | `fotos.deine-domain.ch` | `http://immich:2283` |

Den Token wie ein Passwort behandeln: Wer ihn hat, kann sich als dein Tunnel ausgeben.

### 7. Gemeinsamer Login

In Authentik unter **Applications > Applications > New Application** je eine Anwendung mit dem Typ **OAuth2/OpenID Connect** anlegen. Client ID, Client Secret und Slug brauchst du gleich danach.

**Immich** ([ausführliche Anleitung](https://integrations.goauthentik.io/media/immich/))

- Slug: `immich`
- Redirect URIs (Typ *Strict Authorization*):
  - `app.immich:///oauth-callback`
  - `https://fotos.deine-domain.ch/auth/login`
  - `https://fotos.deine-domain.ch/user-settings`
- In Immich unter **Administration > Settings > OAuth Authentication**:
  - `issuer_url`: `https://login.deine-domain.ch/application/o/immich/`
  - dazu Client ID und Client Secret

**Nextcloud** ([ausführliche Anleitung](https://integrations.goauthentik.io/chat-communication-collaboration/nextcloud/))

- Slug: `nextcloud`
- Redirect URI (Typ *Strict Authorization*): `https://cloud.deine-domain.ch/apps/user_oidc/code`
- Signing Key auswählen, unter *Advanced protocol settings* den Subject Mode auf *Based on the User's UUID* stellen
- In Nextcloud die App [OpenID Connect user backend](https://apps.nextcloud.com/apps/user_oidc) installieren und unter **Settings > OpenID Connect** eintragen:
  - Discovery endpoint: `https://login.deine-domain.ch/application/o/nextcloud/.well-known/openid-configuration`
  - Scope: `email profile openid`
  - User ID mapping: `sub`
  - dazu Client ID und Client Secret

Lass den Login mit Passwort in beiden Diensten vorerst eingeschaltet, sonst sperrst du dich bei einem Tippfehler aus. Nextcloud zeigt ihn immer unter `https://cloud.deine-domain.ch/login?direct=1`.

## Gut zu wissen

- **Grosse Videos:** Im Gratis-Tarif nimmt Cloudflare höchstens 100 MB pro Upload an. Trag in der Immich-App deshalb die Tailscale-Adresse ein (`http://TAILSCALE-IP:2283`), dann gilt die Grenze nicht.
- **Cloudflare liest technisch mit:** Die Verschlüsselung endet bei Cloudflare, nicht erst bei dir. Für Videos und viele grosse Dateien gelten zudem [eigene Bedingungen](https://www.cloudflare.com/service-specific-terms-application-services/). Wer das nicht will, lässt Schritt 6 für Immich weg und nutzt nur Tailscale.
- **Öffentlich heisst öffentlich:** Was im Tunnel steht, kann jeder aufrufen. Starke Passwörter und zweiter Faktor sind Pflicht.
- **`.env`-Dateien** enthalten alle Passwörter. Sie sind vom Repo ausgeschlossen. Bewahre eine Kopie im Passwortmanager auf.

## Backup

Fang früh damit an, spätestens bevor du Fotos vom Handy löschst. Gesichert werden müssen die `.env`-Dateien, die Datenbanken und diese Ordner, am besten auf ein anderes Gerät:

- `immich/library` ([Anleitung von Immich](https://docs.immich.app/administration/backup-and-restore))
- `nextcloud/html`
- `authentik/data`

Datenbanken nicht im laufenden Betrieb als Ordner kopieren, sondern exportieren. Im Hauptordner:

```bash
docker compose --project-directory nextcloud exec -T db pg_dump -U nextcloud nextcloud > nextcloud.sql
docker compose --project-directory authentik exec -T postgresql pg_dump -U authentik authentik > authentik.sql
docker compose --project-directory immich exec -T database pg_dump --clean --if-exists -U postgres immich > immich.sql
```

## Updates

Vorher Backup machen und die Release Notes lesen: [Authentik](https://docs.goauthentik.io/releases/) · [Immich](https://github.com/immich-app/immich/releases) · [Nextcloud](https://nextcloud.com/changelog/) · [cloudflared](https://github.com/cloudflare/cloudflared/releases)

- **Immich und Authentik:** `compose.yml` im jeweiligen Ordner löschen, `./setup.sh deine-domain.ch` erneut ausführen. Das holt die aktuelle Datei, deine `.env` bleibt. Bei einem Versionssprung von Immich zusätzlich `IMMICH_VERSION` in `immich/.env` anpassen.
- **Nextcloud und cloudflared:** Version in der `compose.yml` anpassen. Bei Nextcloud immer nur eine Hauptversion aufs Mal.

Danach im Ordner des Dienstes:

```bash
docker compose pull && docker compose up -d
```

## Wenn etwas nicht geht

```bash
docker compose ps                 # Läuft alles?
docker compose logs -f --tail 50  # Was sagt der Dienst?
```

- **Cloudflare zeigt Fehler 502:** Dienst läuft nicht oder die Service URL im Tunnel ist falsch.
- **Nextcloud unter `http://SERVER:8080` meldet «nicht vertrauenswürdige Domain»:** Normal, benutze die Adresse `cloud.deine-domain.ch`.
