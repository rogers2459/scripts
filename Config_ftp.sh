#!/bin/bash
set -e

echo "=== Instalação automática do servidor FTP - CentOS 10 ==="
echo "Este script instala e configura o servidor FTP e permite criar utilizadores."

# Atualizar o sistema
echo "A atualizar o sistema..."
dnf update -y

# Instalar pacotes necessários
echo "A instalar vsftpd (servidor FTP), ftp (cliente FTP) e restantes dependências..."
dnf install -y vsftpd ftp lftp openssl nano firewalld

# Ativar firewall
echo "A configurar a firewall..."
systemctl enable --now firewalld

# Ativar vsftpd
echo "A activar o servidor FTP..."
systemctl enable --now vsftpd

# Backup configuração original
cp /etc/vsftpd/vsftpd.conf /etc/vsftpd/vsftpd.conf.bak

# Configuração segura (sem obrigatoriedade SSL/TLS e sem tcp_wrappers)
cat > /etc/vsftpd/vsftpd.conf <<EOF
anonymous_enable=NO
local_enable=YES
write_enable=YES
local_umask=022
dirmessage_enable=YES
xferlog_enable=YES
connect_from_port_20=YES

chroot_local_user=YES
allow_writeable_chroot=YES

# Não forçar SSL para compatibilidade com clientes sem FTPS
ssl_enable=YES
rsa_cert_file=/etc/vsftpd/vsftpd.pem
rsa_private_key_file=/etc/vsftpd/vsftpd.pem
force_local_data_ssl=NO
force_local_logins_ssl=NO
ssl_tlsv1=YES
ssl_sslv2=NO
ssl_sslv3=NO
require_ssl_reuse=NO
ssl_ciphers=HIGH

# Desativar tcp_wrappers
tcp_wrappers=NO

listen=NO
listen_ipv6=YES
pasv_enable=YES
pasv_min_port=30000
pasv_max_port=31000

pam_service_name=vsftpd
userlist_enable=YES
userlist_file=/etc/vsftpd/user_list
userlist_deny=NO

xferlog_std_format=YES
xferlog_file=/var/log/xferlog
dual_log_enable=YES
vsftpd_log_file=/var/log/vsftpd.log
EOF

# Gerar certificado TLS
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/vsftpd/vsftpd.pem \
  -out /etc/vsftpd/vsftpd.pem \
  -subj "/C=PT/ST=Lisboa/L=Lisboa/O=ATEC/CN=$(hostname)" 2>/dev/null
chmod 600 /etc/vsftpd/vsftpd.pem

# Configurar firewall para FTP e modo passivo
firewall-cmd --add-service=ftp --permanent
firewall-cmd --add-port=21/tcp --permanent
firewall-cmd --add-port=990/tcp --permanent
firewall-cmd --add-port=30000-31000/tcp --permanent
firewall-cmd --reload

# SELinux
setsebool -P ftpd_full_access on
setsebool -P ftpd_use_passive_mode on

# Criar/configurar vários utilizadores FTP
> /etc/vsftpd/user_list
while true; do
  echo ""
  read -p "Nome do utilizador FTP (ENTER para sair): " username
  [[ -z "$username" ]] && break
  read -s -p "Senha para $username: " password; echo
  read -s -p "Confirma a senha: " pass2; echo
  if [[ "$password" != "$pass2" ]]; then
    echo "As senhas não coincidem, tenta outra vez."
    continue
  fi
  if ! id "$username" &>/dev/null; then
    useradd -m -s /bin/bash "$username"
  fi
  echo "$username:$password" | chpasswd
  ftp_home="/home/$username/ftp"
  mkdir -p "$ftp_home"/{upload,download,public}
  chown root:root "$ftp_home"
  chmod 755 "$ftp_home"
  chown -R "$username:$username" "$ftp_home"/{upload,download,public}
  echo "$username" >> /etc/vsftpd/user_list
  echo "Utilizador $username criado e configurado."
done

# Reiniciar servidor FTP
systemctl restart vsftpd

echo ""
echo "=== Instalação terminada ==="
echo "Podes autenticar-te via FTP ou TLS (não obrigatório):"
echo "ftp [UTILIZADOR]@[IP]   ou   lftp -u [UTILIZADOR] [IP]"