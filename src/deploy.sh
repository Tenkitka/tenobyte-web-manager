# shellcheck shell=bash

twm_admin_path() {
    export PATH=/usr/sbin:/usr/bin:/sbin:/bin
}

twm_reload() {
    nginx -t
    systemctl reload nginx
}

twm_verify() {
    local d=$1 p=$2 file=$3 result
    result=$(curl -q --noproxy '*' -fsS --retry 4 --retry-connrefused --max-time 8 \
        --tlsv1.3 --http2 --resolve "$d:$p:127.0.0.1" "https://$d:$p/" \
        -o "$file" -w '%{http_version} %{http_code}') || return 5
    [[ $result == '2 200' ]] || return 5
    cmp "$file" "/var/www/twm/$d/index.html" || return 5
    printf 'OK TLS 1.3, HTTP/2 200, содержимое проверено\n'
}

twm_units() {
    local d=$1
    cat > /etc/systemd/system/twm-deploy.service <<'UNIT'
[Unit]
Description=TWM verify and reload Nginx
[Service]
Type=oneshot
ExecStart=/usr/sbin/nginx -t
ExecStart=/usr/bin/systemctl reload nginx
UNIT
    cat > /etc/systemd/system/twm-renew.service <<UNIT
[Unit]
Description=TWM Webroot renewal
Wants=network-online.target
After=network-online.target
[Service]
Type=oneshot
RestrictAddressFamilies=AF_INET AF_UNIX AF_NETLINK
ExecStart=/usr/bin/certbot renew --config-dir /etc/twm/letsencrypt --work-dir /var/lib/twm/acme --logs-dir /var/log/twm --cert-name $d --non-interactive --no-random-sleep-on-renew --deploy-hook "/usr/bin/systemctl start twm-deploy.service"
UNIT
    cat > /etc/systemd/system/twm-renew.timer <<'UNIT'
[Unit]
Description=TWM certificate checks
[Timer]
OnCalendar=*-*-* 00,12:00:00
RandomizedDelaySec=4h
Persistent=true
[Install]
WantedBy=timers.target
UNIT
    systemctl daemon-reload
    systemctl enable --now twm-renew.timer
    systemctl is-active --quiet twm-renew.timer
}

