#!/usr/bin/env bash
# HXSY v15: instalacao nova e isolada. Nunca remove instalacoes ou bancos.
set -Eeuo pipefail
umask 077
VERSION=2026.12.06
EXPECTED_SHA256=fe393c0d81acb6a4f7fb6ea3b2db840b05e14e358a9fa222403de6f83d596527
REPOSITORY=joelysom/HXSY
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ARCHIVE="$HERE/HXSY.zip"
INSTALL_DIR=/root/hxsy
SERVER_IP=""
DB_PREFIX=HXSY
DB_ROLE=hxsy_game
ADMIN_USER=admin
ADMIN_PASS_FILE=""
START=1
INSTALL_DEPS=1
INSTALL_SERVICE=1
NONINTERACTIVE=0
PORT_OFFSET=0
DRY_RUN=0
usage() {
cat <<'EOF'
HXSY — instalador completo para Debian/Ubuntu x86_64
  sudo bash instalador.sh --ip=192.168.1.100

  --archive=ARQUIVO       HXSY.zip local; padrao: ao lado deste script
  --dir=/root/hxsy        Nova pasta; uma pasta existente nunca e sobrescrita
  --ip=IPv4              Endereco anunciado aos jogadores
  --db-prefix=HXSY       Cria HXSY_Account, HXSY_Game e HXSY_Member
  --db-role=hxsy_game    Papel PostgreSQL novo, exclusivo desta instalacao
  --admin-user=admin     Conta inicial; senha gerada se nao informada
  --admin-pass-file=FILE Le a senha de um arquivo, sem expo-la nos argumentos
  --port-offset=0        Soma as portas base, permitindo testes isolados
  --no-start             Instala sem iniciar o jogo
  --no-service           Nao cadastra o servico systemd
  --skip-deps            Usa dependencias ja instaladas; verifica ferramentas
  --non-interactive      Exige --ip; gera a senha inicial se necessario
  --dry-run              Mostra o plano e sai sem alterar o sistema
  --help

Sem ZIP local, baixa a release do repositorio privado joelysom/HXSY.
Para download privado: export GITHUB_TOKEN com acesso de leitura ao repositorio.
O token nao e salvo. Tambem pode baixar os dois arquivos manualmente no GitHub.
Nenhuma atualizacao geral de distribuicao, reboot automatico ou limpeza de banco.
EOF
}
fail() { printf '\nERRO: %s\n' "$*" >&2; exit 1; }
for arg in "$@"; do
 case "$arg" in
  --ip=*) SERVER_IP="${arg#*=}";;
  --dir=*) INSTALL_DIR="${arg#*=}";;
  --archive=*) ARCHIVE="${arg#*=}";;
  --db-prefix=*) DB_PREFIX="${arg#*=}";;
  --db-role=*) DB_ROLE="${arg#*=}";;
  --admin-user=*) ADMIN_USER="${arg#*=}";;
  --admin-pass-file=*) ADMIN_PASS_FILE="${arg#*=}";;
  --port-offset=*) PORT_OFFSET="${arg#*=}";;
  --no-start) START=0;;
  --no-service) INSTALL_SERVICE=0;;
  --skip-deps) INSTALL_DEPS=0;;
  --non-interactive) NONINTERACTIVE=1;;
  --dry-run) DRY_RUN=1;;
  --help|-h) usage; exit 0;;
  *) fail "Opcao desconhecida: $arg";;
 esac
