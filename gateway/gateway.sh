source "$(dirname "$0")/../comum/lib.sh"
precisa_root

instalar nftables

LAN_IF="${LAN_IF:-$(interface_com_ip "$IP_GW")}"
WAN_IF="${WAN_IF:-$(interface_default)}"
[ -n "$LAN_IF" ] || erro "não achei a interface com o IP $IP_GW (rode comum/01-definir-papel.sh gw)"
[ -n "$WAN_IF" ] || erro "não achei a interface WAN (sem rota padrão). O adaptador 1 está em NAT?"
info "WAN (saída): $WAN_IF | LAN: $LAN_IF"

echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-cardeal-forward.conf
sysctl -q -w net.ipv4.ip_forward=1
ok "ip_forward ativado"

backup /etc/nftables.conf
cat > /etc/nftables.conf <<NFT
#!/usr/sbin/nft -f
# Gerado por gateway/gateway.sh
flush ruleset

table ip cardeal_nat {
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        oifname "$WAN_IF" masquerade
    }
}
NFT
nft -c -f /etc/nftables.conf || erro "regras nftables inválidas"
if tem_systemd; then
  servico_reiniciar nftables
else
  nft -f /etc/nftables.conf && ok "regras nftables aplicadas (sem systemd)"
fi

echo; nft list ruleset
echo
if ping -c1 -W3 "$DNS_EXTERNO1" >/dev/null 2>&1; then
  ok "o gateway alcança a Internet ($DNS_EXTERNO1)"
else
  aviso "o gateway NÃO alcançou $DNS_EXTERNO1. Confira se o adaptador 1 da VM está em NAT."
fi
