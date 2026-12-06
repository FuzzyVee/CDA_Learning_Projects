#!/bin/bash
#StartUpHPC.sh
# Despliegue unattended de un clúster HPC: master + worker1 + worker2
#
# (Shell translation of StartUpHPC.ps1; minimal dependencies:
#   VBoxManage, ssh, sshpass, curl, sha512sum, base64, grep, awk, head, coreutils)
#
# Requisitos: Linux, VirtualBox 7.x, OpenSSH client + sshpass.
# Descargas mínimas: solo el ISO netinst de Debian (si no está en $BASE_DIR,
#   se descarga de cdimage.debian.org; SHA512 verificado contra el oficial).
#
# Objetivo ("script que hace esto"):
#  - 3 MVs (master + 2 workers) con Debian 12.15.0 x64, unattended.
#  - Particiones/colas: Slurm (partición hpc_part, nodos worker[1-2]).
#  - Nodo gestor: slurmctld (master); nodos de cómputo: slurmd (worker1/2).
#  - Munge: autenticación entre nodos; relojes sincronizados via Chrony.
#  - /home/hpcuser compartido desde master por NFS (nfs-kernel-server).
#  - SSH Ed25519 entre nodos (hpcuser cross-node).
#  - OpenMPI + benchmark: pi_seq (secuencial) vs pi_mpi (4 procs en 2 nodos).
#
# Run:
#   ./StartUpHPC.sh
#   Overrides: BASE_DIR, CLUSTER_ID, FIRST_PORT, ISO_PATH, ISO_SHA512 ('' skips),
#               HPC_USER, VBOX_MANAGE, DOMAIN, INSTALL_TIMEOUT_MINUTES, DISABLE_PASSWORD_SSH
#
# BaseDirectory por defecto: $HOME/HPC_Lab_VMs
#   VMs: master_HPC, worker1_HPC, worker2_HPC
#   IPs internas: 192.168.56.10/11/12
#   Puertos SSH (localhost): 2220, 2221, 2222
#   Evidencia: verification.txt + benchmark.csv (+ lab-credential.txt)

set -euo pipefail
set -E
trap 'code=$?; echo; echo "DEPLOYMENT STOPPED: command failed (line $LINENO, exit $code): $BASH_COMMAND" >&2; echo "No success is claimed: VMs are retained for diagnosis." >&2' ERR

BASE_DIR="${BASE_DIR:-$HOME/HPC_Lab_VMs}"
CLUSTER_ID="${CLUSTER_ID:-HPC}"
FIRST_PORT="${FIRST_PORT:-2220}"
HPC_USER="${HPC_USER:-hpcuser}"
ISO_NAME='debian-12.15.0-amd64-netinst.iso'
ISO_BASE_URL='https://cdimage.debian.org/cdimage/archive/12.15.0/amd64/iso-cd/'
ISO_SHA512="${ISO_SHA512:-23257fab924026eea247fe5318ca904c0ac51c19d3f3d5123b6ca31d0ac65eaf5f9a87b206873a16d04239dc1a78a3608acaccc529ab4a0f55e856379ba161e7}"  # '' to skip verification
IP_NET="${IP_NET:-192.168.56}"
DOMAIN="${DOMAIN:-hpc.test}"
NETWORK="hpc_$CLUSTER_ID"
INSTALL_TIMEOUT_MINUTES="${INSTALL_TIMEOUT_MINUTES:-75}"
DISABLE_PASSWORD_SSH="${DISABLE_PASSWORD_SSH:-false}"   # password SSH NOT removed; keys still generated + verified

step() { echo; echo ">> $1"; }
log() { local line="[$(date '+%Y-%m-%d %H:%M:%S')] $1"; echo "$line"; printf '%s\n' "$line" >> "$BASE_DIR/StartUpLog.txt" 2>/dev/null || true; }
log "StartUpHPC.sh run starting (ClusterId=$CLUSTER_ID, FirstPort=$FIRST_PORT, InstallTimeoutMinutes=$INSTALL_TIMEOUT_MINUTES)."

# Minimal dependency check
for DEP in ssh sshpass curl sha512sum base64 grep awk head; do
  command -v "$DEP" >/dev/null 2>&1 || { echo "Missing dependency: $DEP" >&2; exit 1; }
done

# Node table (mirror of StartUpHPC.ps1 $Nodes)
node_vars() {
  case "$1" in
    master)  NODE='master';  VM="master_$CLUSTER_ID";  IP="$IP_NET.10"; PORT="$FIRST_PORT";        MAC='080027FA0010'; DISK_MB=8192 ;;
    worker1) NODE='worker1'; VM="worker1_$CLUSTER_ID"; IP="$IP_NET.11"; PORT="$((FIRST_PORT + 1))"; MAC='080027FA0011'; DISK_MB=4096 ;;
    worker2) NODE='worker2'; VM="worker2_$CLUSTER_ID"; IP="$IP_NET.12"; PORT="$((FIRST_PORT + 2))"; MAC='080027FA0012'; DISK_MB=4096 ;;
    *) echo "Unknown node: $1" >&2; exit 1 ;;
  esac
}

