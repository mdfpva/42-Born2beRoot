#!/bin/bash

# ============================================================
#  Born2beRoot - Setup Completo
#  mide-fre42 | Debian 13
# ============================================================

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

ok() { echo -e "${GREEN}[OK]${NC} $1"; }
info() { echo -e "${YELLOW}[>>]${NC} $1"; }

# ─── 1. GRUPOS E UTILIZADORES ───────────────────────────────
info "Configurando grupos e utilizadores..."
groupadd -f user42
usermod -aG sudo mide-fre
usermod -aG user42 mide-fre
ok "Grupos configurados"

# ─── 2. SSH ─────────────────────────────────────────────────
info "Configurando SSH..."
sed -i 's/^#*Port .*/Port 4242/' /etc/ssh/sshd_config
sed -i 's/^#*PermitRootLogin .*/PermitRootLogin no/' /etc/ssh/sshd_config
systemctl restart ssh
ok "SSH configurado (porta 4242, root bloqueado)"

# ─── 3. UFW ─────────────────────────────────────────────────
info "Configurando UFW..."
apt install ufw -y -q
ufw allow 4242
ufw --force enable
ok "UFW configurado (só porta 4242)"

# ─── 4. POLÍTICA DE PASSWORDS ───────────────────────────────
info "Configurando política de passwords..."

# login.defs
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS\t30/' /etc/login.defs
sed -i 's/^PASS_MIN_DAYS.*/PASS_MIN_DAYS\t2/' /etc/login.defs
sed -i 's/^PASS_WARN_AGE.*/PASS_WARN_AGE\t7/' /etc/login.defs

# PAM pwquality
apt install libpam-pwquality -y -q
cat > /etc/security/pwquality.conf << 'EOF'
minlen = 10
ucredit = -1
lcredit = -1
dcredit = -1
maxrepeat = 3
reject_username
difok = 7
enforce_for_root
EOF

# Aplicar expiração às contas existentes
chage --maxdays 30 --mindays 2 --warndays 7 root
chage --maxdays 30 --mindays 2 --warndays 7 mide-fre
ok "Política de passwords configurada"

# ─── 5. SUDO ────────────────────────────────────────────────
info "Configurando sudo..."
mkdir -p /var/log/sudo
cat > /etc/sudoers.d/sudo_config << 'EOF'
Defaults  passwd_tries=3
Defaults  badpass_message="Access denied: incorrect password"
Defaults  logfile="/var/log/sudo/sudo.log"
Defaults  log_input
Defaults  log_output
Defaults  iolog_dir="/var/log/sudo"
Defaults  requiretty
Defaults  secure_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/snap/bin"
EOF
chmod 440 /etc/sudoers.d/sudo_config
ok "Sudo configurado"

# ─── 6. APPARMOR ────────────────────────────────────────────
info "Configurando AppArmor..."
apt install apparmor apparmor-utils -y -q
systemctl enable apparmor
systemctl start apparmor
ok "AppArmor configurado"

# ─── 7. MONITORING.SH ───────────────────────────────────────
info "Criando monitoring.sh..."
cat > /usr/local/bin/monitoring.sh << 'SCRIPT'
#!/bin/bash

# Architecture
arch=$(uname -a)

# Physical CPUs
pcpu=$(grep "physical id" /proc/cpuinfo | sort -u | wc -l)
[ "$pcpu" -eq 0 ] && pcpu=1

# Virtual CPUs
vcpu=$(nproc)

# RAM
ram_total=$(free -m | awk '/^Mem:/{print $2}')
ram_used=$(free -m | awk '/^Mem:/{print $3}')
ram_pct=$(free -m | awk '/^Mem:/{printf("%.2f"), $3/$2*100}')

# Disk
disk_total=$(df -Bg | grep '^/dev/' | grep -v '/boot$' | awk '{total += $2} END {printf "%d", total}')
disk_used=$(df -Bm | grep '^/dev/' | grep -v '/boot$' | awk '{used += $3} END {printf "%d", used}')
disk_pct=$(df -Bm | grep '^/dev/' | grep -v '/boot$' | awk '{used += $3; total += $2} END {printf "%d", used/total*100}')

# CPU load
cpu_load=$(vmstat 1 1 | tail -1 | awk '{printf "%.1f", 100-$15}')

# Last boot
last_boot=$(who -b | awk '{print $3, $4}')

# LVM active?
lvm=$(lsblk | grep -c "lvm")
[ "$lvm" -gt 0 ] && lvm_status="yes" || lvm_status="no"

# TCP connections
tcp=$(ss -tn | grep -c ESTAB)

# Users logged in
user_log=$(users | wc -w)

# Network
ip_addr=$(hostname -I | awk '{print $1}')
mac_addr=$(ip link | grep "link/ether" | awk 'NR==1{print $2}')

# Sudo commands
sudo_count=$(grep -c "COMMAND" /var/log/sudo/sudo.log 2>/dev/null || echo 0)

wall "
#Architecture: $arch
#Physical CPU: $pcpu
#vCPU: $vcpu
#Memory Usage: ${ram_used}/${ram_total}MB (${ram_pct}%)
#Disk Usage: ${disk_used}/${disk_total}Gb (${disk_pct}%)
#CPU load: ${cpu_load}%
#Last boot: $last_boot
#LVM use: $lvm_status
#TCP Connections: $tcp ESTABLISHED
#User log: $user_log
#Network: IP $ip_addr ($mac_addr)
#Sudo: $sudo_count cmd"
SCRIPT

chmod +x /usr/local/bin/monitoring.sh
ok "monitoring.sh criado"

# ─── 8. CRON ────────────────────────────────────────────────
info "Configurando cron..."
(crontab -l 2>/dev/null; echo "@reboot bash /usr/local/bin/monitoring.sh") | crontab -
(crontab -l 2>/dev/null; echo "*/10 * * * * bash /usr/local/bin/monitoring.sh") | crontab -
ok "Cron configurado (@reboot + */10)"

# ─── RESUMO ─────────────────────────────────────────────────
echo ""
echo -e "${GREEN}══════════════════════════════════════${NC}"
echo -e "${GREEN}  Setup completo!${NC}"
echo -e "${GREEN}══════════════════════════════════════${NC}"
echo ""
echo "PRÓXIMO PASSO: Muda a password do root"
echo "  passwd root"
echo "  (nova password sem 'root' — ex: Admin42Porto!)"
echo ""
echo "Corre o tester para confirmar:"
echo "  bash ~/tester.sh"
echo ""
