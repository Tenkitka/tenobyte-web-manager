# shellcheck shell=bash

twm_html_title() {
    local value=$1
    [[ -n $value && ${#value} -le 160 && ! $value =~ [[:cntrl:]] ]] || return 2
    printf '%s' "$value" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

twm_new_page() {
    local action=$1 value=$2 escaped
    case $action in
        title)
            escaped=$(twm_html_title "$value") || return 2
            # Only replace an unambiguous single-line title. Preserve the rest byte for byte.
            [[ $(grep -oE '<title>[^<]*</title>' "$index" | wc -l) == 1 ]] || {
                echo 'Нужен один простой <title> в одной строке.' >&2; return 3;
            }
            escaped=$(printf '%s' "$escaped" | sed 's/[\\&|]/\\&/g')
            sed "s|<title>[^<]*</title>|<title>$escaped</title>|" "$index"
            ;;
        upload)
            [[ $value == /* && $value == *.html && -f $value && ! -L $value ]] || return 2
            [[ $(realpath -e -- "$value") == "$value" ]] || return 2
            [[ $(stat -c %s -- "$value") -le 2097152 ]] || return 2
            LC_ALL=C grep -IqEi '<(!doctype[[:space:]]+html|html[ >])' "$value" || return 2
            iconv -f UTF-8 -t UTF-8 -- "$value" >/dev/null || return 2
            if grep -qE 'BEGIN .*PRIVATE KEY' "$value"; then return 2; fi
            cat -- "$value"
            ;;
        template) twm_render "$site_host" "$value" "${lang_choice:-ru}" ;;
        lang)
            local built
            built=$(sed -n 's/^<meta name="twm" content="\([a-z]*\):[a-z]*">$/\1/p' "$index")
            if [[ -z $built ]] && grep -q 'Здесь появится первая публикация' "$index"; then built=minimal; fi
            twm_theme "$built" || { echo 'Нужен встроенный шаблон.' >&2; return 2; }
            twm_render "$site_host" "$built" "$value" ;;
        restore)
            [[ $value =~ ^page\.[[:alnum:]]{8}$ ]] || return 2
            local dir=/var/backups/twm/$value
            [[ -f $dir/domain && $(<"$dir/domain") == "$site_host" && -f $dir/index.html && ! -L $dir/index.html ]] || return 3
            cat "$dir/index.html"
            ;;
        *) return 2 ;;
    esac
}

twm_atomic_copy() {
    local tmp
    tmp=$(mktemp "$(dirname "$2")/.twm.XXXXXXXX") || return 1
    if ! install -m "$3" -- "$1" "$tmp" || ! mv -fT -- "$tmp" "$2"; then
        rm -f -- "$tmp"
        return 1
    fi
}

twm_page_change() (
    local snapshot dirty=0
    snapshot=$(mktemp -d /var/backups/twm/page.XXXXXXXX)
    # shellcheck disable=SC2317,SC2329
    page_exit() {
        local rc=$?
        trap - EXIT
        if (( dirty )); then
            echo 'Проверка не прошла. Восстанавливаю предыдущую страницу.' >&2
            twm_atomic_copy "$snapshot/index.html" "$index" 644 || exit 7
        fi
        exit "$rc"
    }
    trap page_exit EXIT
    trap 'exit 5' INT TERM HUP
    twm_new_page "$1" "$2" > "$snapshot/new.html" || { echo 'Не удалось подготовить HTML. Исходная страница сохранена.'; exit 2; }
    [[ -s $snapshot/new.html ]] || exit 2
    if cmp -s "$index" "$snapshot/new.html"; then echo 'Страница уже актуальна.'; exit 0; fi
    cp -- "$index" "$snapshot/index.html"
    printf '%s\n' "$site_host" > "$snapshot/domain"
    printf 'Предыдущая страница • %s\n' "${snapshot##*/}"
    dirty=1
    twm_atomic_copy "$snapshot/new.html" "$index" 644
    twm_verify "$site_host" "$site_port" "$snapshot/body"
    dirty=0
    printf 'Для возврата выполни twm site restore %s --yes\n' "${snapshot##*/}"
)

twm_port_change() (
    local action=$1 new=$2 config_path=$3 snapshot sockets old=$site_port
    local marker=/etc/twm/pending-port state=/etc/twm/site
    case $action in
        port)
            [[ -z $pending ]] || { echo 'Сначала подтверди или отмени текущий перенос.'; exit 3; }
            twm_port_valid "$new" || exit 2
            [[ $new != "$old" ]] || { echo 'Этот порт уже используется сайтом.'; exit 0; }
            sockets=$(ss -Hltn)
            if twm_listener "$new" "$sockets"; then echo "Порт $new занят."; exit 3; fi
            ;;
        confirm|cancel)
            [[ -n $pending ]] || { echo 'Нет ожидающего переноса.'; exit 3; }
            new=$pending
            ;;
        *) exit 2 ;;
    esac
    snapshot=$(mktemp -d /var/backups/twm/port.XXXXXXXX)
    cp "$config_path" "$snapshot/nginx.conf"
    cp "$state" "$snapshot/site"
    if [[ -n $pending ]]; then cp "$marker" "$snapshot/pending"; fi
    printf 'Снимок %s\n' "$snapshot"
    awk -v old="$old" -v new="$new" -v action="$action" '
      $1=="listen" && $2=="127.0.0.1:"old && $3=="ssl" {
          a++
          if (action=="port") {
              print
              sub("127[.]0[.]0[.]1:"old, "127.0.0.1:"new)
          } else if (action=="confirm") next
      }
      $1=="listen" && $2=="127.0.0.1:"new && $3=="ssl" {
          b++
          if (action=="cancel") next
      }
      {print}
      END {if (a!=1 || b!=1) exit 3}
    ' "$config_path" > "$snapshot/candidate"
    # shellcheck disable=SC2317,SC2329
    port_exit() {
        trap - EXIT
        echo 'Возврат к предыдущему порту.' >&2
        twm_atomic_copy "$snapshot/nginx.conf" "$config_path" 644 || exit 7
        twm_atomic_copy "$snapshot/site" "$state" 600 || exit 7
        if [[ -f $snapshot/pending ]]; then
            twm_atomic_copy "$snapshot/pending" "$marker" 600 || exit 7
        else
            rm -f "$marker" || exit 7
        fi
        if ! nginx -t || ! systemctl reload nginx; then exit 7; fi
        exit 5
    }
    trap port_exit EXIT
    trap 'exit 5' INT TERM HUP
    twm_atomic_copy "$snapshot/candidate" "$config_path" 644
    twm_reload
    sleep 1
    if [[ $action != confirm ]]; then twm_verify "$site_host" "$old" "$snapshot/old"; fi
    if [[ $action != cancel ]]; then twm_verify "$site_host" "$new" "$snapshot/new"; fi
    case $action in
        port)
            printf '%s\n' "$new" > "$snapshot/next"
            twm_atomic_copy "$snapshot/next" "$marker" 600
            printf 'Оба порта активны. Обнови Target в Remnawave на 127.0.0.1:%s и проверь каскад.\n' "$new"
            echo 'Затем twm site confirm --yes. Для отмены верни прежний Target и запусти twm site cancel --yes.'
            ;;
        confirm)
            printf '%s %s\n' "$site_host" "$new" > "$snapshot/next"
            twm_atomic_copy "$snapshot/next" "$state" 600
            rm "$marker"
            printf 'Target 127.0.0.1:%s\n' "$new"
            ;;
        cancel) rm "$marker"; echo 'Новый слушатель убран.' ;;
    esac
    trap - EXIT INT TERM HUP
)