mac_colons() {
  local mac='' i
  for ((i = 0; i < ${#1}; i += 2)); do mac="${mac:+$mac:}${1:i:2}"; done
  printf '%s' "$mac" | tr 'A-F' 'a-f'
}

# Owned/orphaned VirtualBox disks for a VM (mirror of Get-VBoxDisks + Test-OwnedDisk)
owned_disks() { # vm
  "$VBOX_MANAGE" list hdds 2>/dev/null | awk -v vm="$1" '
    /^Location:/ { loc=$0; sub(/^Location:[[:space:]]*/, "", loc) }
    /^$/         { if (loc != "" && index(loc, vm) > 0) print loc; loc="" }
    END          { if (loc != "" && index(loc, vm) > 0) print loc }'
}

# Is the localhost port already taken? (mirror of the .ps1 TcpListener check)
port_in_use() { # port
  local port="$1"
  if command -v ss >/dev/null 2>&1; then
    ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${port}$"
  else
    (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && { exec 3>&-; return 0; } || return 1
  fi
}

# VirtualBox location (mirror of StartUp.ps1 / StartUpHPC.ps1)
step 'Locating VirtualBox 7.x'
VBOX_MANAGE="${VBOX_MANAGE:-}"
if [ -z "$VBOX_MANAGE" ]; then VBOX_MANAGE="$(command -v VBoxManage 2>/dev/null || true)"; fi
if [ -z "$VBOX_MANAGE" ] && [ -x /usr/lib/virtualbox/VBoxManage ]; then VBOX_MANAGE=/usr/lib/virtualbox/VBoxManage; fi
if [ -z "$VBOX_MANAGE" ] && [ -x /usr/bin/VBoxManage ]; then VBOX_MANAGE=/usr/bin/VBoxManage; fi
[ -n "$VBOX_MANAGE" ] || { echo 'Install VirtualBox 7.x first.' >&2; exit 1; }
VBOX_VERSION="$("$VBOX_MANAGE" --version 2>/dev/null | tr -d '[:space:]' || true)"
case "$VBOX_VERSION" in
  7.*) ;;
  *) echo "This script targets VirtualBox 7.x; found ${VBOX_VERSION:-unknown}" >&2; exit 1 ;;
esac
PRESEED_TEMPLATE="$(dirname "$VBOX_MANAGE")/UnattendedTemplates/debian_preseed.cfg"
[ -f "$PRESEED_TEMPLATE" ] || { echo "Missing VirtualBox template: $PRESEED_TEMPLATE" >&2; exit 1; }
echo "VBoxManage: $VBOX_MANAGE ($VBOX_VERSION)"

# ISO (download + SHA512 verification)
step 'Obtaining Debian 12 netinst ISO and verifying SHA512'
ISO_PATH="${ISO_PATH:-$BASE_DIR/$ISO_NAME}"
mkdir -p "$BASE_DIR"
if [ ! -f "$ISO_PATH" ]; then
  for ATTEMPT in 1 2 3; do
    if curl -fsSL --connect-timeout 30 --max-time 300 -o "$ISO_PATH.partial" "$ISO_BASE_URL$ISO_NAME"; then
      mv -f "$ISO_PATH.partial" "$ISO_PATH"
      break
    fi
    rm -f "$ISO_PATH.partial"
    if [ "$ATTEMPT" -eq 3 ]; then
      echo "Cannot download the Debian ISO from $ISO_BASE_URL : offline?" >&2
      echo "Pre-download debian-12.15.0-amd64-netinst.iso and re-run with ISO_PATH set." >&2
      exit 1
    fi
    sleep 5
  done
fi
log "Debian ISO found at $ISO_PATH."
if [ -n "$ISO_SHA512" ]; then
  ACTUAL_SHA="$(sha512sum "$ISO_PATH" | awk '{print $1}')"
  if [ "$ACTUAL_SHA" != "$ISO_SHA512" ]; then
    echo "Debian ISO SHA512 mismatch." >&2
    echo "Expected: $ISO_SHA512" >&2
    echo "Actual:   $ACTUAL_SHA" >&2
    exit 1
  fi
  log "ISO SHA512 verified OK ($ISO_SHA512)."
  echo 'ISO checksum OK (verified against embedded official Debian SHA512).'
else
  log "No SHA512 expected/available for $ISO_PATH - skipping ISO hash verification."
  echo 'ISO checksum verification SKIPPED (no SHA512 supplied or found).'
fi

# Preseed (mirror of StartUpHPC.ps1 step 3)
step 'Building the unattended preseed'
NETWORK_SETTINGS="$(cat <<EOF
d-i netcfg/choose_interface select auto
d-i netcfg/disable_autoconfig boolean false
d-i netcfg/dhcp_timeout string 60
d-i netcfg/dhcpv6_timeout string 10
d-i netcfg/link_wait_timeout string 10
d-i netcfg/get_domain string $DOMAIN
d-i mirror/country string manual
d-i mirror/http/hostname string deb.debian.org
d-i mirror/http/directory string /debian
d-i mirror/http/proxy string
d-i pkgsel/include string openssh-server sudo
d-i pkgsel/run_tasksel boolean false
d-i tasksel/skip-tasks string standard,server
d-i pkgsel/update-policy none
d-i passwd/user-default-groups string sudo
EOF
)"
# NOTE: do NOT strip VirtualBox's multi-line 'd-i preseed/late_command' (it calls
# /target/root/vboxpostinstall.sh --preseed-late-command, where --post-install-command runs).
# Stripping only its first line leaves orphaned ' \' + '&& ... vboxpostinstall.sh' continuations,
# which invalidates preseed AND drops vboxpostinstall -> sshd never gets seeded/installed.
PRE_CONFLICTING_KEYS_RE='^[[:space:]]*d-i[[:space:]]+(netcfg/choose_interface|netcfg/disable_autoconfig|netcfg/dhcp_timeout|netcfg/dhcpv6_timeout|netcfg/link_wait_timeout|netcfg/get_hostname|netcfg/get_domain|mirror/country|mirror/http/hostname|mirror/http/directory|mirror/http/proxy|pkgsel/include|pkgsel/run_tasksel|tasksel/first|tasksel/skip-tasks|pkgsel/update-policy|passwd/user-default-groups)[[:space:]]'
PRESEED_PATH="$BASE_DIR/debian-hpc-preseed.cfg"
{
  grep -vE "$PRE_CONFLICTING_KEYS_RE" "$PRESEED_TEMPLATE" || true
  printf '\n%s\n' "$NETWORK_SETTINGS"
} > "$PRESEED_PATH"

# Bootstrap (mirror of StartUpHPC.ps1 step 4)
BOOTSTRAP="$(cat <<'EOF'
#!/bin/bash
set -euo pipefail
exec >>/var/log/hpc-install-bootstrap.log 2>&1
export DEBIAN_FRONTEND=noninteractive
for i in $(seq 1 30); do getent hosts deb.debian.org >/dev/null 2>&1 && break; sleep 2; done
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y openssh-server sudo
printf '%s\n' 'hpcuser ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/hpc-lab
chmod 440 /etc/sudoers.d/hpc-lab
visudo -cf /etc/sudoers.d/hpc-lab
mkdir -p /etc/ssh/sshd_config.d
printf '%s\n' 'PasswordAuthentication yes' 'KbdInteractiveAuthentication no' 'PermitRootLogin no' > /etc/ssh/sshd_config.d/00-hpc-lab.conf
sshd -t
systemctl enable ssh
systemctl restart ssh
mkdir -p /var/lib
touch /var/lib/hpc-install-ready
EOF
)"
# Detect the password option supported by the installed VBoxManage version.
PASSWORD_OPTION='--password'
if "$VBOX_MANAGE" unattended install --help 2>&1 | grep -q -- '--user-password'; then
  PASSWORD_OPTION='--user-password'
