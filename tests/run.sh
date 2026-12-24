#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
for script in src/*.sh build.sh tests/*.sh; do bash -n "$script"; done
bash build.sh
cp dist/twm.sh "$tmp/standalone.sh"
cp dist/twm-doctor.sh "$tmp/doctor.sh"
bash build.sh
cmp "$tmp/standalone.sh" dist/twm.sh
cmp "$tmp/doctor.sh" dist/twm-doctor.sh
# shellcheck source=src/platform.sh
source src/platform.sh
count=0
expect() {
    local expected=$1 rc=0
    shift
    "$@" > "$tmp/out" 2>&1 || rc=$?
    if [[ $rc != "$expected" ]]; then
        printf 'FAIL (%s instead of %s) %s\n' "$rc" "$expected" "$*" >&2
        cat "$tmp/out" >&2
        exit 1
    fi
    (( ++count ))
}
for os in debian/12 debian/13 ubuntu/22.04 ubuntu/24.04 ubuntu/26.04; do
    printf 'ID=%s\nVERSION_ID="%s"\n' "${os%/*}" "${os#*/}" > "$tmp/release"
    expect 0 twm_platform "$tmp/release" x86_64
done
expect 3 twm_platform "$tmp/release" aarch64
printf 'ID=debian\nVERSION_ID=11\n' > "$tmp/release"
expect 3 twm_platform "$tmp/release" x86_64
listeners=$'LISTEN 0 511 [::]:8443 [::]:*\nLISTEN 0 511 127.0.0.1:9443 0.0.0.0:*'
expect 1 twm_listener 443 "$listeners"
expect 0 twm_listener 8443 "$listeners"
expect 0 twm_listener 9443 "$listeners"
expect 0 twm_listener 443 'LISTEN 0 4096 *:443 *:*'
expect 1 twm_listener 80 ''
# shellcheck source=src/doctor.sh
source src/doctor.sh
# Mock reached indirectly through twm_site_check.
# shellcheck disable=SC2317,SC2329
curl() { printf '%s' "$mock_response"; }
mock_response='200 2'
local_site='LISTEN 0 511 127.0.0.1:9443 0.0.0.0:*'
xray='LISTEN 0 511 *:443 *:* users:(("rw-core",pid=10,fd=5))'
expect 5 twm_site_check node.example 9443 "$local_site"
expect 5 twm_site_check node.example 9443 "$xray"
expect 0 twm_site_check node.example 9443 "$local_site"$'\n'"$xray"
expect 5 twm_site_check node.example 9443 "$local_site"$'\n'"${xray/rw-core/nginx}"
expect 5 twm_site_check node.example 9443 "${local_site/127.0.0.1/0.0.0.0}"$'\n'"$xray"
mock_response='404 2'
expect 5 twm_site_check node.example 9443 "$local_site"$'\n'"$xray"
unset -f curl
version=$(<VERSION)
# shellcheck source=src/preflight.sh
source src/preflight.sh
dig() {
    printf ';; status: NOERROR,\n'
    if [[ ${!#} == A ]]; then printf 'node.example. 60 IN A 192.0.2.1\n'; fi
    if [[ ${!#} == AAAA ]]; then printf 'node.example. 60 IN AAAA 2001:db8::1\n'; fi
}
expect 0 twm_check_dns node.example $'192.0.2.1\n2001:db8::1'
expect 4 twm_check_dns node.example 192.0.2.1
expect 4 twm_check_dns node.example 192.0.2.10
# shellcheck source=src/site.sh
source src/site.sh
# shellcheck source=src/plan.sh
source src/plan.sh
# shellcheck source=src/render.sh
source src/render.sh
# shellcheck disable=SC2034
site_host=node.example.com
# shellcheck source=src/status.sh
source src/status.sh
expect 0 twm_port_valid 9443
expect 2 bash "$tmp/standalone.sh" certificate reset
expect 1 twm_port_valid 443
expect 1 twm_port_valid 65536
expect 1 twm_port_valid '2+2'
expect 0 twm_html_title 'Один & два <три>'
[[ $(<"$tmp/out") == 'Один &amp; два &lt;три&gt;' ]]
expect 2 twm_html_title $'bad\nline'
expect 2 twm_html_title ''
expect 2 twm_html_title "$(printf '%0161d' 1)"
# shellcheck disable=SC2034
index=$tmp/index.html
printf '<title>First</title>\n<p>Stay</p>\n' > "$tmp/index.html"
expect 0 twm_new_page title 'A|B & <x>'
[[ $(<"$tmp/out") == $'<title>A|B &amp; &lt;x&gt;</title>\n<p>Stay</p>' ]]
expect 2 twm_new_page restore ../../etc
expect 2 twm_new_page upload relative.html
expect 2 twm_new_page template missing
# shellcheck disable=SC2317,SC2329
ss() { printf '%s\n' "$xray"; }
expect 0 twm_ports 443 80
[[ $(<"$tmp/out") == *rw-core* && $(<"$tmp/out") == *свободен* ]]
unset -f ss
cd "$tmp"
cli=(bash ./standalone.sh)
expect 0 "${cli[@]}" --version
[[ $(<out) == "Tenobyte Web Manager $version" ]]
expect 0 "${cli[@]}" render node.example.com
[[ $(<out) == *'<title>node.example.com</title>'* ]]
for theme in minimal business technology portfolio maintenance; do
    for language in ru en; do
        expect 0 "${cli[@]}" render node.example.com "$theme" "$language"
        [[ $(<out) == *"<html lang=\"$language\">"* && $(<out) == *"$theme:$language"* && $(<out) == *'</html>'* ]]
    done
done
expect 2 "${cli[@]}" render node.example.com test
expect 2 "${cli[@]}" render node.example.com minimal fr
expect 2 "${cli[@]}" site lang en
expect 2 "${cli[@]}" site template business en
expect 2 "${cli[@]}" watch 0
expect 2 "${cli[@]}" preview bad minimal ru
expect 2 "${cli[@]}" render '<script>.test'
expect 0 "${cli[@]}" </dev/null
expect 2 "${cli[@]}" install --domain node.example.com
expect 2 "${cli[@]}" install --domain node.example.com --yes
expect 2 "${cli[@]}" install --domain node.example.com --yes --no-email
expect 2 "${cli[@]}" install --domain node.example.com --yes --agree-tos
expect 2 "${cli[@]}" install --domain node.example.com --yes --reuse-accounts --no-email
expect 2 "${cli[@]}" install --domain node.example.com --yes --email bad
expect 2 "${cli[@]}" install --domain node.example.com --yes --template business
expect 2 "${cli[@]}" install --domain node.example.com --yes --lang en
expect 2 "${cli[@]}" install --domain node.example.com --yes --network system
expect 2 "${cli[@]}" install --plan --yes --reuse-accounts --domain node.example.com
expect 2 "${cli[@]}" install --plan --domain
expect 2 "${cli[@]}" install --plan --domain example.com --domain example.org
expect 2 "${cli[@]}" install --plan --domain example.com --yes
expect 2 "${cli[@]}" doctor --bad
expect 2 "${cli[@]}" status --yes
expect 2 "${cli[@]}" site title unsigned
expect 2 "${cli[@]}" site upload /tmp/file.html
expect 2 "${cli[@]}" site confirm
expect 2 "${cli[@]}" site cancel
expect 2 "${cli[@]}" site port 9543
expect 2 "${cli[@]}" site restore page.12345678
expect 2 "${cli[@]}" site unknown
expect 2 bash ./doctor.sh site show
expect 2 "${cli[@]}" doctor --domain 'https://node.example'
expect 2 "${cli[@]}" doctor --domain node.example --port 443
expect 2 bash ./doctor.sh --domain '*.example'
expect 2 bash ./doctor.sh install --yes
plan=("${cli[@]}" install --plan --domain)
expect 0 "${plan[@]}" NODE.Example.com
[[ $(<out) == *node.example.com* && $(<out) == *127.0.0.1:9443* ]]
# These inputs must stay literal when passed to the CLI.
# shellcheck disable=SC2016
for name in 'localhost' '127.0.0.1' '-host.tld' 'x-.test' '.foo.com' 'foo..com' 'foo.com.' 'a/b.com' \
    '*.com' 'host:123' '$(touch bad).com' $'a.org\nx' 'https://x.org' "$(printf '%064d' 1).com"; do
    expect 2 "${plan[@]}" "$name"
done
# shellcheck disable=SC2016
for port in 0 08080 443 1023 65536 1e4 '22+33' 'a[$(touch bad)]'; do
    expect 2 "${plan[@]}" example.com --port "$port"
done
[[ ! -e bad ]]
for port in 1024 65535; do
    expect 0 "${plan[@]}" node.example.com --port "$port" --lang en --network system --template business
    [[ $(<out) == *"127.0.0.1:$port"* ]]
done
expect 2 "${plan[@]}" example.org --template unknown
expect 2 "${plan[@]}" example.org --network unknown
expect 2 "${plan[@]}" example.org --lang unknown
printf 'OK • %d проверок, повторяемая сборка и синтаксис Bash\n' "$count"
