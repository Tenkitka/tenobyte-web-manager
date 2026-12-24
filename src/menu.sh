# shellcheck shell=bash

# Execute each action in its own strict shell. Return to the menu on failure.
twm_action() {
    local rc
    set +e
    ( set -e; twm_main "$@" )
    rc=$?
    set -e
    if (( rc )); then printf '\nОперация завершилась с кодом %s. Проверь сообщения выше.\n' "$rc"; fi
    return 0
}

twm_site_menu() {
    local choice action value answer
    local -a args
    while true; do
        printf '\nУПРАВЛЕНИЕ САЙТОМ\n'
        twm_action site show
        cat <<'MENU'

  1  Изменить заголовок вкладки     5  Подготовить новый порт
  2  Загрузить свой HTML           6  Подтвердить новый Target
  3  Вернуть шаблон Minimal        7  Отменить перенос порта
  4  Восстановить страницу         0  Назад
MENU
        read -r -p 'Выбор > ' choice || return 0
        args=()
        case $choice in
            0) return 0 ;;
            1) action=title; read -r -p 'Заголовок > ' value || return 0; args=("$value") ;;
            2) action=upload; read -r -p 'Полный путь к доверенному .html (до 2 МиБ) > ' value || return 0; args=("$value") ;;
            3) action=template; args=(minimal) ;;
            4) action=restore; twm_action site backups; read -r -p 'ID копии page.… > ' value || return 0; args=("$value") ;;
            5) action=port; read -r -p 'Новый локальный порт > ' value || return 0; args=("$value") ;;
            6) action=confirm; echo 'Старый порт будет отключён. Сначала проверь новый Target в Remnawave.' ;;
            7) action=cancel; echo 'Новый порт будет отключён. Сначала верни старый Target в Remnawave.' ;;
            *) continue ;;
        esac
        read -r -p 'Применить изменения? [да/нет] ' answer || return 0
        [[ $answer == да ]] || continue
        twm_action site "$action" "${args[@]}" --yes
    done
}

twm_menu() {
    local choice domain port mail answer
    local -a reg
    while true; do
        twm_status || :
        cat <<'MENU'

  1  Диагностика                   5  Сертификат и расписание
  2  План установки                6  Пробное продление
  3  Установить Minimal            7  Параметры Remnawave
  4  Управление сайтом             8  Обновить сводку
  0  Выход
MENU
        read -r -p 'Выбор > ' choice || return 0
        case $choice in
            0) return 0 ;;
            1) twm_action doctor ;;
            2|3)
                read -r -p 'Домен > ' domain || return 0
                read -r -p 'Порт [9443] > ' port || return 0
                twm_plan --plan --domain "$domain" --port "${port:-9443}" || continue
                if [[ $choice == 3 ]]; then
                    read -r -p 'Email (Enter для регистрации без email) > ' mail || return 0
                    echo 'Будут установлены зависимости, сайт, сертификат и таймер.'
                    echo "Условия Let's Encrypt https://letsencrypt.org/repository/"
                    read -r -p 'Принять условия и установить? [да/нет] ' answer || return 0
                    [[ $answer == да ]] || continue
                    reg=(--no-email)
                    if [[ -n $mail ]]; then reg=(--email "$mail"); fi
                    twm_action install --domain "$domain" --port "${port:-9443}" --yes --agree-tos "${reg[@]}"
                fi ;;
            4) twm_site_menu; continue ;;
            5) twm_action certificate status ;;
            6)
                read -r -p 'Запросить тестовое продление у ACME Staging? [да/нет] ' answer || return 0
                [[ $answer == да ]] || continue
                twm_action certificate test ;;
            7) twm_action site show ;;
            8) continue ;;
            *) continue ;;
        esac
        read -r -p 'Enter для возврата в меню ' answer || return 0
    done
}