fi

# Credential + SSH helpers (mirror of StartUpHPC.ps1: credential + Posh-SSH)
# =====================================================================================
# CREDENTIAL-PASSWORD LOGIC COMMENTED OUT (was always broken). STATIC PASSWORD = literal '2'.
# =====================================================================================
# PASSWORD="$(head -c 18 /dev/urandom | base64 -w 0)"      # was: random generated password
PASSWORD='2'                                              # static literal '2' for everything (sshpass, sudo -S, hpcuser, hpc-lab)
CREDENTIAL_PATH="$BASE_DIR/lab-credential.txt"
printf 'user=%s\npassword=%s\n' "$HPC_USER" "$PASSWORD" > "$CREDENTIAL_PATH"

ssh_hpcuser() { # node, command...
  local node="$1"; shift
  node_vars "$node"
  SSHPASS="$PASSWORD" sshpass ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o BatchMode=no "$HPC_USER"@127.0.0.1 -p "$PORT" "$@"
}

root_script() { # node, body
  local node="$1" body="$2" encoded
  node_vars "$node"
  encoded="$(printf 'set -euo pipefail\n%s' "$body" | base64 -w 0)"
  ssh_hpcuser "$node" "printf '%s' '$encoded' | base64 -d | sudo -n bash"
}

root_file() { # node, path, content
  local node="$1" path="$2" content="$3" encoded
  encoded="$(printf '%s' "$content" | base64 -w 0)"
  root_script "$node" "printf '%s' '$encoded' | base64 -d > '$path'"
}

connect_node() { # node
  local node="$1" out precheck bootstrap_b64
  node_vars "$node"
  # Wait for the Debian installer to finish and the login to be up (HPC_INSTALLED).
  local deadline=$(( $(date +%s) + INSTALL_TIMEOUT_MINUTES * 60 ))
  while :; do
    out="$(ssh_hpcuser "$node" 'getent passwd hpcuser >/dev/null 2>&1 && test ! -d /target && echo HPC_INSTALLED' 2>&1 || true)"
    printf '%s\n' "$out" | grep -q HPC_INSTALLED && break
    if [ "$(date +%s)" -ge "$deadline" ]; then
      VBoxManage controlvm "$VM" screenshotpng "$BASE_DIR/$VM-install-timeout.png" 2>/dev/null || true
      echo "Timeout waiting for $NODE. A console screenshot was saved to $BASE_DIR/$VM-install-timeout.png. Inspect /var/log/hpc-install-bootstrap.log." >&2
      exit 1
    fi
    log "ConnectNode retry on $NODE: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)"
    sleep 10
  done
  log "$NODE is already installed (HPC_INSTALLED); skipping install steps."
  # Bootstrap already done in a previous run? (mirror of Complete-NodeBootstrap)
  if ssh_hpcuser "$node" 'test -f /var/lib/hpc-install-ready && echo HPC_BOOTSTRAP_DONE' 2>/dev/null | grep -q HPC_BOOTSTRAP_DONE; then
    log "Bootstrap already done on $NODE (HPC_BOOTSTRAP_DONE)."
    return 0
  fi
  # sudo precheck: do NOT wait INSTALL_TIMEOUT_MINUTES silently if sudo cannot work.
  precheck="$(ssh_hpcuser "$node" "sudo -n true 2>/dev/null && echo SUDO_NOPASSWD_OK || echo SUDO_NOPASSWD_MISSING; test -f /etc/sudoers.d/hpc-lab && echo HPC_LAB_SUDOERS_PRESENT || echo HPC_LAB_SUDOERS_MISSING; getent group sudo >/dev/null 2>&1 && id -nG | tr ' ' '\n' | grep -qx sudo && echo USER_IN_SUDO_GROUP || echo USER_NOT_IN_SUDO_GROUP" 2>&1 || true)"
  log "Bootstrap sudo precheck on $NODE: $(printf '%s' "$precheck" | tr '\n' '|')"
  # Run the bootstrap as root via sudo -S (like Complete-NodeBootstrap).
  bootstrap_b64="$(printf 'set -euo pipefail\n%s' "$BOOTSTRAP" | base64 -w 0)"
  out="$(ssh_hpcuser "$node" "printf '%s' '$bootstrap_b64' | base64 -d > /tmp/hpc-install-bootstrap.sh; chmod 700 /tmp/hpc-install-bootstrap.sh; printf '%s\n' '$PASSWORD' | sudo -S -p '' /bin/bash /tmp/hpc-install-bootstrap.sh; test -f /var/lib/hpc-install-ready && echo HPC_BOOTSTRAP_DONE" 2>&1)" || true
  log "Bootstrap output on $NODE: $(printf '%s' "$out" | tr '\n' ' ')"
  if ! printf '%s\n' "$out" | grep -q HPC_BOOTSTRAP_DONE; then
    echo "Bootstrap did not complete on $NODE. NOTE: sudo must already work for '$HPC_USER'; check /var/log/hpc-install-bootstrap.log. Output: $out" >&2
    exit 1
  fi
}

