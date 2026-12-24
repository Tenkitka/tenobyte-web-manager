"""Conservative import of a single static loopback vhost."""
import os, re, sys, json, shutil, tempfile, subprocess, time, fcntl
from pathlib import Path as P

os.environ['PATH'] = '/usr/sbin:/usr/bin:/sbin:/bin'
os.umask(0o077)
enabled = P('/etc/nginx/sites-enabled')
available = P('/etc/nginx/sites-available')
base = P('/etc/twm')
meta = base / 'import.json'
site = base / 'site'
store = P('/var/backups/twm')


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def run(*args):
    return subprocess.check_output(args, timeout=20)


def inspect(name):
    check(re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9._-]*', name), 'Недопустимое имя')
    link = enabled / name
    src = link.resolve(strict=True)
    check(link.is_symlink() and src.parent == available and src.is_file(), 'Нужна ссылка на sites-available')
    text = src.read_text()
    clean = re.sub(r'#.*', '', text)
    def single(pattern):
        hits = re.findall(pattern, clean, re.M)
        check(len(hits) == 1, 'Нужна одна директива ' + pattern)
        return hits[0]
    names = set(re.findall(r'\bserver_name\s+([^;]+);', clean))
    check(len(names) == 1, 'Общий хост')
    d = names.pop().strip()
    check(re.fullmatch(r'[a-z0-9-]+(?:\.[a-z0-9-]+)+', d) and len(d) < 240, 'Нужен один домен')
    check(not re.search(r'\b(?:\w+_pass|alias|lua\w*|perl|include\s+(?!/etc/letsencrypt/options-ssl-nginx\.conf;))', clean), 'Сложный хост. Только диагностика.')
    p = single(r'\blisten\s+127\.0\.0\.1:(\d+)\s+ssl\s*(?:http2)?\s*;')
    check(1024 <= int(p) <= 65535, 'Порт вне диапазона')
    for listen in re.findall(r'\blisten\s+([^;]+);', clean):
        check(listen.split()[0] in ('80','[::]:80','127.0.0.1:'+p), 'Дополнительный слушатель')
    root = P(single(r'^\s*root\s+(/var/www/[\w.-]+)\s*;'))
    cert = single(r'\bssl_certificate\s+(/[\w./-]+);')
    check(root.resolve() == root and not root.name.startswith('.') and root.name not in ('twm','twm-acme') and root.parent == P('/var/www'), 'Проверь root')
    check((root/'index.html').is_file(), 'Нет index.html')
    check(P(cert).is_file(), 'Нет сертификата')
    san = run('openssl','x509','-in',cert,'-noout','-ext','subjectAltName').decode().splitlines()
    check(len(san)==2 and san[1].strip()=='DNS:'+d, 'Нужен отдельный сертификат домена')
    active = run('nginx','-T').decode()
    check(str(link)+':' in active and active.count(str(root)+';') == 1, 'Общий или неактивный root')
    size = 0
    for f in root.rglob('*'):
        check(not f.is_symlink() and not f.name.startswith('.') and (f.is_file() or f.is_dir()), 'Скрытый файл, ссылка или спецфайл')
        if f.is_file():
            check(f.suffix.lower() in '.html .css .js .png .jpg .jpeg .svg .gif .ico .webp .woff .woff2 .avif .txt'.split(), 'Проверь типы файлов')
            size += f.stat().st_size
            check(size <= 67108864, 'Лимит 64 МиБ')
    print(f'{d} • 127.0.0.1:{p} • {root} • {size} байт\n{cert} • продление остаётся внешним')
    return dict(domain=d, port=p, cert=cert, root=str(root), link=str(link), original=os.readlink(link))


def probe(info, root):
    d,p = info['domain'],info['port']
    body = run('curl','-q','--noproxy','*','--max-time','7','--http2','--tlsv1.3','-fsS',
               '--resolve',f'{d}:{p}:127.0.0.1', f'https://{d}:{p}/')
    check(body == (root/'index.html').read_bytes(), 'Ответ сайта отличается от index.html')


