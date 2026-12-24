#!/usr/bin/env bash
# Disposable CI container only. Never run on a host.
set -euo pipefail
[[ -e /.dockerenv && ${TWM_CI_DISPOSABLE:-} == yes && ! -e /etc/twm && ! -e /var/www/manual ]] || exit 3
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -qq -y nginx python3 curl openssl ca-certificates iproute2 procps >/dev/null
# The CI container has no systemd. Exercise the real nginx reload.
cat >/usr/local/bin/systemctl <<'SH'
#!/bin/sh
if [ "$1 $2" = "reload nginx" ]; then exec nginx -s reload; fi
echo inactive
exit 3
SH
chmod +x /usr/local/bin/systemctl
mkdir /var/www/manual
echo '<!doctype html><title>Before</title>' >/var/www/manual/index.html
crt=/usr/local/share/ca-certificates/twm-test.crt
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
  -subj '/CN=node.example.com' -addext 'subjectAltName=DNS:node.example.com' \
  -days 1 -keyout /etc/nginx/test.key -out "$crt"
update-ca-certificates
conf=/etc/nginx/sites-available/manual
cat >"$conf" <<CONF
server {
    listen 127.0.0.1:9443 ssl;
    http2 on;
    server_name node.example.com;
    ssl_certificate $crt;
    ssl_certificate_key /etc/nginx/test.key;
    root /var/www/manual;
    index index.html;
}
CONF
ln -s "$conf" /etc/nginx/sites-enabled/manual
nginx
sha256sum "$conf" "$crt" /var/www/manual/index.html > /tmp/initial
t(){ bash dist/twm.sh "$@"; }
t import list
t import inspect manual
ln -s /etc/passwd /var/www/manual/link
if t import attach manual --yes; then exit 1; fi
unlink /var/www/manual/link
t import attach manual --yes
t import status
t certificate status
t status
for theme in minimal technology business portfolio maintenance; do
    t site template "$theme" ru --yes
    t site lang en --yes
    grep -F "$theme:en" /var/www/twm/node.example.com/index.html
done
t import detach --yes
sha256sum -c /tmp/initial
[[ $(readlink /etc/nginx/sites-enabled/manual) == "$conf" && ! -e /etc/twm/site ]]
t import inspect manual