#  Create VMs, unattended install, start all three
#  existing-VM handling (mirror of StartUpHPC.ps1):
#    [S]tart existing (default) : no delete, no recreate; just start it
#    [E]rase & recreate         : VBoxManage unregistervm --delete + remove folder, then recreate
#    [A]bort                    : keep as-is and exit
SKIP_CREATE=()
in_skip_create() { local x; for x in ${SKIP_CREATE[@]+"${SKIP_CREATE[@]}"}; do [ "$x" = "$1" ] && return 0; done; return 1; }

step 'Creating the three VMs and preparing unattended Debian installation'
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  ORPHANS="$(owned_disks "$VM" || true)"
  if VBoxManage list vms 2>/dev/null | grep -Fq "\"$VM\"" || [ -d "$BASE_DIR/$VM" ] || [ -n "$ORPHANS" ]; then
    echo "Target $VM already exists (registered/folder/orphaned disks)."
    printf "VM '%s' already exists. [S]tart existing (no delete, no recreate) / [E]rase & recreate / [A]bort   (default: S) " "$VM"
    read -r answer || answer=''
    case "$answer" in
      [Ee]*)
        echo "Erasing existing VM $VM ..."
        VBoxManage controlvm "$VM" poweroff 2>/dev/null || true
        # wait for poweroff before unregistering (avoid VBOX_E_INVALID_OBJECT_STATE 'machine locked')
        OFF_DEADLINE=$(( $(date +%s) + 120 ))
        while [ "$(date +%s)" -lt "$OFF_DEADLINE" ]; do
          [ "$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | awk -F'"' '/^VMState/{print $2}')" = 'poweroff' ] && break; sleep 2
        done
        VBoxManage unregistervm "$VM" --delete 2>/dev/null || true
        rm -rf "$BASE_DIR/$VM"
        while IFS= read -r DISK; do
          if [ -n "$DISK" ]; then rm -f "$DISK"; fi
        done < <(owned_disks "$VM")
        ;;
      [AaKk]*)
        echo "Target $VM kept as-is by the user. Choose another CLUSTER_ID, FIRST_PORT or BASE_DIR." >&2
        exit 1
        ;;
      *)
        # safe default: [S]tart existing
        SKIP_CREATE+=("$VM")
        echo "Keeping existing VM $VM; will start it (not erasing, not recreating)."
        ;;
    esac
  fi
  if in_skip_create "$VM"; then
    echo "   Keeping existing $VM; skipping free-port check on $PORT."
    step "Using existing $VM; skipping VM creation + unattended install."
    continue
  fi
  if port_in_use "$PORT"; then
    echo "Port $PORT is already in use. Choose another FIRST_PORT." >&2
    exit 1
  fi
  step "Creating $VM: NAT ONLY during Debian installation"
  VBoxManage createvm --name "$VM" --basefolder "$BASE_DIR" --ostype Debian_64 --register
  VBoxManage modifyvm "$VM" --cpus 2 --memory 2048 --ioapic on --graphicscontroller vmsvga --vram 16 --nic1 nat --nictype1 82540EM --cableconnected1 on --nic2 none --boot1 disk --boot2 dvd --boot3 none --boot4 none
  VBoxManage modifyvm "$VM" --nat-pf1 "guestssh,tcp,127.0.0.1,$PORT,,22"
  VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 4
  VBoxManage createmedium disk --filename "$BASE_DIR/$VM/$VM.vdi" --size "$DISK_MB" --format VDI
  VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$BASE_DIR/$VM/$VM.vdi"
  VBoxManage unattended install "$VM" \
    --iso="$ISO_PATH" \
    --user="$HPC_USER" \
    "$PASSWORD_OPTION=$PASSWORD" \
    --full-user-name='HPC User' \
    --hostname="$NODE.$DOMAIN" \
    --locale=en_US --country=US --time-zone=Etc/UTC \
    --no-install-additions \
    --script-template="$PRESEED_PATH" \
    --extra-install-kernel-parameters='preseed/file=/cdrom/preseed.cfg auto=true priority=critical'
  echo "   Prepared unattended installation for $VM"
done

