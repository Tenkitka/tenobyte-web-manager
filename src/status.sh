# shellcheck shell=bash

twm_port_valid() {
    [[ $1 =~ ^[1-9][0-9]{3,4}$ ]] && (( $1 >= 1024 && $1 <= 65535 ))
}

# Caller supplies local variables site_host, site_port, pending.
twm_read_site() {
    local extra
    [[ -r /etc/twm/site ]] || return 3
    read -r site_host site_port extra < /etc/twm/site || return 3
    [[ -z $extra ]] && twm_domain_valid "$site_host" && twm_port_valid "$site_port" || return 3
    pending=''
    if [[ -e /etc/twm/pending-port ]]; then
        pending=$(< /etc/twm/pending-port)
        twm_port_valid "$pending" && [[ $pending != "$site_port" ]] || return 3
    fi
    return 0
}

twm_require_site() {
    twm_read_site || {
        printf 'Нет доступной корректной записи /etc/twm/site. Для сайта TWM используй sudo, для ручной установки — doctor --domain.\n' >&2
        return 3
    }
}

twm_unit() {
    local state
    state=$(systemctl is-active "$1" 2>/dev/null) || :
    printf '%s' "${state:-не проверено}"
}

twm_cert_info() {
    local domain=$1 cert="/etc/twm/letsencrypt/live/$1/cert.pem"
    local until epoch left issuer next enabled
    printf '\nСЕРТИФИКАТ   %s\n' "$domain"
    if [[ -f /etc/twm/import.json ]]; then
        cert=$(twm_import cert) || return 5
    fi
    if ! until=$(openssl x509 -in "$cert" -noout -enddate 2>/dev/null) ||
       ! epoch=$(LC_ALL=C date -u -d "${until#*=}" +%s 2>/dev/null); then
        echo 'Не удалось прочитать сертификат TWM.'
        return 5
    fi
    issuer=$(openssl x509 -in "$cert" -noout -issuer)
    left=$((epoch - $(date +%s)))
    printf 'Издатель     %s\nДо           %s UTC' "${issuer#issuer=}" "$(date -u -d "@$epoch" '+%F %R')"
    if (( left <= 0 )); then
        printf '  [истёк]\n'
    else
        printf '  · %d полных дней\n' "$((left / 86400))"
    fi
    if [[ -f /etc/twm/import.json ]]; then
        printf 'Продление    внешнее • certbot.timer %s • расписание для домена не проверено\n' "$(twm_unit certbot.timer)"
        (( left > 0 )) || return 5
        return 0
    fi
    enabled=$(systemctl is-enabled twm-renew.timer 2>/dev/null) || :
    next=$(TZ=UTC systemctl show twm-renew.timer -p NextElapseUSecRealtime --value 2>/dev/null) || :
    printf 'Продление    %s / %s\nСледующий запуск  %s\n' "$(twm_unit twm-renew.timer)" "${enabled:-?}" "${next:-не назначен}"
    (( left > 0 )) || return 5
}

twm_ports() {
    local sockets p rows
    if ! sockets=$(ss -Hltnp 2>/dev/null); then echo 'Не удалось проверить сокеты TCP.'; return 3; fi
    for p in "$@"; do
        rows=$(awk -v port="$p" '$4 ~ (":"port"$") {
            owner="процесс скрыт"
            if (match($0, /users:\(\("[^"]+"/)) owner=substr($0,RSTART+9,RLENGTH-10)
            print $4 "  " owner
        }' <<< "$sockets")
        printf 'TCP %-8s %s\n' "$p" "${rows:-свободен}"
        if [[ $p == 443 && -z $rows ]]; then
            twm_color '1;33' '             ▲ Нет прямого HTTPS на 443. Проверь inbound REALITY.'
            echo
        fi
    done
}

twm_card() {
    printf 'Домен        %s\nTarget       127.0.0.1:%s\nSNI          %s\nXver         0\n' "$site_host" "$site_port" "$site_host"
    if [[ -n $pending ]]; then
        printf 'Ожидает подтверждения новый Target 127.0.0.1:%s\n' "$pending"
    fi
    printf 'Страница     /var/www/twm/%s/index.html\n' "$site_host"
}

twm_status() {
    local site_host site_port pending node='' result=0 addr info
    printf '\n%s   %s\n─────────────────────────────────────────────────────\n' "$(twm_color '1;36' 'TENOBYTE WEB MANAGER')" "$TWM_VERSION"
    twm_platform /etc/os-release "$(uname -m)" || result=3
    addr=$(ip -o addr show scope global 2>/dev/null | awk '$2 !~ /^(docker|br-|veth)/ {print $4}' | paste -sd ' ' -) || addr=''
    printf 'Интерфейсы   %s\n' "${addr:-нет данных}"
    info=$(nginx -v 2>&1) || info=''
    if [[ -n $info ]]; then printf 'Версия       %s\n' "${info#nginx version: }"; fi
    if (( EUID == 0 )) && command -v docker >/dev/null; then
        node=$(timeout 3 docker inspect --type container -f '{{.State.Status}} / {{.HostConfig.NetworkMode}}' remnanode 2>/dev/null) || node=''
    fi
    printf 'Nginx        %s      Docker   %s\nRemnanode    %s\n' "$(twm_badge "$(twm_unit nginx)")" "$(twm_badge "$(twm_unit docker)")" "$(twm_badge "${node:-не проверено}")"
    if twm_read_site; then
        twm_card
        local design
        design=$(sed -n 's/^<meta name="twm" content="\([a-z]*:[a-z]*\)">$/\1/p' "/var/www/twm/$site_host/index.html" 2>/dev/null) || design=''
        printf 'Шаблон       %s\n' "${design:-свой HTML или прежняя сборка}"
        twm_cert_info "$site_host" || result=5
        printf '\nСЛУШАТЕЛИ НА СЕРВЕРЕ\n'
        twm_ports 80 443 2222 "$site_port" ${pending:+"$pending"} || result=3
        if twm_https_probe "$site_host" "$site_port"; then twm_color '1;32' '● Target доступен'; else twm_color '1;31' '× Ошибка Target'; result=5; fi
        echo
    else
        echo 'Сайт TWM не найден или нет прав на чтение /etc/twm/site.'
        twm_ports 80 443 2222 9443 || result=3
        result=3
    fi
    echo 'Внешняя доступность не проверялась.'
    return "$result"
}

twm_certificate() {
    local site_host site_port pending
    [[ $# == 1 ]] || return 2
    case $1 in status|test) ;; *) return 2 ;; esac
    twm_require_site || return 3
    if [[ $1 == status ]]; then
        twm_cert_info "$site_host"
    elif [[ -f /etc/twm/import.json ]]; then
        echo 'Внешний сертификат. Проверь продление у текущего владельца ACME.' >&2
        return 3
    else
        twm_deploy "$site_host" "$site_port" '' 1 1
    fi
}
