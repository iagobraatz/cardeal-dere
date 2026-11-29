source "$(dirname "$0")/../comum/lib.sh"
precisa_root

instalar samba smbclient

mkdir -p /run/samba /var/log/samba /var/lib/samba/private
groupadd -f "$GRUPO_SMB"
mkdir -p "/srv/samba/$GRUPO_SMB"
chgrp "$GRUPO_SMB" "/srv/samba/$GRUPO_SMB"
chmod 2770 "/srv/samba/$GRUPO_SMB"

for u in $USUARIOS; do
  garantir_usuario "$u"
  usermod -aG "$GRUPO_SMB" "$u"
  printf '%s\n%s\n' "$SENHA_PADRAO" "$SENHA_PADRAO" | smbpasswd -s -a "$u" >/dev/null
  ok "usuário Samba: $u"
done

backup /etc/samba/smb.conf
cat > /etc/samba/smb.conf <<CONF
# Gerado por arquivos/arquivos.sh
[global]
   workgroup = CARDEAL
   server string = Servidor de arquivos Cardeal
   server min protocol = SMB2
   map to guest = never
   log file = /var/log/samba/log.%m

[$GRUPO_SMB]
   comment = Dados de producao e projetos
   path = /srv/samba/$GRUPO_SMB
   valid users = @$GRUPO_SMB
   read only = no
   create mask = 0660
   directory mask = 2770
CONF
TESTPARM="$(testparm -s 2>&1 || true)"
grep -q "Loaded services file OK" <<<"$TESTPARM" || erro "smb.conf inválido (rode: testparm)"

if tem_systemd; then
  systemctl disable --now samba-ad-dc >/dev/null 2>&1 || true
  systemctl mask samba-ad-dc >/dev/null 2>&1 || true
  servico_reiniciar smbd nmbd
else
  aviso "sem systemd: inicie com: smbd -D"
fi
echo
ok "Compartilhamento: \\\\arquivos.$DOMINIO\\$GRUPO_SMB (SMB, porta 445)"