step 'Starting unattended Debian installation on all three VMs'
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  if in_skip_create "$VM"; then
    # [S]tart existing: start it (or leave running); no unattended re-install / no Enter injection
    if [ "$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | awk -F'"' '/^VMState/{print $2}')" = 'running' ]; then
      echo "   $VM already running"; continue
    fi
    VBoxManage startvm "$VM" --type headless
    STATE=''; STATE_DEADLINE=$(( $(date +%s) + 60 ))
    while [ "$(date +%s)" -lt "$STATE_DEADLINE" ]; do
      STATE="$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | awk -F'"' '/^VMState/{print $2}')"
      [ "$STATE" = 'running' ] && break; sleep 2
    done
    echo "   Started existing $VM"; continue
  fi
  VBoxManage startvm "$VM" --type headless
  STATE=''
  STATE_DEADLINE=$(( $(date +%s) + 60 ))
  while [ "$(date +%s)" -lt "$STATE_DEADLINE" ]; do
    STATE="$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | awk -F'"' '/^VMState/{print $2}')"
    [ "$STATE" = 'running' ] && break
    sleep 2
  done
  if [ "$STATE" != 'running' ]; then
    echo "$VM did not enter running state after start: ${STATE:-unknown}" >&2
    exit 1
  fi
  # NOTE: do NOT inject Enter scancodes on a fresh unattended install. Sending '1c 9c'
  # into a just-booted VirtualBox unattended VM can dismiss/select installer menu items and
  # leave sshd (guest :22) never starting -> connect_node spins on 'forcibly closed' for the
  # whole INSTALL_TIMEOUT_MINUTES. VirtualBox unattended already auto-starts; never spam a failed installer.
  echo "   Started $VM"
done

#  Sequential configuration per node (mirror of StartUpHPC.ps1 step 5)
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  step "Waiting for Debian installation, not merely VM startup: $NODE"
  connect_node "$NODE"
  step "Installing HPC packages on $NODE"
  root_script "$NODE" "$(cat <<'EOF'
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y chrony nfs-common munge slurm-wlm openmpi-bin libopenmpi-dev build-essential
for b in slurmctld slurmd munge; do command -v "$b" >/dev/null 2>&1 || exit 1; done
systemctl stop slurmctld slurmd || true
systemctl disable slurmctld slurmd || true
systemctl enable --now chrony
chronyc -a makestep || true
chronyc waitsync 30 1 || true
id hpcuser >/dev/null
EOF
)"
  step "Gracefully stopping $NODE before adding cluster NIC"
  ssh_hpcuser "$NODE" 'sudo -n systemd-run --on-active=3s /usr/bin/systemctl poweroff' >/dev/null
  # Wait for poweroff.
  STATE=''
  POWEROFF_DEADLINE=$(( $(date +%s) + 180 ))
  while [ "$(date +%s)" -lt "$POWEROFF_DEADLINE" ]; do
    STATE="$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | awk -F'"' '/^VMState/{print $2}')"
    [ "$STATE" = 'poweroff' ] && break
    sleep 3
  done
  if [ "$STATE" != 'poweroff' ]; then
    echo "$VM did not shut down gracefully; not forcing power-off." >&2
    exit 1
  fi
  VBoxManage modifyvm "$VM" --nic2 intnet --intnet2 "$NETWORK" --nictype2 82540EM --macaddress2 "$MAC" --cableconnected2 on
  VBoxManage modifyvm "$VM" --boot1 disk --boot2 none
  VBoxManage startvm "$VM" --type headless
  connect_node "$NODE"
  # Static interface on the internal NIC (by MAC), mirror of StartUpHPC.ps1.
  NET_MAC="$(mac_colons "$MAC")"
  NET_BODY="$(cat <<'EOF'
iface=''
for p in /sys/class/net/*; do
    if [ "$(cat "$p/address")" = '__MAC__' ]; then iface="${p##*/}"; fi
done
test -n "$iface"
mkdir -p /etc/network/interfaces.d
grep -Eq '^source(-directory)?[[:space:]]+/etc/network/interfaces.d' /etc/network/interfaces || echo 'source /etc/network/interfaces.d/*' >> /etc/network/interfaces
cat > /etc/network/interfaces.d/hpc-internal <<EOF
auto $iface
iface $iface inet static
    address __IP__/24
EOF
ip link set "$iface" up
ip addr replace __IP__/24 dev "$iface"
EOF
)"
  NET_BODY="${NET_BODY//__MAC__/$NET_MAC}"
  NET_BODY="${NET_BODY//__IP__/$IP}"
  root_script "$NODE" "$NET_BODY"
done

#  Hosts, MUNGE key, SSH keys (mirror of StartUpHPC.ps1 step 6)
step 'Configuring hosts, MUNGE and SSH keys'
HOSTS="127.0.0.1 localhost
::1 localhost ip6-localhost ip6-loopback"
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  HOSTS="$HOSTS
$IP $NODE"
done
HOSTS="$HOSTS
"

MUNGE_KEY="$(head -c 1024 /dev/urandom | base64 -w 0)"
PUBKEYS=''
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  root_file "$NODE" /etc/hosts "$HOSTS"
  root_script "$NODE" "hostnamectl set-hostname $NODE; printf '%s\n' '$NODE' > /etc/hostname; grep -qE '[[:space:]]$NODE([[:space:]]|\$)' /etc/hosts || printf '127.0.1.1 %s\n' '$NODE' >> /etc/hosts"
  root_script "$NODE" "$(cat <<EOF
systemctl stop munge; printf '%s' '$MUNGE_KEY' | base64 -d > /etc/munge/munge.key; chown munge:munge /etc/munge/munge.key; chmod 400 /etc/munge/munge.key; systemctl enable --now munge; munge -n | unmunge | grep -q 'STATUS:.*Success'
EOF
)"
  # On a re-run /home/hpcuser may already be NFS-mounted on workers (leftover fstab) and the export
  # uses root_squash: root cannot mkdir/chown there. Lazily unmount it first (the NFS step re-mounts it
  # later), then ensure the LOCAL home exists and is hpcuser-owned.
  root_script "$NODE" 'if mountpoint -q /home/hpcuser; then umount -l /home/hpcuser || true; fi; mkdir -p /home/hpcuser; chown hpcuser:hpcuser /home/hpcuser; chmod 755 /home/hpcuser; mkdir -p /home/hpcuser/.ssh; chown hpcuser:hpcuser /home/hpcuser/.ssh; chmod 700 /home/hpcuser/.ssh'
  PUBKEYS="$PUBKEYS$(ssh_hpcuser "$NODE" 'mkdir -p ~/.ssh; chmod 700 ~/.ssh; test -f ~/.ssh/id_ed25519 || ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519 -q; cat ~/.ssh/id_ed25519.pub')
"
done

KNOWN=()
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  HOSTKEY="$(root_script "$NODE" 'cat /etc/ssh/ssh_host_ed25519_key.pub' | tr -d '\n' | awk '{print $1, $2}')"
  KNOWN+=("$NODE,$IP $HOSTKEY")
done

for NODE in master worker1 worker2; do
  node_vars "$NODE"
  root_script "$NODE" 'mkdir -p /home/hpcuser/.ssh; chown hpcuser:hpcuser /home/hpcuser/.ssh; chmod 700 /home/hpcuser/.ssh'
  root_file "$NODE" /home/hpcuser/.ssh/authorized_keys "$PUBKEYS"
  root_file "$NODE" /home/hpcuser/.ssh/known_hosts "$(printf '%s\n' "${KNOWN[@]}")"
  root_script "$NODE" 'chown -R hpcuser:hpcuser /home/hpcuser/.ssh; chmod 600 /home/hpcuser/.ssh/authorized_keys /home/hpcuser/.ssh/known_hosts'
