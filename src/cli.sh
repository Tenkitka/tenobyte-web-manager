# shellcheck shell=bash

twm_help() {
    cat <<'HELP'
twm doctor                     Проверить локальное окружение
twm install --plan --domain node.example.com [--check]
twm render node.example.com    HTML шаблона Minimal в stdout
    [--port 9443] [--network ipv4|system] [--lang ru|en]
    [--template minimal|business|technology|portfolio|maintenance]
twm --version                  Версия сборки
В этой сборке доступен только просмотр. Установка отключена.
HELP
}

twm_menu() {
    local choice domain port
    while true; do
        printf '\nTenobyte Web Manager %s\n1. Диагностика\n2. Предварительный план\n0. Выход\n' "$TWM_VERSION"
        read -r -p '> ' choice || return 0
        case $choice in
            0) return 0 ;;
            1) twm_doctor || : ;;
            2)
                read -r -p 'Домен > ' domain || return 0
                read -r -p 'Порт [9443] > ' port || return 0
                twm_plan --plan --domain "$domain" --port "${port:-9443}" || :
                ;;
            *) printf 'Выбери 0, 1 или 2.\n' ;;
        esac
    done
}

twm_main() {
    if (( $# == 0 )); then
        if [[ -t 0 ]]; then twm_menu; else twm_help; fi
        return 0
    fi
    if [[ $1 == install ]]; then shift; twm_plan "$@"; return; fi
    if [[ $1 == render && $# == 2 ]]; then twm_render "$2"; return; fi
    (( $# == 1 )) || { twm_form_error 'Лишние аргументы.'; return 2; }
    case "$1" in
        --version) printf 'Tenobyte Web Manager %s\n' "$TWM_VERSION" ;;
        -h|--help) twm_help ;;
        doctor) twm_doctor ;;
        *) twm_form_error 'См. twm --help.'; return 2 ;;
    esac
}
