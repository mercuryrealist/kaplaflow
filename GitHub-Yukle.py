from pathlib import Path
import datetime, shutil, subprocess, sys, tempfile

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'KaplaFlow_v0.4'
REMOTE = 'https://github.com/mercuryrealist/kaplaflow.git'
LOG = ROOT / 'GitHub-Yukleme.log'
INITIAL_README = '# kaplaflow\nKaplaFlow — Automotive Sales Management SaaS\n'

class InstallError(Exception): pass

def say(message):
    print(message, flush=True)
    with LOG.open('a', encoding='utf-8') as f: f.write(str(message) + '\n')

def run(args, cwd=None, allow_fail=False):
    say('> ' + ' '.join(args))
    p = subprocess.Popen(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace')
    out=[]
    for line in p.stdout:
        line=line.rstrip('\n'); out.append(line); say(line)
    if p.wait() != 0 and not allow_fail: raise InstallError(f'Git komutu basarisiz oldu (kod {p.returncode}).')
    return p.returncode, '\n'.join(out)

def git(cwd, *args, allow_fail=False): return run(['git', *args], cwd=cwd, allow_fail=allow_fail)

def same(a,b):
    return a.read_bytes().replace(b'\r\n',b'\n') == b.read_bytes().replace(b'\r\n',b'\n')

def deploy(remote=REMOTE, source=SOURCE, workspace=None, confirm=input):
    if not shutil.which('git'): raise InstallError('Git bulunamadi. https://git-scm.com/install/windows adresinden Git for Windows kurun.')
    paths=[p.relative_to(source) for p in sorted(source.rglob('*')) if p.is_file()]
    expected={'site/index.html','site/app.js','site/style.css','site/config.js','site/pilot.html','site/_headers','backend/index.ts','backend/migration-v04.sql','backend/schema-v03.sql','backend/test-edge.mjs','README.md','TEST_RESULTS.txt','.gitignore'}
    if {p.as_posix() for p in paths} != expected: raise InstallError('Kaynak dosyalari eksik veya beklenmeyen dosya var. ZIP dosyasinin TAMAMINI cikartin.')
    # Each attempt gets a fresh clone. No earlier working directory is deleted.
    base=Path(workspace) if workspace else ROOT / 'GitHub-Calisma'
    base.mkdir(parents=True,exist_ok=True)
    dest=Path(tempfile.mkdtemp(prefix='kaplaflow-',dir=base))
    say(f'Calisma klasoru: {dest}')
    git(None,'clone','--branch','main','--',remote,str(dest))
    for rel in paths:
        src=source/rel; dst=dest/rel
        if dst.exists() and not same(src,dst):
            if rel.as_posix()=='README.md' and dst.read_text(encoding='utf-8').strip()==INITIAL_README.strip(): continue
            raise InstallError(f'Uzak depoda farkli icerik var: {rel}. Uzerine yazilmadi. Once bu degisikligi inceleyin.')
    for rel in paths:
        dst=dest/rel; dst.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(source/rel,dst)
    git(dest,'add','--',*[p.as_posix() for p in paths])
    _,changed=git(dest,'diff','--cached','--name-only')
    if not changed.strip():
        say('Kaynak dosyalari zaten main dalinda. Yeni commit gerekmedi.')
        return dest
    git(dest,'diff','--cached','--stat')
    if confirm('Bu dosyalari PRIVATE depoya commit ve push etmek icin Y yazin: ').strip().lower()!='y': raise InstallError('Kullanici iptal etti; uzak depoda degisiklik yok.')
    for k,prompt in [('user.name','Git commit adiniz: '),('user.email','Git commit e-postaniz (isterseniz GitHub noreply adresiniz): ')]:
        result=subprocess.run(['git','config','--get',k],cwd=dest,capture_output=True,text=True)
        if result.returncode or not result.stdout.strip():
            val=confirm(prompt).strip()
            if not val: raise InstallError('Commit kimligi eksik.')
            # Avoid recording email in logs; set only this clone's local config.
            subprocess.run(['git','config','--local',k,val],cwd=dest,check=True)
    git(dest,'commit','-m','Import KaplaFlow v0.4 pilot and security release')
    git(dest,'push','origin','HEAD:refs/heads/main')
    _,local=git(dest,'rev-parse','HEAD')
    _,remote_head=git(dest,'ls-remote','--exit-code','origin','refs/heads/main')
    if local.strip()!=remote_head.split()[0]: raise InstallError('Push yapildi ancak uzak main HEAD ayni degil. Depoyu kontrol edin.')
    say('BASARILI: GitHub main commit SHA dogrulandi: '+local.strip())
    return dest

if __name__=='__main__':
    try:
        LOG.write_text('KaplaFlow GitHub aktarimi '+datetime.datetime.now().isoformat()+'\n',encoding='utf-8')
        deploy()
        say('Depo: https://github.com/mercuryrealist/kaplaflow')
    except (InstallError,OSError,subprocess.SubprocessError,KeyboardInterrupt) as e:
        say('HATA: '+str(e)); say('Guclu push veya silme yapilmadi. Hata raporu: '+str(LOG)); sys.exit(1)
