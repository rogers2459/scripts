#!/bin/bash
# --- Perguntas iniciais para configurar --- 
read -p "Qual é o IP fixo do servidor (ex: 192.168.1.10)? " IP_FIXO
read -p "Qual é o prefixo da rede (ex: 24)? " PREFIXO
read -p "Qual é o gateway (ex: 192.168.1.1)? " GATEWAY
read -p "Qual é o nome da placa de rede (ex: ens36)? " INTERFACE
read -p "Qual é o IP inicial do intervalo DHCP (ex: 192.168.1.100)? " RANGE_INICIO
read -p "Qual é o IP final do intervalo DHCP (ex: 192.168.1.200)? " RANGE_FIM
read -p "Qual é a máscara da rede (ex: 255.255.255.0)? " MASCARA

# --- Verifica se o IP fixo já está a ser usado ---
if ping -c1 -W1 $IP_FIXO >/dev/null 2>&1; then
   echo "O IP $IP_FIXO já está em uso na rede. A terminar."
   exit 1
fi

echo "A configurar o IP fixo $IP_FIXO/$PREFIXO na interface $INTERFACE..."
nmcli connection modify $INTERFACE ipv4.method manual ipv4.addresses $IP_FIXO/$PREFIXO ipv4.gateway $GATEWAY ipv4.dns 8.8.8.8
nmcli connection up $INTERFACE

echo "A instalar o dnsmasq..."
dnf clean all
dnf install -y dnsmasq

echo "A preparar o ficheiro de configuração do dnsmasq (/etc/dnsmasq.conf)..."
FICHEIRO_DNSMASQ="/etc/dnsmasq.conf"
cp $FICHEIRO_DNSMASQ "${FICHEIRO_DNSMASQ}.original" 2>/dev/null || true
cat > $FICHEIRO_DNSMASQ <<EOF
# Configuração do dnsmasq para DHCP
interface=$INTERFACE
listen-address=$IP_FIXO
bind-interfaces
dhcp-range=$RANGE_INICIO,$RANGE_FIM,$MASCARA
dhcp-option=option:router,$GATEWAY
dhcp-option=option:dns-server,8.8.8.8
dhcp-option=option:netmask,$MASCARA
dhcp-authoritative
EOF

echo "A ativar e reiniciar o serviço dnsmasq..."
systemctl enable dnsmasq
systemctl restart dnsmasq
if systemctl is-active --quiet dnsmasq; then
   echo "O dnsmasq está a correr sem problemas."
   systemctl status dnsmasq --no-pager | grep Active
else
   echo "Erro ao arrancar o dnsmasq - verifica os logs."
   journalctl -u dnsmasq -n 5 --no-pager
   exit 1
fi

echo "A abrir as portas UDP 67 e 68 na firewall..."
firewall-cmd --add-service=dhcp --permanent
firewall-cmd --permanent --add-port=67/udp
firewall-cmd --permanent --add-port=68/udp
firewall-cmd --reload
echo "Firewall configurada."

echo "A fazer algumas últimas verificações..."
echo "Dnsmasq está a escutar no porto 67:"
netstat -ulnp | grep dnsmasq | grep :67
echo ""
echo "IP configurado na interface:"
ip a show $INTERFACE | grep inet
echo ""
echo "Configuração actual do dnsmasq:"
grep -v "^#" $FICHEIRO_DNSMASQ
echo ""
echo "=== CONFIGURAÇÃO DHCP TERMINADA ==="
echo "Servidor DHCP: $IP_FIXO"
echo "Interface: $INTERFACE"
echo "Intervalo DHCP: $RANGE_INICIO a $RANGE_FIM"
echo "Gateway: $GATEWAY"
echo "Servidor DNS: 8.8.8.8"
echo ""
echo "Agora os clientes podem receber IP automaticamente via DHCP."