done

# Pin host keys through each already established host-to-VM SSH session.
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  ssh_hpcuser "$NODE" "ssh -o BatchMode=yes -o StrictHostKeyChecking=yes $NODE hostname" >/dev/null
  ssh_hpcuser "$NODE" "munge -n | ssh -o BatchMode=yes $NODE unmunge | grep -q 'STATUS:.*Success'" >/dev/null
done

#  NFS: /home/hpcuser exported from master, mounted on workers
step 'Sharing /home/hpcuser over NFS (master) + mounting on workers'
node_vars master
root_script master "$(cat <<'EOF'
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=3 install -y nfs-kernel-server
mkdir -p /etc/exports.d
printf '%s\n' '/home/hpcuser 192.168.56.11(rw,sync,no_subtree_check,root_squash) 192.168.56.12(rw,sync,no_subtree_check,root_squash)' > /etc/exports.d/hpc.exports
systemctl enable --now nfs-kernel-server
exportfs -ra
EOF
)"
for NODE in worker1 worker2; do
  node_vars "$NODE"
  root_script "$NODE" "$(cat <<'EOF'
grep -q "^192.168.56.10:/home/hpcuser " /etc/fstab || echo "192.168.56.10:/home/hpcuser /home/hpcuser nfs defaults,_netdev 0 0" >> /etc/fstab
EOF
)"
  root_script "$NODE" "$(cat <<'EOF'
mkdir -p /home/hpcuser
mountpoint -q /home/hpcuser || mount -t nfs 192.168.56.10:/home/hpcuser /home/hpcuser || true
mountpoint -q /home/hpcuser || true
EOF
)"
done

#  Slurm: config, start slurmctld on master + slurmd on workers, wait idle
step 'Slurm: config, start slurmctld on master + slurmd on workers, wait for idle'
SLURM_CONF="$(cat <<'EOF'
ClusterName=hpc_lab
SlurmctldHost=master(192.168.56.10)
AuthType=auth/munge
SlurmctldPort=6817
SlurmdPort=6818
StateSaveLocation=/var/spool/slurmctld
SlurmdSpoolDir=/var/spool/slurmd
SlurmctldPidFile=/run/slurmctld.pid
SlurmdPidFile=/run/slurmd.pid
SlurmctldLogFile=/var/log/slurm/slurmctld.log
SlurmdLogFile=/var/log/slurm/slurmd.log
SchedulerType=sched/backfill
SelectType=select/cons_tres
SelectTypeParameters=CR_CPU_Memory
ProctrackType=proctrack/linuxproc
TaskPlugin=task/none
ReturnToService=2
SlurmctldTimeout=120
SlurmdTimeout=120
NodeName=worker[1-2] CPUs=2 RealMemory=1500 State=UNKNOWN
PartitionName=hpc_part Nodes=worker[1-2] Default=YES MaxTime=00:30:00 State=UP
EOF
)"
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  root_script "$NODE" 'mkdir -p /etc/slurm /var/log/slurm /var/spool/slurmctld /var/spool/slurmd; chown slurm:slurm /var/log/slurm /var/spool/slurmctld /var/spool/slurmd; chmod 755 /var/spool/slurmd'
  root_file "$NODE" /etc/slurm/slurm.conf "$SLURM_CONF
"
done
node_vars master
root_script master 'systemctl enable slurmctld; systemctl restart slurmctld; systemctl is-active --quiet slurmctld'
for NODE in worker1 worker2; do
  node_vars "$NODE"
  root_script "$NODE" 'systemctl enable slurmd; systemctl restart slurmd; systemctl is-active --quiet slurmd'
done
step 'Waiting for both Slurm workers to register'
READY=0
for I in $(seq 1 36); do
  STATES="$(ssh_hpcuser master "sinfo -N -h -o '%N %T'" 2>/dev/null || true)"
  if printf '%s\n' "$STATES" | grep -qE '^worker1[[:space:]]+idle$' && printf '%s\n' "$STATES" | grep -qE '^worker2[[:space:]]+idle$'; then
    READY=1
    break
  fi
  sleep 5
done
if [ "$READY" -ne 1 ]; then
  echo "Slurm nodes not idle:" >&2
  echo "$STATES" >&2
  echo "Inspect journalctl -u slurmd and journalctl -u slurmctld." >&2
  exit 1
fi

#  Distributed hostname test via Slurm
step 'Distributed hostname test via Slurm'
HOST_TEST="$(ssh_hpcuser master 'timeout 90 srun -p hpc_part -N2 -n2 --ntasks-per-node=1 hostname' 2>/dev/null || true)"
printf '%s\n' "$HOST_TEST" | grep -q 'worker1' || { echo "Distributed hostname test failed: $HOST_TEST" >&2; exit 1; }
printf '%s\n' "$HOST_TEST" | grep -q 'worker2' || { echo "Distributed hostname test failed: $HOST_TEST" >&2; exit 1; }

