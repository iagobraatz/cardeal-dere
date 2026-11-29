source "$(dirname "$0")/../comum/lib.sh"
precisa_root

TIPO="${1:-}"; DUR="${2:-40}"; IFACE="${3:-$(interfaces_fisicas | head -1)}"
case "$TIPO" in
  dhcp)  FILTRO="udp port 67 or udp port 68"
         DICA="Durante a captura, renove o IP:  sudo dhcpcd -k $IFACE; sudo dhcpcd $IFACE   (ou: nmcli device disconnect $IFACE && nmcli device connect $IFACE)"
         VER="dhcp" ;;
  dns)   FILTRO="port 53"
         DICA="Durante a captura:  dig www.$DOMINIO"
         VER='dns.qry.name == "www.'$DOMINIO'"' ;;
  http)  FILTRO="tcp port 80"
         DICA="Durante a captura:  curl http://www.$DOMINIO/"
         VER="tcp.port == 80" ;;
  email) FILTRO="tcp port 25 or tcp port 143"
         DICA="Durante a captura:  swaks --to bruno@$DOMINIO --from ana@$DOMINIO --server mail.$DOMINIO"
         VER="smtp || imap" ;;
  smb)   FILTRO="tcp port 445"
         DICA="Durante a captura:  smbclient //arquivos.$DOMINIO/$GRUPO_SMB -U ana%$SENHA_PADRAO -c ls"
         VER="smb2" ;;
  *) erro "uso: $0 <dhcp|dns|http|email|smb> [segundos] [interface]" ;;
esac

ARQ="$RAIZ/wireshark/$TIPO.pcapng"
info "Interface: $IFACE | filtro: $FILTRO | duração: ${DUR}s"
info "$DICA"
if command -v dumpcap >/dev/null; then
  dumpcap -q -i "$IFACE" -f "$FILTRO" -a "duration:$DUR" -w "$ARQ"
elif command -v tcpdump >/dev/null; then
  timeout "$DUR" tcpdump -i "$IFACE" -n -U -w "$ARQ" "$FILTRO" 2>/dev/null || true
  aviso "salvo pelo tcpdump (formato pcap clássico); o Wireshark abre normalmente."
else
  erro "instale o tcpdump ou o Wireshark (dumpcap)"
fi
[ -n "${SUDO_USER:-}" ] && chown "$SUDO_USER":"$SUDO_USER" "$ARQ" 2>/dev/null || true
ok "captura salva em $ARQ"
info "No Wireshark, aplique o filtro de exibição:  $VER"
