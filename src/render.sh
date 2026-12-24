# shellcheck shell=bash

twm_theme() {
    case $1 in minimal|business|technology|portfolio|maintenance) return 0 ;; *) return 2 ;; esac
}

twm_render() {
    local LC_ALL=C domain=${1,,} theme=${2:-minimal} lang=${3:-ru}
    local tag heading intro a b c x y z nav more
    twm_domain_valid "$domain" && twm_theme "$theme" || return 2
    case $lang in
        ru) nav='Подробнее'; more='Наверх' ;;
        en) nav='Explore'; more='Back to top' ;;
        *) return 2 ;;
    esac
    case $theme/$lang in
        minimal/ru)
            tag='Первый выпуск'; heading='Скоро здесь'; intro='Готовим небольшое издание о вещах, которые обычно ускользают от внимания.'
            a='Наблюдения'; x='Короткие заметки о повседневных деталях.'
            b='Разговоры'; y='Люди и идеи, которые меняют наш взгляд.'
            c='Коллекции'; z='Подборки для неспешного чтения.' ;;
        minimal/en)
            tag='First edition'; heading='Coming soon'; intro='A small publication about the things we tend to overlook is taking shape.'
            a='Field notes'; x='Small details from everyday life.'
            b='Conversations'; y='People and ideas that shift our perspective.'
            c='Collections'; z='Reading lists to take your time with.' ;;
        business/ru)
            tag='Студия стратегии'; heading='От идеи<br>до запуска'; intro='Помогаем командам понять свой рынок, выбрать направление и спланировать запуск продукта.'
            a='Исследование'; x='Беседуем с клиентами и изучаем, как они выбирают продукт.'
            b='Стратегия'; y='Определяем аудиторию, ценность предложения и критерии успеха.'
            c='Запуск'; z='Тестируем гипотезу на небольшой аудитории и уточняем план.' ;;
        business/en)
            tag='Strategy studio'; heading='From idea<br>to launch'; intro='We help teams understand their market, choose a direction and plan a product launch.'
            a='Research'; x='We interview customers to learn how they make decisions.'
            b='Strategy'; y='We define the audience, value proposition and measures of success.'
            c='Launch'; z='We test the idea with a small audience and refine the plan.' ;;
        technology/ru)
            tag='Лаборатория данных'; heading='Живые<br>сигналы'; intro='Заметки об устройстве систем, которые превращают потоки событий в понятные графики.'
            a='Сбор'; x='Отделяем измерения от служебных сообщений и приводим время к UTC.'
            b='Анализ'; y='Сравниваем текущие значения с привычным диапазоном для каждого часа.'
            c='Визуализация'; z='На графике отмечаем интервалы без данных, чтобы отличить их от нуля.' ;;
        technology/en)
            tag='Data lab'; heading='Live<br>signals'; intro='Notes on building systems that turn a stream of events into readable charts.'
            a='Collect'; x='Separate measurements from service messages and normalize timestamps to UTC.'
            b='Analyze'; y='Compare current values with the typical range for each hour.'
            c='Visualize'; z='Mark missing intervals so readers can tell them apart from zero.' ;;
        portfolio/ru)
            tag='Избранные работы'; heading='Форма<br>и цвет'; intro='Визуальный дневник. Три этюда о равновесии, масштабе и ритме простых геометрических фигур.'
            a='Орбита'; x='Круг и касательная. Исследование равновесия.'
            b='Модуль'; y='Один элемент в трёх масштабах.'
            c='Пауза'; z='Ритм цветных плоскостей и пустого пространства.' ;;
        portfolio/en)
            tag='Selected work'; heading='Shape<br>and color'; intro='A visual journal. Three geometric studies exploring balance, scale and rhythm.'
            a='Orbit'; x='A circle and its tangent. An exercise in balance.'
            b='Module'; y='One shape at three different scales.'
            c='Pause'; z='A rhythm of colored planes and open space.' ;;
        maintenance/ru)
            tag='Техническое обслуживание'; heading='Пауза<br>в работе'; intro='Сайт временно недоступен. Попробуйте открыть страницу позже.'
            a='Что происходит?'; x='Идёт техническое обслуживание сайта.'
            b='Что делать?'; y='Сохраните адрес и вернитесь к нему позже.'
            c='Когда вернуться?'; z='После завершения работ главная страница снова откроется по этому адресу.' ;;
        maintenance/en)
            tag='Maintenance'; heading='Taking<br>a break'; intro='The site is temporarily unavailable. Please try again later.'
            a='What happened?'; x='The website is undergoing maintenance.'
            b='What can I do?'; y='Bookmark this address and visit again later.'
            c='Where to return?'; z='The home page will be available at this same address once work is complete.' ;;
        *) return 2 ;;
    esac
    cat <<HTML
