source "$(dirname "$0")/lib.sh"
precisa_root

PAPEL="${1:-}"; OPCAO="${2:-}"
ETC="${CARDEAL_ETC:-/etc}"
APLICAR=1; [ -n "${CARDEAL_SEM_APLICAR:-}" ] && APLICAR=0

case "$PAPEL" in
  gw)       NOME="gw";           IP="$IP_GW" ;;
  dns-web)  NOME="srv-dns-web";  IP="$IP_DNS_WEB" ;;
  mail-arq) NOME="srv-mail-arq"; IP="$IP_MAIL_ARQ" ;;
  cliente)  NOME="cliente";      IP="" ;;
  *) erro "uso: $0 <gw|dns-web|mail-arq|cliente> [--dns-interno]" ;;
esac
mkdir -p "$ETC/network"

info "Hostname: $NOME"
echo "$NOME" > "$ETC/hostname"
if [ "$APLICAR" -eq 1 ]; then hostname "$NOME"; fi
touch "$ETC/hosts"
sed -i '/^127\.0\.1\.1/d' "$ETC/hosts"
echo "127.0.1.1 $NOME.$DOMINIO $NOME" >> "$ETC/hosts"

if [ "$APLICAR" -eq 1 ] && [ ! -f /var/lib/cardeal-clone-ok ]; then
  info "Gerando novas chaves SSH e machine-id (VM clonada)"
  rm -f /etc/ssh/ssh_host_*
  dpkg-reconfigure -f noninteractive openssh-server >/dev/null 2>&1 || aviso "não consegui regenerar as chaves SSH"
  rm -f /etc/machine-id /var/lib/dbus/machine-id
  systemd-machine-id-setup >/dev/null 2>&1 || true
  [ -d /var/lib/dbus ] && ln -sf /etc/machine-id /var/lib/dbus/machine-id
  touch /var/lib/cardeal-clone-ok
fi

if [ -f "$ETC/nsswitch.conf" ]; then
  backup "$ETC/nsswitch.conf"
  sed -i -E 's/^(hosts:).*/\1          files dns/' "$ETC/nsswitch.conf"
fi
if [ "$APLICAR" -eq 1 ] && tem_systemd; then
  systemctl disable --now avahi-daemon.service avahi-daemon.socket >/dev/null 2>&1 || true
fi

if [ "$PAPEL" = "cliente" ]; then
  ok "Cliente: o IP vem do DHCP (nada a fixar). Hostname e nsswitch ajustados."
  exit 0
fi

if [ "$APLICAR" -eq 1 ]; then
  if tem_systemd && systemctl is-active --quiet NetworkManager 2>/dev/null; then
    erro "NetworkManager está ativo nesta VM. Os servidores devem ser instalados SEM desktop (usam ifupdown)."
  fi
  command -v ifup >/dev/null || erro "ifupdown ausente. Instale: apt install ifupdown"
fi

mapfile -t IFS_REAIS < <(interfaces_fisicas)
if [ "$PAPEL" = "gw" ]; then
  WAN_IF="${WAN_IF:-${IFS_REAIS[0]:-}}"; LAN_IF="${LAN_IF:-${IFS_REAIS[1]:-}}"
  [ -n "$WAN_IF" ] && [ -n "$LAN_IF" ] || erro "o gw precisa de 2 adaptadores (1=NAT, 2=Rede Interna). Detectei: ${IFS_REAIS[*]:-nenhum}"
  info "WAN (NAT): $WAN_IF | LAN (Rede Interna): $LAN_IF"
  backup "$ETC/network/interfaces"
  cat > "$ETC/network/interfaces" <<NET
# Gerado por comum/01-definir-papel.sh
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

# WAN: adaptador 1 (NAT do VirtualBox), IP por DHCP
auto $WAN_IF
iface $WAN_IF inet dhcp

# LAN: adaptador 2 (Rede Interna "rede-cardeal")
auto $LAN_IF
iface $LAN_IF inet static
    address $IP
    netmask $MASCARA
NET
else
  LAN_IF="${LAN_IF:-${IFS_REAIS[0]:-}}"
  [ -n "$LAN_IF" ] || erro "nenhuma interface de rede encontrada"
  info "Interface da LAN: $LAN_IF"
  backup "$ETC/network/interfaces"
  cat > "$ETC/network/interfaces" <<NET
# Gerado por comum/01-definir-papel.sh
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

auto $LAN_IF
iface $LAN_IF inet static
    address $IP
    netmask $MASCARA
    gateway $IP_GW
NET
  backup "$ETC/resolv.conf"
  if [ "$OPCAO" = "--dns-interno" ]; then
    printf 'search %s\nnameserver %s\n' "$DOMINIO" "$IP_DNS_WEB" > "$ETC/resolv.conf"
    ok "resolv.conf aponta para o DNS da Cardeal ($IP_DNS_WEB)"
  else
    printf 'search %s\nnameserver %s\nnameserver %s\n' "$DOMINIO" "$DNS_EXTERNO1" "$DNS_EXTERNO2" > "$ETC/resolv.conf"
    ok "resolv.conf aponta para o DNS externo (temporário)"
  fi
fi

if [ "$APLICAR" -eq 1 ]; then
  if [ "$PAPEL" != "gw" ]; then
    pkill -x dhcpcd 2>/dev/null || true
    systemctl disable --now dhcpcd >/dev/null 2>&1 || true
  fi
  info "Aplicando a rede (reiniciando o serviço networking)"
  if tem_systemd; then systemctl restart networking || aviso "falha ao reiniciar networking; tente: sudo reboot"; fi
  if [ "$PAPEL" != "gw" ]; then
    ip -4 -o addr show dev "$LAN_IF" | awk '{print $4}' | grep -v "^$IP/" | while read -r extra; do
      ip addr del "$extra" dev "$LAN_IF" && aviso "removido IP extra $extra de $LAN_IF"
    done || true
  fi
  ip -br addr
else
  info "(modo teste) arquivo gerado em $ETC/network/interfaces"
fi
ok "Papel '$PAPEL' definido."