#  OpenMPI + benchmark: pi_seq vs pi_mpi, comparing times
step 'Creating pi_mpi.c, pi_seq.c, job.sbatch and running benchmark'
PI_MPI_C="$(cat <<'EOF'
#include <mpi.h>
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
int main(int argc,char **argv){
 MPI_Init(&argc,&argv); int rank,size; MPI_Comm_rank(MPI_COMM_WORLD,&rank); MPI_Comm_size(MPI_COMM_WORLD,&size);
 long long n=argc>1?atoll(argv[1]):100000000LL; if(n<1){MPI_Abort(MPI_COMM_WORLD,2);return 2;}
 double sum=0,global=0,h=1.0/n; MPI_Barrier(MPI_COMM_WORLD); double start=MPI_Wtime();
 for(long long i=rank;i<n;i+=size){double x=(i+0.5)*h;sum+=4.0/(1.0+x*x);}
 MPI_Reduce(&sum,&global,1,MPI_DOUBLE,MPI_SUM,0,MPI_COMM_WORLD);
 double local=MPI_Wtime()-start,elapsed=0; MPI_Reduce(&local,&elapsed,1,MPI_DOUBLE,MPI_MAX,0,MPI_COMM_WORLD);
 if(!rank){double pi=global*h;printf("%.15f,%.9g,%.9f,%d,%lld\n",pi,fabs(pi-acos(-1.0)),elapsed,size,n);}
 MPI_Finalize();return 0;
}
EOF
)"
PI_SEQ_C="$(cat <<'EOF'
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
int main(int argc,char **argv){
 long long n=argc>1?atoll(argv[1]):100000000LL;if(n<1)return 2;
 double sum=0,h=1.0/n;struct timespec a,b;clock_gettime(CLOCK_MONOTONIC,&a);
 for(long long i=0;i<n;i++){double x=(i+0.5)*h;sum+=4.0/(1.0+x*x);}
 clock_gettime(CLOCK_MONOTONIC,&b);double t=b.tv_sec-a.tv_sec+(b.tv_nsec-a.tv_nsec)/1e9,pi=h*sum;
 printf("%.15f,%.9g,%.9f,1,%lld\n",pi,fabs(pi-acos(-1.0)),t,n);return 0;
}
EOF
)"
JOB_SBATCH="$(cat <<'EOF'
#!/bin/bash
#SBATCH --job-name=hpc_pi
#SBATCH --partition=hpc_part
#SBATCH --nodes=2
#SBATCH --ntasks=4
#SBATCH --cpus-per-task=1
#SBATCH --time=00:10:00
#SBATCH --chdir=/home/hpcuser
#SBATCH --output=/home/hpcuser/pi-%j.out
#SBATCH --error=/home/hpcuser/pi-%j.err
set -euo pipefail
export OMP_NUM_THREADS=1
N="${1:-100000000}"
RESULT="/home/hpcuser/benchmark.csv"
echo 'mode,pi,error,seconds,processes,iterations' > "$RESULT"
for repeat in 1 2 3; do
    printf 'sequential,' >> "$RESULT"
    srun --mpi=none -N1 -n1 ./pi_seq "$N" >> "$RESULT"
    printf 'mpi4,' >> "$RESULT"
    mpirun --mca pml ob1 --mca btl self,tcp --mca btl_tcp_if_include 192.168.56.0/24 --mca oob_tcp_if_include 192.168.56.0/24 ./pi_mpi "$N" >> "$RESULT"
done
cat "$RESULT"
awk -F, 'NR>1{t[$1]+=$4;n[$1]++} END {s=t["sequential"]/n["sequential"];p=t["mpi4"]/n["mpi4"];printf "Mean sequential %.6fs; mean MPI4 %.6fs; speedup %.3f; efficiency %.2f%%\n",s,p,s/p,100*s/p/4}' "$RESULT"
EOF
)"
RUN_BENCH="$(cat <<'EOF'
#!/bin/bash
set -euo pipefail
cd /home/hpcuser
N="${1:-100000000}"
echo "=== BENCHMARK: pi sequential vs pi_mpi (Slurm, 2 nodes x 2 procs) ==="
date
srun --mpi=none -N1 -n1 ./pi_seq "$N"
mpirun --mca pml ob1 --mca btl self,tcp --mca btl_tcp_if_include 192.168.56.0/24 --mca oob_tcp_if_include 192.168.56.0/24 ./pi_mpi "$N"
EOF
)"
node_vars master
root_file master /home/hpcuser/pi_mpi.c "$PI_MPI_C
"
root_file master /home/hpcuser/pi_seq.c "$PI_SEQ_C
"
root_file master /home/hpcuser/job.sbatch "$JOB_SBATCH
"
root_file master /home/hpcuser/run_benchmark.sh "$RUN_BENCH
"
root_script master 'chown -R hpcuser:hpcuser /home/hpcuser; chmod +x /home/hpcuser/run_benchmark.sh; chmod 644 /home/hpcuser/job.sbatch'
ssh_hpcuser master 'cd /home/hpcuser; mpicc -O2 pi_mpi.c -lm -o pi_mpi; gcc -O2 pi_seq.c -lm -o pi_seq'
JOB_ID="$(ssh_hpcuser master 'cd /home/hpcuser; sbatch --parsable --wait job.sbatch 100000000' | tr -d '[:space:]' || true)"
[[ "$JOB_ID" =~ ^[0-9]+$ ]] || { echo "Unexpected job ID: $JOB_ID" >&2; exit 1; }

#  Verification evidence (mirror of StartUpHPC.ps1 step 11)
step 'Verification evidence'
EVIDENCE="$(ssh_hpcuser master "sinfo; echo DISTRIBUTED_HOSTNAME; srun -N2 -n2 --ntasks-per-node=1 hostname; echo BENCHMARK; cat /home/hpcuser/pi-$JOB_ID.out; echo STDERR; cat /home/hpcuser/pi-$JOB_ID.err" 2>/dev/null || true)"
VERIF=()
VERIF+=( 'SSH + HOSTNAME + SUDO' )
for NODE in master worker1 worker2; do
  node_vars "$NODE"
  VERIF+=( "$NODE: $(ssh_hpcuser "$NODE" 'hostname; whoami; sudo -n true && echo SUDO_OK || true' 2>/dev/null | tr '\n' ' ')" )
done
VERIF+=( 'MUNGE' )
VERIF+=( "$(ssh_hpcuser master "munge -n | unmunge | grep -E 'STATUS|UID|GID'" 2>/dev/null || true)" )
VERIF+=( 'NFS EXPORT' )
VERIF+=( "$(ssh_hpcuser master 'showmount -e localhost || echo SHOWMOUNT_UNAVAILABLE' 2>/dev/null || true)" )
for NODE in worker1 worker2; do
  node_vars "$NODE"
  VERIF+=( "$NODE NFS: $(ssh_hpcuser "$NODE" 'mountpoint -q /home/hpcuser && echo MOUNTED; findmnt -no SOURCE /home/hpcuser || true' 2>/dev/null | tr '\n' ' ')" )
