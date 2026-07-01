#!/bin/bash

# ============================================================
#  Born2beRoot - Tester de Requisitos
#  mide-fre42 | Debian 13
# ============================================================

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

ok()   { echo -e "  ${GREEN}[OK]${NC}    $1"; ((PASS++)); }
fail() { echo -e "  ${RED}[FAIL]${NC}  $1"; ((FAIL++)); }
warn() { echo -e "  ${YELLOW}[WARN]${NC}  $1"; ((WARN++)); }
section() { echo -e "\n${BLUE}══════════════════════════════════════${NC}"; echo -e "${BLUE}  $1${NC}"; echo -e "${BLUE}══════════════════════════════════════${NC}"; }

# ─── 1. OS & HOSTNAME ───────────────────────────────────────
section "OS & HOSTNAME"

# Debian
if grep -qi "debian" /etc/os-release; then
    ok "OS é Debian"
else
    fail "OS não é Debian"
fi

# Sem GUI
if ! dpkg -l | grep -qE "xorg|wayland|gnome|kde|xfce"; then
    ok "Sem interface gráfica instalada"
else
    fail "Interface gráfica detetada!"
fi

# Hostname
HOSTNAME=$(hostname)
if echo "$HOSTNAME" | grep -qE "42$"; then
    ok "Hostname termina em 42: $HOSTNAME"
else
    fail "Hostname incorreto: $HOSTNAME (deve terminar em 42)"
fi

# AppArmor
if systemctl is-active --quiet apparmor; then
    ok "AppArmor ativo"
elif systemctl is-enabled --quiet apparmor; then
    warn "AppArmor enabled mas não ativo (normal se active (exited))"
else
    fail "AppArmor não está ativo nem enabled"
fi

# ─── 2. PARTICIONAMENTO LVM ─────────────────────────────────
section "PARTICIONAMENTO LVM"

LVM_COUNT=$(lsblk | grep -c " lvm")
if [ "$LVM_COUNT" -ge 2 ]; then
    ok "LVM encontrado: $LVM_COUNT volumes"
else
    fail "Menos de 2 volumes LVM encontrados (detetados: $LVM_COUNT)"
fi

if lsblk | grep -q "crypt"; then
    ok "Volume encriptado (LUKS) detetado"
else
    fail "Nenhum volume encriptado encontrado"
fi

if lsblk | grep -q "/boot"; then
    ok "/boot existe e está separado"
else
    fail "/boot não encontrado"
fi

# ─── 3. UTILIZADORES & GRUPOS ───────────────────────────────
section "UTILIZADORES & GRUPOS"

# Utilizador com login da 42
USER42="mide-fre"
if id "$USER42" &>/dev/null; then
    ok "Utilizador $USER42 existe"
else
    fail "Utilizador $USER42 não encontrado"
fi

# Grupo sudo
if groups "$USER42" | grep -q "sudo"; then
    ok "$USER42 pertence ao grupo sudo"
else
    fail "$USER42 não pertence ao grupo sudo"
fi

# Grupo user42
if groups "$USER42" | grep -q "user42"; then
    ok "$USER42 pertence ao grupo user42"
else
    fail "$USER42 não pertence ao grupo user42"
fi

# ─── 4. POLÍTICA DE PASSWORDS ───────────────────────────────
section "POLÍTICA DE PASSWORDS"

PWQUALITY="/etc/security/pwquality.conf"

check_pwquality() {
    local key=$1 expected=$2
    val=$(grep "^$key" "$PWQUALITY" 2>/dev/null | awk -F'=' '{print $2}' | tr -d ' ')
    if [ "$val" = "$expected" ]; then
        ok "pwquality: $key = $val"
    else
        fail "pwquality: $key = '$val' (esperado: $expected)"
    fi
}

check_pwquality "minlen" "10"
check_pwquality "ucredit" "-1"
check_pwquality "lcredit" "-1"
check_pwquality "dcredit" "-1"
check_pwquality "maxrepeat" "3"
check_pwquality "difok" "7"

if grep -q "^reject_username" "$PWQUALITY"; then
    ok "pwquality: reject_username ativo"
else
    fail "pwquality: reject_username não encontrado"
fi

if grep -q "^enforce_for_root" "$PWQUALITY"; then
    ok "pwquality: enforce_for_root ativo"
else
    fail "pwquality: enforce_for_root não encontrado"
fi

# login.defs
check_logindefs() {
    local key=$1 expected=$2
    val=$(grep "^$key" /etc/login.defs | awk '{print $2}')
    if [ "$val" = "$expected" ]; then
        ok "login.defs: $key = $val"
    else
        fail "login.defs: $key = '$val' (esperado: $expected)"
    fi
}

check_logindefs "PASS_MAX_DAYS" "30"
check_logindefs "PASS_MIN_DAYS" "2"
check_logindefs "PASS_WARN_AGE" "7"

