# shellcheck shell=bash

twm_render() {
    local domain=${1,,}
    twm_domain_valid "$domain" || { twm_form_error 'Некорректный домен.'; return 2; }
    cat <<HTML
<!doctype html>
<html lang="ru">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$domain</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f6f5ee;color:#153a35;font:1rem/1.5 system-ui,sans-serif}
main{max-width:76rem;padding:8vh 7vw;margin:auto;min-height:100vh;display:flex;flex-direction:column;justify-content:space-between}
header,footer{border-block-end:1px solid #153a3544;padding-block:1rem;overflow-wrap:anywhere}
header:before{content:"";display:inline-block;width:.85em;height:.85em;background:#d65638;border-radius:50%;margin-right:.7em}
h1{font-size:clamp(2.4rem,8vw,7.2rem);line-height:1.04;letter-spacing:-.05em;margin:.4em 0}
section{padding:10vh 0}p{max-width:33em;font-size:clamp(1rem,2vw,1.3rem)}
</style>
<main><header>$domain</header>
<section><h1>Сайт готовится<br>к запуску</h1>
<p>Здесь появится первая публикация. Загляните позже.</p></section>
<footer>$domain</footer></main>
</html>
HTML
}
