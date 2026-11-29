# Cardeal Ltda — Infraestrutura de rede

Trabalho de Redes de Computadores - Universidade Federal de Pelotas (UFPel), Centro de Desenvolvimento Tecnológico (CDTec).
Autores: Iago Kainan Bubolz Braatz e Nicolas Mattozo Ciriaco.

Infraestrutura interna da empresa hipotética Cardeal Ltda, montada em 4 máquinas virtuais (VirtualBox, Debian 13) e configurada 100% por scripts. Os funcionários trocam e-mail, acessam a página Web e arquivos compartilhados da empresa e navegam na Internet pela rede local (LAN).

## O que foi implementado

- **DNS** (BIND9): domínio `cardeal.local`, com `www`, `mail`, `arquivos`, `ns1` e `gw`, registro MX, zona reversa e encaminhamento (forwarders) para nomes externos.
- **Web** (Apache): página da empresa em `http://www.cardeal.local/`, em servidor com IP estático.
- **Arquivos** (Samba, protocolo SMB): compartilhamento `\\arquivos.cardeal.local\producao`, com acesso restrito ao grupo `producao`.
- **E-mail** (Postfix + Dovecot): caixas `usuario@cardeal.local`, SMTP na porta 25 e IMAP na porta 143, sem TLS de propósito, para permitir a análise no Wireshark.
- **DHCP** (isc-dhcp-server): faixa dinâmica, máscara, gateway padrão e DNS entregues aos clientes.
- **Gateway** (encaminhamento de IP + NAT com nftables): interface WAN (NAT) e interface LAN (Rede Interna).

## Topologia (4 VMs no VirtualBox, rede interna 192.168.10.0/24, domínio cardeal.local)

```
                  Internet
                     |
              NAT do VirtualBox
                     |
              enp0s3 (WAN)
        +---------------------------+
        |  gw  (Gateway + DHCP)     |
        |  enp0s8 (LAN) 192.168.10.1|
        +-------------+-------------+
                      |
 ======== Rede Interna "rede-cardeal" 192.168.10.0/24 ========
        |                  |                      |
  srv-dns-web        srv-mail-arq              cliente
  192.168.10.10      192.168.10.20      DHCP: 192.168.10.100 a .200
  DNS + Web          E-mail + SMB       testes e capturas (Wireshark)
```

O diagrama em imagem está em `topologia/topologia.png`.

| VM | Papel | RAM | Adaptadores | IP |
|----|-------|-----|-------------|----|
| gw | Gateway (NAT) + DHCP | 512 MB | 1: NAT (WAN) · 2: Rede Interna `rede-cardeal` (LAN) | 192.168.10.1 |
| srv-dns-web | DNS (BIND9) + Web (Apache) | 1024 MB | 1: Rede Interna `rede-cardeal` | 192.168.10.10 |
| srv-mail-arq | E-mail (Postfix + Dovecot) + SMB (Samba) | 1024 MB | 1: Rede Interna `rede-cardeal` | 192.168.10.20 |
| cliente | Testes e capturas (Wireshark, Xfce) | 2048 MB | 1: Rede Interna `rede-cardeal` | DHCP (.100 a .200) |

Todas as VMs usam Debian 13 (trixie), com 1 vCPU (2 no cliente se disponível) e disco de 20 GB com alocação dinâmica, clonadas de uma VM base (`debian-base`).

## Protocolos por camada

| Serviço | Aplicação | Transporte | Rede |
|---------|-----------|------------|------|
| Endereço IP | DHCP (Discover, Offer, Request, ACK) | UDP 67/68 | IP (broadcast no início) |
| Nomes | DNS | UDP 53 | IP |
| Web | HTTP | TCP 80 | IP |
| Envio de e-mail | SMTP | TCP 25 | IP |
| Leitura de e-mail | IMAP | TCP 143 | IP |
| Arquivos | SMB | TCP 445 | IP |
| Acesso externo | DNS, HTTP etc. via NAT | TCP/UDP | IP e ICMP |

## Estrutura do repositório

```
comum/        config.env, lib.sh, 00-preparar-vm-base.sh, 01-definir-papel.sh
gateway/      gateway.sh   (ip_forward + NAT com nftables)
dhcp/         dhcp.sh      (isc-dhcp-server)
dns/          dns.sh       (BIND9: zona cardeal.local, zona reversa, forwarders)
web/          web.sh + site/index.html   (Apache, www.cardeal.local)
email/        email.sh     (Postfix + Dovecot, usuario@cardeal.local)
arquivos/     arquivos.sh  (Samba, compartilhamento "producao")
testes/       testar-cliente.sh (17 testes) + resultado-*.txt (evidência)
wireshark/    capturar.sh + dhcp.pcapng, dns.pcapng, http.pcapng, email.pcapng
topologia/    topologia.png
relatorio/    relatorio.pdf
```

Tudo é configurado em `comum/config.env` (IPs, domínio, usuários, faixa do DHCP). Os scripts foram escritos e testados para o **Debian 13 (trixie)**.

Usuários de teste (somente laboratório): `ana` e `bruno`, senha `cardeal123` (e-mail e SMB).

## Pré-requisitos (computador com Windows)