# chage das contas
for USER in root "$USER42"; do
    MAX=$(chage -l "$USER" 2>/dev/null | grep "Maximum" | awk '{print $NF}')
    MIN=$(chage -l "$USER" 2>/dev/null | grep "Minimum" | awk '{print $NF}')
    WARN_DAYS=$(chage -l "$USER" 2>/dev/null | grep "warning" | awk '{print $NF}')
    if [ "$MAX" = "30" ] && [ "$MIN" = "2" ] && [ "$WARN_DAYS" = "7" ]; then
        ok "chage $USER: max=$MAX min=$MIN warn=$WARN_DAYS"
    else
        fail "chage $USER: max=$MAX min=$MIN warn=$WARN_DAYS (esperado 30/2/7)"
    fi
done

# ─── 5. SSH ─────────────────────────────────────────────────
section "SSH"

SSHD_CFG="/etc/ssh/sshd_config"

SSH_PORT=$(grep "^Port" "$SSHD_CFG" | awk '{print $2}')
if [ "$SSH_PORT" = "4242" ]; then
    ok "SSH na porta 4242"
else
    fail "SSH porta incorreta: '$SSH_PORT' (esperado: 4242)"
fi

ROOT_LOGIN=$(grep "^PermitRootLogin" "$SSHD_CFG" | awk '{print $2}')
if [ "$ROOT_LOGIN" = "no" ]; then
    ok "PermitRootLogin no"
else
    fail "PermitRootLogin = '$ROOT_LOGIN' (esperado: no)"
fi

if ss -tlnp | grep -q ":4242"; then
    ok "SSH a escutar na porta 4242"
else
    fail "SSH não está a escutar na porta 4242"
fi

# ─── 6. UFW ─────────────────────────────────────────────────
section "UFW"

if /usr/sbin/ufw status | grep -q "Status: active"; then
    ok "UFW ativo"
else
    fail "UFW inativo"
fi

if /usr/sbin/ufw status | grep -q "4242"; then
    ok "Porta 4242 permitida no UFW"
else
    fail "Porta 4242 não encontrada nas regras UFW"
fi

if systemctl is-enabled --quiet ufw; then
    ok "UFW enabled no boot"
else
    fail "UFW não está enabled no boot"
fi

# ─── 7. SUDO ────────────────────────────────────────────────
section "SUDO"

SUDO_CFG="/etc/sudoers.d/sudo_config"

if [ -f "$SUDO_CFG" ]; then
    ok "Ficheiro sudo_config existe"
else
    fail "Ficheiro $SUDO_CFG não encontrado"
fi

check_sudo() {
    local key=$1 label=$2
    if grep -q "$key" "$SUDO_CFG" 2>/dev/null; then
        ok "sudo: $label"
    else
        fail "sudo: $label não encontrado"
    fi
}

check_sudo "passwd_tries=3"   "passwd_tries=3"
check_sudo "badpass_message"  "badpass_message definido"
check_sudo "logfile"          "logfile definido"
check_sudo "log_input"        "log_input ativo"
check_sudo "log_output"       "log_output ativo"
check_sudo "requiretty"       "requiretty ativo"
check_sudo "secure_path"      "secure_path definido"

if [ -d "/var/log/sudo" ]; then
    ok "Diretório /var/log/sudo existe"
else
    fail "Diretório /var/log/sudo não existe"
fi

# ─── 8. MONITORING.SH ───────────────────────────────────────
section "MONITORING.SH"

SCRIPT="/usr/local/bin/monitoring.sh"

if [ -f "$SCRIPT" ]; then
    ok "monitoring.sh existe"
else
    fail "monitoring.sh não encontrado em $SCRIPT"
fi

if [ -x "$SCRIPT" ]; then
    ok "monitoring.sh é executável"
else
    fail "monitoring.sh não tem permissão de execução"
fi

if head -1 "$SCRIPT" | grep -q "#!/bin/bash"; then
    ok "monitoring.sh tem shebang correto"
else
    fail "monitoring.sh sem shebang #!/bin/bash"
fi

# ─── 9. CRON ────────────────────────────────────────────────
section "CRON"

CRONTAB=$(crontab -l 2>/dev/null)

if echo "$CRONTAB" | grep -q "@reboot.*monitoring.sh"; then
    ok "Cron @reboot configurado"
else
    fail "Cron @reboot não encontrado"
fi

if echo "$CRONTAB" | grep -q "\*/10.*monitoring.sh"; then
    ok "Cron */10 configurado"
else
    fail "Cron */10 não encontrado"
fi

if systemctl is-active --quiet cron; then
    ok "Serviço cron ativo"
else
    fail "Serviço cron inativo"
fi

# ─── RESULTADO FINAL ────────────────────────────────────────
echo -e "\n${BLUE}══════════════════════════════════════${NC}"
echo -e "${BLUE}  RESULTADO FINAL${NC}"
echo -e "${BLUE}══════════════════════════════════════${NC}"
echo -e "  ${GREEN}OK:${NC}   $PASS"
echo -e "  ${RED}FAIL:${NC} $FAIL"
echo -e "  ${YELLOW}WARN:${NC} $WARN"
echo ""

if [ "$FAIL" -eq 0 ]; then
    echo -e "  ${GREEN}✔ Todos os requisitos obrigatórios cumpridos!${NC}"
else
    echo -e "  ${RED}✘ $FAIL requisito(s) falhado(s) — verifica os itens [FAIL] acima.${NC}"
fi
echo ""