def switch(link, target):
    with tempfile.TemporaryDirectory(dir=available) as tmp:
        new = P(tmp)/'link'
        new.symlink_to(target)
        new.replace(link)
    run('nginx','-t')
    run('systemctl','reload','nginx')
    time.sleep(1)


def main(args):
    if args == ['list']:
        for f in sorted(enabled.iterdir()):
            if f.is_symlink() and re.fullmatch(r'[\w.-]+', f.name):
                print(f.name)
        return
    check(os.geteuid() == 0, 'Нужны права root')
    if args[:1] == ['inspect'] and len(args)==2:
        i = inspect(args[1])
        probe(i,P(i['root']))
        print('HTTPS проверен. Без изменений.')
        return
    if args in (['status'],['cert'],['link']):
        i = json.loads(meta.read_text())
        print(i.get(args[0],json.dumps(i,ensure_ascii=False,indent=2)))
        return
    attach = len(args)==3 and args[0]=='attach' and args[2]=='--yes'
    check(attach or args==['detach','--yes'], 'import list | inspect NAME | attach NAME --yes | status | detach --yes')
    lock = open('/run/lock/twm.lock','a')
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    if attach:
        check(not base.exists() and not base.is_symlink(), 'Уже есть /etc/twm. Импорт остановлен.')
        i = inspect(args[1])
    else:
        i = json.loads(meta.read_text())
        check(not (base/'pending-port').exists(), 'Заверши перенос порта')
    link = P(i['link'])
    old = os.readlink(link)
    d = i['domain']
    root = P(i['root'])
    copy = P('/var/www/twm')/d
    cfg = available/f'twm-{d}.conf'
    check(not copy.parent.is_symlink(), 'Недопустимая ссылка')
    if copy.parent.exists():
        check(copy.parent.stat().st_uid == 0 and not copy.parent.stat().st_mode & 0o022, 'Проверь владельца каталога TWM')
    store.mkdir(mode=0o700,parents=True,exist_ok=True)
    snap = P(tempfile.mkdtemp(prefix='import.',dir=store))
    print('Снимок',snap)
    if attach:
        check(not any(f.exists() or f.is_symlink() for f in (cfg,copy)), 'Целевые файлы уже существуют')
        probe(i,root)
        shutil.copy2(link,snap/'original.conf')
        (snap/'link').write_text(old)
        replacement,n = re.subn(r'(?m)^(\s*root\s+)'+re.escape(str(root))+r'(\s*;)',r'\g<1>'+str(copy)+r'\2',link.read_text())
        check(n==1,'Неоднозначный root')
        dest = str(cfg)
    else:
        check(link.resolve()==cfg and (link.parent/i['original']).is_file(), 'Ссылка изменилась')
        dest = i['original']
    switched = False
    try:
        if attach:
            base.mkdir()
            if not copy.parent.exists():
                copy.parent.mkdir()
                copy.parent.chmod(0o755)
            shutil.copytree(root,copy,symlinks=True)
            for f in [copy,*copy.rglob('*')]:
                check(not f.is_symlink(),'Ссылка при копировании')
                f.chmod(0o755 if f.is_dir() else 0o644)
            cfg.write_text(replacement)
            meta.write_text(json.dumps(i))
            site.write_text(d+' '+i['port']+'\n')
        switched = True
        switch(link,dest)
        probe(i,copy if attach else root)
    except BaseException:
        if switched:
            switch(link,old)
        if attach:
            archive(base,copy,cfg,snap)
        raise
    if not attach:
        archive(base,copy,cfg,snap)
    print('Подключена копия TWM' if attach else 'Возвращён исходный сайт')


def archive(base,copy,cfg,snap):
    for f in (base,copy,cfg):
        if f.exists():
            shutil.move(str(f),str(snap/f.name))


try:
    main(sys.argv[1:])
except (OSError,ValueError,subprocess.SubprocessError) as error:
    print('Импорт •',error,file=sys.stderr)
    sys.exit(3)
