source "$(dirname "$0")/../comum/lib.sh"
precisa_root

instalar bind9 bind9-utils dnsutils

ZREV="$(zona_reversa)"
SERIAL="$(date +%Y%m%d%H)"
mkdir -p /etc/bind/zones
backup /etc/bind/named.conf.options
backup /etc/bind/named.conf.local

cat > /etc/bind/named.conf.options <<CONF
// Gerado por dns/dns.sh
options {
    directory "/var/cache/bind";
    listen-on { $IP_DNS_WEB; 127.0.0.1; };
    listen-on-v6 { none; };
    allow-query { ${REDE_LAN}.0/24; 127.0.0.1; };
    recursion yes;
    allow-recursion { ${REDE_LAN}.0/24; 127.0.0.1; };
    forwarders { $DNS_EXTERNO1; $DNS_EXTERNO2; };
    forward only;
    dnssec-validation no;   // simplifica o laboratório
};
CONF

cat > /etc/bind/named.conf.local <<CONF
// Gerado por dns/dns.sh
zone "$DOMINIO" {
    type master;
    file "/etc/bind/zones/db.$DOMINIO";
};
zone "$ZREV" {
    type master;
    file "/etc/bind/zones/db.$REDE_LAN";
};
CONF

cat > "/etc/bind/zones/db.$DOMINIO" <<ZONA
\$TTL 604800
@        IN SOA ns1.$DOMINIO. admin.$DOMINIO. ( $SERIAL 604800 86400 2419200 604800 )
@        IN NS  ns1.$DOMINIO.
@        IN MX  10 mail.$DOMINIO.
gw       IN A   $IP_GW
ns1      IN A   $IP_DNS_WEB
www      IN A   $IP_DNS_WEB
mail     IN A   $IP_MAIL_ARQ
arquivos IN A   $IP_MAIL_ARQ
ZONA

cat > "/etc/bind/zones/db.$REDE_LAN" <<ZONA
\$TTL 604800
@   IN SOA ns1.$DOMINIO. admin.$DOMINIO. ( $SERIAL 604800 86400 2419200 604800 )
@   IN NS  ns1.$DOMINIO.
$(ultimo_octeto "$IP_GW")   IN PTR gw.$DOMINIO.
$(ultimo_octeto "$IP_DNS_WEB")  IN PTR ns1.$DOMINIO.
$(ultimo_octeto "$IP_MAIL_ARQ")  IN PTR mail.$DOMINIO.
ZONA

named-checkconf || erro "configuração do BIND inválida"
named-checkzone "$DOMINIO" "/etc/bind/zones/db.$DOMINIO" >/dev/null || erro "zona direta inválida"
named-checkzone "$ZREV" "/etc/bind/zones/db.$REDE_LAN" >/dev/null || erro "zona reversa inválida"
ok "configuração e zonas validadas"

if tem_systemd; then
  servico_reiniciar bind9
  sleep 1
  if [ "$(dig +short +time=2 +tries=1 @127.0.0.1 "www.$DOMINIO")" = "$IP_DNS_WEB" ]; then
    ok "www.$DOMINIO -> $IP_DNS_WEB (resolvido pelo BIND local)"
  else
    aviso "o BIND não respondeu como esperado. Veja: journalctl -xeu named"
  fi
else
  aviso "sem systemd: inicie com: named -u bind -c /etc/bind/named.conf"
fi
echo
info "Ao editar a zona, aumente o número de série (primeiro número do SOA) e rode: sudo rndc reload"
info "Depois, use o DNS interno nesta VM:  sudo ./comum/01-definir-papel.sh dns-web --dns-interno"
