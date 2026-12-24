# shellcheck shell=bash

twm_check_dns() {
    local domain=$1 local_ips=$2 rr answer addr found=0 rc=0
    for rr in A AAAA; do
        answer=$(dig +time=3 +tries=1 +noall +comments +answer "$domain." "$rr") || return 4
        if [[ $answer != *'status: NOERROR,'* ]]; then
            printf 'DNS %s — нет успешного ответа\n' "$rr"
            return 4
        fi
        while read -r addr; do
            [[ -n $addr ]] || continue
            found=1
            if grep -Fqx -- "$addr" <<< "$local_ips"; then
                printf 'DNS %-4s %s — адрес сервера\n' "$rr" "$addr"
            else
                printf 'DNS %-4s %s — не найден локально, проверь NAT и DNS\n' "$rr" "$addr"
                rc=4
            fi
        done < <(awk -v rr="$rr" '$4 == rr && $3 == "IN" {print $5}' <<< "$answer")
    done
    if (( ! found )); then printf 'Нет записей A и AAAA.\n'; return 4; fi
    return "$rc"
}

twm_preflight() {
    local domain=$1 port=$2 tool sockets local_ips rc=0 p owners
    for tool in dig ip ss awk grep; do
        if ! command -v "$tool" >/dev/null; then
            printf 'Не найден %s. Нужны dnsutils, iproute2, awk и grep.\n' "$tool" >&2
            return 3
        fi
    done
    local_ips=$(ip -o addr show scope global | awk '{split($4,a,"/");print a[1]}') || return 3
    twm_check_dns "$domain" "$local_ips" || rc=4
    sockets=$(ss -Hlntp) || return 3
    for p in 80 443 "$port"; do
        if twm_listener "$p" "$sockets"; then
            owners=$(awk -v p="$p" '$4 ~ (":"p"$") {print $6}' <<< "$sockets")
            if [[ $p == "$port" ]]; then
                printf 'Конфликт Target на TCP %s. Выбери другой порт.\n' "$p"
                rc=3
            elif [[ $owners == *'"nginx"'* ]]; then
                printf 'TCP %s занят Nginx. ' "$p"
                if [[ $p == 443 ]]; then
                    printf 'Перед запуском REALITY потребуется перенос слушателя.\n'
                else
                    printf 'Нужна проверка существующих сайтов.\n'
                fi
            else
                printf 'TCP %s занят. Проверь владельца слушателя.\n' "$p"
                if [[ $p == 80 ]]; then rc=3; fi
            fi
        else
            printf 'TCP %s — слушатель не найден.\n' "$p"
        fi
    done
    printf 'Внешняя доступность HTTP-01 не проверена.\n'
    return "$rc"
}
