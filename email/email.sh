source "$(dirname "$0")/../comum/lib.sh"
precisa_root

export DEBIAN_FRONTEND=noninteractive
echo "postfix postfix/mailname string $DOMINIO" | debconf-set-selections
echo "postfix postfix/main_mailer_type select Internet Site" | debconf-set-selections
instalar postfix dovecot-core dovecot-imapd

for u in $USUARIOS; do
  garantir_usuario "$u"
  ok "usuário/caixa: $u@$DOMINIO (senha: $SENHA_PADRAO)"
done

backup /etc/postfix/main.cf
postconf -e "myhostname = mail.$DOMINIO" \
            "mydomain = $DOMINIO" \
            'myorigin = $mydomain' \
            'mydestination = $myhostname, $mydomain, localhost' \
            "mynetworks = ${REDE_LAN}.0/24, 127.0.0.0/8" \
            "inet_interfaces = all" \
            "inet_protocols = ipv4" \
            "home_mailbox = Maildir/" \
            "relayhost =" \
            "smtpd_tls_security_level = none" \
            "smtp_tls_security_level = none" \
            "maillog_file = /var/log/mail.log"
newaliases 2>/dev/null || true
postfix check || erro "configuração do Postfix inválida"

DOVECOT_VER="$(dovecot --version 2>/dev/null | awk '{print $1}')"
info "Dovecot versão: ${DOVECOT_VER:-desconhecida}"
if [[ "$DOVECOT_VER" == 2.4* ]]; then
  cat > /etc/dovecot/local.conf <<CONF
# Gerado por email/email.sh (sintaxe Dovecot 2.4)
dovecot_config_version = 2.4.0
dovecot_storage_version = 2.4.0
protocols = imap
listen = *
ssl = no
auth_allow_cleartext = yes
auth_mechanisms = plain, login
mail_driver = maildir
mail_path = ~/Maildir
mail_inbox_path = ~/Maildir
CONF
else
  cat > /etc/dovecot/local.conf <<CONF
# Gerado por email/email.sh (sintaxe Dovecot 2.3)
protocols = imap
listen = *
ssl = no
disable_plaintext_auth = no
auth_mechanisms = plain login
mail_location = maildir:~/Maildir
CONF
fi
doveconf -n >/dev/null 2>&1 || erro "configuração do Dovecot inválida (rode: doveconf -n)"

servico_reiniciar postfix dovecot
if tem_systemd; then
  sleep 1
  for u in $USUARIOS; do
    if curl -s --max-time 5 --user "$u:$SENHA_PADRAO" "imap://127.0.0.1/INBOX" -X "NOOP" >/dev/null 2>&1; then
      ok "login IMAP de $u funcionando"
    else
      aviso "login IMAP de $u FALHOU. Veja: journalctl -xeu dovecot  e  doveconf -n"
    fi
  done
fi
echo
ok "SMTP na porta 25 e IMAP na porta 143 (sem TLS)."
info "Log do Postfix: /var/log/mail.log | caixas: /home/<usuario>/Maildir/new"
