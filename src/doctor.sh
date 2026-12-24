# shellcheck shell=bash

twm_https_probe() {
    local host=$1 p=$2 report status http
    if report=$(curl -q --noproxy '*' --proto '=https' --connect-timeout 3 --max-time 8 \
        --resolve "$host:$p:127.0.0.1" --tlsv1.3 --http2 -sS -o /dev/null \
        -w '%{http_code} %{http_version}' "https://$host:$p/"); then
        read -r status http <<< "$report"
        printf 'TCP %s • сертификат действителен для %s • TLS 1.3 • HTTP/%s %s\n' "$p" "$host" "$http" "$status"
        [[ $status == 200 && $http == 2 ]] || return 5
    else
        printf 'TCP %s • ошибка curl %s. Проверь TLS, SNI, доверие к цепочке и поддержку HTTP/2.\n' "$p" "$?"
        return 5
    fi
}

twm_site_check() {
    local host=$1 target=$2 sockets=$3 rc=0 bindings listeners
    bindings=$(awk -v p="$target" '$4 ~ (":"p"$") {print $4}' <<< "$sockets")
    printf '\nЛокальный сайт • %s\n' "$host"
    if [[ -z $bindings ]]; then
        printf '[!] Target TCP %s не слушается.\n' "$target"
        rc=5
    else
        if [[ $bindings != "127.0.0.1:$target" ]]; then
            printf '[!] Проверь привязку Target, ожидается только 127.0.0.1. Найдено %s\n' "$bindings"
            rc=5
        fi
        twm_https_probe "$host" "$target" || rc=5
    fi
    printf '\nHTTPS через TCP 443\n'
    listeners=$(awk '$4 ~ /:443$/ {print}' <<< "$sockets")
    if [[ -z $listeners ]]; then
        echo '[!] TCP 443 свободен. При прямом подключении HTTPS недоступен.'
        printf 'Проверь inbound REALITY в Remnawave. TCP 443, Target 127.0.0.1:%s, SNI %s.\n' "$target" "$host"
        rc=5
    else
        case $listeners in
            *'"nginx"'*) echo '[!] На 443 обнаружен Nginx. Проверь конфликт с Xray.'; rc=5 ;;
            *'"rw-core"'*|*'"xray"'*) echo 'На 443 обнаружен процесс Xray.' ;;
            *) echo 'Владелец 443 не установлен однозначно. Без sudo имя процесса может быть скрыто.' ;;
        esac
        twm_https_probe "$host" 443 || rc=5
    fi
    echo 'Запросы идут на 127.0.0.1. Внешний доступ, firewall и авторизация VLESS не проверены.'
    return "$rc"
}

twm_doctor() {
    local rc=0 tool sockets port unit active host='' target='' saved=''
    local LC_ALL=C
    while (( $# )); do
        [[ $# -ge 2 && -n $2 ]] || return 2
        case $1 in
            --domain) [[ -z $host ]] || return 2; host=${2,,} ;;
            --port) [[ -z $target ]] || return 2; target=$2 ;;
            *) echo 'Используй doctor --domain node.example.com --port 9443' >&2; return 2 ;;
        esac
        shift 2
    done
    if [[ -z $host && -r /etc/twm/site ]]; then
        read -r host saved < /etc/twm/site || return 2
        target=${target:-$saved}
    fi
    if [[ -n $host || -n $target ]]; then
        target=${target:-9443}
        if ! twm_domain_valid "$host" || [[ ! $target =~ ^[1-9][0-9]{3,4}$ ]] || (( target < 1024 || target > 65535 )); then
            echo 'Нужны домен без схемы и порт 1024–65535.' >&2
            return 2
        fi
    fi
    twm_platform /etc/os-release "$(uname -m)" || {
        printf 'Среда вне целевой матрицы Debian/Ubuntu amd64.\n'
        rc=3
    }
    for tool in nginx certbot nft docker curl openssl; do
        if command -v "$tool" >/dev/null; then
            printf '%-12s %s\n' "$tool" "$(command -v "$tool")"
        else
            printf '%-12s нет в PATH\n' "$tool"
        fi
    done
    if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null; then
        for unit in nginx.service twm-renew.timer certbot.timer nftables.service docker.service; do
            active=$(systemctl is-active "$unit" 2>/dev/null) || :
            printf '%-20s %s\n' "$unit" "${active:-не проверено}"
        done
    else
        printf 'systemd не обнаружен.\n'
        rc=3
    fi
    if sockets=$(ss -H -ltnp 2>/dev/null); then
        for port in 80 443 "${target:-9443}" 2222; do
            if twm_listener "$port" "$sockets"; then
                printf 'TCP %-6s есть локальный слушатель\n' "$port"
            else
                printf 'TCP %-6s слушатель не найден\n' "$port"
            fi
        done
        if [[ -n $host ]]; then
            twm_site_check "$host" "$target" "$sockets" || rc=5
            return "$rc"
        fi
        echo 'Для проверки сайта укажи --domain и при необходимости --port.'
    else
        printf 'TCP-порты не проверены (нужен ss из iproute2).\n'
        rc=3
    fi
    printf 'Проверка локальная. Доступ извне и правила firewall не проверялись.\n'
    return "$rc"
}
