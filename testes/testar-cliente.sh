source "$(dirname "$0")/../comum/lib.sh"
set +e; set +o pipefail   

NOME_EXTERNO="${NOME_EXTERNO:-example.com}"
IP_EXTERNO="${IP_EXTERNO:-8.8.8.8}"

faltam=()
for c in dig curl swaks smbclient; do command -v "$c" >/dev/null || faltam+=("$c"); done
if [ "${#faltam[@]}" -gt 0 ]; then
  erro "faltam ferramentas: ${faltam[*]}  ->  sudo apt install dnsutils curl swaks smbclient"
fi

SAIDA="$RAIZ/testes/resultado-$(date +%Y%m%d-%H%M%S).txt"
exec > >(tee "$SAIDA") 2>&1

PASSOU=0; FALHOU=0
teste() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then printf '  [PASSOU] %s\n' "$desc"; PASSOU=$((PASSOU+1))
  else printf '  [FALHOU] %s\n' "$desc"; FALHOU=$((FALHOU+1)); fi
}
secao() { printf '\n== %s ==\n' "$*"; }

MEU_IP="$(ip -o -4 addr show scope global | awk '{print $4}' | head -1 | cut -d/ -f1)"
ULT="${MEU_IP##*.}"

ip_na_faixa()  { [[ "$MEU_IP" == ${REDE_LAN}.* ]] && [ "$ULT" -ge "${DHCP_INICIO##*.}" ] && [ "$ULT" -le "${DHCP_FIM##*.}" ]; }
rota_gw()      { ip route show default | grep -q "via $IP_GW"; }
dns_config()   { grep -q "nameserver $IP_DNS_WEB" /etc/resolv.conf; }
resolve()      { [ "$(dig +short +time=3 +tries=1 "$1" | head -1)" = "$2" ]; }
mx_ok()        { dig +short +time=3 +tries=1 MX "$DOMINIO" | grep -q "mail.$DOMINIO"; }
ptr_ok()       { dig +short +time=3 +tries=1 -x "$IP_MAIL_ARQ" | grep -q "mail.$DOMINIO"; }
externo_ok()   { [ -n "$(dig +short +time=3 +tries=1 "$NOME_EXTERNO" | head -1)" ]; }
web_ok()       { curl -fsS --max-time 5 "http://www.$DOMINIO/" | grep -q "Cardeal"; }

secao "1. DHCP (configuração recebida)"
echo "  IP do cliente : $MEU_IP"
echo "  Rota padrão   : $(ip route show default | head -1)"
echo "  DNS           : $(grep nameserver /etc/resolv.conf | tr '\n' ' ')"
teste "IP dentro da faixa $DHCP_INICIO a $DHCP_FIM" ip_na_faixa
teste "gateway padrão = $IP_GW" rota_gw
teste "DNS = $IP_DNS_WEB" dns_config

secao "2. DNS"
teste "www.$DOMINIO -> $IP_DNS_WEB" resolve "www.$DOMINIO" "$IP_DNS_WEB"
teste "mail.$DOMINIO -> $IP_MAIL_ARQ" resolve "mail.$DOMINIO" "$IP_MAIL_ARQ"
teste "arquivos.$DOMINIO -> $IP_MAIL_ARQ" resolve "arquivos.$DOMINIO" "$IP_MAIL_ARQ"
teste "registro MX de $DOMINIO" mx_ok
teste "reverso de $IP_MAIL_ARQ" ptr_ok
teste "nome externo ($NOME_EXTERNO) via forwarder" externo_ok

secao "3. Gateway / Internet"
teste "ping no gateway $IP_GW" ping -c1 -W2 "$IP_GW"
teste "ping em $IP_EXTERNO (via NAT)" ping -c1 -W3 "$IP_EXTERNO"

secao "4. Web"
teste "http://www.$DOMINIO/ devolve a página da Cardeal" web_ok

secao "5. E-mail (ana -> bruno)"
MARCA="teste-$(date +%s)"
smtp_envia()  { swaks --to "bruno@$DOMINIO" --from "ana@$DOMINIO" --server "mail.$DOMINIO" --header "Subject: $MARCA" --body "Teste de infraestrutura Cardeal" ; }
imap_busca()  { curl -s --max-time 10 --user "bruno:$SENHA_PADRAO" "imap://mail.$DOMINIO/INBOX" -X "SEARCH SUBJECT \"$MARCA\"" | grep -qE '^\* SEARCH [0-9]'; }
teste "SMTP: ana envia mensagem para bruno@$DOMINIO" smtp_envia
sleep 1
teste "IMAP: bruno encontra a mensagem na caixa de entrada" imap_busca

secao "6. Arquivos (SMB)"
TMP="$(mktemp -d)"; echo "arquivo de teste $MARCA" > "$TMP/envio.txt"
smb_put()   { smbclient "//arquivos.$DOMINIO/$GRUPO_SMB" -U "ana%$SENHA_PADRAO" -c "put $TMP/envio.txt $MARCA.txt"; }
smb_get()   { smbclient "//arquivos.$DOMINIO/$GRUPO_SMB" -U "bruno%$SENHA_PADRAO" -c "get $MARCA.txt $TMP/recebido.txt" && cmp -s "$TMP/envio.txt" "$TMP/recebido.txt"; }
smb_nega()  { ! smbclient "//arquivos.$DOMINIO/$GRUPO_SMB" -U "ana%senha-errada" -c ls; }
teste "ana grava um arquivo em //arquivos.$DOMINIO/$GRUPO_SMB" smb_put
teste "bruno lê o mesmo arquivo" smb_get
teste "senha errada é recusada" smb_nega
smbclient "//arquivos.$DOMINIO/$GRUPO_SMB" -U "ana%$SENHA_PADRAO" -c "rm $MARCA.txt" >/dev/null 2>&1
rm -rf "$TMP"

printf '\n== RESUMO: %d passaram, %d falharam ==\n' "$PASSOU" "$FALHOU"
echo "Resultado salvo em: $SAIDA"
[ "$FALHOU" -eq 0 ]