twm_deploy() (
    set -euo pipefail
    local d=$1 p=$2 email=$3 dry=$4 existing=$5
    local base=/etc/twm acme=/etc/twm/letsencrypt web=/var/www/twm-acme
    local root=/var/www/twm/$d cfg=/etc/nginx/sites-available/twm-$d.conf
    local link=/etc/nginx/sites-enabled/twm-$d.conf state=/etc/twm/site
    local backup path token ip6='' version tool
    local -a packages=() registration=() cmd
    twm_admin_path
    [[ $EUID == 0 && -d /run/systemd/system ]] || { echo 'Нужны root и systemd.'; exit 3; }
    twm_platform /etc/os-release "$(uname -m)"
    exec 9>/run/lock/twm.lock
    flock -n 9 || exit 3
    if [[ -e /etc/twm/import.json ]]; then echo 'Сайт импортирован. Используй site или import status.'; exit 3; fi
    if [[ -f $state ]]; then
        [[ $(<"$state") == "$d $p" ]] || { echo 'Уже настроен другой домен или порт.'; exit 3; }
        if (( dry )); then
            systemd-run --quiet --pipe --collect --wait -p 'RestrictAddressFamilies=AF_INET AF_UNIX AF_NETLINK' \
                /usr/bin/certbot renew --config-dir "$acme" --work-dir /var/lib/twm/acme --logs-dir /var/log/twm \
                --cert-name "$d" --dry-run --non-interactive --no-random-sleep-on-renew
            exit 0
        fi
        echo 'Уже установлено. Проверка без перевыпуска.'
        file=$(mktemp)
        trap 'rm -f -- "$file"' EXIT
        twm_verify "$d" "$p" "$file"
        systemctl is-active twm-renew.timer
        exit 0
    fi
    for path in "$cfg" "$link" "$web" "$root" "$base" /var/www/twm /var/lib/twm /var/log/twm \
        /etc/systemd/system/twm-{renew.timer,renew.service,deploy.service} "/etc/letsencrypt/live/$d"; do
        if [[ -e $path || -L $path ]]; then echo "Конфликт $path. Требуется проверка."; exit 3; fi
    done
    for tool in nginx certbot curl openssl dig ip ss; do
        command -v "$tool" >/dev/null && continue
        case $tool in
            dig) packages+=(dnsutils) ;;
            ip|ss) packages+=(iproute2) ;;
            *) packages+=("$tool") ;;
        esac
    done
    if (( ${#packages[@]} )); then
        apt-get update
        DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}" ca-certificates
    fi
    twm_preflight "$d" "$p"
    [[ -x /usr/bin/certbot && -d /etc/nginx/sites-enabled ]] || exit 3
    nginx -t
    if nginx -T 2>/dev/null | grep -F "$d" >/dev/null; then echo 'Домен уже встречается в Nginx.'; exit 3; fi
    systemctl is-active --quiet nginx || systemctl start nginx
    install -d -m 700 /var/backups/twm
    backup=$(mktemp -d /var/backups/twm/initial.XXXXXXXX)
    cp -a /etc/nginx "$backup/"
    echo "Снимок Nginx $backup"
    # Called by the EXIT trap.
    # shellcheck disable=SC2317,SC2329
    rollback() {
        local rc=$?
        trap - EXIT
        set +e
        printf 'Возврат исходного состояния. Снимок %s\n' "$backup"
        if [[ -f /etc/systemd/system/twm-renew.timer ]]; then
            systemctl disable --now twm-renew.timer
        fi
        rm -f /etc/systemd/system/twm-{renew.timer,renew.service,deploy.service}
        systemctl daemon-reload
        rm -f -- "$link" "$cfg"
        if ! nginx -t || ! systemctl reload nginx; then exit 7; fi
        for path in /var/www/twm "$web" "$base" /var/lib/twm /var/log/twm; do
            if [[ -d $path ]]; then mv -T -- "$path" "$backup/${path//\//_}" || exit 7; fi
        done
        exit "$rc"
    }
    trap rollback EXIT
    trap 'exit 5' INT TERM HUP
    install -d -m 700 "$base" "$acme" /var/lib/twm/acme /var/log/twm
    if (( existing )); then
        for path in acme-v02.api.letsencrypt.org acme-staging-v02.api.letsencrypt.org; do
            [[ -d /etc/letsencrypt/accounts/$path/directory ]] || exit 3
        done
        cp -a /etc/letsencrypt/accounts "$acme/"
    else
        registration+=(--agree-tos)
        if [[ $email == none ]]; then registration+=(--register-unsafely-without-email); else registration+=(--email "$email"); fi
    fi
    install -d -m 755 "$root" "$web/.well-known/acme-challenge"
    twm_render "$d" "${6:-minimal}" "${7:-ru}" > "$root/index.html"
    chmod 644 "$root/index.html"
    if [[ -s /proc/net/if_inet6 ]]; then ip6='listen [::]:80;'; fi
    cat > "$cfg" <<CONF
server {
    listen 80;
    $ip6
    server_name $d;
    server_tokens off;
    location ^~ /.well-known/acme-challenge/ { root $web; default_type text/plain; try_files \$uri =404; }
    location / { return 404; }
}
CONF
    ln -s "$cfg" "$link"
    twm_reload
    token=$(mktemp "$web/.well-known/acme-challenge/twm.XXXXXXXX")
    echo twm-ready > "$token"
    chmod 644 "$token"
    sleep 1
    curl -fsS --max-time 10 --noproxy '*' --resolve "$d:80:127.0.0.1" \
        "http://$d/.well-known/acme-challenge/${token##*/}" | cmp - "$token"
    rm -f "$token"
    cmd=(systemd-run --quiet --pipe --collect --wait -p 'RestrictAddressFamilies=AF_INET AF_UNIX AF_NETLINK'
        /usr/bin/certbot certonly --config-dir "$acme" --work-dir /var/lib/twm/acme --logs-dir /var/log/twm
        --non-interactive --webroot -w "$web" --cert-name "$d" -d "$d" --key-type ecdsa "${registration[@]}")
    "${cmd[@]}" --dry-run
    if (( dry )); then echo 'Staging OK'; exit 0; fi
    "${cmd[@]}" --keep-until-expiring
    version=$(nginx -v 2>&1)
    local proto='http2' directive=''
    if [[ $version =~ nginx/([0-9]+)\.([0-9]+)\.([0-9]+) ]] &&
        (( BASH_REMATCH[1] > 1 || BASH_REMATCH[2] > 25 || (BASH_REMATCH[2] == 25 && BASH_REMATCH[3] >= 1) )); then
        proto=''
        directive='http2 on;'
    fi
    cat >> "$cfg" <<CONF
server {
    listen 127.0.0.1:$p ssl $proto;
    $directive
    server_name $d;
    ssl_certificate $acme/live/$d/fullchain.pem;
    ssl_certificate_key $acme/live/$d/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    server_tokens off;
    root $root;
    index index.html;
    location ~ /\. { deny all; }
    location / { try_files \$uri \$uri/ =404; }
}
CONF
    twm_reload
    sleep 1
    twm_verify "$d" "$p" "$backup/check.html"
    twm_units "$d"
    systemctl enable nginx
    printf '%s %s\n' "$d" "$p" > "$state"
    trap - EXIT INT TERM HUP
    printf 'Готово. Target 127.0.0.1:%s • SNI %s • xver 0\n' "$p" "$d"
)
