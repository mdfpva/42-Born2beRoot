# Born2beRoot

*This project has been created as part of the 42 curriculum by mide-fre.*

---

## Table of Contents

1. [Description](#description)
2. [OS Choice: Debian vs Rocky Linux](#os-choice-debian-vs-rocky-linux)
3. [Key Comparisons](#key-comparisons)
4. [Design Choices](#design-choices)
5. [Instructions](#instructions)
   - [Virtual Machine Setup](#1-virtual-machine-setup)
   - [Debian Installation](#2-debian-installation)
   - [Bonus Partitioning (LVM)](#3-bonus-partitioning-lvm)
   - [System Configuration](#4-system-configuration)
   - [Security Policies](#5-security-policies)
   - [Monitoring Script](#6-monitoring-script)
   - [Bonus: WordPress Stack](#7-bonus-wordpress-stack)
   - [Bonus: Netdata](#8-bonus-netdata)
   - [Submission](#9-submission)
6. [Credentials](#credentials)
7. [Command Glossary](#command-glossary)
8. [Resources](#resources)

---

## Description

Born2beRoot is a system administration project from the 42 curriculum. The goal is to set up a secure Linux server from scratch inside a virtual machine, following strict security rules. No graphical interface is allowed. The server must enforce strong password policies, configure a firewall, run SSH on a non-standard port, and display system information at regular intervals via a custom monitoring script.

The mandatory part covers the server setup and security configuration. The bonus part adds a functional WordPress website (using lighttpd, MariaDB, and PHP) and an additional service of choice (Netdata, a real-time system monitoring dashboard).

---

## OS Choice: Debian vs Rocky Linux

### Why Debian?

Debian was chosen over Rocky Linux for this project for the following reasons:

**Debian advantages:**
- Widely documented — a massive community and extensive online resources make debugging much easier.
- AppArmor is the default Mandatory Access Control (MAC) system, which is simpler to configure than SELinux.
- `apt` package manager is straightforward and well-known.
- Better suited for beginners in system administration, as explicitly recommended by the project subject.
- Stable release cycle — Debian "stable" is rock-solid and predictable.
- The `netinst` ISO is minimal (~400MB) and only installs what you need.

**Debian disadvantages:**
- Packages can be slightly older than cutting-edge distributions.
- Not the industry standard in enterprise RHEL/CentOS environments.

**Rocky Linux advantages:**
- Binary-compatible with Red Hat Enterprise Linux (RHEL) — widely used in enterprise environments.
- SELinux provides more granular security policies.
- `dnf`/`yum` package manager is the standard in enterprise Linux.

**Rocky Linux disadvantages:**
- SELinux is significantly more complex to configure correctly.
- Less beginner-friendly — more moving parts and stricter defaults.
- Smaller community and fewer tutorials compared to Debian.
- KDump configuration is not required, but SELinux must be running and configured for the project's needs.

**Conclusion:** Debian was chosen for its simplicity, documentation, and explicit recommendation in the project subject.

---

## Key Comparisons

### AppArmor vs SELinux

Both are Mandatory Access Control (MAC) systems — they restrict what programs can do, beyond standard Unix permissions.

| | AppArmor | SELinux |
|---|---|---|
| **Used by** | Debian, Ubuntu | Red Hat, Rocky, Fedora |
| **Model** | Path-based profiles | Label-based policies |
| **Complexity** | Low — profiles are human-readable | High — labels on every file and process |
| **Default state** | Enabled on Debian by default | Enforcing mode on Rocky |
| **Configuration** | `/etc/apparmor.d/` | `semanage`, `restorecon`, `audit2allow` |
| **Learning curve** | Gentle | Steep |

AppArmor works by defining profiles for specific programs, specifying which files and capabilities they can access. If a program is not profiled, it runs unrestricted. SELinux labels every file, process, and port on the system and enforces policies based on those labels — much more comprehensive but also much harder to manage.

For this project, AppArmor is sufficient and appropriate.

### UFW vs firewalld

Both are front-ends for managing firewall rules (both use `iptables`/`nftables` under the hood).

| | UFW | firewalld |
|---|---|---|
| **Used by** | Debian, Ubuntu | Red Hat, Rocky, Fedora |
| **Interface** | Command-line, simple syntax | `firewall-cmd`, zones-based |
| **Concept** | Rules applied globally | Network zones with different trust levels |
| **Complexity** | Low | Medium |
| **Persistence** | Rules saved automatically | Rules saved with `--permanent` flag |

UFW (Uncomplicated Firewall) lives up to its name — adding a rule is as simple as `ufw allow 4242`. firewalld introduces the concept of zones (trusted, public, dmz, etc.) which is more powerful but requires more understanding to use correctly.

For this project, UFW is used on Debian.

### VirtualBox vs UTM

| | VirtualBox | UTM |
|---|---|---|
| **Platform** | Windows, macOS, Linux | macOS (Apple Silicon) |
| **Architecture** | x86/x64 | ARM (native) + x86 via emulation |
| **Performance** | Good on x86 hosts | Excellent on Apple Silicon |
| **Guest support** | Very broad | Broad, growing |
| **Cost** | Free | Free (open source) |
| **Maturity** | Very mature (Oracle, 20+ years) | Newer, actively developed |
| **Snapshots** | Full feature set | Full feature set |

VirtualBox is the project standard and was used here on a Linux host. UTM is the alternative for Apple Silicon Macs where VirtualBox does not run natively.

---

## Design Choices

### Partitioning Strategy (Bonus)

The bonus partitioning scheme separates system directories into independent logical volumes within a single encrypted LVM container:

```
/dev/sda1         499MB    ext4    /boot        (unencrypted — GRUB needs it)
/dev/sda5         ~30GB    crypto  sda5_crypt   (LUKS encrypted container)
  LVMGroup-root   3GB      ext4    /
  LVMGroup-swap   2GB      swap    [SWAP]
  LVMGroup-home   5GB      ext4    /home
  LVMGroup-var    3GB      ext4    /var
  LVMGroup-srv    3GB      ext4    /srv
  LVMGroup-tmp    3GB      ext4    /tmp
  LVMGroup-var--log 12GB   ext4    /var/log
```

**Why separate partitions?**
- `/home` — user data is isolated from the system; a full `/home` cannot crash the OS.
- `/var` — package manager and runtime data; isolation prevents a runaway process from filling `/`.
- `/var/log` — logs can grow unbounded; a separate partition prevents them from crashing the system.
- `/tmp` — temporary files are isolated; prevents exploits that write to `/tmp` from filling the root partition.
- `/srv` — service data (web server files, etc.) is isolated.

**Why encryption?**
Full disk encryption (LUKS via `dm-crypt`) ensures that if the physical disk is stolen, the data cannot be read without the passphrase. `/boot` is kept unencrypted because GRUB must read the kernel before the encryption layer is unlocked.

### Security Policies

**Password policy** enforces complexity and rotation:
- Minimum 10 characters, must contain uppercase, lowercase, and a digit.
- No more than 3 consecutive identical characters.
- Cannot contain the username.
- At least 7 characters must differ from the previous password (non-root).
- Expires every 30 days, minimum 2 days between changes, 7-day warning.

**Sudo configuration** follows the principle of least privilege:
- Maximum 3 password attempts.
- Custom error message on wrong password.
- All input and output logged to `/var/log/sudo/`.
- TTY mode required (prevents sudo from being used in non-interactive scripts).
- `secure_path` restricts which directories sudo searches for commands.

**SSH** is configured to:
- Listen only on port 4242 (non-standard, reduces automated scan exposure).
- Deny root login entirely (all administrative access goes through a user account + sudo).

**UFW** blocks all inbound traffic except the explicitly allowed ports (4242 for SSH, 80 for HTTP, 19999 for Netdata).

### Services Installed

| Service | Purpose |
|---|---|
| openssh-server | Remote access via SSH |
| ufw | Firewall |
| sudo | Privilege escalation |
| libpam-pwquality | Password quality enforcement |
| apparmor + apparmor-utils | Mandatory access control |
| lighttpd | Web server (WordPress) |
| mariadb-server | Database (WordPress) |
| php + php-mysql + php-cgi + php-fpm | PHP runtime (WordPress) |
| netdata | Real-time system monitoring dashboard |

---

## Instructions

### 1. Virtual Machine Setup

**Create the VM in VirtualBox:**

```
Name:    mide-fre42
Type:    Linux
Version: Debian (64-bit)
RAM:     2048 MB
CPU:     1
Disk:    30 GB (VDI, Dynamically allocated)
```

> ⚠️ Check "Skip Unattended Installation" — otherwise VirtualBox installs Debian automatically and you cannot configure manual partitioning.

**Network → Port Forwarding** (add these rules):

| Name | Protocol | Host IP | Host Port | Guest Port |
|---|---|---|---|---|
| SSH | TCP | 127.0.0.1 | 4242 | 4242 |
| HTTP | TCP | 127.0.0.1 | 8080 | 80 |
| Netdata | TCP | 127.0.0.1 | 19999 | 19999 |

---

### 2. Debian Installation

Boot the VM from the Debian 13 "Trixie" netinst ISO and follow the installer:

| Step | Choice |
|---|---|
| Language | English |
| Location | Other → Europe → Portugal |
| Locale | en_US.UTF-8 |
| Keyboard | American English |
| Hostname | `mide-fre42` |
| Domain | (leave empty) |
| Root password | `Admin42Porto!` |
| User full name | mide-fre |
| Username | `mide-fre` |
| User password | `Miguel42Porto!` |
| Timezone | Lisbon |

**Software selection** — deselect everything except:
- `[*] SSH server`
- `[*] standard system utilities`

> ⚠️ Deselect "Debian desktop environment" and "GNOME" — graphical interfaces are forbidden.

**GRUB** → Yes → `/dev/sda`

---

### 3. Bonus Partitioning (LVM)

At the partitioning step, choose **Manual** and follow these steps:

**Step 1 — Create partition table on `sda`**

Select the disk → create new empty partition table.

**Step 2 — Create `/boot` partition**

Select free space → Create new partition:
- Size: `500MB`
- Type: Primary
- Use as: ext4
- Mount point: `/boot`
- Bootable flag: **on**

**Step 3 — Create encrypted container**

Select remaining free space → Create new partition:
- Size: max (remaining)
- Type: Logical
- Use as: **physical volume for encryption**

Then: **Configure encrypted volumes** → Create encrypted volumes → select `sda5` → Done → Finish → enter passphrase: `Porto42#Server$Encript!`

**Step 4 — Configure LVM**

Go to **Configure the Logical Volume Manager** → Yes.

Create Volume Group:
- Name: `LVMGroup`
- Device: `/dev/mapper/sda5_crypt`

Create Logical Volumes (one at a time):

| LV Name | Size |
|---|---|
| `root` | `3G` |
| `swap` | `2G` |
| `home` | `5G` |
| `var` | `3G` |
| `srv` | `3G` |
| `tmp` | `3G` |
| `var--log` | `12G` |

Then **Finish**.

**Step 5 — Assign filesystems**

For each LV, select it and configure:

| LV | Use as | Mount point |
|---|---|---|
| root | ext4 | `/` |
| swap | swap area | — |
| home | ext4 | `/home` |
| var | ext4 | `/var` |
| srv | ext4 | `/srv` |
| tmp | ext4 | `/tmp` |
| var--log | ext4 | `/var/log` (enter manually) |

Select **Finish partitioning and write changes to disk** → Yes.

---

### 4. System Configuration

After first boot, log in as root (passphrase → root password).

**Install sudo and update system:**
```bash
apt update && apt upgrade -y
apt install sudo -y
```

**Create groups and assign user:**
```bash
groupadd user42
usermod -aG sudo mide-fre
usermod -aG user42 mide-fre
```

Verify:
```bash
groups mide-fre
# Expected: mide-fre cdrom floppy sudo audio dip video plugdev users netdev user42
```

---

### 5. Security Policies

**SSH configuration** (`/etc/ssh/sshd_config`):
```bash
sed -i 's/^#*Port .*/Port 4242/' /etc/ssh/sshd_config
sed -i 's/^#*PermitRootLogin .*/PermitRootLogin no/' /etc/ssh/sshd_config
systemctl restart ssh
```

Verify:
```bash
ss -tlnp | grep 4242
```

**UFW firewall:**
```bash
apt install ufw -y
ufw allow 4242
ufw enable
ufw status
```

**Password expiry policy** (`/etc/login.defs`):
```bash
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS\t30/' /etc/login.defs
sed -i 's/^PASS_MIN_DAYS.*/PASS_MIN_DAYS\t2/' /etc/login.defs
sed -i 's/^PASS_WARN_AGE.*/PASS_WARN_AGE\t7/' /etc/login.defs
```

Apply to existing accounts:
```bash
chage --maxdays 30 --mindays 2 --warndays 7 root
chage --maxdays 30 --mindays 2 --warndays 7 mide-fre
```

Verify:
```bash
chage -l root
chage -l mide-fre
```

**Password complexity policy** (`/etc/security/pwquality.conf`):
```bash
apt install libpam-pwquality -y
```

Contents of `/etc/security/pwquality.conf`:
```
minlen = 10
ucredit = -1
lcredit = -1
dcredit = -1
maxrepeat = 3
reject_username
difok = 7
enforce_for_root
```

**Sudo configuration** (`/etc/sudoers.d/sudo_config`):
```bash
mkdir -p /var/log/sudo
```

Contents of `/etc/sudoers.d/sudo_config`:
```
Defaults  passwd_tries=3
Defaults  badpass_message="Access denied: incorrect password"
Defaults  logfile="/var/log/sudo/sudo.log"
Defaults  log_input
Defaults  log_output
Defaults  iolog_dir="/var/log/sudo"
Defaults  requiretty
Defaults  secure_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/snap/bin"
```

```bash
chmod 440 /etc/sudoers.d/sudo_config
```

**AppArmor:**
```bash
apt install apparmor apparmor-utils -y
systemctl enable apparmor
systemctl start apparmor
systemctl status apparmor
```

**Change passwords to comply with policy:**
```bash
passwd root       # Admin42Porto!
passwd mide-fre   # Miguel42Porto!
```

---

### 6. Monitoring Script

Create `/usr/local/bin/monitoring.sh`:

```bash
#!/bin/bash

arch=$(uname -a)
pcpu=$(grep "physical id" /proc/cpuinfo | sort -u | wc -l)
[ "$pcpu" -eq 0 ] && pcpu=1
vcpu=$(nproc)
ram_total=$(free -m | awk '/^Mem:/{print $2}')
ram_used=$(free -m | awk '/^Mem:/{print $3}')
ram_pct=$(free -m | awk '/^Mem:/{printf("%.2f"), $3/$2*100}')
disk_total=$(df -Bg | grep '^/dev/' | grep -v '/boot$' | awk '{total += $2} END {printf "%d", total}')
disk_used=$(df -Bm | grep '^/dev/' | grep -v '/boot$' | awk '{used += $3} END {printf "%d", used}')
disk_pct=$(df -Bm | grep '^/dev/' | grep -v '/boot$' | awk '{used += $3; total += $2} END {printf "%d", used/total*100}')
cpu_load=$(vmstat 1 1 | tail -1 | awk '{printf "%.1f", 100-$15}')
last_boot=$(who -b | awk '{print $3, $4}')
lvm=$(lsblk | grep -c "lvm")
[ "$lvm" -gt 0 ] && lvm_status="yes" || lvm_status="no"
tcp=$(ss -tn | grep -c ESTAB)
user_log=$(users | wc -w)
ip_addr=$(hostname -I | awk '{print $1}')
mac_addr=$(ip link | grep "link/ether" | awk 'NR==1{print $2}')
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
```

```bash
chmod +x /usr/local/bin/monitoring.sh
```

**Configure cron** (run as root with `crontab -e`):
```
@reboot bash /usr/local/bin/monitoring.sh
*/10 * * * * bash /usr/local/bin/monitoring.sh
```

**To stop the script without modifying it** (as required during evaluation):
```bash
crontab -e
# Comment out or remove the */10 line
```

Or temporarily:
```bash
systemctl stop cron
```

---

### 7. Bonus: WordPress Stack

**Install packages:**
```bash
apt install lighttpd mariadb-server php php-mysql php-cgi php-cli php-fpm -y
```

**Configure lighttpd:**
```bash
systemctl enable lighttpd
systemctl start lighttpd
lighttpd-enable-mod fastcgi
lighttpd-enable-mod fastcgi-php
systemctl restart lighttpd
ufw allow 80
```

**Configure MariaDB:**
```bash
systemctl enable mariadb
systemctl start mariadb
mariadb-secure-installation
```

Answers during `mariadb-secure-installation`:
- Enter current password: (Enter — blank)
- Switch to unix_socket auth: `n`
- Change root password: `n`
- Remove anonymous users: `Y`
- Disallow root login remotely: `Y`
- Remove test database: `Y`
- Reload privilege tables: `Y`

**Create WordPress database:**
```bash
mariadb -u root << EOF
CREATE DATABASE wordpress;
CREATE USER 'wpuser'@'localhost' IDENTIFIED BY 'Wp42Porto!';
GRANT ALL PRIVILEGES ON wordpress.* TO 'wpuser'@'localhost';
FLUSH PRIVILEGES;
EOF
```

Verify:
```bash
mariadb -u root -e "SHOW DATABASES;"
```

**Install WordPress:**
```bash
cd /tmp
wget https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz
cp -r wordpress/* /var/www/html/
chown -R www-data:www-data /var/www/html/
chmod -R 755 /var/www/html/
cp /var/www/html/wp-config-sample.php /var/www/html/wp-config.php
```

Edit `/var/www/html/wp-config.php` and set:
```php
define( 'DB_NAME', 'wordpress' );
define( 'DB_USER', 'wpuser' );
define( 'DB_PASSWORD', 'Wp42Porto!' );
```

Access the WordPress setup wizard at `http://<VM_IP>:8080` and complete the installation:
- Site Title: `mide-fre42`
- Username: `mide-fre`
- Password: `Wp42Porto!`
- Email: `mide-fre@student.42porto.com`

---

### 8. Bonus: Netdata

Netdata was chosen as the additional service because it provides a real-time web-based monitoring dashboard for the server. It displays CPU usage, RAM, disk I/O, network traffic, running processes, and much more — all accessible through a browser. This directly complements the `monitoring.sh` script required by the mandatory part, extending its capabilities into a fully interactive interface. Unlike heavier monitoring solutions, Netdata is lightweight, requires no external database, and is trivial to set up.

**Install:**
```bash
wget -O /tmp/netdata-kickstart.sh https://get.netdata.cloud/kickstart.sh
bash /tmp/netdata-kickstart.sh --non-interactive
```

**Enable and start:**
```bash
systemctl enable netdata
systemctl start netdata
ufw allow 19999
```

**Verify:**
```bash
systemctl status netdata
```

Access the dashboard at `http://<VM_IP>:19999`

---

### 9. Submission

**Get the disk signature** (VM must be powered off):

```bash
# On the host machine
sha1sum ~/sgoinfre/VirtualBox\ VMs/mide-fre42/mide-fre42.vdi
```

Copy only the hash (without the filename) into `signature.txt` at the root of your git repository.

> ⚠️ The signature changes every time the VM is started. Power off the VM before evaluations and use the snapshot feature during the evaluation session.

**Repository structure:**
```
├── README.md
└── signature.txt
```

> The VM itself must NOT be included in the git repository.

---

## Credentials

| What | Value |
|---|---|
| LVM encryption passphrase | `Porto42#Server$Encript!` |
| root password | `Admin42Porto!` |
| mide-fre password | `Miguel42Porto!` |
| WordPress DB user | `wpuser` |
| WordPress DB password | `Wp42Porto!` |
| WordPress admin user | `mide-fre` |
| WordPress admin password | `Wp42Porto!` |

---

## Command Glossary

### System & Package Management

| Command | Explanation |
|---|---|
| `apt update` | Downloads the latest package list from the configured repositories. Does not install or upgrade anything. |
| `apt upgrade -y` | Upgrades all installed packages to their latest versions. `-y` auto-confirms all prompts. |
| `apt install <pkg> -y` | Installs a package. `-y` skips confirmation. |
| `apt remove <pkg>` | Removes a package but keeps its configuration files. |
| `apt autoremove -y` | Removes packages that were installed as dependencies but are no longer needed. |
| `dpkg -l` | Lists all installed packages with their status and version. |
| `systemctl enable <service>` | Configures a service to start automatically at boot. Creates a symlink in systemd's targets. |
| `systemctl start <service>` | Starts a service immediately without waiting for a reboot. |
| `systemctl stop <service>` | Stops a running service immediately. |
| `systemctl restart <service>` | Stops then starts a service — useful after configuration changes. |
| `systemctl status <service>` | Shows the current state of a service: active/inactive, recent logs, PID. |
| `systemctl is-active <service>` | Returns "active" or "inactive" — useful in scripts. |
| `systemctl is-enabled <service>` | Returns "enabled" or "disabled" — checks boot persistence. |
| `reboot` / `/sbin/reboot` | Reboots the system immediately. |
| `poweroff` / `/sbin/poweroff` | Shuts down the system immediately. |

### User & Group Management

| Command | Explanation |
|---|---|
| `adduser <name>` | Interactive command to create a new user — prompts for password, full name, etc. |
| `useradd <name>` | Low-level command to create a user — no prompts, needs flags for home dir, shell, etc. |
| `usermod -aG <group> <user>` | Adds a user to a group. `-a` appends (does not remove from other groups). `-G` specifies supplementary groups. |
| `groupadd <name>` | Creates a new group. `-f` flag makes it non-fatal if the group already exists. |
| `groups <user>` | Lists all groups a user belongs to. |
| `id <user>` | Shows user ID (UID), primary group ID (GID), and all group memberships. |
| `passwd <user>` | Changes the password for a user. Run as root to change any user's password. |
| `chage -l <user>` | Lists password aging information: last change date, expiry, warning period. |
| `chage --maxdays N --mindays N --warndays N <user>` | Sets password aging policy for a specific existing account. `--maxdays` = max days before expiry; `--mindays` = minimum days between changes; `--warndays` = days before expiry to warn. |
| `su -` | Switches to root with a full login shell — loads root's environment, PATH, etc. The `-` is critical. |
| `su` | Switches user without loading the full environment — PATH may be missing `/usr/sbin` etc. |
| `whoami` | Prints the current user's username. |
| `who` | Lists currently logged-in users and their terminals. |
| `who -b` | Shows the time of the last system boot. |
| `users` | Lists usernames of all currently logged-in users. |

### Password Policy

| Command | Explanation |
|---|---|
| `sed -i 's/pattern/replacement/' file` | Edits a file in-place, replacing matching patterns. `-i` means in-place (modifies the file directly). |
| `grep "pattern" file` | Searches for a pattern in a file and prints matching lines. |
| `grep -v "pattern" file` | Inverts the match — prints lines that do NOT match the pattern. |
| `grep -c "pattern" file` | Counts the number of lines matching the pattern instead of printing them. |
| `grep -q "pattern" file` | Quiet mode — returns exit code 0 if found, 1 if not. Used in scripts. |
| `grep -E "pattern"` | Enables extended regular expressions (ERE) — allows `|`, `+`, `?`, `()`. |

**pwquality.conf options:**

| Option | Explanation |
|---|---|
| `minlen = 10` | Minimum password length of 10 characters. |
| `ucredit = -1` | Requires at least 1 uppercase letter. Negative values mean minimum required count. |
| `lcredit = -1` | Requires at least 1 lowercase letter. |
| `dcredit = -1` | Requires at least 1 digit. |
| `maxrepeat = 3` | Maximum of 3 consecutive identical characters allowed. |
| `reject_username` | Rejects passwords containing the username (forward or reversed). |
| `difok = 7` | At least 7 characters must differ from the previous password. Does not apply to root. |
| `enforce_for_root` | Applies the complexity rules to the root account as well. |

### SSH

| Command | Explanation |
|---|---|
| `ssh user@host -p port` | Connects to a remote host via SSH on a specific port. |
| `scp -P port file user@host:path` | Copies a file to a remote host over SSH. `-P` specifies the port (capital P, unlike ssh). |
| `systemctl restart ssh` | Restarts the SSH daemon — required after changes to `sshd_config`. |
| `ss -tlnp` | Shows listening TCP sockets. `-t` TCP, `-l` listening, `-n` numeric (no DNS), `-p` shows process. |
| `ss -tn \| grep ESTAB` | Shows established TCP connections. Used in monitoring.sh to count active connections. |

**sshd_config directives:**

| Directive | Explanation |
|---|---|
| `Port 4242` | SSH listens on port 4242 instead of the default 22. Reduces automated scan exposure. |
| `PermitRootLogin no` | Completely disallows SSH login as root. All admin access must go through a regular user. |

### Firewall (UFW)

| Command | Explanation |
|---|---|
| `ufw allow <port>` | Creates a rule to allow inbound traffic on the specified port (both TCP and UDP). |
| `ufw allow <port>/tcp` | Allows inbound TCP traffic only on the specified port. |
| `ufw enable` | Activates the firewall and persists the rules across reboots. |
| `ufw disable` | Deactivates the firewall. |
| `ufw status` | Shows whether UFW is active and lists all current rules. |
| `ufw --force enable` | Enables UFW without the "disrupt existing connections?" confirmation prompt. |
| `ufw delete allow <port>` | Removes an allow rule for a port. |

### LVM & Disk

| Command | Explanation |
|---|---|
| `lsblk` | Lists all block devices (disks, partitions, LVM volumes) in a tree structure showing mount points and types. |
| `df -h` | Shows disk space usage for all mounted filesystems in human-readable format (GB, MB). |
| `df -Bg` | Shows disk space with sizes in gigabytes. |
| `df -Bm` | Shows disk space with sizes in megabytes. |
| `free -m` | Shows RAM and swap usage in megabytes. |
| `pvs` | Lists Physical Volumes in the LVM setup. |
| `vgs` | Lists Volume Groups. |
| `lvs` | Lists Logical Volumes with their size and VG. |

### Monitoring & Processes

| Command | Explanation |
|---|---|
| `uname -a` | Prints all system information: kernel name, hostname, kernel version, architecture. |
| `nproc` | Prints the number of processing units (logical CPUs / vCPUs) available. |
| `vmstat 1 1` | Reports virtual memory statistics. `1 1` means: 1 second interval, 1 sample. The 15th column in the output is idle CPU %; subtracting from 100 gives load. |
| `hostname -I` | Prints all IP addresses assigned to the host's network interfaces. |
| `ip link` | Shows network interfaces and their MAC addresses. |
| `ip link \| grep "link/ether"` | Filters to show only lines containing MAC addresses. |
| `wall "message"` | Broadcasts a message to all logged-in terminals. Used by monitoring.sh. |
| `who -b \| awk '{print $3, $4}'` | Extracts the date and time of the last system boot from `who -b` output. |

### Sudo

| Command | Explanation |
|---|---|
| `sudo <command>` | Executes a command with root privileges (if the user is in the sudo group). |
| `visudo` | Opens the sudoers file in a safe editor that validates syntax before saving. |
| `chmod 440 file` | Sets file permissions to read-only for owner and group, no permissions for others. Required for sudoers drop-in files. |

**sudoers Defaults options:**

| Option | Explanation |
|---|---|
| `passwd_tries=3` | Allows at most 3 incorrect password attempts before sudo aborts. |
| `badpass_message="..."` | Custom message displayed when the wrong password is entered. |
| `logfile="/path"` | Path to the sudo log file where commands are recorded. |
| `log_input` | Logs the standard input of commands run via sudo. |
| `log_output` | Logs the standard output of commands run via sudo. |
| `iolog_dir="/path"` | Directory where input/output logs are stored. |
| `requiretty` | Requires sudo to be run from a real terminal (TTY). Prevents use in cron jobs or scripts without a terminal. |
| `secure_path="..."` | Restricts the PATH used when running sudo commands to only these directories. Prevents PATH injection attacks. |

### Cron

| Syntax | Explanation |
|---|---|
| `crontab -e` | Opens the current user's crontab file for editing. |
| `crontab -l` | Lists the current user's crontab entries. |
| `@reboot command` | Runs the command once at system startup, after all services are initialized. |
| `*/10 * * * * command` | Runs the command every 10 minutes. The five fields are: minute, hour, day-of-month, month, day-of-week. `*` means "every", `*/10` means "every 10th". |

### Network & Web

| Command | Explanation |
|---|---|
| `wget -O file url` | Downloads a file from a URL and saves it with the specified filename. `-O` sets the output filename. |
| `tar -xzf file.tar.gz` | Extracts a gzipped tar archive. `-x` extract, `-z` gunzip, `-f` specify file. |
| `cp -r src dst` | Copies files and directories recursively. `-r` enables recursive copy. |
| `chown -R user:group path` | Changes ownership of files and directories recursively. `-R` is recursive. |
| `chmod -R 755 path` | Sets permissions recursively. `755` = owner: rwx, group: r-x, others: r-x. |
| `mariadb -u root` | Opens a MariaDB SQL shell as the root database user. |
| `mariadb -u root -e "SQL;"` | Executes a SQL statement directly without opening an interactive shell. |
| `mariadb-secure-installation` | Interactive script to harden a MariaDB installation by removing test databases and anonymous users. |

### AppArmor

| Command | Explanation |
|---|---|
| `aa-status` / `/usr/sbin/aa-status` | Shows AppArmor status: loaded profiles, enforced profiles, processes with profiles. |
| `aa-enforce /etc/apparmor.d/profile` | Sets a profile to enforcing mode. |
| `aa-complain /etc/apparmor.d/profile` | Sets a profile to complain mode (logs violations but does not block). |

### Miscellaneous

| Command | Flag/Option | Explanation |
|---|---|---|
| `echo "text"` | — | Prints text to standard output. |
| `cat file` | — | Prints the contents of a file to standard output. |
| `nano file` | — | Opens a file in the nano text editor. |
| `vim file` | — | Opens a file in the vim text editor. |
| `find / -name "name"` | `2>/dev/null` | Searches the entire filesystem for a file by name. `2>/dev/null` discards error messages (e.g. permission denied). |
| `mkdir -p path` | `-p` | Creates a directory and all parent directories if they don't exist. Does not error if directory already exists. |
| `awk '{print $N}'` | — | Extracts the Nth field from each line of input, splitting on whitespace. |
| `awk '/pattern/{action}'` | — | Only executes the action on lines matching the pattern. |
| `wc -l` | `-l` | Counts the number of lines in input. |
| `wc -w` | `-w` | Counts the number of words in input. |
| `sort -u` | `-u` | Sorts input and removes duplicate lines. |
| `tail -1` | `-1` | Prints only the last line of input. |
| `head -1` | `-1` | Prints only the first line of input. |
| `\| (pipe)` | — | Passes the output of one command as the input to the next. |
| `> file` | — | Redirects output to a file, overwriting it. |
| `>> file` | — | Redirects output to a file, appending to it. |
| `2>/dev/null` | — | Discards error output (stderr). `/dev/null` is a special file that discards all data written to it. |
| `2>&1` | — | Redirects stderr to the same destination as stdout — merges error and normal output. |
| `sha1sum file` | — | Computes the SHA-1 hash of a file. Used to generate the VM disk signature for submission. |

---

## Resources

- [Debian Official Documentation](https://www.debian.org/doc/)
- [Debian Installation Guide](https://www.debian.org/releases/stable/amd64/install.pdf)
- [LVM Administrator's Guide](https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/8/html/configuring_and_managing_logical_volumes/index)
- [LUKS/dm-crypt Documentation](https://gitlab.com/cryptsetup/cryptsetup/-/wikis/home)
- [UFW Manual](https://manpages.debian.org/bullseye/ufw/ufw.8.en.html)
- [AppArmor Documentation](https://gitlab.com/apparmor/apparmor/-/wikis/home)
- [PAM pwquality Documentation](https://manpages.debian.org/testing/libpam-pwquality/pam_pwquality.8.en.html)
- [Sudoers Manual](https://www.sudo.ws/docs/man/sudoers.man/)
- [WordPress Documentation](https://wordpress.org/documentation/)
- [Netdata Documentation](https://learn.netdata.cloud/docs/)
- [lighttpd Documentation](https://redmine.lighttpd.net/projects/lighttpd/wiki)
- [MariaDB Documentation](https://mariadb.com/kb/en/documentation/)
- [Cron Manual](https://manpages.debian.org/bookworm/cron/cron.8.en.html)

### AI Usage

An AI assistant was used throughout this project for the following purposes:
- Explaining concepts (LVM, LUKS encryption, AppArmor, PAM, UFW) in plain language.
- Writing and debugging bash scripts (`monitoring.sh`, setup automation, and the requirements tester).
- Drafting this README, including comparisons between technologies and the command glossary.
- Troubleshooting installation errors (e.g. disk full during encryption, repository access issues, PATH problems in SSH sessions).

All configuration decisions were verified and understood before being applied to the system.