twm_site() (
    local site_host site_port pending action=${1:-show} index cfg path lang_choice=ru active_link
    case $action in
        show|backups) (( $# <= 1 )) || exit 2 ;;
        cancel|confirm) [[ $# == 2 && $2 == --yes ]] || exit 2 ;;
        template)
            if [[ $# == 4 && $4 == --yes ]]; then lang_choice=$3
            elif [[ $# != 3 || $3 != --yes ]]; then exit 2; fi
            twm_theme "$2" && [[ $lang_choice == ru || $lang_choice == en ]] || exit 2 ;;
        title|upload|lang|port|restore) [[ $# == 3 && $3 == --yes && -n $2 ]] || exit 2 ;;
        *) exit 2 ;;
    esac
    if [[ $action != show && $action != backups ]]; then
        (( EUID == 0 )) || { echo 'Нужны права root.'; exit 3; }
        twm_admin_path
        umask 077
        exec 9>/run/lock/twm.lock
        flock -n 9 || { echo 'Сайт занят другой операцией.'; exit 3; }
    fi
    twm_require_site
    case $action in
        show) twm_card; exit 0 ;;
        backups)
            for path in /var/backups/twm/page.????????; do
                [[ -f $path/domain && $(<"$path/domain") == "$site_host" ]] || continue
                printf '%s   %s\n' "${path##*/}" "$(date -u -r "$path/index.html" '+%F %T UTC')"
            done
            exit 0 ;;
    esac
    index=/var/www/twm/$site_host/index.html
    cfg=/etc/nginx/sites-available/twm-$site_host.conf
    for path in "$index" "$cfg" /etc/twm/site; do
        [[ -f $path && $(realpath -e "$path") == "$path" && $(stat -c %u "$path") == 0 ]] || {
            echo "Небезопасный путь или владелец $path"; exit 3;
        }
    done
    active_link="/etc/nginx/sites-enabled/twm-$site_host.conf"
    if [[ -f /etc/twm/import.json ]]; then
        active_link=$(twm_import link)
    fi
    [[ $(readlink -f "$active_link") == "$cfg" ]] || exit 3
    install -d -m 700 /var/backups/twm
    case $action in
        port|confirm|cancel) twm_port_change "$action" "${2:-}" "$cfg" ;;
        *) twm_page_change "$action" "$2" ;;
    esac
)
