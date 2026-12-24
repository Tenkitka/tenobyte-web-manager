# shellcheck shell=bash

twm_color() {
    if [[ -t 1 && ${TERM:-dumb} != dumb && ! -v NO_COLOR ]]; then
        printf '\033[%sm%s\033[0m' "$1" "$2"
    else
        printf '%s' "$2"
    fi
}

twm_badge() {
    case $1 in
        active|running*|enabled|OK) twm_color '1;32' "● $1" ;;
        failed|inactive|expired) twm_color '1;31' "× $1" ;;
        *) twm_color '1;33' "○ $1" ;;
    esac
}

twm_watch() {
    local interval=${1:-5} key
    [[ $# -le 1 && $interval =~ ^([2-9]|[1-5][0-9]|60)$ && -t 0 && -t 1 ]] || {
        echo 'Нужен терминал и интервал от 2 до 60 секунд.' >&2; return 2;
    }
    while true; do
        if [[ ${TERM:-dumb} != dumb ]]; then printf '\033[H\033[2J'; fi
        twm_status || :
        printf '\n%s UTC  ·  интервал %s с  ·  любая клавиша для выхода\n' "$(date -u +%T)" "$interval"
        if read -rsn1 -t "$interval" key; then break; else
            if (( $? < 128 )); then break; fi
        fi
    done
}

twm_pick() {
    local n
    echo '1 Minimal   2 Business   3 Technology   4 Portfolio   5 Maintenance'
    read -r -p 'Шаблон [1] > ' n || return 1
    case ${n:-1} in
        1) theme=minimal ;; 2) theme=business ;; 3) theme=technology ;;
        4) theme=portfolio ;; 5) theme=maintenance ;; *) return 1 ;;
    esac
    read -r -p 'Язык сайта ru / en [ru] > ' language || return 1
    language=${language:-ru}
    [[ $language == ru || $language == en ]]
}

twm_design() {
    local site_host site_port pending theme language answer
    twm_require_site || return 0
    twm_pick || return 0
    twm_action preview "$site_host" "$theme" "$language"
    read -r -p 'Заменить index.html выбранным шаблоном? [да/нет] ' answer || return 0
    if [[ $answer == да ]]; then twm_action site template "$theme" "$language" --yes; fi
}

twm_import_menu() {
    local name answer
    echo 'Проверка сайта Nginx • исходная статика и сертификаты остаются на месте.'
    if [[ -e /etc/twm/import.json ]]; then
        twm_action import status
        read -r -p 'Вернуть исходный сайт? Текущая копия уйдёт в архив. [да/нет] ' answer || return 0
        if [[ $answer == да ]]; then twm_action import detach --yes; fi
        return 0
    fi
    twm_action import list
    read -r -p 'Имя файла из sites-enabled (Enter для выхода) > ' name || return 0
    if [[ -n $name ]] && twm_import inspect "$name"; then
        read -r -p 'Подключить копию под управление TWM и перечитать Nginx? [да/нет] ' answer || return 0
        if [[ $answer == да ]]; then twm_action import attach "$name" --yes; fi
    fi
    return 0
}