done
[[ $INSTALL_DIR == /* && $INSTALL_DIR != / && $INSTALL_DIR != /root && $INSTALL_DIR != /opt && $INSTALL_DIR != /srv ]] || fail 'Use uma pasta absoluta especifica.'
[[ $INSTALL_DIR != *$'\n'* && $INSTALL_DIR != *$'\r'* ]] || fail 'Pasta invalida.'
[[ $DB_PREFIX =~ ^[A-Za-z][A-Za-z0-9_]{0,29}$ ]] || fail 'Prefixo de banco invalido.'
[[ $DB_ROLE =~ ^[a-z][a-z0-9_]{0,30}$ && $DB_ROLE != postgres ]] || fail 'Use um papel novo, diferente de postgres.'
[[ $ADMIN_USER =~ ^[a-z0-9_]{3,16}$ ]] || fail 'Conta: 3 a 16 letras minusculas, numeros ou _.'
[[ $PORT_OFFSET =~ ^[0-9]{1,5}$ ]] && (( 10#$PORT_OFFSET <= 45000 )) || fail 'Offset de porta invalido.'
[[ $(uname -m) == x86_64 ]] || fail 'Os ELFs exigem x86_64 com suporte i386.'
if [[ -z $SERVER_IP ]]; then
 (( NONINTERACTIVE == 0 )) && [[ -t 0 ]] || fail 'Informe --ip=IPv4.'
 read -r -p 'IPv4 para os jogadores: ' SERVER_IP
fi
if (( DRY_RUN == 1 )); then
 printf 'Plano: ZIP=%s\nPasta nova=%s\nIP=%s\nBancos=%s_{Account,Game,Member}\nPapel=%s\nOffset=%s\nDependencias=%s\nIniciar=%s\n' "$ARCHIVE" "$INSTALL_DIR" "$SERVER_IP" "$DB_PREFIX" "$DB_ROLE" "$PORT_OFFSET" "$INSTALL_DEPS" "$START"
 exit 0
fi
[[ $EUID -eq 0 ]] || fail 'Execute com sudo bash instalador.sh.'
[[ ! -e $INSTALL_DIR && ! -L $INSTALL_DIR ]] || fail "A pasta ja existe: $INSTALL_DIR. Escolha --dir diferente."
[[ -r /etc/os-release ]] || fail '/etc/os-release ausente.'
. /etc/os-release
case "$ID" in debian|ubuntu) ;; *) fail 'Este instalador atende Debian e Ubuntu; validado em Debian 11.';; esac
LOG="/var/log/hxsy-install-$(date +%Y%m%d_%H%M%S)-$$.log"
touch "$LOG"; chmod 600 "$LOG"
exec > >(tee -a "$LOG") 2>&1
trap 'printf "\nInstalacao interrompida na linha %s. Log: %s\nNenhum banco preexistente foi apagado.\n" "$LINENO" "$LOG"' ERR
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=l
if (( INSTALL_DEPS == 1 )); then
 printf '\n[1/6] Atualizando indice e instalando dependencias\n'
 apt-get update
 apt-get -y -o Dpkg::Options::=--force-confold install python3 postgresql postgresql-client postgresql-contrib ca-certificates curl unzip iproute2 procps libc6 libstdc++6 libgcc-s1 zlib1g
 systemctl start postgresql
fi
for tool in python3 psql pg_dump runuser ss; do command -v "$tool" >/dev/null || fail "Dependencia ausente: $tool"; done
printf '\n[2/6] Preparando pacote\n'
if [[ ! -f $ARCHIVE ]]; then
 python3 - "$ARCHIVE" "$REPOSITORY" <<'PY'
import json,os,sys,urllib.request,urllib.parse,shutil
from pathlib import Path
destination=Path(sys.argv[1]);repo=sys.argv[2];token=os.environ.get('GITHUB_TOKEN')
if not token:raise SystemExit('Baixe HXSY.zip da release privada e coloque ao lado do instalador, ou defina GITHUB_TOKEN.')
headers={'Authorization':'Bearer '+token,'Accept':'application/vnd.github+json','User-Agent':'HXSY-installer'}
with urllib.request.urlopen(urllib.request.Request('https://api.github.com/repos/'+repo+'/releases/latest',headers=headers),timeout=45) as f:release=json.load(f)
asset=next(a for a in release['assets'] if a['name']=='HXSY.zip');headers['Accept']='application/octet-stream'
# The redirect handler deliberately strips Authorization on a change of host.
class Redirect(urllib.request.HTTPRedirectHandler):
 def redirect_request(self,req,fp,code,msg,hdrs,newurl):
  out=super().redirect_request(req,fp,code,msg,hdrs,newurl)
  if urllib.parse.urlsplit(req.full_url).netloc!=urllib.parse.urlsplit(newurl).netloc:out.remove_header('Authorization')
  return out
opener=urllib.request.build_opener(Redirect);temp=destination.with_suffix('.zip.part')
destination.parent.mkdir(parents=True,exist_ok=True)
with opener.open(urllib.request.Request(asset['url'],headers=headers),timeout=180) as src,temp.open('xb') as dst:shutil.copyfileobj(src,dst,1024*1024)
os.replace(temp,destination)
print('Pacote baixado da release privada.')
PY
fi
STAGING="${INSTALL_DIR}.installing-$(date +%Y%m%d_%H%M%S)-$$"
mkdir -p -- "$(dirname -- "$INSTALL_DIR")"
python3 - "$ARCHIVE" "$STAGING" "$EXPECTED_SHA256" <<'PY'
import sys,zipfile,hashlib,os,stat
from pathlib import Path,PurePosixPath
src,out,wanted=Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3];h=hashlib.sha256()
with src.open('rb') as f:
 for b in iter(lambda:f.read(1048576),b''):h.update(b)
if h.hexdigest()!=wanted:raise SystemExit('SHA256 do ZIP nao confere; extracao cancelada.')
assert not out.exists();out.mkdir(mode=0o700)
with zipfile.ZipFile(src) as z:
 seen=set();total=sum(x.file_size for x in z.infolist());v=os.statvfs(out)
 if total+1024**3>v.f_bavail*v.f_frsize:raise SystemExit('Espaco insuficiente: exige pacote extraido + 1 GiB livre.')
 for member in z.infolist():
  p=PurePosixPath(member.filename);mode=member.external_attr>>16
  if p.is_absolute() or '..' in p.parts or '\\' in member.filename or not p.parts or p.parts[0]!='hxsy' or str(p) in seen or stat.S_ISLNK(mode):raise SystemExit('Caminho ZIP inseguro ou duplicado.')
  seen.add(str(p));z.extract(member,out)
for p in out.rglob('*'):
 if p.is_file():p.chmod(0o600)
print('SHA256 e caminhos do pacote verificados.')
PY
printf '\n[3/6] Validando arquivos, IP e bancos novos\n'
args=(--root "$STAGING/hxsy" --final-root "$INSTALL_DIR" --ip "$SERVER_IP" --prefix "$DB_PREFIX" --role "$DB_ROLE" --admin-user "$ADMIN_USER" --port-offset "$PORT_OFFSET")
[[ -z $ADMIN_PASS_FILE ]] || args+=(--admin-pass-file "$ADMIN_PASS_FILE")
python3 "$STAGING/hxsy/installer/configure.py" "${args[@]}"
printf '\n[4/6] Instalando arquivos e controle dos seis servicos\n'
[[ ! -e $INSTALL_DIR && ! -L $INSTALL_DIR ]] || fail 'Destino surgiu durante a instalacao; nao foi sobrescrito.'
mv -T -- "$STAGING/hxsy" "$INSTALL_DIR"
rmdir -- "$STAGING"
chmod 700 "$INSTALL_DIR/start" "$INSTALL_DIR/stop" "$INSTALL_DIR/status" "$INSTALL_DIR/account_creator.sh"
printf '\n[5/6] Verificando compatibilidade do kernel\n'
REBOOT_NEEDED=0
if ! grep -qw 'vsyscall=emulate' /proc/cmdline; then
 if [[ -f /etc/default/grub ]] && command -v update-grub >/dev/null; then
  cp -a /etc/default/grub "$INSTALL_DIR/installer/grub.before"
  python3 - <<'PY'
from pathlib import Path
import re
p=Path('/etc/default/grub');s=p.read_text()
if 'vsyscall=emulate' not in s:
 s=re.sub(r'^(GRUB_CMDLINE_LINUX="[^"]*)"',r'\1 vsyscall=emulate"',s,flags=re.M) if re.search(r'^GRUB_CMDLINE_LINUX="',s,re.M) else s+'\nGRUB_CMDLINE_LINUX="vsyscall=emulate"\n'
 p.write_text(s)
PY
  update-grub
 fi
 REBOOT_NEEDED=1
 printf 'Kernel legado: vsyscall=emulate necessario. Reinicie manualmente e depois execute ./start.\n'
fi
if (( INSTALL_SERVICE == 1 )); then
 python3 "$INSTALL_DIR/installer/configure.py" --service-only --root "$INSTALL_DIR"
fi
printf '\n[6/6] Inicializacao\n'
if (( START == 1 && REBOOT_NEEDED == 0 )); then
 if (( INSTALL_SERVICE == 1 )); then systemctl start "$(cat "$INSTALL_DIR/installer/service-name")"; python3 "$INSTALL_DIR/serverctl.py" wait; else "$INSTALL_DIR/start" --daemon; fi
 "$INSTALL_DIR/status"
else
 printf 'Instalacao preparada. Para iniciar: %q/start --daemon\n' "$INSTALL_DIR"
fi
printf '\nInstalacao finalizada em %s\nCredenciais iniciais: %s/installer/credenciais.txt (somente root).\nIP do cliente: %s; porta de login: %s\nLog: %s\n' "$INSTALL_DIR" "$INSTALL_DIR" "$SERVER_IP" "$((6543 + PORT_OFFSET))" "$LOG"
