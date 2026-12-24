#!/usr/bin/env bash
# Run on an isolated Linux test VM, using a local disposable certificate.
set -euo pipefail
domain=${1:-node.example.com}
bundle=${2:-dist/twm.sh}
umask 077
dir=$(mktemp -d)
pid=''
cleanup() {
    if [[ -n $pid ]]; then
        kill -QUIT "$pid" 2>/dev/null || :
        wait "$pid" || :
    fi
    rm -rf -- "$dir"
}
trap cleanup EXIT
bash "$bundle" render "$domain" > "$dir/index.html"
mkdir -p "$dir/.well-known/acme-challenge"
echo webroot-ok > "$dir/.well-known/acme-challenge/probe"
chmod 711 "$dir" "$dir/.well-known" "$dir/.well-known/acme-challenge"
chmod 644 "$dir/index.html" "$dir/.well-known/acme-challenge/probe"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
    -keyout "$dir/key" -out "$dir/cert" -days 1 -subj "/CN=$domain" \
    -addext "subjectAltName=DNS:$domain"
cat > "$dir/nginx.conf" <<CONF
pid $dir/nginx.pid;
error_log stderr error;
events {}
http {
    access_log off;
    server {
        listen 127.0.0.1:19080;
        server_name $domain;
        location ^~ /.well-known/acme-challenge/ { root $dir; }
        location / { return 404; }
    }
    server {
        listen 127.0.0.1:9443 ssl;
        http2 on;
        server_name $domain;
        ssl_certificate $dir/cert;
        ssl_certificate_key $dir/key;
        root $dir;
        location = / { try_files /index.html =404; }
        location / { return 404; }
    }
}
CONF
nginx -p "$dir/" -c nginx.conf -t
nginx -p "$dir/" -c nginx.conf -g 'daemon off;' &
pid=$!
sleep 1
kill -0 "$pid"
curl_opts=(-fsS --noproxy '*' --max-time 5)
[[ $(curl "${curl_opts[@]}" --resolve "$domain:19080:127.0.0.1" \
    "http://$domain:19080/.well-known/acme-challenge/probe") == webroot-ok ]]
version=$(curl "${curl_opts[@]}" --tlsv1.3 --http2 --cacert "$dir/cert" \
    --resolve "$domain:9443:127.0.0.1" -o "$dir/body" -w '%{http_version} %{http_code}' "https://$domain:9443/")
[[ $version == '2 200' ]]
cmp "$dir/index.html" "$dir/body"
printf 'OK %s • Webroot loopback, TLS 1.3, HTTP/2 200, HTML совпадает\n' "$domain"