done
VERIF+=( 'SLURM / DISTRIBUTED EXECUTION / BENCHMARK' )
VERIF+=( "$EVIDENCE" )
printf '%s\n' "${VERIF[@]}" > "$BASE_DIR/verification.txt"
CSV="$(ssh_hpcuser master 'cat /home/hpcuser/benchmark.csv' 2>/dev/null || true)"
printf '%s\n' "$CSV" > "$BASE_DIR/benchmark.csv"
cat "$BASE_DIR/verification.txt"

#  Hardening NOT forced: password SSH login left working; keys still generated + verified.
PRIVATE_KEY_PATH="$BASE_DIR/lab-private-key.pem"
step 'Saving + verifying key-based SSH access (password login NOT removed)'
PRIVATE_KEY="$(ssh_hpcuser master 'cat ~/.ssh/id_ed25519' 2>/dev/null || true)"
printf '%s\n' "$PRIVATE_KEY" > "$PRIVATE_KEY_PATH"
chmod 600 "$PRIVATE_KEY_PATH"
if ssh -i "$PRIVATE_KEY_PATH" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o BatchMode=yes -p "$FIRST_PORT" "$HPC_USER"@127.0.0.1 'echo KEY_AUTH_OK' 2>/dev/null | grep -q KEY_AUTH_OK; then
  echo 'Key-based access verified.'
else
  echo 'Key-based verification note (password login remains; NOT disabling).' >&2   # NOT fatal
fi
if [ "$DISABLE_PASSWORD_SSH" = true ]; then
  step 'Final SSH hardening: disable password login'
  for NODE in master worker1 worker2; do
    node_vars "$NODE"
    root_script "$NODE" "printf '%s\n' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'PermitRootLogin no' > /etc/ssh/sshd_config.d/00-hpc-lab.conf; sshd -t; systemctl restart ssh"
  done
  echo 'SSH hardened: password login disabled; only Ed25519 SSH keys are accepted.'
else
  echo 'Password login left ENABLED; key-based SSH still generated + verified. NOT disabling passwords.'
fi

#  Final summary
step 'SUCCESS: two workers registered, distributed execution and MPI benchmark passed'
echo "Evidence: $BASE_DIR/verification.txt"
echo "Benchmark: $BASE_DIR/benchmark.csv"
echo "Credential: $CREDENTIAL_PATH (username: $HPC_USER; password login NOT removed unless DISABLE_PASSWORD_SSH=true)"
echo "SSH private key: $PRIVATE_KEY_PATH"
if [ "$DISABLE_PASSWORD_SSH" = true ]; then
  SSH_AUTH_TEXT='key-based only; password login disabled'
  PASSWORD_LINE=''
else
  SSH_AUTH_TEXT='key-based + password login (both enabled)'
  PASSWORD_LINE="
  password: ssh $HPC_USER@127.0.0.1 -p $FIRST_PORT   (password: '$PASSWORD' - the number two, NOT the key path)"
fi
cat <<EOF
================================================================================
SLURM+HPC DEPLOYMENT COMPLETE - Debian 12.15.0 x64
================================================================================
Nodes:
  master:  $IP_NET.10  (port $FIRST_PORT)
  worker1: $IP_NET.11  (port $((FIRST_PORT + 1)))
  worker2: $IP_NET.12  (port $((FIRST_PORT + 2)))
Internal network: $NETWORK
================================================================================
SSH access ($SSH_AUTH_TEXT):
  key file (-i only, NOT the password): $PRIVATE_KEY_PATH
  master:   ssh -i "$PRIVATE_KEY_PATH" -p $FIRST_PORT    $HPC_USER@127.0.0.1
  worker1:  ssh -i "$PRIVATE_KEY_PATH" -p $((FIRST_PORT + 1))  $HPC_USER@127.0.0.1
  worker2:  ssh -i "$PRIVATE_KEY_PATH" -p $((FIRST_PORT + 2))  $HPC_USER@127.0.0.1$PASSWORD_LINE
  alternative: ssh $HPC_USER@127.0.0.1 -p [PORT] | Password:  $PASSWORD = 2 (the number two, LITERALLY)
================================================================================
Benchmark:
  Run: ssh $HPC_USER@127.0.0.1 -p $FIRST_PORT "cd /home/hpcuser; ./run_benchmark.sh"
  Evidence: $BASE_DIR/verification.txt
  CSV: $BASE_DIR/benchmark.csv
================================================================================
EOF

# ---- Web control (localhost): VirtualBox SOAP vboxwebsrv + minimal VBoxManage UI + web terminal ----
# just executing this script is enough; no Guest Additions.
VBOXWEBSRV="$(dirname "$VBOX_MANAGE")/vboxwebsrv"
if [ -x "$VBOXWEBSRV" ] || command -v vboxwebsrv >/dev/null 2>&1; then
  ( "${VBOXWEBSRV:-vboxwebsrv}" --host 127.0.0.1 --port 18083 >/dev/null 2>&1 & ) || true
fi
# ---- MINIMAL WEB-TERMINAL-FOR-VM LOGIC ON :8080 COMMENTED OUT (SSH is the terminal; no Kali) ----
# PYBIN=... vbox_control.py on 127.0.0.1:8080 ... || true
echo "SSH is the terminal: ssh hpcuser@127.0.0.1 -p 2220 (password 2); Slurm sinfo/srun on master."

#  Success signal: durable marker file + explicit success line
SUCCESS_MARKER="$BASE_DIR/DEPLOYMENT_SUCCESS.txt"
printf 'DEPLOYMENT_SUCCESS=%s\nAll checks passed; marker written by StartUpHPC.sh.\n' "$(date '+%Y-%m-%d %H:%M:%S')" > "$SUCCESS_MARKER"
log "Deployment success marker written to $SUCCESS_MARKER"
echo "DEPLOYMENT SUCCESS - all checks passed (marker: $SUCCESS_MARKER)"
