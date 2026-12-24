# shellcheck shell=bash

twm_domain_valid() {
    local LC_ALL=C name=$1 label
    local -a labels
    [[ ${#name} -le 253 && $name == *.* && $name != *. && $name != *..* ]] || return 1
    [[ $name =~ ^[a-z0-9.-]+$ && ${name##*.} =~ [a-z] ]] || return 1
    IFS=. read -r -a labels <<< "$name"
    for label in "${labels[@]}"; do
        [[ ${#label} -le 63 && $label =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || return 1
    done
}

twm_form_error() {
    printf 'Ошибка параметров. %s\n' "$1" >&2
    return 2
}

twm_plan() {
    local LC_ALL=C domain='' port=9443 template=minimal lang=ru network=ipv4
    local opt plan=0 check=0
    local -A seen=()
    while (( $# )); do
        opt=$1
        shift
        case "$opt" in
            --plan) plan=1; continue ;;
            --check) check=1; continue ;;
            --domain|--port|--template|--lang|--network) ;;
            *) twm_form_error "Неизвестный параметр $opt"; return 2 ;;
        esac
        if (( $# == 0 )) || [[ -z $1 || $1 == --* || -n ${seen[$opt]:-} ]]; then
            twm_form_error "Нужно одно значение для $opt"
            return 2
        fi
        seen[$opt]=1
        case $opt in
            --domain) domain=${1,,} ;;
            --port) port=$1 ;;
            --template) template=$1 ;;
            --lang) lang=$1 ;;
            --network) network=$1 ;;
        esac
        shift
    done
    if (( ! plan )); then
        twm_form_error 'Доступен только предварительный просмотр install --plan.'
        return 2
    fi
    twm_domain_valid "$domain" || { twm_form_error 'Укажи полное ASCII-имя домена.'; return 2; }
    if [[ ! $port =~ ^[1-9][0-9]{3,4}$ ]] || (( port < 1024 || port > 65535 )); then
        twm_form_error 'Допустим порт от 1024 до 65535.'
        return 2
    fi
    case $template in
        minimal|business|technology|portfolio|maintenance) ;;
        *) twm_form_error 'Неизвестный шаблон.'; return 2 ;;
    esac
    [[ $lang == ru || $lang == en ]] || { twm_form_error 'Язык ru или en.'; return 2; }
    [[ $network == ipv4 || $network == system ]] || { twm_form_error 'Сеть ipv4 или system.'; return 2; }
    printf 'Предварительный план без изменений на сервере\n'
    printf 'Server Names    %s\nTarget          127.0.0.1:%s\nXver            0\n' "$domain" "$port"
    printf 'Сайт            /var/www/twm/%s/ (%s, %s)\n' "$domain" "$template" "$lang"
    printf 'Certbot         Webroot HTTP-01, TCP 80, сеть %s\n' "$network"
    printf 'TCP 443         остаётся под управлением администратора\n'
    if (( check )); then
        twm_preflight "$domain" "$port"
    else
        printf 'Для проверки DNS и портов добавь --check.\n'
    fi
}
