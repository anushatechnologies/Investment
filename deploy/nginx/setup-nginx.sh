#!/usr/bin/env bash
# Run on the Ubuntu EC2 instance:  sudo bash setup-nginx.sh you@example.com
# Prereqs: DNS A record api.anushatrade.com -> this server's public IP,
#          security group open on 80 and 443.
set -euo pipefail

DOMAIN="api.anushatrade.com"
EMAIL="${1:?usage: sudo bash setup-nginx.sh <email-for-letsencrypt>}"
CONF_SRC="$(dirname "$0")/${DOMAIN}.conf"

apt-get update
apt-get install -y nginx certbot ufw

mkdir -p /var/www/certbot

# Stage 1: minimal HTTP site so certbot can validate the domain
cat > /etc/nginx/sites-available/${DOMAIN} <<STAGE1
server {
    listen 80;
    server_name ${DOMAIN};
    location /.well-known/acme-challenge/ { root /var/www/certbot; }
    location / { return 200 'ok'; }
}
STAGE1
ln -sf /etc/nginx/sites-available/${DOMAIN} /etc/nginx/sites-enabled/${DOMAIN}
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx

# Get the certificate
certbot certonly --webroot -w /var/www/certbot -d "${DOMAIN}" \
  --non-interactive --agree-tos -m "${EMAIL}"

# Stage 2: install the hardened config, reload nginx after every renewal
cp "${CONF_SRC}" /etc/nginx/sites-available/${DOMAIN}
nginx -t
systemctl reload nginx
mkdir -p /etc/letsencrypt/renewal-hooks/deploy
printf '#!/bin/sh\nsystemctl reload nginx\n' > /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
chmod +x /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh

# Host firewall: SSH + web only (8080 stays internal behind nginx)
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo "Done. Test: curl -I https://${DOMAIN}/actuator/health"
