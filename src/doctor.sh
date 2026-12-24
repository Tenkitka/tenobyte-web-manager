# shellcheck shell=bash

twm_doctor() {
    local rc=0 tool sockets port unit active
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
    if sockets=$(ss -H -ltn 2>/dev/null); then
        for port in 80 443 9443 2222; do
            if twm_listener "$port" "$sockets"; then
                printf 'TCP %-6s есть локальный слушатель\n' "$port"
            else
                printf 'TCP %-6s слушатель не найден\n' "$port"
            fi
        done
    else
        printf 'TCP-порты не проверены (нужен ss из iproute2).\n'
        rc=3
    fi
    printf 'Проверка локальная. Доступ извне и правила firewall не проверялись.\n'
    return "$rc"
}
