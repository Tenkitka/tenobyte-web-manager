# shellcheck shell=bash

# Read only the fields we need. Never execute the contents of os-release.
twm_platform() {
    local file=$1 arch=$2 key value id='' version=''
    if [[ -r $file ]]; then
        while IFS='=' read -r key value || [[ -n $key ]]; do
            value=${value%\"}
            value=${value#\"}
            value=${value%\'}
            value=${value#\'}
            case $key in
                ID) id=$value ;;
                VERSION_ID) version=$value ;;
            esac
        done < "$file"
    fi
    printf 'ОС           %s %s (%s)\n' "${id:-?}" "${version:-?}" "$arch"
    [[ $arch == x86_64 || $arch == amd64 ]] || return 3
    case "$id/$version" in
        debian/12|debian/13|ubuntu/22.04|ubuntu/24.04|ubuntu/26.04) return 0 ;;
        *) return 3 ;;
    esac
}

# ss -H -ltn returns the local address in field four. Match the whole port.
twm_listener() {
    local port=$1 sockets=$2 state addr
    while read -r state _ _ addr _; do
        [[ $state == LISTEN && ${addr##*:} == "$port" ]] && return 0
    done <<< "$sockets"
    return 1
}
