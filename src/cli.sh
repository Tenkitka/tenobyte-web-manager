# shellcheck shell=bash

twm_help() {
    cat <<'HELP'
twm                                    Главное меню в терминале
twm status                             Состояние сервера и сайта
twm watch [5]                          Обновление каждые 2–60 секунд
twm import list|status                 Сайты Nginx или текущий импорт
twm import inspect ИМЯ                 Проверка без записи
twm import attach ИМЯ --yes            Подключить копию статики
twm import detach --yes                Вернуть исходный сайт
twm doctor [--domain node.example.com] [--port 9443]
twm certificate status|test            Сертификат или проверка Staging
twm site show|backups                  Параметры Remnawave или копии
twm site title "Текст" --yes           Заголовок вкладки
twm site upload /path/index.html --yes Доверенный HTML до 2 МиБ
twm site template ИМЯ [ru|en] --yes    Применить встроенную страницу
twm site lang ru|en --yes              Пересобрать встроенную страницу
twm site restore page.XXXXXXXX --yes   Восстановить страницу
twm site port 9543 --yes               Добавить второй Target
twm site confirm|cancel --yes          Завершить или отменить смену порта
twm render ДОМЕН [ИМЯ] [ru|en]         Вывести HTML
twm preview ДОМЕН ИМЯ ru|en            Временный HTML без публикации
ИМЯ шаблона: minimal, business, technology, portfolio, maintenance
twm install --plan --domain node.example.com [--check] [--port 9443]
twm install --domain node.example.com --yes --agree-tos --no-email
    [--port 9443] [--staging-only]  Вместо --no-email доступен --email EMAIL
    --agree-tos означает согласие с условиями https://letsencrypt.org/repository/
    Для существующих аккаунтов доступен --reuse-accounts вместо --agree-tos --no-email.
twm --version
HELP
}

twm_main() {
    if (( $# == 0 )); then
        if [[ -t 0 ]]; then twm_menu; else twm_help; fi
        return 0
    fi
    local command=$1
    shift
    case $command in
        install) twm_plan "$@" ;;
        doctor) twm_doctor "$@" ;;
        render) (( $# >= 1 && $# <= 3 )) || return 2; twm_render "$@" ;;
        preview) twm_preview "$@" ;;
        import) twm_import "$@" ;;
        watch) twm_watch "$@" ;;
        certificate) twm_certificate "$@" ;;
        site) twm_site "$@" ;;
        status) (( $# == 0 )) || return 2; twm_status ;;
        --version) (( $# == 0 )) || return 2; printf 'Tenobyte Web Manager %s\n' "$TWM_VERSION" ;;
        -h|--help) (( $# == 0 )) || return 2; twm_help ;;
        *) twm_form_error 'См. twm --help.'; return 2 ;;
    esac
}
