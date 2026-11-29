source "$(dirname "$0")/../comum/lib.sh"
precisa_root

instalar apache2

mkdir -p /var/www/cardeal
cp "$RAIZ/web/site/index.html" /var/www/cardeal/index.html
chown -R root:root /var/www/cardeal && chmod -R a+rX /var/www/cardeal

cat > /etc/apache2/sites-available/cardeal.conf <<CONF
# Gerado por web/web.sh
<VirtualHost *:80>
    ServerName www.$DOMINIO
    DocumentRoot /var/www/cardeal
    <Directory /var/www/cardeal>
        Require all granted
    </Directory>
    ErrorLog \${APACHE_LOG_DIR}/cardeal-error.log
    CustomLog \${APACHE_LOG_DIR}/cardeal-access.log combined
</VirtualHost>
CONF
echo "ServerName www.$DOMINIO" > /etc/apache2/conf-available/servername.conf

a2dissite -q 000-default >/dev/null 2>&1 || true
a2ensite -q cardeal >/dev/null
a2enconf -q servername >/dev/null
apache2ctl configtest || erro "configuração do Apache inválida"

if tem_systemd; then
  servico_reiniciar apache2
  PAGINA="$(curl -fsS -H "Host: www.$DOMINIO" http://127.0.0.1/ 2>/dev/null || true)"
  if grep -q "Cardeal" <<<"$PAGINA"; then
    ok "página da Cardeal respondendo em http://127.0.0.1/ (Host: www.$DOMINIO)"
  else
    aviso "o Apache não devolveu a página esperada. Veja: journalctl -xeu apache2"
  fi
else
  aviso "sem systemd: inicie com: apache2ctl start"
fi