<!doctype html>
<html lang="$lang">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="twm" content="$theme:$lang">
<title>$domain</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Ccircle cx='12' cy='12' r='11' fill='%23df573a'/%3E%3C/svg%3E">
<style>
*{box-sizing:border-box}body{--paper:#f8f6ef;--ink:#193f35;--accent:#b73a1d;--art:#dd5032;--panel:#e5e9db;margin:0;background:var(--paper);color:var(--ink);font:1rem/1.5 system-ui,sans-serif}
.business{--paper:#f0f3f6;--ink:#102947;--accent:#174baf;--art:#306ae4;--panel:#dce7fa}
.technology{--paper:#0e1721;--ink:#e3f6fd;--accent:#8af5cb;--art:#65edc2;--panel:#192937}
.portfolio{--paper:#f8eaea;--ink:#321e52;--accent:#752446;--art:#ff6043;--panel:#dfd1f6}
.maintenance{--paper:#fff8e4;--ink:#332c24;--accent:#824014;--art:#ffb426;--panel:#f8e7c2}
main{width:min(88%,76rem);margin:auto}header,footer{display:flex;align-items:center;justify-content:space-between;gap:1em;padding:1.55em 0;flex-wrap:wrap}
header,#details{border-bottom:1px solid currentColor}b{overflow-wrap:anywhere}b:before{content:"";display:inline-block;background:var(--art);height:.78em;width:.78em;border-radius:50%;margin-right:.65em}
a{color:inherit;text-underline-offset:.32em;font-weight:600}a:focus-visible{outline:3px solid var(--accent);outline-offset:6px}
.hero{display:grid;grid-template-columns:1.25fr 1fr;align-items:center;gap:5%;padding:clamp(2.5rem,6vw,6rem) 0}
small,footer{font:600 .8rem/1.6 monospace;letter-spacing:.08em;text-transform:uppercase;color:var(--accent)}
h1{font-size:clamp(2.6rem,6.4vw,6.1rem);letter-spacing:-.065em;line-height:1.02;margin:.27em 0;overflow-wrap:anywhere}
.minimal h1,.portfolio h1{font-family:Georgia,serif;font-weight:400}.portfolio h1{font-style:italic}
.hero p{font-size:clamp(1rem,1.5vw,1.28rem);max-width:38ch;margin-bottom:0}
svg{display:block;width:100%;height:auto;background:var(--panel);color:var(--art);border-radius:1rem}
.minimal svg{border-radius:50% 50% 1rem 1rem}.technology svg{border:1px solid #335064}
#details{display:grid;grid-template-columns:repeat(3,1fr);gap:4%;padding:2rem 0;border-top:1px solid currentColor}
h2{font-size:1.25rem;margin:.5em 0;letter-spacing:-.02em}article p{margin:0;max-width:34ch}
.portfolio article:before{content:"";display:block;height:8rem;margin-bottom:1rem;background:radial-gradient(circle at 50% 50%,var(--art) 0 30%,transparent 31%),linear-gradient(30deg,var(--ink) 49%,var(--panel) 50%)}
.portfolio article:nth-child(2):before{background:repeating-radial-gradient(circle at bottom,var(--ink) 0 18px,var(--panel) 19px 36px)}
.portfolio article:last-child:before{background:repeating-linear-gradient(110deg,var(--art) 0 30px,var(--panel) 30px 60px,var(--ink) 60px 75px)}
@media(max-width:740px){.hero,#details{grid-template-columns:1fr;gap:1.8rem}.hero{padding:2rem 0}svg{max-width:28rem;margin:auto}h1{font-size:clamp(2.6rem,11vw,4.7rem)}}
</style></head>
<body class="$theme"><main id="top">
<header><b>$domain</b><a href="#details">$nav ↓</a></header>
<section class="hero"><div><small>$tag</small><h1>$heading</h1><p>$intro</p></div>
<svg viewBox="0 0 480 360" aria-hidden="true" fill="none">
HTML
    case $theme in
        minimal) echo '<circle cx="240" cy="142" r="85" fill="currentColor"/><path d="M0 180Q90 245 250 212T480 174V360H0Z" fill="#69947b"/><path d="M0 240Q80 210 200 258T480 227V360H0Z" fill="#193f35"/><path d="M0 318Q290 220 480 334" stroke="#f8f6ef" stroke-width="2"/>' ;;
        business) echo '<path fill="#102947" d="M60 323V196L166 90V323Z"/><path fill="#7299ed" d="M166 323V187L272 81V323Z"/><path fill="currentColor" d="M272 323V143L378 37V323Z"/><path d="M38 259L248 49H190M248 49V106" stroke="white" stroke-width="6"/>' ;;
        technology) echo '<defs><pattern id="grid" width="32" height="32" patternUnits="userSpaceOnUse"><circle cx="16" cy="16" r="1.6" fill="#87acc1"/></pattern></defs><rect width="480" height="360" fill="url(#grid)"/><path d="M0 240H98L174 151L256 248L372 112H480" stroke="#4981cc" stroke-width="3"/><path d="M0 195H60L100 105L169 277L239 61L305 211L347 160H480" stroke="currentColor" stroke-width="6"/><circle cx="239" cy="61" r="12" fill="currentColor"/>' ;;
        portfolio) echo '<circle cx="155" cy="140" r="111" fill="currentColor"/><path d="M270 25L440 319H100Z" fill="#321e52"/><circle cx="269" cy="220" r="58" fill="#ffd66d"/><path d="M45 310L419 35" stroke="#fff" stroke-width="4"/>' ;;
        maintenance) echo '<circle cx="240" cy="180" r="130" stroke="#332c24" stroke-width="22" stroke-dasharray="4 13"/><circle cx="240" cy="180" r="104" fill="currentColor"/><path d="M215 133V227M265 133V227" stroke="#332c24" stroke-width="23" stroke-linecap="round"/>' ;;
    esac
    cat <<HTML
</svg></section>
<section id="details">
<article><small>01</small><h2>$a</h2><p>$x</p></article>
<article><small>02</small><h2>$b</h2><p>$y</p></article>
<article><small>03</small><h2>$c</h2><p>$z</p></article>
</section>
<footer><span>$tag</span><a href="#top">$more ↑</a></footer>
</main></body></html>
HTML
}

twm_preview() {
    local file
    [[ $# == 3 ]] || return 2
    file=$(mktemp /tmp/twm-preview-XXXXXXXX.html) || return 3
    if ! twm_render "$@" > "$file"; then rm -f -- "$file"; return 2; fi
    printf 'Предпросмотр без публикации • %s\nСкачай HTML по SSH и открой локально. После просмотра файл можно удалить.\n' "$file"
}
