source "$(dirname "$0")/../comum/lib.sh"
precisa_root

instalar isc-dhcp-server

LAN_IF="${LAN_IF:-$(interface_com_ip "$IP_GW")}"
[ -n "$LAN_IF" ] || erro "não achei a interface com o IP $IP_GW (rode comum/01-definir-papel.sh gw)"
info "DHCP vai escutar somente em $LAN_IF"

backup /etc/dhcp/dhcpd.conf
cat > /etc/dhcp/dhcpd.conf <<CONF
# Gerado por dhcp/dhcp.sh
authoritative;
default-lease-time 600;
max-lease-time 7200;

option domain-name "$DOMINIO";
option domain-name-servers $IP_DNS_WEB;

subnet ${REDE_LAN}.0 netmask $MASCARA {
    range $DHCP_INICIO $DHCP_FIM;
    option routers $IP_GW;
    option subnet-mask $MASCARA;
    option broadcast-address ${REDE_LAN}.255;
}
CONF

mkdir -p /etc/default
if [ -f /etc/default/isc-dhcp-server ]; then
  sed -i "s|^#\?INTERFACESv4=.*|INTERFACESv4=\"$LAN_IF\"|" /etc/default/isc-dhcp-server
  grep -q '^INTERFACESv4=' /etc/default/isc-dhcp-server || echo "INTERFACESv4=\"$LAN_IF\"" >> /etc/default/isc-dhcp-server
else
  echo "INTERFACESv4=\"$LAN_IF\"" > /etc/default/isc-dhcp-server
fi

dhcpd -t -4 -cf /etc/dhcp/dhcpd.conf || erro "dhcpd.conf inválido"
mkdir -p /var/lib/dhcp && touch /var/lib/dhcp/dhcpd.leases

if tem_systemd; then
  servico_reiniciar isc-dhcp-server
else
  aviso "sem systemd: inicie com: dhcpd -4 -cf /etc/dhcp/dhcpd.conf -lf /var/lib/dhcp/dhcpd.leases $LAN_IF"
fi
echo
ok "Escopo: $DHCP_INICIO a $DHCP_FIM | gateway $IP_GW | DNS $IP_DNS_WEB"
info "Acompanhe os leases com: sudo tail -f /var/lib/dhcp/dhcpd.leases"
