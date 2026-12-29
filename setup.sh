#!/usr/bin/env bash
# Bereitet alles vor: Docker-Netz, offizielle Compose-Dateien, .env-Dateien mit Zufallspasswörtern.
# Mehrfach ausführbar, Bestehendes wird nicht überschrieben. Startet keine Container.
set -euo pipefail
cd "$(dirname "$0")"
umask 077

DOMAIN="${1:-}"
if [[ ! "$DOMAIN" =~ ^[a-z0-9-]+(\.[a-z0-9-]+)+$ ]]; then
  echo "Aufruf: ./setup.sh deine-domain.ch" >&2
  exit 1
fi

for tool in docker curl openssl; do
  command -v "$tool" >/dev/null || { echo "Fehlt: $tool" >&2; exit 1; }
done
docker compose version >/dev/null

secret() { openssl rand -hex "$1"; }

# Erst in eine temporäre Datei, damit ein Abbruch keine halbe Datei hinterlässt
write_new() {
  if [[ -e "$1" ]]; then echo "bleibt:   $1"; cat >/dev/null; return; fi
  cat > "$1.tmp"; mv "$1.tmp" "$1"; echo "erstellt: $1"
}
download() {
  if [[ -e "$1" ]]; then echo "bleibt:   $1"; return; fi
  curl -fsSL "$2" -o "$1.tmp"; mv "$1.tmp" "$1"; echo "geladen:  $1"
}

docker network inspect proxy >/dev/null 2>&1 ||
  docker network create --subnet 172.30.0.0/24 proxy >/dev/null

download authentik/compose.yml https://docs.goauthentik.io/compose.yml
download immich/compose.yml https://github.com/immich-app/immich/releases/latest/download/docker-compose.yml

write_new authentik/.env <<EOF
PG_PASS=$(secret 24)
# Nach dem ersten Start nicht mehr ändern
AUTHENTIK_SECRET_KEY=$(secret 40)
AUTHENTIK_WEB__BASE_URL=https://login.$DOMAIN
EOF

if [[ -e immich/.env ]]; then
  echo "bleibt:   immich/.env"
else
  curl -fsSL https://github.com/immich-app/immich/releases/latest/download/example.env |
    sed -e "s/^DB_PASSWORD=.*/DB_PASSWORD=$(secret 24)/" -e "s|^# TZ=.*|TZ=Europe/Zurich|" > immich/.env.tmp
  mv immich/.env.tmp immich/.env
  echo "erstellt: immich/.env"
fi

write_new nextcloud/.env <<EOF
DOMAIN=$DOMAIN
DB_PASSWORD=$(secret 24)
ADMIN_USER=admin
ADMIN_PASSWORD=$(secret 12)
EOF

write_new cloudflared/.env <<EOF
# Token aus dem Cloudflare-Dashboard, siehe README Schritt 6
TUNNEL_TOKEN=
EOF

echo
echo "Fertig. Weiter mit Schritt 3 in der README."