VirtualBox 7.2, ISO do Debian 13 netinst (amd64), Wireshark, Git e o cliente OpenSSH do Windows. Virtualização habilitada na BIOS.

## Ordem de execução

0. **VM base** `debian-base` (1 CPU, 1 GB de RAM, 20 GB, adaptador 1 em NAT com redirecionamento `127.0.0.1:2222` para a porta 22 do convidado). Instale o Debian 13 sem ambiente gráfico, com "SSH server" e utilitários padrão. Copie o projeto e prepare a VM:
   ```
   scp -P 2222 -r .\cardeal-dere <usuario>@127.0.0.1:~/
   ssh -p 2222 <usuario>@127.0.0.1
   cd ~/cardeal-dere && find . -name '*.sh' -exec chmod +x {} +
   sudo ./comum/00-preparar-vm-base.sh
   sudo poweroff
   ```
   Clone a base (clone completo, novos endereços MAC) para `gw`, `srv-dns-web` e `srv-mail-arq`.
1. **gw**: `sudo ./comum/01-definir-papel.sh gw` → `sudo ./gateway/gateway.sh` → `sudo ./dhcp/dhcp.sh`
2. **srv-dns-web**: `sudo ./comum/01-definir-papel.sh dns-web` → `ping 8.8.8.8` → `sudo ./dns/dns.sh` → `sudo ./web/web.sh` → `sudo ./comum/01-definir-papel.sh dns-web --dns-interno`
3. **srv-mail-arq**: `sudo ./comum/01-definir-papel.sh mail-arq` → `sudo ./email/email.sh` → `sudo ./arquivos/arquivos.sh` → `sudo ./comum/01-definir-papel.sh mail-arq --dns-interno`
4. **cliente** (clone da base, com NAT só para instalar): `sudo apt install xfce4 xfce4-terminal lightdm firefox-esr thunderbird wireshark` (responda "Sim" à captura sem root), `sudo usermod -aG wireshark $USER`, `sudo ./comum/01-definir-papel.sh cliente`, desligue, troque o adaptador 1 para a Rede Interna `rede-cardeal`, ligue e rode `./testes/testar-cliente.sh`
5. **Capturas**: Wireshark no cliente (ou `sudo ./wireshark/capturar.sh dhcp|dns|http|email|smb`)

Se os scripts perderem a permissão de execução ao copiar do Windows: `find . -name '*.sh' -exec chmod +x {} +`

## Acesso às VMs pelo Windows (SSH)

- `gw` (ou a base, uma de cada vez, pois as duas usam a porta 2222): `ssh -p 2222 <usuario>@127.0.0.1`
- Servidores e cliente, usando o gw como ponte (jump host):
  ```
  ssh -J <usuario>@127.0.0.1:2222 <usuario>@192.168.10.10
  scp -J <usuario>@127.0.0.1:2222 <usuario>@192.168.10.102:~/cardeal-dere/wireshark/*.pcapng .
  ```
- Se a chave SSH mudar após a clonagem: `ssh-keygen -R "[127.0.0.1]:2222"`.

## Testes

`./testes/testar-cliente.sh`, executado no cliente, faz 17 testes: DHCP (IP na faixa, gateway e DNS), DNS (diretos, MX, reverso e nome externo), gateway/Internet, Web, e-mail (SMTP e IMAP) e SMB (envio, leitura e senha errada). O resultado ficará em um arquivo com nome assim: `testes/resultado-AAAAMMDD-HHMMSS.txt`, no nosso caso é o arquivo resultado-20261125-165758.txt que foi nosso teste e está na pasta testes.

## Capturas (Wireshark, no cliente)

| Arquivo | Filtro de exibição | O que mostra |
|---------|--------------------|--------------|
| `dhcp.pcapng` | `dhcp` | Release e ciclo DORA: Discover (0.0.0.0 para 255.255.255.255), Offer, Request e ACK (192.168.10.1 para o cliente), lease de 600 s, gateway e DNS |
| `dns.pcapng` | `dns.qry.name == "www.cardeal.local"` | Consulta tipo A do cliente e resposta autoritativa do servidor 192.168.10.10 |
| `http.pcapng` | `tcp.port == 80` | Handshake TCP (SYN, SYN/ACK, ACK), `GET / HTTP/1.1` com `Host: www.cardeal.local`, resposta 200 e encerramento |
| `email.pcapng` | `smtp \|\| imap` | SMTP (220, EHLO, MAIL FROM, RCPT TO, DATA, 250) e consulta IMAP; o cliente inicia a conexão com o servidor (porta 25) |

## Onde está cada entrega do enunciado

| Item | Onde |
|------|------|
| 1. Protocolos por serviço | tabela "Protocolos por camada" e relatório (3.e) |
| 2. Capturas no Wireshark | `wireshark/*.pcapng` e relatório (3.f e 3.g) |
| 3. Relatório | `relatorio/` |
| 4. Scripts de configuração | `comum/`, `gateway/`, `dhcp/`, `dns/`, `web/`, `email/`, `arquivos/`, `testes/` e `wireshark/capturar.sh` |
| Git e topologia | este repositório e `topologia/topologia.png` |