set -euo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$RAIZ/comum/config.env"

info()  { printf '[*] %s\n' "$*"; }
ok()    { printf '[ok] %s\n' "$*"; }
aviso() { printf '[!] %s\n' "$*" >&2; }
erro()  { printf '[ERRO] %s\n' "$*" >&2; exit 1; }

precisa_root() { [ "$(id -u)" -eq 0 ] || erro "execute como root: sudo $0 $*"; }
tem_systemd()  { [ -d /run/systemd/system ]; }

instalar() {
  export DEBIAN_FRONTEND=noninteractive
  local criou_policy=0
  if [ ! -e /usr/sbin/policy-rc.d ]; then
    printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d && chmod +x /usr/sbin/policy-rc.d && criou_policy=1
  fi
  if [ -z "${CARDEAL_SEM_APT_UPDATE:-}" ] && [ -z "${APT_ATUALIZADO:-}" ]; then
    apt-get update -qq -o Acquire::Retries=1 || aviso "apt-get update falhou (sem Internet no gateway?). Tentando instalar mesmo assim."
    APT_ATUALIZADO=1
  fi
  local rc=0
  apt-get install -y -qq "$@" || rc=$?
  [ "$criou_policy" -eq 1 ] && rm -f /usr/sbin/policy-rc.d
  [ "$rc" -eq 0 ] || erro "falha ao instalar: $*"
  ok "pacotes instalados: $*"
}

servico_reiniciar() {
  local s
  for s in "$@"; do
    if tem_systemd; then
      systemctl enable "$s" >/dev/null 2>&1 || true
      systemctl restart "$s" || erro "não foi possível reiniciar $s (veja: journalctl -xeu $s)"
      ok "serviço reiniciado: $s"
    else
      aviso "systemd ausente: inicie $s manualmente"
    fi
  done
}

backup() { [ -f "$1" ] && [ ! -f "$1.orig-cardeal" ] && cp -a "$1" "$1.orig-cardeal" || true; }

interfaces_fisicas() {
  local d n
  for d in /sys/class/net/*; do
    n="$(basename "$d")"
    case "$n" in lo|docker*|veth*|virbr*|br-*) continue;; esac
    printf '%s %s\n' "$(cat "$d/ifindex")" "$n"
  done | sort -n | awk '{print $2}'
}
interface_com_ip() { ip -o -4 addr show | awk -v ip="$1" '{split($4,a,"/"); if (a[1]==ip) {print $2; exit}}'; }
interface_default() { ip -o -4 route show default | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}'; }

zona_reversa() { local a b c; IFS=. read -r a b c <<<"$REDE_LAN"; echo "$c.$b.$a.in-addr.arpa"; }
ultimo_octeto() { echo "${1##*.}"; }

garantir_usuario() {
  local u="$1"
  id "$u" >/dev/null 2>&1 || useradd -m -s /bin/bash "$u"
  echo "$u:$SENHA_PADRAO" | chpasswd
}
