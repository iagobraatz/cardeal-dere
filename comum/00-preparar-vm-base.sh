source "$(dirname "$0")/lib.sh"
precisa_root

instalar sudo openssh-server curl git rsync ifupdown \
         dnsutils iputils-ping iproute2 netcat-openbsd tcpdump \
         swaks smbclient

ok "VM base pronta."
cat <<MSG

Próximos passos:
  1) sudo poweroff
  2) No VirtualBox, clone esta VM 3 vezes (clone COMPLETO, marcando
     "Reinicializar o endereço MAC de todas as placas de rede"):
        gw, srv-dns-web, srv-mail-arq   (o cliente é outra VM, com desktop)
  3) Nos clones, ajuste os adaptadores de rede (veja o README.md).
MSG
