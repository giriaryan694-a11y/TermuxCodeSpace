#!/data/data/com.termux/files/usr/bin/bash
set -uo pipefail
unset LD_PRELOAD

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/$(basename -- "${BASH_SOURCE[0]}")"
BASE_DIR="$HOME/.termux-codespace"
CODESPACES_DIR="$BASE_DIR/codespaces"
META_DIR="$BASE_DIR/meta"
STATE_FILE="$BASE_DIR/.setup_done"
BASE_READY_FILE="$BASE_DIR/base/.ready"
PROOT_DISTRO_DIR="$PREFIX/var/lib/proot-distro"
BASE_IMAGE_DIR="$BASE_DIR/base"
BASE_ROOTFS="$BASE_IMAGE_DIR/rootfs"
TEMP_DISTRO_NAME="termux-codespace-base"
TEMP_ROOTFS_V5="$PROOT_DISTRO_DIR/containers/$TEMP_DISTRO_NAME/rootfs"
TEMP_ROOTFS_V4="$PROOT_DISTRO_DIR/installed-rootfs/$TEMP_DISTRO_NAME"
LEGACY_UBUNTU_ROOTFS_V5="$PROOT_DISTRO_DIR/containers/ubuntu/rootfs"
LEGACY_UBUNTU_ROOTFS_V4="$PROOT_DISTRO_DIR/installed-rootfs/ubuntu"
PROOT_BIN="$PREFIX/bin/proot"

detect_distro_rootfs() {
    local name="$1"
    local v5="$PROOT_DISTRO_DIR/containers/$name/rootfs"
    local v4="$PROOT_DISTRO_DIR/installed-rootfs/$name"
    if [[ -d "$v5" ]]; then echo "$v5"
    elif [[ -d "$v4" ]]; then echo "$v4"
    else echo ""; fi
}

TEMP_ROOTFS="$(detect_distro_rootfs "$TEMP_DISTRO_NAME")"
PORT_RANGE_START=2000
PORT_RANGE_END=3000
PROXY_PORT_RANGE_START=8000
PROXY_PORT_RANGE_END=9000
SSH_PORT_RANGE_START=22000
SSH_PORT_RANGE_END=22999
FM_PORT_RANGE_START=10000
FM_PORT_RANGE_END=10999
NETPROXY_SCRIPT="$BASE_DIR/proxy_server.py"
ADMIN_SERVER_SCRIPT="$BASE_DIR/admin_panel.py"
ADMIN_PANEL_PORT_START=8787
ADMIN_PANEL_PORT_END=8807

DEFAULT_QUOTA_MB=0
QUOTA_CHECK_INTERVAL=30
QUOTA_CHECK_INTERVAL_FAST=5
QUOTA_DEBOUNCE_SECONDS=1
QUOTA_IMAGES_DIR="$BASE_DIR/quota_images"
HARD_QUOTA_CAPABILITY_FILE="$BASE_DIR/.hard_quota_supported"
mkdir -p "$QUOTA_IMAGES_DIR"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
mkdir -p "$CODESPACES_DIR" "$META_DIR" "$PREFIX/tmp"

PROOT_BIND_EXCLUDES=(".l2s" "data" "dev" "proc" "sys" "storage" "sdcard" "system" "system_ext" "apex" "vendor" "product" "odm" "linkerconfig")

banner() {
    echo -e "${CYAN}${BOLD}"
    cat << 'EOF'
 _____                   
|_   _|__ _ __ _ __ ___  _   ___  __
  | |/ _ \ '__| '_ ` _ \| | | \ \/ /
  | |  __/ |  | | | | | | |_| |>  < 
  |_|\___|_|  |_| |_| |_|\__,_/_/\_\
 ____          _      ____                       
/ ___|___   __| | ___/ ___| _ __   __ _  ___ ___
| |   / _ \ / _` |/ _ \___ \| '_ \ / _` |/ __/ _ \
| |__| (_) | (_| |  __/___) | |_) | (_| | (_|  __/
 \____\___/ \__,_|\___|____/| .__/ \__,_|\___\___|
                             |_|
EOF
    echo -e "${RESET}"
    echo -e "${YELLOW}    Multiple isolated Ubuntu codespaces for Termux, powered by proot${RESET}"
    echo -e "${BOLD}    Made By Aryan Giri | giriaryan694-a11y${RESET}"
    echo
}

press_any_key() {
    echo
    local _junk
    while IFS= read -r -t 0.01 -n 1 _junk 2>/dev/null; do :; done
    read -n1 -rsp "Press any key to continue..."
    echo
}

read_key() {
    local key rest
    IFS= read -rsn1 key
    if [[ $key == $'\x1b' ]]; then IFS= read -rsn2 -t 0.10 rest; key+="$rest"; fi
    printf '%s' "$key"
}

ARROW_MENU_RESULT=""
arrow_menu() {
    local title="$1"; shift; local options=("$@"); local count=${#options[@]}; local sel=0; local key
    while true; do
        clear; banner; echo -e "${BOLD}${title}${RESET}"; echo
        for i in "${!options[@]}"; do
            if [[ $i -eq $sel ]]; then echo -e "  ${CYAN}> ${options[$i]}${RESET}"
            else echo "    ${options[$i]}"; fi
        done
        if [[ "$title" == "Manage Codespaces" ]]; then
            echo; echo -e "${YELLOW}UP/DOWN move   Enter select   c CLI   h SSH share   f file explorer HTTP/HTTPS   n network log   b domain policy${RESET}"
            echo -e "${YELLOW}r revoke codespace creds   R restrict mode   p proxy   s quota   d delete   t stop   q back${RESET}"
        else
            echo; echo -e "${YELLOW}UP/DOWN move   Enter select   v view admin credential   r revoke admin credential   q exit${RESET}"
        fi
        key=$(read_key)
        case "$key" in
            $'\x1b[A') sel=$(( (sel - 1 + count) % count )) ;;
            $'\x1b[B') sel=$(( (sel + 1) % count )) ;;
            "")        ARROW_MENU_RESULT="select:$sel"; return 0 ;;
            c|C)       ARROW_MENU_RESULT="cli:$sel"; return 0 ;;
            h|H)       [[ "$title" == "Manage Codespaces" ]] && { ARROW_MENU_RESULT="ssh:$sel"; return 0; } ;;
            f|F)       [[ "$title" == "Manage Codespaces" ]] && { ARROW_MENU_RESULT="fmprotocol:$sel"; return 0; } ;;
            n|N)       ARROW_MENU_RESULT="netlog:$sel"; return 0 ;;
            b|B)       ARROW_MENU_RESULT="domains:$sel"; return 0 ;;
            r)         ARROW_MENU_RESULT="revoke:$sel"; return 0 ;;
            v|V)       [[ "$title" != "Manage Codespaces" ]] && { ARROW_MENU_RESULT="reveal:$sel"; return 0; } ;;
            R)         ARROW_MENU_RESULT="restrict:$sel"; return 0 ;;
            p|P)       ARROW_MENU_RESULT="toggleproxy:$sel"; return 0 ;;
            s|S)       ARROW_MENU_RESULT="quota:$sel"; return 0 ;;
            d|D)       ARROW_MENU_RESULT="delete:$sel"; return 0 ;;
            t|T)       ARROW_MENU_RESULT="terminate:$sel"; return 0 ;;
            e|E)       ARROW_MENU_RESULT="export:$sel"; return 0 ;;
            i|I)       ARROW_MENU_RESULT="import:$sel"; return 0 ;;
            q|Q)       ARROW_MENU_RESULT="back:-1"; return 0 ;;
        esac
    done
}

is_port_free() {
    local port="$1" f value
    for f in "$META_DIR"/*.port "$META_DIR"/*.proxyport "$META_DIR"/*.sshport "$META_DIR"/*.fmport "$META_DIR"/*.fmbackendport; do
        [[ -f "$f" ]] || continue
        value=$(cat "$f" 2>/dev/null || true)
        [[ "$value" == "$port" ]] && return 1
    done
    if command -v ss >/dev/null 2>&1; then
        if ss -tlnH 2>/dev/null | grep -Eq "(:|\])${port}([[:space:]]|$)"; then return 1; fi
    elif command -v netstat >/dev/null 2>&1; then
        if netstat -tln 2>/dev/null | grep -Eq "(:|\])${port}([[:space:]]|$)"; then return 1; fi
    else
        # A listener bound to a LAN-specific address may not answer on loopback.
        # Binding wildcard here detects that port regardless of its local address.
        python3 -c 'import socket,sys; s=socket.socket(); s.bind(("0.0.0.0", int(sys.argv[1]))); s.close()' "$port" >/dev/null 2>&1 || return 1
    fi
    return 0
}

find_free_port() {
    local preferred="${1:-}"
    if [[ -n "$preferred" ]]; then
        if is_port_free "$preferred"; then echo "$preferred"; return 0; fi
        echo -e "${YELLOW}Port $preferred is busy, picking the next free one...${RESET}" >&2
    fi
    local port
    for (( port=PORT_RANGE_START; port<=PORT_RANGE_END; port++ )); do
        if is_port_free "$port"; then echo "$port"; return 0; fi
    done
    return 1
}

is_proxy_port_free() {
    local port="$1" owner="${2:-}" f reserved

    # A proxy may not collide with a code-server or SSH port either.
    for f in "$META_DIR"/*.port "$META_DIR"/*.proxyport "$META_DIR"/*.sshport "$META_DIR"/*.fmport "$META_DIR"/*.fmbackendport; do
        [[ -f "$f" ]] || continue
        if [[ -n "$owner" && "$f" == "$META_DIR/$owner.proxyport" ]]; then continue; fi
        reserved=$(cat "$f" 2>/dev/null || true)
        [[ "$reserved" == "$port" ]] && return 1
    done

    if command -v ss >/dev/null 2>&1; then
        if ss -tlnH 2>/dev/null | grep -Eq "(^|[[:space:]])[^[:space:]]*:${port}([[:space:]]|$)"; then return 1; fi
    elif command -v netstat >/dev/null 2>&1; then
        if netstat -tln 2>/dev/null | grep -Eq "(^|[[:space:]])[^[:space:]]*:${port}([[:space:]]|$)"; then return 1; fi
    else
        # A listener bound to a LAN-specific address may not answer on loopback.
        # Binding wildcard here detects that port regardless of its local address.
        python3 -c 'import socket,sys; s=socket.socket(); s.bind(("0.0.0.0", int(sys.argv[1]))); s.close()' "$port" >/dev/null 2>&1 || return 1
    fi
    return 0
}

find_free_proxy_port() {
    local owner="${1:-}" port
    for (( port=PROXY_PORT_RANGE_START; port<=PROXY_PORT_RANGE_END; port++ )); do
        if is_proxy_port_free "$port" "$owner"; then echo "$port"; return 0; fi
    done
    return 1
}

acquire_ssh_port_lock() {
    local lock_dir="$META_DIR/.ssh-port-allocation.lock" lock_pid i
    for (( i=0; i<50; i++ )); do
        if mkdir "$lock_dir" 2>/dev/null; then
            printf '%s\n' "$BASHPID" > "$lock_dir/pid"
            return 0
        fi
        lock_pid=$(cat "$lock_dir/pid" 2>/dev/null || true)
        if [[ ! "$lock_pid" =~ ^[0-9]+$ ]] || ! kill -0 "$lock_pid" 2>/dev/null; then
            rm -rf "$lock_dir" 2>/dev/null || true
            continue
        fi
        sleep 0.1
    done
    echo "Timed out waiting for the SSH port allocator lock" >&2
    return 1
}

release_ssh_port_lock() {
    local lock_dir="$META_DIR/.ssh-port-allocation.lock" lock_pid
    lock_pid=$(cat "$lock_dir/pid" 2>/dev/null || true)
    [[ "$lock_pid" == "$BASHPID" ]] && rm -rf "$lock_dir" 2>/dev/null || true
}

is_ssh_port_free() {
    local port="$1" owner="${2:-}" f value
    [[ "$port" =~ ^[0-9]{1,5}$ ]] || return 1
    (( port >= 1024 && port <= 65535 )) || return 1
    for f in "$META_DIR"/*.port "$META_DIR"/*.proxyport "$META_DIR"/*.sshport "$META_DIR"/*.fmport "$META_DIR"/*.fmbackendport; do
        [[ -f "$f" ]] || continue
        [[ -n "$owner" && "$f" == "$META_DIR/$owner.sshport" ]] && continue
        value=$(cat "$f" 2>/dev/null || true)
        [[ "$value" == "$port" ]] && return 1
    done
    for f in "$META_DIR/admin.httpsport"; do
        [[ -f "$f" ]] || continue
        value=$(cat "$f" 2>/dev/null || true)
        [[ "$value" == "$port" ]] && return 1
    done
    if command -v ss >/dev/null 2>&1; then
        ss -tlnH 2>/dev/null | grep -Eq "(:|\])${port}([[:space:]]|$)" && return 1
    elif command -v netstat >/dev/null 2>&1; then
        netstat -tln 2>/dev/null | grep -Eq "(:|\])${port}([[:space:]]|$)" && return 1
    else
        # Detect listeners bound to any local IPv4 address, not just 127.0.0.1.
        python3 -c 'import socket,sys; s=socket.socket(); s.bind(("0.0.0.0", int(sys.argv[1]))); s.close()' "$port" >/dev/null 2>&1 || return 1
    fi
    return 0
}

reserve_ssh_port() {
    local owner="$1" port="" saved="" tmp
    acquire_ssh_port_lock || return 1
    saved=$(cat "$META_DIR/$owner.sshport" 2>/dev/null || true)
    if [[ "$saved" =~ ^[0-9]{1,5}$ ]] && (( saved >= SSH_PORT_RANGE_START && saved <= SSH_PORT_RANGE_END )) && is_ssh_port_free "$saved" "$owner"; then
        port="$saved"
    else
        for (( port=SSH_PORT_RANGE_START; port<=SSH_PORT_RANGE_END; port++ )); do
            if is_ssh_port_free "$port" "$owner"; then break; fi
        done
        if (( port > SSH_PORT_RANGE_END )); then
            release_ssh_port_lock
            echo "No free unprivileged SSH port in ${SSH_PORT_RANGE_START}-${SSH_PORT_RANGE_END}" >&2
            return 1
        fi
    fi
    tmp="$META_DIR/$owner.sshport.tmp.$BASHPID"
    printf '%s\n' "$port" > "$tmp" && chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$META_DIR/$owner.sshport" || { rm -f "$tmp"; release_ssh_port_lock; return 1; }
    release_ssh_port_lock
    printf '%s\n' "$port"
}


is_filemanager_public_port_free() {
    local port="$1" owner="${2:-}" f value
    [[ "$port" =~ ^[0-9]{1,5}$ ]] || return 1
    (( port >= 1024 && port <= 65535 )) || return 1
    for f in "$META_DIR"/*.port "$META_DIR"/*.proxyport "$META_DIR"/*.sshport "$META_DIR"/*.fmport "$META_DIR"/*.fmbackendport "$META_DIR/admin.httpsport"; do
        [[ -f "$f" ]] || continue
        [[ -n "$owner" && "$f" == "$META_DIR/$owner.fmport" ]] && continue
        value=$(cat "$f" 2>/dev/null || true)
        [[ "$value" == "$port" ]] && return 1
    done
    if command -v ss >/dev/null 2>&1; then
        ss -tlnH 2>/dev/null | grep -Eq "(:|\])${port}([[:space:]]|$)" && return 1
    elif command -v netstat >/dev/null 2>&1; then
        netstat -tln 2>/dev/null | grep -Eq "(:|\])${port}([[:space:]]|$)" && return 1
    else
        python3 -c 'import socket,sys; s=socket.socket(); s.bind(("0.0.0.0", int(sys.argv[1]))); s.close()' "$port" >/dev/null 2>&1 || return 1
    fi
    return 0
}

reserve_filemanager_public_port() {
    local owner="$1" port="" saved="" tmp
    acquire_ssh_port_lock || return 1
    saved=$(cat "$META_DIR/$owner.fmport" 2>/dev/null || true)
    if [[ "$saved" =~ ^[0-9]{1,5}$ ]] && (( saved >= FM_PORT_RANGE_START && saved <= FM_PORT_RANGE_END )); then
        # A healthy instance owns its already-reserved listener. Keep that
        # reservation even though the OS correctly reports the port as busy.
        if is_filemanager_running "$owner" || is_filemanager_public_port_free "$saved" "$owner"; then
            port="$saved"
        fi
    fi
    if [[ -z "$port" ]]; then
        for (( port=FM_PORT_RANGE_START; port<=FM_PORT_RANGE_END; port++ )); do
            if is_filemanager_public_port_free "$port" "$owner"; then break; fi
        done
        if (( port > FM_PORT_RANGE_END )); then
            release_ssh_port_lock
            echo "No free File Explorer port in ${FM_PORT_RANGE_START}-${FM_PORT_RANGE_END}" >&2
            return 1
        fi
    fi
    tmp="$META_DIR/$owner.fmport.tmp.$BASHPID"
    printf '%s\n' "$port" > "$tmp" && chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$META_DIR/$owner.fmport" || { rm -f "$tmp"; release_ssh_port_lock; return 1; }
    release_ssh_port_lock
    printf '%s\n' "$port"
}

harden_proot_ubuntu() {
    proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
if [[ ! -s /etc/machine-id ]]; then
    echo "$(cat /proc/sys/kernel/random/uuid | tr -d "-")" > /etc/machine-id
fi
printf "%s\n" "#!/bin/sh" "exit 101" > /usr/sbin/policy-rc.d
chmod +x /usr/sbin/policy-rc.d

divert_binary() {
    local binpath="$1"
    local divert="${binpath}.real"
    if [[ -f "$binpath" && ! -L "$binpath" ]]; then
        dpkg-divert --add --rename --divert "$divert" "$binpath" 2>/dev/null || true
    else
        dpkg-divert --add --divert "$divert" "$binpath" 2>/dev/null || true
    fi
}

divert_binary /usr/bin/systemd-machine-id-setup
divert_binary /bin/systemctl
divert_binary /usr/bin/systemctl
divert_binary /usr/bin/systemd-sysusers
divert_binary /usr/bin/systemd-tmpfiles
divert_binary /usr/lib/systemd/systemd-sysusers
divert_binary /usr/lib/systemd/systemd-tmpfiles
divert_binary /usr/bin/systemd-firstboot
divert_binary /usr/lib/systemd/systemd-network-generator

for binpath in \
    /usr/bin/systemd-machine-id-setup \
    /bin/systemctl \
    /usr/bin/systemctl \
    /usr/bin/systemd-sysusers \
    /usr/bin/systemd-tmpfiles \
    /usr/lib/systemd/systemd-sysusers \
    /usr/lib/systemd/systemd-tmpfiles \
    /usr/bin/systemd-firstboot \
    /usr/lib/systemd/systemd-network-generator; do
    mkdir -p "$(dirname "$binpath")"
    printf "%s\n" "#!/bin/sh" "exit 0" > "$binpath"
    chmod +x "$binpath"
done

cat > /usr/bin/systemd-machine-id-setup << "MIDEOF"
#!/bin/sh
if [ ! -s /etc/machine-id ]; then
    echo "$(cat /proc/sys/kernel/random/uuid | tr -d "-")" > /etc/machine-id
fi
exit 0
MIDEOF
chmod +x /usr/bin/systemd-machine-id-setup

for pkg in systemd systemd-sysv systemd-timesyncd systemd-resolved \
    systemd-cryptsetup libsystemd-shared libpam-systemd \
    libnss-systemd dbus dbus-user-session; do
    script="/var/lib/dpkg/info/${pkg}.postinst"
    if [[ -f "$script" ]]; then
        printf "%s\n" "#!/bin/sh" "exit 0" > "$script"
    fi
done

dpkg --configure --force-all -a 2>/dev/null || true
apt --fix-broken install -y 2>/dev/null || true
apt-mark hold systemd systemd-sysv systemd-timesyncd \
    systemd-resolved systemd-cryptsetup libsystemd-shared \
    libpam-systemd libnss-systemd 2>/dev/null || true

if command -v sudo >/dev/null 2>&1; then
    chmod u+s "$(command -v sudo)" 2>/dev/null || true
fi

mkdir -p /usr/local/bin
cat > /usr/local/bin/sudo << "SUDOEOF"
#!/bin/bash
while [[ $# -gt 0 ]]; do
    case "$1" in
        -u|-g|-C|-p) shift 2 ;;
        --)          shift; break ;;
        -*)          shift ;;
        *)           break ;;
    esac
done
exec "$@"
SUDOEOF
chmod +x /usr/local/bin/sudo

mkdir -p /etc/systemd/system
for unit in systemd-resolved systemd-timesyncd systemd-networkd \
    getty@tty1 remote-fs systemd-pstore; do
    ln -sf /dev/null "/etc/systemd/system/${unit}.service" 2>/dev/null || true
done

for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [[ -f "$f" ]] || continue
    sed -i -E "s#http://(archive\.ubuntu\.com|security\.ubuntu\.com|ports\.ubuntu\.com|old-releases\.ubuntu\.com|[a-z]{2}\.archive\.ubuntu\.com)#https://\1#g" "$f" 2>/dev/null || true
done
'
}

post_apt_fix() {
    proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
export DEBIAN_FRONTEND=noninteractive
for pkg in systemd systemd-sysv systemd-timesyncd systemd-resolved \
    systemd-cryptsetup libsystemd-shared libpam-systemd \
    libnss-systemd dbus dbus-user-session; do
    script="/var/lib/dpkg/info/${pkg}.postinst"
    if [[ -f "$script" ]]; then
        printf "%s\n" "#!/bin/sh" "exit 0" > "$script"
    fi
done
dpkg --configure --force-all -a 2>/dev/null || true
if command -v sudo >/dev/null 2>&1; then
    chmod u+s "$(command -v sudo)" 2>/dev/null || true
fi
apt-mark hold systemd systemd-sysv systemd-timesyncd \
    systemd-resolved systemd-cryptsetup libsystemd-shared \
    libpam-systemd libnss-systemd 2>/dev/null || true
'
}

migrate_legacy_base() {
    [[ -d "$BASE_ROOTFS" ]] && return 0
    [[ -f "$STATE_FILE" ]] || return 0
    local legacy_rootfs=""
    if [[ -d "$LEGACY_UBUNTU_ROOTFS_V5" ]]; then legacy_rootfs="$LEGACY_UBUNTU_ROOTFS_V5"
    elif [[ -d "$LEGACY_UBUNTU_ROOTFS_V4" ]]; then legacy_rootfs="$LEGACY_UBUNTU_ROOTFS_V4"; fi
    [[ -n "$legacy_rootfs" ]] || return 0
    clear; banner
    echo -e "${CYAN}[*] Migrating the existing CodeSpace Ubuntu base...${RESET}"
    mkdir -p "$BASE_IMAGE_DIR"
    if ! cp -a "$legacy_rootfs" "$BASE_ROOTFS"; then
        echo -e "${RED}Failed to migrate the existing Ubuntu base.${RESET}"
        press_any_key; return 1
    fi
    fix_l2s_symlinks "$legacy_rootfs" "$BASE_ROOTFS"
    if proot-distro remove ubuntu >/dev/null 2>&1; then
        echo -e "${GREEN}[+] Legacy CodeSpace Ubuntu container removed.${RESET}"
    else
        echo -e "${YELLOW}[!] Could not remove the legacy Ubuntu registration automatically.${RESET}"
    fi
    press_any_key; return 0
}

prepare_base_image() {
    local source_rootfs="$1"
    mkdir -p "$BASE_IMAGE_DIR"
    rm -f "$BASE_READY_FILE"
    rm -rf "$BASE_ROOTFS"
    if ! cp -a "$source_rootfs" "$BASE_ROOTFS"; then
        echo -e "${RED}Failed to copy the configured Ubuntu base into $BASE_ROOTFS${RESET}"
        return 1
    fi
    chmod 755 "$BASE_ROOTFS" 2>/dev/null || true
    # Fix dangling symlinks (specifically .l2s hardlink emulation) pointing to the temp container
    fix_l2s_symlinks "$source_rootfs" "$BASE_ROOTFS"
    rm -f "$BASE_ROOTFS"/etc/ssh/ssh_host_* 2>/dev/null || true
    return 0
}

resolve_rootfs_path() {
    local path="$1"
    local tgt i
    for (( i=0; i<8; i++ )); do
        if [[ -L "$path" ]]; then
            tgt=$(readlink "$path" 2>/dev/null)
            [[ -n "$tgt" ]] || return 1
            if [[ "$tgt" == /* ]]; then path="$BASE_ROOTFS$tgt"
            else path="$(dirname "$path")/$tgt"; fi
        else break; fi
    done
    if [[ -e "$path" ]]; then printf '%s' "$path"; return 0; fi
    return 1
}

base_is_ready() {
    [[ -f "$BASE_READY_FILE" && -d "$BASE_ROOTFS" ]] || return 1
    [[ -x "$BASE_ROOTFS/usr/bin/bash" ]] || return 1
    local cs candidate resolved
    for cs in usr/bin/code-server root/.local/bin/code-server usr/local/bin/code-server; do
        candidate="$BASE_ROOTFS/$cs"
        resolved=$(resolve_rootfs_path "$candidate") || continue
        [[ -x "$resolved" ]] && return 0
    done
    return 1
}

mark_base_ready() {
    mkdir -p "$BASE_IMAGE_DIR"
    printf 'ready\n' > "$BASE_READY_FILE"
    touch "$STATE_FILE"
}

cleanup_all() {
    clear; banner
    echo -e "${RED}${BOLD}Cleanup Everything${RESET}"
    echo "This permanently removes all TermuxCodeSpace data."
    read -rp "Type CLEAN to continue: " confirm
    [[ "$confirm" == "CLEAN" ]] || { echo "Cancelled."; press_any_key; return; }
    stop_admin_panel 2>/dev/null || true
    local name
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        stop_filemanager "$name" 2>/dev/null || true
        stop_codespace "$name" --no-fm 2>/dev/null || true
    done < <(list_codespaces)
    if proot-distro list 2>/dev/null | grep -q "^[[:space:]]*$TEMP_DISTRO_NAME"; then
        proot-distro remove "$TEMP_DISTRO_NAME" >/dev/null 2>&1 || true
    fi
    rm -rf "$BASE_DIR"
    mkdir -p "$CODESPACES_DIR" "$META_DIR" "$BASE_IMAGE_DIR" "$QUOTA_IMAGES_DIR"
    echo -e "${GREEN}${BOLD}TermuxCodeSpace cleanup complete.${RESET}"
    press_any_key
}

bootstrap_ca_bundle() {
    local host_ca=""
    if command -v curl-config >/dev/null 2>&1; then host_ca=$(curl-config --ca 2>/dev/null || true); fi
    if [[ -z "$host_ca" || ! -f "$host_ca" ]]; then
        for candidate in "$PREFIX/etc/tls/cert.pem" "$PREFIX/etc/ssl/certs/ca-certificates.crt" "$PREFIX/etc/ssl/cert.pem"; do
            if [[ -f "$candidate" ]]; then host_ca="$candidate"; break; fi
        done
    fi
    if [[ -n "$host_ca" && -f "$host_ca" ]]; then
        mkdir -p "$TEMP_ROOTFS/etc/ssl/certs" "$TEMP_ROOTFS/etc/ssl"
        cp -f "$host_ca" "$TEMP_ROOTFS/etc/ssl/certs/ca-certificates.crt" || true
        cp -f "$host_ca" "$TEMP_ROOTFS/etc/ssl/cert.pem" || true
        return 0
    fi
    return 0
}

apt_bootstrap_and_update() {
    proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
CA_FILE="/etc/ssl/certs/ca-certificates.crt"
APT_CA_CONF="/etc/apt/apt.conf.d/99-codespace-ca"
write_ca_config() {
    if [[ -f "$CA_FILE" ]]; then
        printf "%s\n" "Acquire::https::CAInfo \"$CA_FILE\";" > "$APT_CA_CONF"
    fi
}
write_ca_config
if apt-get update; then
    if apt-get install -y --no-install-recommends ca-certificates 2>/dev/null; then
        update-ca-certificates 2>/dev/null || true
        rm -f "$APT_CA_CONF"
    fi
    exit 0
fi
backup_dir=$(mktemp -d)
cp -a /etc/apt/sources.list "$backup_dir/sources.list" 2>/dev/null || true
cp -a /etc/apt/sources.list.d "$backup_dir/sources.list.d" 2>/dev/null || true
restore_sources() {
    if [[ -f "$backup_dir/sources.list" ]]; then cp -f "$backup_dir/sources.list" /etc/apt/sources.list; fi
    if [[ -d "$backup_dir/sources.list.d" ]]; then rm -rf /etc/apt/sources.list.d; cp -a "$backup_dir/sources.list.d" /etc/apt/sources.list.d; fi
    rm -rf "$backup_dir"
}
trap restore_sources EXIT
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [[ -f "$f" ]] || continue
    sed -i -E "s#https://#http://#g" "$f"
done
rm -rf /var/lib/apt/lists/*
apt-get clean
apt-get update
apt-get install -y --no-install-recommends ca-certificates openssl
update-ca-certificates
restore_sources
trap - EXIT
write_ca_config
rm -rf /var/lib/apt/lists/*
apt-get clean
update_ok=0
for attempt in 1 2 3 4 5; do
    if apt-get update; then update_ok=1; break; fi
    sleep $((attempt * 3))
done
rm -f "$APT_CA_CONF"
if [[ "$update_ok" -ne 1 ]]; then exit 20; fi
'
}

install_code_server_with_retry() {
    local attempt
    for attempt in 1 2 3 4 5; do
        if proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
export PATH="/usr/local/bin:/usr/local/sbin:$HOME/.local/bin:$PATH"
arch="$(dpkg --print-architecture)"
case "$arch" in
    arm64) release_arch="linux-arm64" ;;
    amd64) release_arch="linux-amd64" ;;
    *) exit 31 ;;
esac
latest_url="$(curl -fsSLI --retry 5 --retry-all-errors --connect-timeout 15 --max-time 60 -o /dev/null -w "%{url_effective}" https://github.com/coder/code-server/releases/latest)"
version="$(printf "%s" "$latest_url" | sed -n "s#.*/tag/v\([^/?#]*\).*#\1#p")"
if [[ -z "$version" ]]; then exit 32; fi
archive="code-server-${version}-${release_arch}.tar.gz"
archive_url="https://github.com/coder/code-server/releases/download/v${version}/${archive}"
tmpdir="$(mktemp -d)"
trap "rm -rf \"$tmpdir\"" EXIT
curl -fL --retry 5 --retry-delay 5 --retry-max-time 300 --retry-all-errors --connect-timeout 20 --max-time 600 "$archive_url" -o "$tmpdir/$archive"
test -s "$tmpdir/$archive"
topdir="$(tar -tzf "$tmpdir/$archive" | head -n1 | cut -d/ -f1)"
[[ -n "$topdir" ]]
tar -xzf "$tmpdir/$archive" -C "$tmpdir"
[[ -d "$tmpdir/$topdir" ]]
rm -rf "/usr/local/lib/code-server-${version}"
mkdir -p /usr/local/lib /usr/local/bin
mv "$tmpdir/$topdir" "/usr/local/lib/code-server-${version}"
ln -sfn "/usr/local/lib/code-server-${version}/bin/code-server" /usr/local/bin/code-server
command -v code-server >/dev/null 2>&1
code-server --version
mkdir -p /root/.config/code-server
'; then return 0; fi
        sleep $((attempt * 5))
    done
    return 1
}

run_initial_setup() {
    clear; banner
    if ! command -v proot-distro >/dev/null 2>&1; then exit 1; fi
    if [[ ! -x "$PROOT_BIN" ]]; then exit 1; fi
    proot-distro install ubuntu --name "$TEMP_DISTRO_NAME"
    TEMP_ROOTFS="$(detect_distro_rootfs "$TEMP_DISTRO_NAME")"
    if [[ -z "$TEMP_ROOTFS" || ! -d "$TEMP_ROOTFS" ]]; then exit 1; fi
    harden_proot_ubuntu
    bootstrap_ca_bundle
    if ! apt_bootstrap_and_update; then
        proot-distro remove "$TEMP_DISTRO_NAME" 2>/dev/null || true
        return 1
    fi
    if ! proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
cat >/etc/apt/apt.conf.d/99-codespace-performance <<APTCONF
Acquire::Retries "5";
Acquire::http::Timeout "60";
Acquire::https::Timeout "60";
Acquire::http::Pipeline-Depth "0";
Acquire::ForceIPv4 "true";
APTCONF
apt-get install -y --no-install-recommends ca-certificates curl wget git openssh-client openssh-server tar gzip xz-utils sudo bash unzip zip
'; then
        proot-distro remove "$TEMP_DISTRO_NAME" 2>/dev/null || true
        return 1
    fi
    post_apt_fix
    if ! install_code_server_with_retry; then return 1; fi
    post_apt_fix
    if ! command -v php >/dev/null 2>&1; then apt update -y && apt install -y php; fi
    ensure_filemanager_script
    proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
mkdir -p /root/.local/share/code-server/User
cat > /root/.local/share/code-server/User/settings.json <<SETTINGS
{
  "terminal.integrated.defaultProfile.linux": "bash",
  "terminal.integrated.profiles.linux": {
    "bash": { "path": "/bin/bash", "args": ["-l"] },
    "sh":   { "path": "/bin/sh" }
  },
  "terminal.integrated.env.linux": { "SHELL": "/bin/bash" }
}
SETTINGS
'
    if ! proot-distro login "$TEMP_DISTRO_NAME" -- bash -c '
set -e
command -v code-server >/dev/null 2>&1
code-server --version >/dev/null 2>&1
command -v git >/dev/null 2>&1
'; then return 1; fi

    TEMP_ROOTFS="$(detect_distro_rootfs "$TEMP_DISTRO_NAME")"
    if [[ -z "$TEMP_ROOTFS" || ! -d "$TEMP_ROOTFS" ]]; then return 1; fi
    if ! prepare_base_image "$TEMP_ROOTFS"; then return 1; fi
    if proot-distro remove "$TEMP_DISTRO_NAME" >/dev/null 2>&1; then :; fi
    mark_base_ready
    press_any_key
}

list_codespaces() {
    local d
    for d in "$CODESPACES_DIR"/*/; do
        [[ -d "$d" ]] && basename "$d"
    done 2>/dev/null | sort
}

kill_tree() {
    local pid="$1" sig="${2:-TERM}"
    [[ "$pid" =~ ^[0-9]+$ ]] || return 0
    local kids c
    if command -v pgrep >/dev/null 2>&1; then
        kids=$(pgrep -P "$pid" 2>/dev/null || true)
    else
        kids=$(
            for st in /proc/[0-9]*/stat; do
                [[ -r "$st" ]] || continue
                c="${st#/proc/}"; c="${c%/stat}"
                p=$(awk '{print $4}' "$st" 2>/dev/null)
                [[ "$p" == "$pid" ]] && printf '%s\n' "$c"
            done
        )
    fi
    for c in $kids; do
        kill_tree "$c" "$sig"
    done
    kill -s "$sig" "$pid" 2>/dev/null || true
}

is_running() {
    local name="$1"
    local pidfile="$META_DIR/$name.pid"
    local rootfs="$CODESPACES_DIR/$name"
    local launcher="$META_DIR/$name.launcher.sh"
    [[ -f "$pidfile" ]] || return 1
    local pid
    pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
    if [[ -z "$pid" ]] || ! kill -0 "$pid" 2>/dev/null; then
        rm -f "$pidfile"; return 1
    fi
    if [[ -r "/proc/$pid/cmdline" ]]; then
        local cmdline
        cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)
        if [[ "$cmdline" == *"--rootfs=$rootfs"* || "$cmdline" == *"$launcher"* || "$cmdline" == *"code-server"* ]]; then
            return 0
        fi
        rm -f "$pidfile"; return 1
    fi
    return 0
}

random_password() { head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 16; }
device_ip() { ip addr show 2>/dev/null | grep -oE 'inet [0-9.]+' | grep -v '127.0.0.1' | head -n1 | awk '{print $2}'; }


# Return every non-loopback IPv4 assigned to a network interface.
# Termux Android hotspot interfaces vary by device (ap0, wlan0, swlan0, etc.),
# so do not hard-code a single interface name.
device_ipv4_records() {
    local records=""
    if command -v ifconfig >/dev/null 2>&1; then
        records=$(ifconfig -a 2>/dev/null | awk '
            /^[^[:space:]]/ { iface=$1; sub(/:$/, "", iface) }
            {
                for (i=1; i<=NF; i++) {
                    ip=""
                    if ($i == "inet" && i < NF) {
                        ip=$(i+1); sub(/^addr:/, "", ip); sub(/:.*/, "", ip)
                    } else if ($i ~ /^inet[[:space:]]+addr:/) {
                        ip=$i; sub(/^inet[[:space:]]+addr:/, "", ip)
                    } else if ($i ~ /^inet[[:space:]]*addr:/) {
                        ip=$i; sub(/^inet[[:space:]]*addr:/, "", ip)
                    }
                    if (ip ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && ip !~ /^127\./ && ip !~ /^169\.254\./ && iface != "")
                        print iface, ip
                }
            }
        ' | sort -u)
    fi
    # iproute2 is a fallback for installations without a usable ifconfig.
    if [[ -z "$records" ]] && command -v ip >/dev/null 2>&1; then
        records=$(ip -4 -o addr show 2>/dev/null | awk '{ split($4, a, "/"); if (a[1] ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && a[1] !~ /^127\./ && a[1] !~ /^169\.254\./) print $2, a[1] }' | sort -u)
    fi
    printf '%s\n' "$records"
}

admin_panel_enabled() { [[ "$(cat "$META_DIR/admin.enabled" 2>/dev/null)" == "on" ]]; }

ensure_admin_server_script() {
    local marker="$BASE_DIR/.admin_server_v18"
    if [[ -f "$ADMIN_SERVER_SCRIPT" && -f "$marker" ]]; then return 0; fi
    # An older server process cannot load updated dashboard routes just because its source file was replaced. Stop it before installing v18.
    if [[ -f "$META_DIR/admin.pid" ]]; then
        stop_admin_panel >/dev/null 2>&1 || true
    fi
    cat > "$ADMIN_SERVER_SCRIPT" << 'ADMINPYEOF'
#!/usr/bin/env python3
"""LAN-only TermuxCodeSpace admin panel. Standard library only."""
import argparse
import base64
import codecs
import fcntl
import hashlib
import hmac
import http.cookies
import json
import os
import posixpath
import pty
import queue
import re
import secrets
import signal
import shutil
import socket
import stat
import struct
import subprocess
import sys
import tarfile
import tempfile
import termios
import threading
import time
import urllib.parse
import zlib
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

NAME_RE = re.compile(r"^[A-Za-z0-9_-]{1,48}$")
MAX_BODY = 1024 * 1024
MAX_IMPORT_BYTES = 4 * 1024 * 1024 * 1024
MAX_ARCHIVE_MEMBERS = 500000
SESSION_TTL = 12 * 60 * 60
MAX_TERMINALS = 8
TERMINAL_BUFFER_LIMIT = 250_000

class TransferCancelled(Exception):
    """Raised when an authenticated user cancels an import/export job."""

HTML = r'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="dark"><meta name="robots" content="noindex,nofollow">
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/@xterm/xterm@5.5.0/css/xterm.css">
<title>TermuxCodeSpace · Admin</title>
<style>
:root{--bg:#0b1020;--panel:#111a2d;--panel2:#172239;--line:#26334d;--text:#e8eef9;--muted:#91a0b8;--accent:#62d6b1;--blue:#7ba7ff;--red:#ff7185;--amber:#f2c36b;--radius:16px;font-family:Inter,ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif}
*{box-sizing:border-box}body{margin:0;background:radial-gradient(900px 500px at 70% -12%,#1b3150 0%,transparent 65%),var(--bg);color:var(--text);min-height:100vh}
button,input,select,textarea{font:inherit}button{cursor:pointer;border:1px solid var(--line);border-radius:10px;padding:9px 13px;color:var(--text);background:#1a2942;transition:.15s}button:hover{border-color:#54739d;transform:translateY(-1px)}button:disabled{opacity:.5;cursor:wait;transform:none}.primary{background:var(--accent);border-color:var(--accent);color:#071a17;font-weight:750}.danger{color:#ffdce2;background:#3b1b2a;border-color:#6b2d43}.quiet{background:transparent}.small{padding:6px 9px;font-size:12px}.muted{color:var(--muted)}.hidden{display:none!important}
#login{min-height:100vh;display:grid;place-items:center;padding:22px}.login-card{width:min(420px,100%);background:rgba(17,26,45,.94);border:1px solid var(--line);border-radius:22px;padding:28px;box-shadow:0 24px 80px #0008}.brand{display:flex;align-items:center;gap:12px}.brand-mark{width:42px;height:42px;border-radius:13px;background:linear-gradient(145deg,#72e4bc,#7da7ff);display:grid;place-items:center;color:#09202a;font-weight:900;font-size:18px}.brand h1{font-size:18px;margin:0}.brand p{margin:3px 0 0;color:var(--muted);font-size:12px}.login-card h2{margin:28px 0 7px;font-size:23px}.login-card label,.field label{display:block;color:var(--muted);font-size:12px;margin:15px 0 7px}.login-card input,.field input,.field select{width:100%;border:1px solid var(--line);background:#0b1426;color:var(--text);border-radius:10px;padding:12px;outline:none}.login-card input:focus,.field input:focus,.field select:focus{border-color:var(--blue)}.login-card button{width:100%;margin-top:18px;padding:12px}.error{color:#ff9aa8;min-height:20px;font-size:13px;margin-top:10px}
#app{display:none}.topbar{height:70px;border-bottom:1px solid var(--line);display:flex;align-items:center;justify-content:space-between;padding:0 28px;background:#0b1020d9;position:sticky;top:0;z-index:5;backdrop-filter:blur(14px)}.topbar .brand-mark{width:36px;height:36px;border-radius:11px}.topbar .brand h1{font-size:15px}.top-right{display:flex;align-items:center;gap:12px}.lan-tag{font-size:11px;color:var(--accent);border:1px solid #285a50;background:#102820;padding:6px 9px;border-radius:20px}.layout{display:grid;grid-template-columns:220px minmax(0,1fr);max-width:1480px;margin:auto;min-height:calc(100vh - 70px)}aside{padding:25px 15px;border-right:1px solid var(--line)}.nav-label{font-size:10px;letter-spacing:1.3px;color:#64748b;padding:8px 12px}.nav{display:flex;align-items:center;gap:11px;width:100%;text-align:left;background:transparent;border-color:transparent;color:#aab8ce;padding:11px 12px;margin:2px 0}.nav.active{color:var(--text);background:#1a2b43;border-color:#304565}.nav .ico{width:18px;text-align:center;color:var(--accent)}main{padding:30px;min-width:0}.page-head{display:flex;justify-content:space-between;gap:18px;align-items:center;margin-bottom:24px}.page-head h2{font-size:25px;letter-spacing:-.5px;margin:0}.page-head p{margin:6px 0 0;color:var(--muted);font-size:13px}.stats{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px;margin-bottom:20px}.stat,.card{background:linear-gradient(160deg,#15223a,#111a2c);border:1px solid var(--line);border-radius:var(--radius)}.stat{padding:17px}.stat .label{color:var(--muted);font-size:12px}.stat .value{font-size:27px;font-weight:750;margin-top:8px}.stat .sub{color:#6e809d;font-size:11px;margin-top:3px}.card{padding:19px;margin-bottom:16px}.card-head{display:flex;justify-content:space-between;align-items:center;gap:12px;margin-bottom:14px}.card-head h3{font-size:15px;margin:0}.card-head p{font-size:12px;color:var(--muted);margin:4px 0 0}.table-wrap{overflow:auto}table{width:100%;border-collapse:collapse;min-width:620px}th{text-align:left;font-size:10px;letter-spacing:.8px;text-transform:uppercase;color:#8292aa;font-weight:650;padding:11px;border-bottom:1px solid var(--line)}td{padding:13px 11px;border-bottom:1px solid #202d43;font-size:13px}tr:last-child td{border-bottom:0}.space-name{font-weight:700}.space-port{font-size:11px;color:var(--muted);margin-top:4px}.pill{display:inline-flex;align-items:center;gap:6px;border-radius:30px;padding:5px 8px;font-size:10px;border:1px solid var(--line);color:#b9c8dc}.pill:before{content:"";width:6px;height:6px;border-radius:50%;background:currentColor}.pill.on{color:var(--accent);border-color:#2b6054}.pill.off{color:#93a1b8}.pill.warn{color:var(--amber);border-color:#69552c}.actions{display:flex;flex-wrap:wrap;gap:6px}.actions a.small{display:inline-flex;align-items:center;text-decoration:none}.empty{padding:35px;text-align:center;color:var(--muted)}.toolbar{display:flex;gap:9px;align-items:center;flex-wrap:wrap}.field{min-width:150px}.field input,.field select{padding:9px}.log-box{background:#080e1a;border:1px solid #1d2a40;border-radius:12px;padding:15px;min-height:320px;max-height:58vh;overflow:auto;color:#c7d5e8;font:12px/1.65 ui-monospace,SFMono-Regular,Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere}.terminal{background:#070c15;border:1px solid #26334d;border-radius:12px;overflow:hidden}.terminal-top{background:#121d30;padding:10px 13px;display:flex;justify-content:space-between;align-items:center;color:var(--muted);font-size:11px}.terminal-mount{height:min(62vh,620px);min-height:340px;padding:8px;background:#070c15}.terminal-mount .xterm{height:100%;padding:2px}.terminal-mount .xterm-viewport{overflow-y:auto!important}.terminal-keybar{display:flex;gap:6px;flex-wrap:wrap;padding:9px;background:#101a2b;border-top:1px solid #26334d}.terminal-keybar button{min-width:42px;padding:7px 10px;font:12px ui-monospace,monospace}.terminal-keybar button.active{background:var(--accent);color:#071a17;border-color:var(--accent)}.notice{padding:12px 14px;background:#17253b;border:1px solid #2d4568;border-radius:12px;color:#b9c9e1;font-size:12px;line-height:1.5;margin-bottom:16px}.notice.warn{background:#302617;border-color:#69552c;color:#f2d59a}.modal-backdrop{position:fixed;inset:0;background:#030711bf;display:grid;place-items:center;padding:18px;z-index:10}.modal{width:min(560px,100%);max-height:calc(100vh - 36px);overflow:auto;background:#15223a;border:1px solid #344865;border-radius:18px;padding:22px;box-shadow:0 25px 80px #0009}.modal h3{margin:0 0 8px}.modal p{font-size:13px;color:var(--muted);line-height:1.5}.secret{font-family:ui-monospace,monospace;word-break:break-all;background:#08111f;border:1px solid #304565;border-radius:10px;padding:13px;color:#8ce7c8;font-size:13px;margin:13px 0}.modal-actions{display:flex;justify-content:flex-end;gap:9px;margin-top:16px}.footer{color:#64748b;font-size:11px;text-align:center;padding:20px 0}.toast{position:fixed;right:22px;bottom:22px;background:#1d314b;border:1px solid #3e5c7d;border-radius:11px;padding:12px 16px;font-size:13px;z-index:20;box-shadow:0 12px 40px #0008;max-width:min(420px,calc(100vw - 40px))}
.transfer-list{display:grid;gap:11px}.transfer-item{background:#0c1628;border:1px solid #263851;border-radius:12px;padding:13px}.transfer-top{display:flex;align-items:center;justify-content:space-between;gap:12px}.transfer-name{font-weight:700;font-size:13px;overflow-wrap:anywhere}.transfer-detail{font-size:11px;color:var(--muted);margin-top:5px}.progress-track{height:9px;background:#25334a;border-radius:20px;overflow:hidden;margin-top:10px}.progress-fill{height:100%;background:linear-gradient(90deg,#62d6b1,#7ba7ff);border-radius:20px;transition:width .2s ease}.progress-fill.indeterminate{width:38%;animation:progress-slide 1.2s ease-in-out infinite}@keyframes progress-slide{0%{transform:translateX(-110%)}100%{transform:translateX(290%)}}.progress-meta{display:flex;justify-content:space-between;gap:10px;color:#a9bad2;font-size:11px;margin-top:8px}.drop-zone{border:2px dashed #3b5878;background:#0b1628;border-radius:14px;padding:26px 18px;text-align:center;transition:.15s}.drop-zone.drag-over{border-color:var(--accent);background:#102a2b}.drop-zone strong{display:block;margin-bottom:5px}.drop-zone p{margin:0;color:var(--muted);font-size:12px}.export-actions{display:flex;gap:7px;flex-wrap:wrap}.file-chip{display:inline-flex;padding:6px 9px;border:1px solid #304565;border-radius:8px;background:#111d31;color:#b8c9de;font-size:11px;margin-top:10px;max-width:100%;overflow-wrap:anywhere}
@media(max-width:900px){.stats{grid-template-columns:repeat(2,minmax(0,1fr))}.layout{grid-template-columns:1fr}aside{display:flex;gap:5px;overflow:auto;padding:8px 12px;border-right:0;border-bottom:1px solid var(--line);position:sticky;top:70px;background:#0b1020;z-index:4}.nav-label{display:none}.nav{white-space:nowrap;width:auto;margin:0}.nav .ico{display:none}main{padding:22px 16px}}@media(max-width:560px){.topbar{padding:0 14px}.lan-tag{display:none}main{padding:18px 12px}.stats{gap:9px}.stat{padding:13px}.stat .value{font-size:23px}.page-head{align-items:flex-start;flex-direction:column}.card{padding:14px}.terminal-mount{height:52vh;min-height:300px}.terminal-output{height:320px}}
.action-activity{position:relative;border-color:#38516f}.action-activity .card-head{margin-bottom:10px}.action-job{border-top:1px solid var(--line);padding-top:12px;margin-top:12px}.action-job:first-of-type{border-top:0;padding-top:0;margin-top:0}.action-job-top{display:flex;align-items:center;justify-content:space-between;gap:10px}.action-job-name{font-size:13px;font-weight:750;overflow-wrap:anywhere}.action-job-detail{font-size:12px;line-height:1.5;color:var(--muted);margin:7px 0}.action-job-error{font-size:12px;line-height:1.5;color:#ff9aa8;overflow-wrap:anywhere}.action-job .progress-track{margin-top:9px}.action-job .progress-meta{align-items:center}.actions button:disabled{opacity:.48;cursor:wait;transform:none}
@media(max-width:560px){#spacesTable table,#overviewSpaces table{min-width:0;width:100%;table-layout:fixed}#spacesTable thead,#overviewSpaces thead{display:none}#spacesTable tbody,#overviewSpaces tbody,#spacesTable tr,#overviewSpaces tr,#spacesTable td,#overviewSpaces td{display:block;width:100%}#spacesTable tr,#overviewSpaces tr{border:1px solid var(--line);border-radius:12px;padding:8px 10px;margin:8px 0;background:#0e192b}#spacesTable td,#overviewSpaces td{padding:8px 2px;border-bottom:1px solid #202d43}#spacesTable td:last-child,#overviewSpaces td:last-child{border-bottom:0}#spacesTable td:nth-child(2)::before,#overviewSpaces td:nth-child(2)::before{content:"Status";display:block;color:var(--muted);font-size:10px;text-transform:uppercase;letter-spacing:.7px;margin-bottom:5px}#spacesTable td:nth-child(3)::before,#overviewSpaces td:nth-child(3)::before{content:"Network";display:block;color:var(--muted);font-size:10px;text-transform:uppercase;letter-spacing:.7px;margin-bottom:5px}#spacesTable td:nth-child(4)::before,#overviewSpaces td:nth-child(4)::before{content:"Controls";display:block;color:var(--muted);font-size:10px;text-transform:uppercase;letter-spacing:.7px;margin-bottom:7px}.actions{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:7px}.actions button,.actions a.small{min-width:0;justify-content:center;text-align:center;min-height:38px;white-space:normal;overflow-wrap:anywhere}.action-job-top{align-items:flex-start}.action-activity .card-head{align-items:flex-start}}

.action-steps{display:grid;grid-template-columns:repeat(var(--step-count,4),minmax(0,1fr));gap:5px;margin:13px 0 8px}.action-step{position:relative;display:flex;flex-direction:column;align-items:center;gap:6px;min-width:0;text-align:center;color:var(--muted);font-size:10px;line-height:1.25}.action-step:not(:last-child)::after{content:"";position:absolute;top:10px;left:calc(50% + 13px);width:calc(100% - 22px);height:2px;background:#30415b}.action-step.done:not(:last-child)::after{background:var(--accent)}.action-step-dot{width:21px;height:21px;display:grid;place-items:center;border:2px solid #40516c;border-radius:50%;background:#111a2c;color:#91a0b8;font-size:11px;font-weight:800;z-index:1}.action-step.done{color:var(--accent)}.action-step.done .action-step-dot{background:#12332e;border-color:var(--accent);color:var(--accent)}.action-step.current{color:#f2d59a;font-weight:700}.action-step.current .action-step-dot{border-color:var(--amber);color:var(--amber);animation:action-pulse 1.35s ease-in-out infinite}.action-step.failed{color:#ff9aa8}.action-step.failed .action-step-dot{border-color:var(--red);color:var(--red)}@keyframes action-pulse{0%,100%{box-shadow:0 0 0 0 #f2c36b00}50%{box-shadow:0 0 0 5px #f2c36b22}}.action-view{display:inline-flex;align-items:center;justify-content:center;margin-top:10px;text-decoration:none;font-weight:750}.action-job{padding-bottom:4px}
@media(max-width:560px){.action-steps{gap:2px}.action-step{font-size:9px}.action-step:not(:last-child)::after{left:calc(50% + 11px);width:calc(100% - 18px)}.action-step-dot{width:19px;height:19px}}
</style>
</head><body>
<section id="login"><div class="login-card"><div class="brand"><div class="brand-mark">TS</div><div><h1>TermuxCodeSpace</h1><p>LOCAL ADMIN CONSOLE</p></div></div><h2>Admin sign in</h2><p class="muted" style="font-size:13px">Enter the randomly generated panel credential shown in Termux.</p><form id="loginForm"><label for="password">Admin credential</label><input id="password" type="password" autocomplete="current-password" required autofocus><button class="primary" type="submit">Unlock dashboard</button></form><div class="error" id="loginError"></div><div class="footer">Made By Aryan Giri | giriaryan694-a11y</div></div></section>
<section id="app"><header class="topbar"><div class="brand"><div class="brand-mark">TS</div><div><h1>TermuxCodeSpace</h1><p>ADMIN CONSOLE</p></div></div><div class="top-right"><span class="lan-tag">● WI-FI LAN ONLY</span><button class="quiet small" id="logoutBtn">Sign out</button></div></header>
<div class="layout"><aside><div class="nav-label">WORKSPACE</div><button class="nav active" data-page="overview"><span class="ico">◫</span>Overview</button><button class="nav" data-page="spaces"><span class="ico">▦</span>Codespaces</button><button class="nav" data-page="transfers"><span class="ico">⇅</span>Exports & imports</button><button class="nav" data-page="logs"><span class="ico">≋</span>Logs</button><button class="nav" data-page="terminal"><span class="ico">›_</span>Terminal</button><div class="nav-label" style="margin-top:18px">SYSTEM</div><button class="nav" data-page="settings"><span class="ico">⚙</span>Settings</button></aside>
<main>
<div id="actionActivity" class="card action-activity hidden" aria-live="polite" aria-atomic="true"></div>
<div id="page-overview" class="page"><div class="page-head"><div><h2>Overview</h2><p>Manage your local codespaces from another device on the same Wi-Fi.</p></div><button class="primary" onclick="openCreate()">＋ New codespace</button></div><div class="notice">Panel access is restricted to this phone's Wi-Fi IP. Keep this credential private and use a trusted local network. Use the Files action on a codespace to open its authenticated workspace explorer, where you can download files or create time-limited share links. SSH sharing binds to a detected LAN IPv4 address and uses a unique unprivileged port per codespace. Do not configure router port forwarding.</div><div class="stats"><div class="stat"><div class="label">Total codespaces</div><div class="value" id="statTotal">0</div><div class="sub">Managed environments</div></div><div class="stat"><div class="label">Running</div><div class="value" id="statRunning">0</div><div class="sub">Active code-server instances</div></div><div class="stat"><div class="label">Proxy enabled</div><div class="value" id="statProxy">0</div><div class="sub">Network logging available</div></div><div class="stat"><div class="label">Panel status</div><div class="value" style="font-size:20px;color:var(--accent)">ONLINE</div><div class="sub">Authenticated session</div></div></div><div class="card"><div class="card-head"><div><h3>Codespace activity</h3><p>Quick actions for your environments</p></div><button class="small" onclick="showPage('spaces')">View all →</button></div><div id="overviewSpaces"></div></div><div class="footer">Made By Aryan Giri | giriaryan694-a11y</div></div>
<div id="page-spaces" class="page hidden"><div class="page-head"><div><h2>Codespaces</h2><p>Create, import, export, start, stop, delete, or rotate credentials.</p></div><div class="toolbar"><button onclick="openImport()">＋ Import codespace</button><button class="primary" onclick="openCreate()">＋ New codespace</button></div></div><div class="card"><div class="card-head"><h3>All environments</h3><button class="small" onclick="loadState()">↻ Refresh</button></div><div id="spacesTable" class="table-wrap"></div></div><div class="footer">Made By Aryan Giri | giriaryan694-a11y</div></div>
<div id="page-transfers" class="page hidden"><div class="page-head"><div><h2>Exports & imports</h2><p>Track compression, uploads and extraction. Finished exports stay here until you remove them from Termux storage.</p></div><button class="small" onclick="refreshTransfers()">↻ Refresh</button></div>
<div class="card"><div class="card-head"><div><h3>Active transfers</h3><p>Live progress from the phone and this browser</p></div></div><div id="activeTransfers" class="transfer-list"><div class="empty">No active transfers.</div></div></div>
<div class="card"><div class="card-head"><div><h3>Import a codespace</h3><p>Choose an existing TermuxCodeSpace .tar.gz or .tgz archive, or drop it below.</p></div></div>
<div id="importDropZone" class="drop-zone"><strong>Drop archive here</strong><p>or choose a file from this device</p><button type="button" class="small" onclick="document.getElementById('transferImportFile').click()">Choose archive</button><input id="transferImportFile" type="file" accept=".tar.gz,.tgz,application/gzip,application/x-gzip" hidden><div id="selectedImportFile"></div></div>
<div class="toolbar" style="margin-top:14px"><div class="field" style="flex:1"><label for="transferImportName">New codespace name</label><input id="transferImportName" maxlength="48" placeholder="my-imported-space" pattern="[A-Za-z0-9_-]+"></div><button class="primary" id="startImportBtn" type="button" onclick="importSpace()">Import archive</button></div>
<p class="muted" style="font-size:12px;line-height:1.5;margin:12px 0 0">The archived codeserver password is preserved. Existing codespace names are never overwritten. Only import archives you trust.</p></div>
<div class="card"><div class="card-head"><div><h3>Saved exports</h3><p>Archives are stored privately on the phone and can be downloaded again to this device.</p></div><button class="small danger" onclick="deleteAllExports()">Delete all exports</button></div><div id="savedExports" class="table-wrap"><div class="empty">No saved exports yet.</div></div></div><div class="footer">Made By Aryan Giri | giriary694-a11y</div></div>
<div id="page-logs" class="page hidden"><div class="page-head"><div><h2>Codespace logs</h2><p>Inspect proxy traffic, SSH daemon events and login attempts, code-server output, File Explorer and quota logs. The selected view refreshes automatically.</p></div><button class="small" onclick="loadLogs()">↻ Refresh</button></div><div class="card"><div class="toolbar"><div class="field" style="min-width:180px"><label for="logSpace">Codespace</label><select id="logSpace"></select></div><div class="field" style="min-width:190px"><label for="logType">Log source</label><select id="logType"><option value="all">All logs</option><option value="proxy">Proxy traffic and runtime</option><option value="ssh">SSH daemon</option><option value="ssh-auth">SSH login attempts</option><option value="codespace">Codespace / code-server</option><option value="file-explorer">File Explorer</option><option value="quota">Quota manager</option></select></div><div class="field"><label for="logLimit">Lines per source</label><select id="logLimit"><option>100</option><option selected>250</option><option>500</option></select></div><div style="align-self:end"><span id="logProxyStatus" class="pill off">Proxy off</span></div></div><div id="logPaths" class="muted" style="font-size:12px;line-height:1.7;overflow-wrap:anywhere;white-space:pre-wrap;margin:8px 0 12px">Choose a codespace to view its log paths.</div><pre class="log-box" id="logOutput">Choose a codespace to view its logs.</pre></div><div class="footer">Log files are stored locally under <code>~/.termux-codespace/meta/</code>. SSH login events are read from the OpenSSH daemon log; the page refreshes every 2 seconds while open.</div></div>
<div id="page-terminal" class="page hidden"><div class="page-head"><div><h2>Browser terminal</h2><p>Interactive PRoot shell with ANSI rendering, cursor control, resize, selection and terminal keyboard handling.</p></div></div><div class="notice warn">PRoot is a userspace environment, not a hardened security boundary. The browser terminal runs commands inside the selected codespace with its configured mounts.</div><div class="card"><div class="toolbar"><div class="field" style="min-width:190px"><label for="terminalSpace">Codespace for new session</label><select id="terminalSpace"></select></div><button class="primary" id="terminalConnect">＋ New session</button><div class="field" style="min-width:190px"><label for="terminalSessionSelect">Active terminal session</label><select id="terminalSessionSelect"><option value="">No sessions</option></select></div><button class="small danger" id="terminalDisconnect" disabled>Close session</button><span class="pill off" id="terminalStatus">Disconnected</span></div><div class="terminal" style="margin-top:14px"><div class="terminal-top"><span id="terminalLabel">No active session</span><span id="terminalTransportLabel">xterm.js · PTY</span></div><div id="terminalMount" class="terminal-mount" aria-label="Interactive shell terminal"></div><div class="terminal-keybar" aria-label="Mobile terminal keys"><button type="button" data-terminal-key="CTRL" aria-pressed="false">CTRL</button><button type="button" data-terminal-key="ESC">ESC</button><button type="button" data-terminal-key="TAB">TAB</button><button type="button" data-terminal-key="UP">↑</button><button type="button" data-terminal-key="DOWN">↓</button><button type="button" data-terminal-key="LEFT">←</button><button type="button" data-terminal-key="RIGHT">→</button><button type="button" data-terminal-key="HOME">HOME</button><button type="button" data-terminal-key="END">END</button><button type="button" data-terminal-key="PGUP">PGUP</button><button type="button" data-terminal-key="PGDN">PGDN</button></div></div><p class="muted" style="font-size:12px;margin:10px 2px 0">Tap CTRL, then tap or type the next key (for example CTRL then C sends Ctrl+C). Switch sessions from the selector without terminating them. Close session kills its shell and child processes.</p></div><div class="footer">Up to 8 terminal sessions can be open at once. Sessions are restored after a browser refresh and closed on sign out or server shutdown.</div></div>
<div id="page-settings" class="page hidden"><div class="page-head"><div><h2>Settings & credentials</h2><p>Control access to this LAN admin panel.</p></div></div><div class="card"><div class="card-head"><div><h3>Admin credential</h3><p>Generate a new random credential and revoke the current one.</p></div><span class="pill on">Protected</span></div><p class="muted" style="font-size:13px;line-height:1.6">The credential is stored in Termux's private app data with restrictive file permissions. Rotating it invalidates existing browser sessions and terminal sessions.</p><button class="danger" id="revokeAdmin">Revoke & generate new credential</button></div><div class="card"><h3 style="margin:0 0 10px">Network & transport</h3><p class="muted" style="font-size:13px;line-height:1.7;margin:0">Choose the network interface and HTTP or HTTPS mode from the Termux menu when enabling this panel. HTTP is plaintext: credentials, session cookies and terminal traffic are not encrypted, so use it only on a trusted private home network. For HTTPS, the panel uses a loopback HTTP backend and the <a href="https://github.com/giriaryan694-a11y/http2https" target="_blank" rel="noopener noreferrer">http2https</a> reverse proxy for browser-facing TLS. Do not expose either port through router forwarding or public Wi-Fi.</p></div><div class="footer">Made By Aryan Giri | giriaryan694-a11y</div></div>
</main></div></section>
<div id="modal" class="modal-backdrop hidden"><div class="modal" id="modalContent"></div></div><div id="toast" class="toast hidden"></div>
<script src="https://cdn.jsdelivr.net/npm/@xterm/xterm@5.5.0/lib/xterm.js" onerror="this.onerror=null;this.src='https://unpkg.com/@xterm/xterm@5.5.0/lib/xterm.js'"></script>
<script src="https://cdn.jsdelivr.net/npm/@xterm/addon-fit@0.10.0/lib/addon-fit.js" onerror="this.onerror=null;this.src='https://unpkg.com/@xterm/addon-fit@0.10.0/lib/addon-fit.js'"></script>
<script>
let csrf='',spaces=[],viewHosts=[],termId='',termCursor=0,pollTimer=null,logTimer=null,transferPollTimer=null;
let activeActionJobs=new Map(),lastActionJob=null;
const autoDownloadExports=new Set(),startedDownloads=new Set(),startingDownloads=new Set(),localTransfers=new Map(),activeImportRequests=new Map();let serverTransferTasks=[];
let terminal=null,fitAddon=null,terminalSocket=null,terminalTransport="none",terminalSendQueue=Promise.resolve(),terminalPendingInput="",terminalFlushTimer=null,terminalCtrlSticky=false,terminalManualClose=false,terminalResizeObserver=null;
let terminalSessions=new Map(),terminalSessionsLoaded=false,terminalSessionsLoadPromise=null;
const $=id=>document.getElementById(id);
function esc(v){return String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
function toast(msg){$('toast').textContent=msg;$('toast').classList.remove('hidden');setTimeout(()=>$('toast').classList.add('hidden'),3300)}
function modal(title,body,buttons){$('modalContent').innerHTML=`<h3>${title}</h3>${body}<div class="modal-actions">${buttons}</div>`;$('modal').classList.remove('hidden')}
function closeModal(){$('modal').classList.add('hidden')}
async function api(path,options={}){const headers={'Content-Type':'application/json',...(options.headers||{})};if(csrf&&options.method&&options.method!=='GET')headers['X-CSRF-Token']=csrf;const res=await fetch(path,{credentials:'same-origin',...options,headers});let data={};try{data=await res.json()}catch{}if(res.status===401){showLogin();throw new Error(data.error||'Session expired')}if(!res.ok)throw new Error(data.error||`Request failed (${res.status})`);return data}
function showLogin(){$('app').style.display='none';$('login').style.display='grid';csrf='';stopPolling();if(logTimer){clearInterval(logTimer);logTimer=null}terminalSessions.clear();terminalSessionsLoaded=false;terminalSessionsLoadPromise=null;termId='';if(transferPollTimer){clearInterval(transferPollTimer);transferPollTimer=null;}}
function showApp(){$('login').style.display='none';$('app').style.display='block';}
function showPage(page){document.querySelectorAll('.page').forEach(p=>p.classList.add('hidden'));$('page-'+page).classList.remove('hidden');document.querySelectorAll('.nav').forEach(n=>n.classList.toggle('active',n.dataset.page===page));if(logTimer){clearInterval(logTimer);logTimer=null}if(page==='logs'){loadLogs();logTimer=setInterval(()=>{if(!document.hidden)loadLogs(true)},2000)}if(page==='terminal'){fillSpaceSelects();restoreTerminalSessions()}if(page==='transfers'){refreshTransfers();startTransferPolling();}}
async function init(){try{const s=await api('/api/session');if(s.authenticated){csrf=s.csrf;showApp();await loadState();await restoreActionJobs()}else showLogin()}catch{showLogin()}}
$('loginForm').addEventListener('submit',async e=>{e.preventDefault();$('loginError').textContent='';try{const d=await api('/api/login',{method:'POST',body:JSON.stringify({password:$('password').value})});csrf=d.csrf;$('password').value='';showApp();await loadState();await restoreActionJobs()}catch(err){$('loginError').textContent=err.message}});
$('logoutBtn').onclick=async()=>{try{await api('/api/logout',{method:'POST',body:'{}'})}catch{}showLogin()};
document.querySelectorAll('.nav').forEach(n=>n.onclick=()=>showPage(n.dataset.page));
function codespaceViewHref(s){if(!s.running)return '';const port=Number(s.port);if(!Number.isInteger(port)||port<1||port>65535)return '';let host=window.location.hostname;const localHost=!host||host==='localhost'||host==='::1'||host==='127.0.0.1'||host.startsWith('127.');if(localHost)host=viewHosts.find(x=>/^\d{1,3}(?:\.\d{1,3}){3}$/.test(x))||'';if(!host)return '';const authority=host.includes(':')?`[${host}]`:host;return `http://${authority}:${port}/`}
function actionForSpace(name){return Array.from(activeActionJobs.values()).find(job=>job.name===name)||null}
function spaceRow(s){
 const job=actionForSpace(s.name),busy=!!job;
 let status=s.running?'<span class="pill on">Running</span>':'<span class="pill off">Stopped</span>',primaryLabel=s.running?'Stop':(s.ssh_only?'Start web + SSH':'Start'),primaryAction=s.running?'stop':'start';
 if(s.ssh_only)status+='<div style="margin-top:5px"><span class="pill warn">SSH-only mode</span></div>';
 if(job){const labels={creating:'Creating…',created:'Created · starting…',preparing:'Preparing…',starting:'Starting…',ready:'Live…',stopping:'Stopping…',deleting:'Removing…',verifying:'Verifying…'};status=`<span class="pill warn">${esc(labels[job.stage]||'Working…')}</span>`;primaryLabel=labels[job.stage]||'Working…'}
 const proxy=s.proxy?'<span class="pill on">Proxy on</span>':'<span class="pill off">Proxy off</span>',net=s.netmode==='restricted'?'Restricted':'Open',quota=s.quota>0?`${s.quota} MB (${s.quota_mode||'soft'})`:`Unlimited (${s.quota_mode||'soft'})`;
 const viewHref=busy?'':codespaceViewHref(s),viewAction=viewHref?`<a class="small primary" href="${esc(viewHref)}" target="_blank" rel="noopener noreferrer">View ↗</a>`:'',lock=busy?'disabled':'';
 const primaryButton=busy?`<button class="small" disabled>${esc(primaryLabel)}</button>`:`<button class="small" onclick="spaceAction('${esc(s.name)}','${primaryAction}')">${primaryLabel}</button>`;
 const sshLabel=s.ssh_enabled?(s.ssh_running?'SSH details':'Start SSH'):'Share SSH';
 const sshPill=s.ssh_enabled?(s.ssh_running?`<span class="pill on">SSH on · ${esc(s.ssh_port||'—')}</span>`:`<span class="pill warn">SSH enabled · stopped</span>`):'<span class="pill off">SSH off</span>';
 return `<tr><td><div class="space-name">${esc(s.name)}</div><div class="space-port">Web port ${esc(s.port||'—')} · ${esc(quota)}</div></td><td>${status}</td><td>${proxy}<div class="space-port">${net} network mode</div><div class="space-port">${sshPill}</div></td><td><div class="actions">${viewAction}${primaryButton}<button class="small primary" ${lock} onclick="openFileExplorer('${esc(s.name)}')">Files ↗</button><button class="small" ${lock} onclick="showPage('logs');$('logSpace').value='${esc(s.name)}';loadLogs()">Logs</button><button class="small" ${lock} onclick="openTerminalFor('${esc(s.name)}')">CLI</button><button class="small" ${lock} onclick="manageSsh('${esc(s.name)}')">${sshLabel}</button><button class="small" ${lock} onclick="openDomainPolicy('${esc(s.name)}')">Policy</button><button class="small" ${lock} onclick="toggleRestrict('${esc(s.name)}')">${s.netmode==='restricted'?'Open mode':'Restrict'}</button><button class="small" ${lock} onclick="toggleProxy('${esc(s.name)}')">Proxy ${s.proxy?'off':'on'}</button><button class="small" ${lock} onclick="openQuota('${esc(s.name)}')">Quota</button><button class="small" ${lock} onclick="downloadExport('${esc(s.name)}')">Export</button><button class="small" ${lock} onclick="revealSpacePassword('${esc(s.name)}')">Password</button><button class="small" ${lock} onclick="spaceAction('${esc(s.name)}','revoke')">Revoke</button><button class="small danger" ${lock} onclick="deleteSpace('${esc(s.name)}')">Delete</button></div></td></tr>`
}
async function loadState(){try{const d=await api('/api/state');spaces=d.spaces||[];viewHosts=Array.isArray(d.view_hosts)?d.view_hosts:[];$('statTotal').textContent=spaces.length;$('statRunning').textContent=spaces.filter(s=>s.running).length;$('statProxy').textContent=spaces.filter(s=>s.proxy).length;const html=spaces.length?`<table><thead><tr><th>Codespace</th><th>Status</th><th>Network</th><th>Actions</th></tr></thead><tbody>${spaces.map(spaceRow).join('')}</tbody></table>`:'<div class="empty">No codespaces yet. Create your first environment.</div>';$('spacesTable').innerHTML=html;$('overviewSpaces').innerHTML=spaces.length?`<table><thead><tr><th>Codespace</th><th>Status</th><th>Network</th><th>Actions</th></tr></thead><tbody>${spaces.slice(0,5).map(spaceRow).join('')}</tbody></table>`:'<div class="empty">No environments found.</div>';fillSpaceSelects()}catch(e){toast(e.message)}}
function fillSpaceSelects(){for(const id of ['logSpace','terminalSpace']){const el=$(id),old=el.value;el.innerHTML=spaces.map(s=>`<option value="${esc(s.name)}">${esc(s.name)}</option>`).join('');if(spaces.some(s=>s.name===old))el.value=old}}
function actionFlow(job){const flows={create:[['creating','Create'],['created','Created'],['starting','Start'],['complete','Live']],start:[['preparing','Prepare'],['starting','Start'],['complete','Live']],stop:[['stopping','Stop'],['complete','Stopped']],delete:[['stopping','Stop'],['deleting','Remove'],['complete','Deleted']]};return flows[job.action]||[]}
function actionStepIndex(job,flow){if(job.status==='complete')return flow.length-1;let stage=job.status==='failed'?(job.failed_from_stage||job.stage):job.stage;let index=flow.findIndex(step=>step[0]===stage);if(index<0&&['readiness','ready'].includes(stage))index=flow.findIndex(step=>step[0]==='starting');if(index<0&&stage==='verifying')index=job.action==='delete'?1:0;return Math.max(0,index)}
function actionViewHref(job){if(!['create','start'].includes(job.action))return '';const port=Number(job.port||spaces.find(s=>s.name===job.name)?.port);if(!Number.isInteger(port)||port<1||port>65535)return '';let host=location.hostname;if(!host||host==='localhost'||host==='::1'||host==='127.0.0.1'||host.startsWith('127.'))host=viewHosts.find(x=>/^\d{1,3}(?:\.\d{1,3}){3}$/.test(x))||'';if(!host)return '';const authority=host.includes(':')?`[${host}]`:host;return `http://${authority}:${port}/`}
async function restoreActionJobs(){try{const d=await api('/api/action/jobs');const jobs=Array.isArray(d.jobs)?d.jobs:[];activeActionJobs.clear();const active=jobs.filter(job=>!['complete','failed'].includes(job.status));for(const job of active)activeActionJobs.set(job.id,job);lastActionJob=jobs.filter(job=>['complete','failed'].includes(job.status)).slice(-1)[0]||null;await loadState();renderActionActivity();for(const job of active)pollActionJob(job.id)}catch(e){if(!String(e.message).includes('Session expired'))toast(e.message)}}
function renderActionActivity(){const panel=$('actionActivity');if(!panel)return;const jobs=Array.from(activeActionJobs.values());if(lastActionJob&&!jobs.some(job=>job.id===lastActionJob.id))jobs.push(lastActionJob);if(!jobs.length){panel.classList.add('hidden');panel.innerHTML='';return}const html=jobs.slice(-4).map(job=>{const terminal=['complete','failed'].includes(job.status);const pill=job.status==='failed'?'warn':job.status==='complete'?'on':'warn';const labels={creating:'Creating',created:'Created',preparing:'Preparing',starting:'Starting',ready:'Live',stopping:'Stopping',deleting:'Removing',verifying:'Verifying',complete:job.action==='create'||job.action==='start'?'Live':job.action==='stop'?'Stopped':job.action==='delete'?'Deleted':'Completed'};const label=job.status==='failed'?'Failed':labels[job.stage]||(job.status==='queued'?'Queued':'Working');const flow=actionFlow(job);const current=flow.length?actionStepIndex(job,flow):-1;const steps=flow.length?`<div class="action-steps" style="--step-count:${flow.length}">${flow.map((step,index)=>{const done=job.status==='complete'||index<current;const active=!terminal&&index===current;const failed=job.status==='failed'&&index===current;return `<div class="action-step ${done?'done':''} ${active?'current':''} ${failed?'failed':''}"><span class="action-step-dot">${done?'✓':index+1}</span><span>${esc(step[1])}</span></div>`}).join('')}</div>`:'';const progress=terminal?'':`<div class="progress-track"><div class="progress-fill indeterminate"></div></div>`;const viewHref=job.status==='complete'?actionViewHref(job):'';const view=viewHref?`<a class="small primary action-view" href="${esc(viewHref)}" target="_blank" rel="noopener noreferrer">View codespace ↗</a>`:'';return `<div class="action-job"><div class="action-job-top"><div class="action-job-name">${esc((job.action||'Action').toUpperCase())} · ${esc(job.name||'codespace')}</div><span class="pill ${pill}">${label}</span></div><p class="action-job-detail">${esc(job.stage_label||'Waiting for backend…')}</p>${steps}${progress}${job.status==='failed'?`<p class="action-job-error">${esc(job.error||'The backend operation failed.')}</p>`:''}${terminal&&job.message?`<p class="action-job-detail">${esc(job.message)}</p>`:''}${view}</div>`}).join('');panel.innerHTML=`<div class="card-head"><div><h3>Backend activity</h3><p>Live process stages from the Termux backend</p></div><button class="small quiet" onclick="dismissActionActivity()">Dismiss</button></div>${html}`;panel.classList.remove('hidden')}
function dismissActionActivity(){lastActionJob=null;if(!activeActionJobs.size)renderActionActivity()}
function trackActionJob(job){activeActionJobs.set(job.id,job);lastActionJob=null;renderActionActivity();loadState();pollActionJob(job.id)}
async function pollActionJob(id){while(activeActionJobs.has(id)){try{const job=await api(`/api/action/status?id=${encodeURIComponent(id)}`);activeActionJobs.set(id,job);lastActionJob=null;renderActionActivity();if(['complete','failed'].includes(job.status)){activeActionJobs.delete(id);lastActionJob=job;renderActionActivity();await loadState();if(['ssh-enable','ssh-only'].includes(job.action)){try{const info=await api(`/api/ssh-info?name=${encodeURIComponent(job.name)}`);showSshDetails(info)}catch(e){toast(e.message)}}else if(job.password)showSecret(`${job.name} ${job.action==='create'?'created':'credential rotated'}`,job.password,job.action==='create'?`Code-server URL: http://${location.hostname}:${job.port}\nSave this credential. It is stored privately on the phone.`:'Code-server and recovery manager now use this new credential.');toast(job.message||(job.status==='complete'?'Action completed':job.error||'Action failed'));return}}catch(e){if(String(e.message).includes('Session expired')||!csrf){activeActionJobs.delete(id);renderActionActivity();return}if(String(e.message).includes('Action not found')){lastActionJob={...(activeActionJobs.get(id)||{}),status:'failed',stage_label:'Backend no longer has this job',error:e.message};activeActionJobs.delete(id);renderActionActivity();toast(e.message);return}const current=activeActionJobs.get(id);if(current){activeActionJobs.set(id,{...current,stage_label:'Connection interrupted; retrying backend status…'});renderActionActivity()}}await new Promise(resolve=>setTimeout(resolve,1100))}}
async function submitSpaceAction(payload){const d=await api('/api/action',{method:'POST',body:JSON.stringify(payload)});if(!d.id)throw new Error('Backend did not return an action ID');trackActionJob(d)}
async function spaceAction(name,action,extra={}){if(actionForSpace(name)){toast(`Live status for ${name} is shown in Backend activity`);return}try{await submitSpaceAction({action,name,...extra})}catch(e){toast(e.message)}}
function openFileExplorer(name){modal('Open File Explorer',`<p>Choose how this browser should connect to the selected codespace.</p><div class="notice"><strong>HTTPS</strong> encrypts traffic but uses a locally generated self-signed certificate, so verify its fingerprint and expect a browser trust warning on first use.</div><div class="notice warn" style="margin-top:10px"><strong>HTTP</strong> has no transport encryption. Use it only on a trusted private Wi-Fi or hotspot network. Do not use it on public Wi-Fi.</div>`,`<button onclick="closeModal()">Cancel</button><button onclick="launchFileExplorer('${esc(name)}','http')">Use HTTP</button><button class="primary" onclick="launchFileExplorer('${esc(name)}','https')">Use HTTPS</button>`)}
async function launchFileExplorer(name,scheme){closeModal();const popup=window.open('about:blank','_blank');try{const d=await api('/api/file-explorer',{method:'POST',body:JSON.stringify({name,scheme})});if(!d.url)throw new Error('Backend did not return a File Explorer URL');if(popup){popup.location.replace(d.url);}else{window.location.assign(d.url);}const loginHint=d.auth==='ssh'?'SSH password':'codespace password';if(d.fingerprint)toast(`File Explorer ready. Sign in with the ${loginHint}. HTTPS SHA-256 fingerprint: ${d.fingerprint}`);else toast(`File Explorer ready over HTTP. Sign in with the ${loginHint}.`);}catch(e){if(popup)popup.close();toast(e.message)}}
async function manageSsh(name){const s=spaces.find(x=>x.name===name);if(!s)return;if(s.ssh_enabled&&s.ssh_running){try{showSshDetails(await api(`/api/ssh-info?name=${encodeURIComponent(name)}`))}catch(e){toast(e.message)}return}const message=s.ssh_enabled?'Restart the SSH-only listener for this codespace?':'Enable SSH-only access with an SSH listener bound to 0.0.0.0 (all IPv4 interfaces)? This grants a root shell inside the PRoot codespace. Use trusted networks only and do not expose the port to the Internet.';if(!confirm(message))return;await spaceAction(name,'ssh-enable')}
function showSshDetails(d){const command=`ssh -p ${d.port} ${d.user}@${d.host}`,textValue=`${command}\nPassword: ${d.password}`;const bindList=(d.hosts||[]).map(x=>esc(x)).join(', ');const modeText=d.ssh_only?'SSH-only mode is active; the web editor is stopped.':(d.web_running?'SSH is active alongside the web editor.':'The web editor is currently stopped.');const switchButton=!d.ssh_only&&d.web_running?`<button onclick="switchSshOnly('${esc(d.name)}')">Switch to SSH-only</button>`:'';modal(`SSH access · ${esc(d.name)}`,`<p>${d.running?'SSH listener is running.':'SSH is enabled, but the listener is currently stopped.'} ${modeText} The SSH daemon binds to <code>${esc(d.bind_address||'0.0.0.0')}</code> on all IPv4 interfaces. Any device that can reach this port can attempt authentication. It grants root-equivalent access inside the PRoot environment; PRoot is not a security boundary.</p><p><strong>Connection:</strong> <code>${esc(command)}</code></p><p class="muted">Client address: ${bindList||esc(d.host)} · Listener: ${esc(d.bind_address||'0.0.0.0')}</p><div class="secret" id="secretValue">${esc(textValue)}</div><p class="muted">The SSH password is separate from the code-server password. Keep it private.</p>`,`<button class="danger" onclick="disableSsh('${esc(d.name)}')">Disable SSH</button>${switchButton}<button onclick="closeModal()">Close</button><button class="primary" onclick="copySecret()">Copy connection details</button>`)}
async function switchSshOnly(name){if(!confirm(`Stop the web editor for ${name} and leave SSH as the only codespace access service?`))return;closeModal();await spaceAction(name,'ssh-only')}
async function disableSsh(name){if(!confirm(`Disable SSH access for ${name} and revoke its SSH password?`))return;closeModal();await spaceAction(name,'ssh-disable')}
async function toggleProxy(name){const s=spaces.find(x=>x.name===name);if(!s)return;await spaceAction(name,'proxy',{enabled:s.proxy?'off':'on'})}
async function toggleRestrict(name){const s=spaces.find(x=>x.name===name);if(!s)return;await spaceAction(name,'restrict',{mode:s.netmode==='restricted'?'open':'restricted'})}
async function openDomainPolicy(name){try{const d=await api(`/api/policy?name=${encodeURIComponent(name)}`);renderDomainPolicy(d)}catch(e){toast(e.message)}}
function renderDomainPolicy(p){const list=(items,kind)=>items.length?`<div style="display:grid;gap:7px;margin:8px 0 16px">${items.map((x,i)=>`<div class="toolbar" style="justify-content:space-between;background:#0d1728;border:1px solid #26334d;border-radius:9px;padding:8px 10px"><code>${esc(x)}</code><button class="small danger" onclick="removeDomainRule('${esc(p.name)}','${kind}',${i})">Remove</button></div>`).join('')}</div>`:'<p class="muted">No entries.</p>';modal(`Domain policy · ${esc(p.name)}`,`<p>Restricted mode permits only allowed domains and always denies blocked domains. Rules apply to traffic routed through this codespace proxy.</p><div class="field"><label>Network mode</label><select id="policyMode"><option value="open" ${p.mode==='open'?'selected':''}>Open</option><option value="restricted" ${p.mode==='restricted'?'selected':''}>Restricted</option></select></div><button class="small primary" onclick="savePolicyMode('${esc(p.name)}')">Save mode</button><h4>Blocked domains</h4>${list(p.blocked,'block')}<h4>Allowed domains</h4>${list(p.allowed,'allow')}<div class="field"><label>Domain</label><input id="policyDomain" placeholder="example.com" maxlength="253"></div><div class="toolbar"><button class="small danger" onclick="addDomainRule('${esc(p.name)}','block-add')">Block domain</button><button class="small primary" onclick="addDomainRule('${esc(p.name)}','allow-add')">Allow domain</button></div>`,`<button onclick="closeModal()">Close</button>`)}
async function savePolicyMode(name){try{await api('/api/domain-policy',{method:'POST',body:JSON.stringify({name,operation:'mode',mode:$('policyMode').value})});await loadState();await openDomainPolicy(name);toast('Network mode updated')}catch(e){toast(e.message)}}
async function addDomainRule(name,operation){const domain=$('policyDomain').value.trim();if(!domain){toast('Enter a domain');return}try{await api('/api/domain-policy',{method:'POST',body:JSON.stringify({name,operation,domain})});await openDomainPolicy(name);toast('Domain rule added')}catch(e){toast(e.message)}}
async function removeDomainRule(name,kind,index){try{await api('/api/domain-policy',{method:'POST',body:JSON.stringify({name,operation:`${kind}-remove`,index})});await openDomainPolicy(name);toast('Domain rule removed')}catch(e){toast(e.message)}}
function openQuota(name){const s=spaces.find(x=>x.name===name);if(!s)return;modal(`Storage quota · ${esc(name)}`,`<p>Current limit: <b>${esc(String(s.quota||0))} MB</b> (${esc(s.quota_mode||'soft')}). Set 0 MB for unlimited. Hard quota uses a loop-mounted filesystem and may require supported Android kernel features.</p><div class="field"><label>Quota (MB)</label><input id="quotaValue" type="number" min="0" max="100000" step="1" value="${esc(String(s.quota||0))}"></div><div class="field"><label>Enforcement</label><select id="quotaMode"><option value="soft" ${s.quota_mode!=='hard'?'selected':''}>Soft (monitored)</option><option value="hard" ${s.quota_mode==='hard'?'selected':''}>Hard (filesystem limit)</option></select></div>`,`<button onclick="closeModal()">Cancel</button><button class="primary" onclick="saveQuota('${esc(name)}')">Save quota</button>`)}
async function saveQuota(name){const quota=Number($('quotaValue').value),mode=$('quotaMode').value;if(!Number.isInteger(quota)||quota<0||quota>100000){toast('Quota must be 0–100000 MB');return}closeModal();await spaceAction(name,'quota',{quota,mode})}
async function revealSpacePassword(name){try{const d=await api('/api/reveal-credential',{method:'POST',body:JSON.stringify({name})});showStoredSecret(`${name} password`,d.password)}catch(e){toast(e.message)}}
function showStoredSecret(title,secret){modal(title,`<p>This is the currently stored code-server/recovery-manager password for this codespace.</p><div class="secret" id="secretValue">${esc(secret)}</div><p class="muted">Keep it private. Revealing it does not rotate or change the credential.</p>`,`<button onclick="closeModal()">Close</button><button class="primary" onclick="copySecret()">Copy password</button>`)}
async function deleteSpace(name){modal('Delete codespace',`<p>This permanently deletes <b>${esc(name)}</b> and its stored metadata. This cannot be undone.</p>`,`<button onclick="closeModal()">Cancel</button><button class="danger" onclick="confirmDelete('${esc(name)}')">Delete codespace</button>`)}
async function confirmDelete(name){closeModal();await spaceAction(name,'delete')}
function openImport(){showPage('transfers');$('transferImportFile').click()}
function makeTransferId(){try{return Array.from(crypto.getRandomValues(new Uint8Array(12)),b=>b.toString(16).padStart(2,'0')).join('')}catch{return Date.now().toString(36)+Math.random().toString(36).slice(2,14)}}
function formatBytes(n){n=Number(n)||0;if(n<1024)return `${n} B`;const units=['KB','MB','GB','TB'];let i=-1;do{n/=1024;i++}while(n>=1024&&i<units.length-1);return `${n.toFixed(n>=100?0:1)} ${units[i]}`}
function setImportFile(file){if(!file)return;if(!/\.(tar\.gz|tgz)$/i.test(file.name)){toast('Choose a .tar.gz or .tgz archive');return}const input=$('transferImportFile');const dt=new DataTransfer();dt.items.add(file);input.files=dt.files;$('selectedImportFile').innerHTML=`<span class="file-chip">${esc(file.name)} · ${formatBytes(file.size)}</span>`;if(!$('transferImportName').value){$('transferImportName').value=file.name.replace(/\.(tar\.gz|tgz)$/i,'').replace(/[^A-Za-z0-9_-]/g,'-').slice(0,48)}}
(function initImportDrop(){const zone=$('importDropZone');if(!zone)return;['dragenter','dragover'].forEach(ev=>zone.addEventListener(ev,e=>{e.preventDefault();e.stopPropagation();zone.classList.add('drag-over')}));['dragleave','dragend'].forEach(ev=>zone.addEventListener(ev,e=>{e.preventDefault();zone.classList.remove('drag-over')}));zone.addEventListener('drop',e=>{e.preventDefault();e.stopPropagation();zone.classList.remove('drag-over');setImportFile(e.dataTransfer.files&&e.dataTransfer.files[0])});$('transferImportFile').addEventListener('change',e=>setImportFile(e.target.files&&e.target.files[0]));})();
function renderProgress(t){const hasPct=t.progress!==null&&t.progress!==undefined&&Number.isFinite(Number(t.progress));const pct=hasPct?Math.max(0,Math.min(100,Number(t.progress))):null;const detail=t.type==='export'&&t.stage==='compressing'?`${esc(t.stage_label||'Compressing archive')} · ${formatBytes(t.bytes_written||0)} written`:t.type==='download'&&t.bytes_total?`${formatBytes(t.bytes_done||0)} / ${formatBytes(t.bytes_total)}`:t.type==='import'&&t.bytes_total&&t.stage==='uploading'?`${formatBytes(t.bytes_done||0)} / ${formatBytes(t.bytes_total)}`:t.type==='import'&&t.extract_total?`${formatBytes(t.extract_done||0)} / ${formatBytes(t.extract_total)} extracted`:esc(t.stage_label||t.stage||'Working');const active=['running','queued'].includes(t.status);const cancelLabel=t.type==='export'?'Stop':'Cancel';let controls='';if(active&&(t.type==='export'||t.type==='import'))controls=`<button class="small danger" onclick="cancelTransfer('${esc(t.id)}','${esc(t.type)}')">${cancelLabel}</button>`;else if(t.status==='cancelling')controls='<button class="small" disabled>Stopping…</button>';else if(t.type==='import'&&t.status==='failed')controls=`<button class="small danger" onclick="deleteFailedImport('${esc(t.id)}')">Delete failed import</button>`;const pill=t.status==='complete'?'on':['failed','cancelled'].includes(t.status)?'warn':'off';return `<div class="transfer-item"><div class="transfer-top"><div class="transfer-name">${esc(t.name||'Transfer')} · ${esc(t.type||'job')}</div><div style="display:flex;align-items:center;gap:8px"><span class="pill ${pill}">${esc(t.status||'running')}</span>${controls}</div></div><div class="transfer-detail">${detail}${t.error?` · ${esc(t.error)}`:''}</div><div class="progress-track"><div class="progress-fill ${pct===null?'indeterminate':''}" ${pct===null?'':`style="width:${pct}%"`}></div></div><div class="progress-meta"><span>${esc(t.stage_label||t.stage||'Working')}</span><span>${pct===null?'In progress':`${Math.round(pct)}%`}</span></div></div>`}
function renderActiveTransfers(){const activeMap=new Map(serverTransferTasks.filter(t=>['running','queued','cancelling','failed','cancelled'].includes(t.status)).map(t=>[t.id,t]));for(const [id,t] of localTransfers)activeMap.set(id,t);const active=Array.from(activeMap.values());$('activeTransfers').innerHTML=active.length?active.map(renderProgress).join(''):'<div class=\"empty\">No active transfers.</div>'}
async function refreshTransfers(){try{const d=await api('/api/transfers');const tasks=d.tasks||[],exports=d.exports||[];serverTransferTasks=tasks;for(const t of tasks){if(t.type==='download'&&(t.status==='complete'||t.status==='failed')&&t.export_id)startingDownloads.delete(t.export_id)}renderActiveTransfers();const rows=exports.filter(x=>x.status==='complete'||x.status==='failed').map(x=>`<tr><td><div class=\"space-name\">${esc(x.name)}</div><div class=\"space-port\">${esc(x.created_label||'Saved archive')} · ${x.status==='complete'?formatBytes(x.size_bytes||0):esc(x.error||'Export interrupted')}</div></td><td><span class=\"pill ${x.status==='complete'?'on':'warn'}\">${x.status==='complete'?'Ready':'Failed'}</span></td><td><div class=\"export-actions\">${x.status==='complete'?`<button class=\"small primary\" onclick=\"downloadSavedExport('${esc(x.id)}','${esc(x.name)}')\">↓ Download</button>`:'<span class=\"muted\">Run export again</span>'}</div></td></tr>`).join('');$('savedExports').innerHTML=rows?`<table><thead><tr><th>Codespace archive</th><th>Status</th><th>Actions</th></tr></thead><tbody>${rows}</tbody></table>`:'<div class=\"empty\">No completed exports yet. Export a codespace to keep a downloadable archive here.</div>';for(const t of tasks){if(t.type==='export'&&t.status==='complete'&&autoDownloadExports.has(t.id)&&!startedDownloads.has(t.id)){autoDownloadExports.delete(t.id);startedDownloads.add(t.id);downloadSavedExport(t.id,t.name)}}const transferBusy=tasks.some(t=>t.status==='running'||t.status==='queued')||autoDownloadExports.size||startingDownloads.size||localTransfers.size;const transferPageOpen=!$('page-transfers').classList.contains('hidden');if(!transferBusy&&!transferPageOpen&&transferPollTimer){clearInterval(transferPollTimer);transferPollTimer=null}}catch(e){if(!String(e.message).includes('Session expired'))toast(e.message)}}
function startTransferPolling(){if(!transferPollTimer)transferPollTimer=setInterval(refreshTransfers,1000)}
async function importSpace(){const file=$('transferImportFile').files[0],name=$('transferImportName').value.trim();if(!file){toast('Choose or drop an archive first');return}if(!/^[A-Za-z0-9_-]{1,48}$/.test(name)){toast('Use 1–48 letters, numbers, _ or -');return}const id=makeTransferId(),xhr=new XMLHttpRequest();const local={id,type:'import',name,status:'running',stage:'uploading',stage_label:'Uploading archive',progress:0,bytes_done:0,bytes_total:file.size,cancelRequested:false,xhr};localTransfers.set(id,local);activeImportRequests.set(id,xhr);startTransferPolling();$('startImportBtn').disabled=true;refreshTransfers();xhr.open('POST','/api/import');xhr.withCredentials=true;xhr.setRequestHeader('Content-Type','application/gzip');xhr.setRequestHeader('X-CSRF-Token',csrf);xhr.setRequestHeader('X-Codespace-Name',name);xhr.setRequestHeader('X-Transfer-ID',id);xhr.upload.onprogress=e=>{if(e.lengthComputable){local.progress=Math.round(e.loaded/e.total*60);local.bytes_done=e.loaded;local.bytes_total=e.total;local.stage='uploading';local.stage_label='Uploading archive';refreshLocalTransferView()}};xhr.upload.onload=()=>{localTransfers.delete(id);refreshTransfers()};xhr.onload=async()=>{let d={};try{d=JSON.parse(xhr.responseText||'{}')}catch{}localTransfers.delete(id);activeImportRequests.delete(id);$('startImportBtn').disabled=false;if(xhr.status===401){showLogin();toast(d.error||'Session expired');return}if(xhr.status<200||xhr.status>=300){toast(d.error||`Import failed (${xhr.status})`);refreshTransfers();return}await loadState();await refreshTransfers();$('transferImportFile').value='';$('transferImportName').value='';$('selectedImportFile').innerHTML='';toast(`${name} imported. Original password preserved.`)};xhr.onerror=()=>{localTransfers.delete(id);activeImportRequests.delete(id);$('startImportBtn').disabled=false;toast('Import connection failed. Check the network and refresh transfer status.');refreshTransfers()};xhr.onabort=()=>{localTransfers.delete(id);activeImportRequests.delete(id);$('startImportBtn').disabled=false;toast(local.cancelRequested?'Import cancellation requested.':'Import upload was aborted.');refreshTransfers()};xhr.send(file)}
async function cancelTransfer(id,type){const label=type==='export'?'Stop this export?':'Cancel this import?';const detail=type==='export'?'The partial archive will be removed. A previously running codespace will be restarted when possible.':'The upload/extraction will stop and temporary files will be removed.';if(!confirm(`${label}\n\n${detail}`))return;try{await api('/api/transfer/cancel',{method:'POST',body:JSON.stringify({id})});const local=localTransfers.get(id);if(local){local.cancelRequested=true;local.status='cancelling';local.stage_label='Cancellation requested'}const xhr=activeImportRequests.get(id);if(xhr){try{xhr.abort()}catch{}activeImportRequests.delete(id)}refreshLocalTransferView();startTransferPolling();await refreshTransfers();toast(type==='export'?'Export stop requested.':'Import cancellation requested.')}catch(e){toast(e.message)}}
async function deleteFailedImport(id){if(!confirm('Delete this failed import from transfer history? Any partial files are cleaned up by the import failure handler; existing codespaces will not be touched.'))return;try{await api('/api/transfer/delete-failed-import',{method:'POST',body:JSON.stringify({id})});await refreshTransfers();toast('Failed import removed.')}catch(e){toast(e.message)}}
async function deleteAllExports(){if(!confirm('Permanently delete all saved export archives from phone storage? Active exports will be left alone. This cannot be undone.'))return;try{const d=await api('/api/exports/delete-all',{method:'POST',body:'{}'});await refreshTransfers();toast(`Deleted ${d.deleted||0} saved export(s), freed ${formatBytes(d.bytes_freed||0)}.`)}catch(e){toast(e.message)}}
function refreshLocalTransferView(){renderActiveTransfers()}
async function downloadExport(name){if(!confirm(`Export ${name} as a private .tar.gz archive? It contains the codespace filesystem and code-server password.`))return;try{const d=await api('/api/export',{method:'POST',body:JSON.stringify({name})});if(d.id)autoDownloadExports.add(d.id);showPage('transfers');startTransferPolling();await refreshTransfers();toast(`Export queued for ${name}. It will download automatically when compression finishes.`)}catch(e){toast(e.message)}}
function downloadSavedExport(id,name){if(startingDownloads.has(id))return;startingDownloads.add(id);const transferId=makeTransferId(),url=`/api/exports/download?id=${encodeURIComponent(id)}&transfer_id=${encodeURIComponent(transferId)}`;const a=document.createElement('a');a.href=url;a.download=`${name}.tar.gz`;a.style.display='none';document.body.appendChild(a);a.click();a.remove();startTransferPolling();refreshTransfers();setTimeout(()=>startingDownloads.delete(id),120000)}

function openCreate(){modal('Create codespace',`<div class="field"><label>Name</label><input id="newName" maxlength="48" placeholder="my-project" pattern="[A-Za-z0-9_-]+"></div><div class="field"><label>Storage quota (MB, 0 = unlimited)</label><input id="newQuota" type="number" min="0" max="100000" value="0"></div><p>A fresh Ubuntu clone will be created and started automatically. The generated code-server credential is shown once.</p>`,`<button onclick="closeModal()">Cancel</button><button class="primary" onclick="createSpace()">Create & start</button>`)}
async function createSpace(){const name=$('newName').value.trim(),quota=Number($('newQuota').value||0);if(!/^[A-Za-z0-9_-]{1,48}$/.test(name)){toast('Use 1–48 letters, numbers, _ or -');return}if(!Number.isInteger(quota)||quota<0||quota>100000){toast('Invalid quota');return}closeModal();try{await submitSpaceAction({action:'create',name,quota})}catch(e){toast(e.message)}}
function showSecret(title,secret,description){modal(title,`<p>${esc(description).replace(/\n/g,'<br>')}</p><div class="secret" id="secretValue">${esc(secret)}</div><p class="muted">Copy this now. The old credential has been revoked.</p>`,`<button onclick="closeModal()">Close</button><button class="primary" onclick="copySecret()">Copy credential</button>`)}
async function copySecret(){try{await navigator.clipboard.writeText($('secretValue').textContent);toast('Credential copied')}catch{toast('Clipboard unavailable; select and copy it manually')}}
let logsLoading=false;
$('logSpace').onchange=loadLogs;$('logLimit').onchange=loadLogs;$('logType').onchange=loadLogs;
async function loadLogs(silent=false){if(logsLoading)return;if(!$('logSpace').value){$('logOutput').textContent='No codespaces available.';$('logPaths').textContent='';return}logsLoading=true;try{const name=$('logSpace').value,limit=$('logLimit').value,type=$('logType').value,d=await api(`/api/logs?name=${encodeURIComponent(name)}&limit=${limit}&type=${encodeURIComponent(type)}`);$('logOutput').textContent=d.lines||d.message||'No entries in this log yet.';$('logPaths').textContent=(d.paths||[]).map(p=>`${p.label}: ${p.path}${p.exists?'':' (not created yet)'}`).join('\n');const statusLabel=(type==='ssh'||type==='ssh-auth')?(d.ssh_running?'SSH listener on':'SSH listener off'):(type==='proxy'||type==='all'?(d.proxy?'Proxy on':'Proxy off'):(type==='codespace'?'Codespace log':type==='file-explorer'?'File Explorer log':'Quota log'));$('logProxyStatus').textContent=statusLabel;$('logProxyStatus').className='pill '+((type==='ssh'||type==='ssh-auth')? (d.ssh_running?'on':'off') : ((type==='proxy'||type==='all')?(d.proxy?'on':'off'):'on'));$('logOutput').scrollTop=$('logOutput').scrollHeight}catch(e){$('logOutput').textContent=e.message;if(!silent)$('logPaths').textContent=''}finally{logsLoading=false}}
$('terminalConnect').onclick=()=>connectTerminal($('terminalSpace').value);$('terminalDisconnect').onclick=disconnectTerminal;$('terminalSessionSelect').onchange=()=>activateTerminalSession($('terminalSessionSelect').value);
function initTerminalUI(){
 if(terminal)return true;
 if(typeof window.Terminal==='undefined'||typeof window.FitAddon==='undefined'||!$('terminalMount')){
  $('terminalMount').textContent='The terminal renderer could not load. Check the browser internet connection and reload the admin panel.';
  return false;
 }
 terminal=new window.Terminal({cursorBlink:true,convertEol:false,scrollback:6000,allowProposedApi:false,fontSize:13,lineHeight:1.25,fontFamily:'ui-monospace, SFMono-Regular, Consolas, monospace',theme:{background:'#070c15',foreground:'#d7e5f7',cursor:'#62d6b1',selectionBackground:'#365b82',black:'#101827',red:'#ff7185',green:'#62d6b1',yellow:'#f2c36b',blue:'#7ba7ff',magenta:'#c89bff',cyan:'#66d9e8',white:'#d7e5f7',brightBlack:'#52627c',brightRed:'#ff8b9b',brightGreen:'#8ce7c8',brightYellow:'#ffda91',brightBlue:'#9bbcff',brightMagenta:'#d6b5ff',brightCyan:'#8cecf6',brightWhite:'#ffffff'}});
 fitAddon=new window.FitAddon.FitAddon();terminal.loadAddon(fitAddon);terminal.open($('terminalMount'));
 terminal.onData(data=>queueTerminalData(data));
 terminal.onResize(({cols,rows})=>{if(termId)queueTerminalResize(cols,rows)});
 terminalResizeObserver=new ResizeObserver(()=>{if(terminal&&$('page-terminal')&&!$('page-terminal').classList.contains('hidden')){try{fitAddon.fit()}catch{}}});terminalResizeObserver.observe($('terminalMount'));
 document.querySelectorAll('[data-terminal-key]').forEach(btn=>btn.addEventListener('click',()=>sendMobileTerminalKey(btn.dataset.terminalKey,btn)));
 return true;
}
function clearTerminalCtrl(){terminalCtrlSticky=false;const b=document.querySelector('[data-terminal-key="CTRL"]');if(b){b.classList.remove('active');b.setAttribute('aria-pressed','false')}}
function applyTerminalCtrl(data){
 if(!terminalCtrlSticky||!data)return data;
 const chars=Array.from(data);const index=chars.findIndex(ch=>{const cp=ch.codePointAt(0);return cp>=0x20&&cp<=0x7e});
 if(index<0){if(chars.length===1&&chars[0].codePointAt(0)<0x20)clearTerminalCtrl();return data}
 const cp=chars[index].codePointAt(0);chars[index]=String.fromCharCode(cp===0x3f?0x7f:(cp&0x1f));clearTerminalCtrl();return chars.join('');
}
function sendMobileTerminalKey(key,button){if(!terminal)return;const seq={ESC:'\x1b',TAB:'\t',UP:'\x1b[A',DOWN:'\x1b[B',LEFT:'\x1b[D',RIGHT:'\x1b[C',HOME:'\x1b[H',END:'\x1b[F',PGUP:'\x1b[5~',PGDN:'\x1b[6~'};if(key==='CTRL'){terminalCtrlSticky=!terminalCtrlSticky;button.classList.toggle('active',terminalCtrlSticky);button.setAttribute('aria-pressed',String(terminalCtrlSticky));terminal.focus();return}const value=seq[key];if(value)queueTerminalData(value);terminal.focus()}
async function openTerminalFor(name){showPage('terminal');$('terminalSpace').value=name;await restoreTerminalSessions();await connectTerminal(name)}
function renderTerminalSessions(){
 const select=$('terminalSessionSelect');if(!select)return;
 const items=Array.from(terminalSessions.values());select.innerHTML=items.length?items.map((session,index)=>`<option value="${esc(session.id)}">${esc(session.name)} · Session ${index+1}${session.closed?' · exited':''}</option>`).join(''):'<option value="">No sessions</option>';
 select.value=termId&&terminalSessions.has(termId)?termId:(items[0]?.id||'');
 $('terminalConnect').disabled=items.length>=8||!!terminalSessionsLoadPromise;
 $('terminalDisconnect').disabled=!termId||!terminalSessions.has(termId);
}
function restoreTerminalSessions(){
 if(terminalSessionsLoaded)return Promise.resolve();
 if(terminalSessionsLoadPromise)return terminalSessionsLoadPromise;
 terminalSessionsLoadPromise=(async()=>{
  try{
   const d=await api('/api/terminal/list');terminalSessions.clear();
   for(const item of (d.sessions||[]))terminalSessions.set(item.id,{id:item.id,name:item.name,cursor:0,closed:!!item.closed});
   terminalSessionsLoaded=true;
   const first=Array.from(terminalSessions.values()).find(x=>!x.closed)||Array.from(terminalSessions.values())[0];
   if(first&&initTerminalUI())await activateTerminalSession(first.id);
  }catch(e){terminalSessionsLoaded=false;if(!String(e.message).includes('Session expired'))toast(e.message)}
  finally{terminalSessionsLoadPromise=null;renderTerminalSessions()}
 })();
 renderTerminalSessions();
 return terminalSessionsLoadPromise;
}
async function detachTerminalTransport(){
 stopPolling();
 if(terminalFlushTimer){clearTimeout(terminalFlushTimer);terminalFlushTimer=null}
 if(terminalPendingInput&&termId){const pending=terminalPendingInput;terminalPendingInput='';if(terminalSocket&&terminalSocket.readyState===WebSocket.OPEN){try{terminalSocket.send(pending)}catch{}}else{try{await api('/api/terminal/input',{method:'POST',body:JSON.stringify({id:termId,data:pending})})}catch{}}}
 terminalManualClose=true;const ws=terminalSocket;terminalSocket=null;terminalTransport='none';if(ws){try{ws.close(1000,'switch terminal session')}catch{}}terminalManualClose=false;termId='';clearTerminalCtrl();
}
async function attachTerminalSession(session){
 if(!session||!initTerminalUI())return;
 await detachTerminalTransport();termId=session.id;termCursor=session.cursor||0;terminal.clear();fitAddon.fit();
 $('terminalLabel').textContent=`${session.name} · /root`;$('terminalStatus').textContent=session.closed?'Exited':'Connecting';$('terminalStatus').className='pill '+(session.closed?'off':'warn');$('terminalTransportLabel').textContent='xterm.js · PTY';renderTerminalSessions();terminal.focus();
 if(session.closed){terminalTransport='poll';await pollTerminal();$('terminalStatus').textContent='Exited';$('terminalStatus').className='pill off';renderTerminalSessions();return}
 try{if(location.protocol==='http:'){await connectTerminalSocket(termId)}else{throw new Error('Use authenticated HTTP polling behind the HTTPS proxy')}}catch{terminalTransport='poll';$('terminalTransportLabel').textContent='xterm.js · HTTP polling';}
 if(terminalTransport==='poll'){pollTimer=setInterval(pollTerminal,140);await pollTerminal();queueTerminalResize(terminal.cols,terminal.rows)}
 $('terminalStatus').textContent='Connected';$('terminalStatus').className='pill on';$('terminalDisconnect').disabled=false;renderTerminalSessions();
}
async function activateTerminalSession(id){const session=terminalSessions.get(id);if(!session)return;try{await attachTerminalSession(session)}catch(e){toast(e.message)}}
async function connectTerminal(name){
 if(!name){toast('Select a codespace');return}
 if(terminalSessions.size>=8){toast('Terminal session limit reached (8)');return}
 if(!initTerminalUI())return;
 const previousId=termId;await detachTerminalTransport();terminal.clear();terminal.writeln('Opening a new session in '+name+'…');
 try{
  fitAddon.fit();const d=await api('/api/terminal/start',{method:'POST',body:JSON.stringify({name,cols:terminal.cols||100,rows:terminal.rows||28})});
  const session={id:d.id,name:d.name||name,cursor:0,closed:false};terminalSessions.set(session.id,session);terminalSessionsLoaded=true;renderTerminalSessions();await attachTerminalSession(session);toast(`New terminal session opened for ${name}`)
 }catch(e){terminal.writeln('\r\n[Terminal error] '+e.message);$('terminalStatus').textContent='Error';$('terminalStatus').className='pill warn';renderTerminalSessions();if(previousId&&terminalSessions.has(previousId))await activateTerminalSession(previousId);toast(e.message)}
}
function terminalSocketUrl(id,offset=0){const u=new URL('/ws/terminal',location.href);u.protocol=location.protocol==='https:'?'wss:':'ws:';u.searchParams.set('id',id);u.searchParams.set('offset',String(offset));return u.toString()}
async function connectTerminalSocket(id){return new Promise((resolve,reject)=>{let settled=false;const ws=new WebSocket(terminalSocketUrl(id,termCursor));ws.binaryType='arraybuffer';const timer=setTimeout(()=>{if(!settled){settled=true;try{ws.close()}catch{}reject(new Error('WebSocket handshake timed out'))}},2200);ws.onopen=()=>{if(settled)return;settled=true;clearTimeout(timer);terminalSocket=ws;terminalTransport='websocket';$('terminalTransportLabel').textContent='xterm.js · WebSocket · PTY';ws.send(JSON.stringify({type:'resize',cols:terminal.cols,rows:terminal.rows}));resolve(true)};ws.onmessage=event=>{if(!termId||terminalSocket!==ws)return;if(event.data instanceof ArrayBuffer)terminal.write(new Uint8Array(event.data));else if(typeof event.data==='string')terminal.write(event.data)};ws.onerror=()=>{if(!settled){settled=true;clearTimeout(timer);reject(new Error('WebSocket unavailable'))}};ws.onclose=()=>{if(terminalSocket===ws){terminalSocket=null;if(termId&&!terminalManualClose){$('terminalStatus').textContent='Terminal connection closed';$('terminalStatus').className='pill warn'}}};})}
async function pollTerminal(){if(!termId||terminalTransport!=='poll')return;try{const d=await api(`/api/terminal/poll?id=${encodeURIComponent(termId)}&offset=${termCursor}`);if(d.output){terminal.write(d.output);termCursor=d.next;const session=terminalSessions.get(termId);if(session)session.cursor=termCursor}if(d.closed){const session=terminalSessions.get(termId);if(session)session.closed=true;terminal.writeln('\r\n[Shell exited]');$('terminalStatus').textContent='Exited';$('terminalStatus').className='pill off';stopPolling();renderTerminalSessions()}}catch(e){toast(e.message);stopPolling()}}
function queueTerminalData(data){if(!termId||!data)return;data=applyTerminalCtrl(data);if(terminalSocket&&terminalSocket.readyState===WebSocket.OPEN){terminalSocket.send(data);return}terminalPendingInput+=data;if(!terminalFlushTimer)terminalFlushTimer=setTimeout(flushTerminalInput,12)}
async function flushTerminalInput(){terminalFlushTimer=null;const id=termId;if(!id||!terminalPendingInput)return;const chars=Array.from(terminalPendingInput);const batch=chars.slice(0,8000).join('');terminalPendingInput=chars.slice(8000).join('');try{await api('/api/terminal/input',{method:'POST',body:JSON.stringify({id,data:batch})})}catch(e){toast(e.message)}if(terminalPendingInput&&!terminalFlushTimer)terminalFlushTimer=setTimeout(flushTerminalInput,0)}
function queueTerminalResize(cols,rows){if(!termId||!cols||!rows)return;cols=Math.max(20,Math.min(240,cols|0));rows=Math.max(5,Math.min(100,rows|0));if(terminalSocket&&terminalSocket.readyState===WebSocket.OPEN){terminalSocket.send(JSON.stringify({type:'resize',cols,rows}));return}const id=termId;api('/api/terminal/resize',{method:'POST',body:JSON.stringify({id,cols,rows})}).catch(()=>{})}
function stopPolling(){if(pollTimer)clearInterval(pollTimer);pollTimer=null}
async function disconnectTerminal(){
 const id=termId;if(!id){$('terminalStatus').textContent='Disconnected';$('terminalStatus').className='pill off';$('terminalDisconnect').disabled=true;return}
 await detachTerminalTransport();
 try{await api('/api/terminal/stop',{method:'POST',body:JSON.stringify({id})})}catch(e){toast(e.message)}
 terminalSessions.delete(id);clearTerminalCtrl();renderTerminalSessions();
 const next=Array.from(terminalSessions.values())[0];if(next){await attachTerminalSession(next)}else{terminal.clear();$('terminalLabel').textContent='No active session';$('terminalTransportLabel').textContent='xterm.js · PTY';$('terminalStatus').textContent='Disconnected';$('terminalStatus').className='pill off';$('terminalDisconnect').disabled=true}
 toast('Terminal session closed; its process tree was terminated')
}
$('revokeAdmin').onclick=()=>modal('Revoke admin credential',`<p>This invalidates the current panel password, all browser sessions, and active browser terminals. A new random credential will be generated.</p>`,`<button onclick="closeModal()">Cancel</button><button class="danger" onclick="rotateAdmin()">Revoke credential</button>`);
async function rotateAdmin(){closeModal();try{const d=await api('/api/revoke-admin',{method:'POST',body:'{}'});showLogin();modal('New admin credential',`<p>Old sessions and terminal sessions have been revoked. Save this new credential.</p><div class="secret" id="secretValue">${esc(d.password)}</div>`,`<button class="primary" onclick="copySecret()">Copy credential</button><button onclick="closeModal()">Close</button>`)}catch(e){toast(e.message)}}
$('modal').addEventListener('click',e=>{if(e.target===$('modal'))closeModal()});
init();setInterval(()=>{if($('app').style.display==='block')loadState()},12000);
</script></body></html>'''

class PanelState:
    def __init__(self, args):
        self.base = Path(args.base_dir).resolve()
        self.meta = self.base / "meta"
        self.spaces = self.base / "codespaces"
        self.script = str(Path(args.script).resolve())
        self.prefix = args.prefix
        self.proot = args.proot
        self.bind = args.bind
        self.allowed_hosts = {value.strip().lower() for value in args.allowed_hosts.split(",") if value.strip()}
        self.view_hosts = [value.strip() for value in args.view_hosts.split(",") if value.strip()]
        self.port = args.port
        self.origin_port = args.origin_port
        self.public_protocol = args.public_protocol
        self.secure_cookies = args.secure_cookies == "1"
        self.password_file = self.meta / ".admin.pass"
        self.sessions = {}
        self.failures = {}
        self.terminals = {}
        self.lock = threading.RLock()
        self.archive_lock = threading.Lock()
        self.action_jobs = {}
        self.active_action_names = set()
        self.transfer_tasks = {}
        self.transfer_controls = {}
        self.export_dir = self.base / "admin-exports"
        self.export_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
        try:
            os.chmod(self.export_dir, 0o700)
        except OSError:
            pass

    def add_transfer(self, task):
        transfer_id = str(task.get("id", ""))
        with self.lock:
            self.transfer_tasks[transfer_id] = task
            if task.get("type") in {"export", "import"}:
                self.transfer_controls[transfer_id] = {"cancel": threading.Event(), "process": None, "socket": None}
            if len(self.transfer_tasks) > 120:
                finished = sorted((item for item in self.transfer_tasks.values() if item.get("status") not in {"running", "queued", "cancelling"}), key=lambda item: float(item.get("updated", item.get("created", 0))))
                for item in finished[:max(0, len(self.transfer_tasks) - 90)]:
                    old_id = str(item.get("id", ""))
                    self.transfer_tasks.pop(old_id, None)
                    self.transfer_controls.pop(old_id, None)

    def transfer_cancelled(self, transfer_id):
        with self.lock:
            control = self.transfer_controls.get(transfer_id)
            return bool(control and control["cancel"].is_set())

    def check_transfer_cancelled(self, transfer_id):
        if self.transfer_cancelled(transfer_id):
            raise TransferCancelled("Transfer cancelled by user")

    def set_transfer_socket(self, transfer_id, sock):
        with self.lock:
            control = self.transfer_controls.get(transfer_id)
            if control:
                control["socket"] = sock
                cancelled = control["cancel"].is_set()
            else:
                cancelled = False
        if cancelled and sock is not None:
            try:
                sock.shutdown(socket.SHUT_RD)
            except OSError:
                pass

    def set_transfer_process(self, transfer_id, proc):
        with self.lock:
            control = self.transfer_controls.get(transfer_id)
            if control:
                control["process"] = proc
                cancelled = control["cancel"].is_set()
            else:
                cancelled = False
        if cancelled:
            self.terminate_process(proc)

    def clear_transfer_process(self, transfer_id, proc=None):
        with self.lock:
            control = self.transfer_controls.get(transfer_id)
            if control and (proc is None or control.get("process") is proc):
                control["process"] = None

    def remove_transfer_control(self, transfer_id):
        with self.lock:
            self.transfer_controls.pop(transfer_id, None)

    @staticmethod
    def terminate_process(proc):
        if not proc or proc.poll() is not None:
            return
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except (OSError, ProcessLookupError):
            try:
                proc.terminate()
            except OSError:
                pass
        try:
            proc.wait(timeout=1.5)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except (OSError, ProcessLookupError):
                try:
                    proc.kill()
                except OSError:
                    pass
            try:
                proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                pass

    def cancel_transfer(self, transfer_id):
        with self.lock:
            task = self.transfer_tasks.get(transfer_id)
            control = self.transfer_controls.get(transfer_id)
            if not task or not control:
                return False, "Transfer is no longer active"
            if task.get("type") not in {"export", "import"}:
                return False, "This transfer cannot be cancelled here"
            if task.get("status") not in {"running", "queued", "cancelling"}:
                return False, "Transfer has already finished"
            control["cancel"].set()
            proc = control.get("process")
            sock = control.get("socket")
            task.update({"status": "cancelling", "stage": "cancelling", "stage_label": "Cancellation requested", "updated": time.time()})
            snapshot = dict(task)
        if snapshot.get("type") == "export":
            self.save_export_meta(snapshot)
        if proc:
            self.terminate_process(proc)
        if sock:
            try:
                sock.shutdown(socket.SHUT_RD)
            except OSError:
                pass
        return True, "Cancellation requested"

    def delete_failed_import(self, transfer_id):
        with self.lock:
            task = self.transfer_tasks.get(transfer_id)
            if not task or task.get("type") != "import":
                return False, "Import record not found"
            if task.get("status") != "failed":
                return False, "Only failed imports can be removed"
            self.transfer_tasks.pop(transfer_id, None)
            self.transfer_controls.pop(transfer_id, None)
        return True, "Failed import removed from transfer history"

    def import_name_reserved(self, name):
        with self.lock:
            return any(task.get("type") == "import" and task.get("name") == name and task.get("status") in {"running", "queued", "cancelling"}
                       for task in self.transfer_tasks.values())

    def import_name_available(self, name):
        if (self.spaces / name).exists() or (self.spaces / name).is_symlink():
            return False
        try:
            return not any(self.meta.glob(name + ".*"))
        except OSError:
            return False

    def cleanup_partial_import(self, name):
        target = self.spaces / name
        if target.is_dir() and not target.is_symlink():
            shutil.rmtree(target, ignore_errors=True)
        elif target.is_symlink():
            try:
                target.unlink()
            except OSError:
                pass
        try:
            for path in self.meta.glob(name + ".*"):
                try:
                    if path.is_dir() and not path.is_symlink():
                        shutil.rmtree(path, ignore_errors=True)
                    else:
                        path.unlink()
                except OSError:
                    pass
        except OSError:
            pass
        image = self.base / "quota_images" / (name + ".img")
        try:
            image.unlink()
        except OSError:
            pass

    def run_action_for_transfer(self, transfer_id, action, *values, timeout=3600):
        command = ["bash", self.script, "--admin-action", action, *[str(x) for x in values]]
        with tempfile.TemporaryFile(mode="w+t", encoding="utf-8") as log:
            proc = subprocess.Popen(command, stdout=log, stderr=log, text=True, env=os.environ.copy(), start_new_session=True)
            self.set_transfer_process(transfer_id, proc)
            started = time.time()
            try:
                while proc.poll() is None:
                    self.check_transfer_cancelled(transfer_id)
                    if time.time() - started > timeout:
                        self.terminate_process(proc)
                        raise RuntimeError("Import finalization timed out")
                    time.sleep(0.2)
                self.check_transfer_cancelled(transfer_id)
                if proc.returncode != 0:
                    log.seek(0, 2)
                    end = log.tell()
                    log.seek(max(0, end - 2400))
                    detail = log.read().strip() or "No details returned by the import process."
                    raise RuntimeError(detail[-1800:])
            finally:
                self.clear_transfer_process(transfer_id, proc)

    def update_transfer(self, transfer_id, **updates):
        with self.lock:
            task = self.transfer_tasks.get(transfer_id)
            if not task:
                return
            task.update(updates)
            task["updated"] = time.time()
            snapshot = dict(task)
        if snapshot.get("type") == "export":
            self.save_export_meta(snapshot)

    def complete_transfer(self, transfer_id, **updates):
        with self.lock:
            control = self.transfer_controls.get(transfer_id)
            if control and control["cancel"].is_set():
                raise TransferCancelled("Transfer cancelled by user")
            task = self.transfer_tasks.get(transfer_id)
            if not task:
                raise RuntimeError("Transfer record no longer exists")
            task.update(updates)
            task["updated"] = time.time()
            snapshot = dict(task)
        if snapshot.get("type") == "export":
            self.save_export_meta(snapshot)

    def save_export_meta(self, task):
        export_id = str(task.get("id", ""))
        if not re.fullmatch(r"[a-f0-9]{24}", export_id):
            return
        target = self.export_dir / (export_id + ".json")
        temporary = self.export_dir / (export_id + ".json.tmp")
        safe = {key: task.get(key) for key in ("id", "type", "name", "filename", "status", "stage", "stage_label", "created", "updated", "progress", "size_bytes", "bytes_written", "error")}
        try:
            with temporary.open("w", encoding="utf-8") as fp:
                json.dump(safe, fp, ensure_ascii=False)
            os.chmod(temporary, 0o600)
            os.replace(temporary, target)
        except OSError:
            try:
                temporary.unlink()
            except OSError:
                pass

    def list_exports(self):
        items = []
        with self.lock:
            active_ids = {str(key) for key, task in self.transfer_tasks.items() if task.get("type") == "export" and task.get("status") in {"running", "queued", "cancelling"}}
        try:
            paths = sorted(self.export_dir.glob("*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
        except OSError:
            return items
        for meta_path in paths[:100]:
            try:
                if meta_path.is_symlink():
                    continue
                data = json.loads(meta_path.read_text(encoding="utf-8"))
                export_id = str(data.get("id", ""))
                if not re.fullmatch(r"[a-f0-9]{24}", export_id):
                    continue
                archive = self.export_dir / (export_id + ".tar.gz")
                if data.get("status") == "complete" and (not archive.is_file() or archive.is_symlink()):
                    continue
                if data.get("status") in {"running", "cancelling"} and export_id not in active_ids:
                    data["status"] = "failed"
                    data["stage"] = "interrupted"
                    data["stage_label"] = "Panel restarted before export finished"
                    data["error"] = "Incomplete export removed or interrupted"
                    try:
                        archive.unlink()
                    except OSError:
                        pass
                    self.save_export_meta(data)
                data["created_label"] = time.strftime("%Y-%m-%d %H:%M", time.localtime(float(data.get("created", 0))))
                if archive.is_file():
                    data["size_bytes"] = archive.stat().st_size
                items.append(data)
            except (OSError, ValueError, TypeError, json.JSONDecodeError):
                continue
        return items

    def delete_all_exports(self):
        with self.lock:
            active_ids = {str(key) for key, task in self.transfer_tasks.items()
                          if task.get("type") == "export" and task.get("status") in {"running", "queued", "cancelling"}}
        deleted = 0
        bytes_freed = 0
        try:
            paths = list(self.export_dir.iterdir())
        except OSError:
            return {"deleted": 0, "bytes_freed": 0}
        for path in paths:
            match = re.fullmatch(r"([a-f0-9]{24})(?:\.tar\.gz|\.json(?:\.tmp)?)", path.name)
            if not match or match.group(1) in active_ids:
                continue
            try:
                if path.is_symlink():
                    path.unlink()
                elif path.is_file():
                    if path.name.endswith(".tar.gz"):
                        bytes_freed += path.stat().st_size
                    path.unlink()
                else:
                    continue
                if path.name.endswith(".tar.gz"):
                    deleted += 1
            except OSError:
                continue
        return {"deleted": deleted, "bytes_freed": bytes_freed}

    def run_export_job(self, transfer_id, name, archive, filename):
        archive = Path(archive)
        proc = None
        was_running = False
        try:
            was_running = bool(self.space_state(name).get("running"))
            self.check_transfer_cancelled(transfer_id)
            self.update_transfer(transfer_id, stage="preparing", stage_label="Stopping codespace for a consistent archive", progress=3)
            self.close_space_terminals(name)
            self.check_transfer_cancelled(transfer_id)
            self.update_transfer(transfer_id, stage="compressing", stage_label="Compressing codespace", progress=None)
            command = ["bash", self.script, "--admin-action", "export", name, str(archive)]
            with tempfile.TemporaryFile(mode="w+t", encoding="utf-8") as log:
                try:
                    proc = subprocess.Popen(command, stdout=log, stderr=log, text=True, env=os.environ.copy(), start_new_session=True)
                except OSError as exc:
                    raise RuntimeError(str(exc))
                self.set_transfer_process(transfer_id, proc)
                started = time.time()
                last_size = -1
                while proc.poll() is None:
                    self.check_transfer_cancelled(transfer_id)
                    if time.time() - started > 3600:
                        self.terminate_process(proc)
                        raise RuntimeError("Export timed out. Check Termux storage and logs.")
                    try:
                        size = archive.stat().st_size
                    except OSError:
                        size = 0
                    if size != last_size:
                        self.update_transfer(transfer_id, bytes_written=size)
                        last_size = size
                    time.sleep(0.25)
                self.check_transfer_cancelled(transfer_id)
                code = proc.returncode
                try:
                    size = archive.stat().st_size
                except OSError:
                    size = 0
                if code != 0 or size <= 0:
                    log.seek(0, 2)
                    end = log.tell()
                    log.seek(max(0, end - 2400))
                    detail = log.read().strip() or "No details returned by the export process."
                    raise RuntimeError(detail[-1800:])
            self.check_transfer_cancelled(transfer_id)
            try:
                os.chmod(archive, 0o600)
            except OSError:
                pass
            self.complete_transfer(transfer_id, status="complete", stage="complete", stage_label="Export ready · downloading to this device", progress=100, size_bytes=size, bytes_written=size, filename=filename, error="")
        except TransferCancelled:
            if proc and proc.poll() is None:
                self.terminate_process(proc)
            try:
                archive.unlink()
            except OSError:
                pass
            if was_running:
                try:
                    # The CLI export stops a running codespace before archiving it.
                    # A forced cancellation can interrupt that action before its restart step.
                    state = self.space_state(name)
                    if not state.get("running"):
                        self.run_action("start", name, timeout=240)
                except Exception as restart_error:
                    self.update_transfer(transfer_id, error=("Export cancelled; restart attempt failed: " + str(restart_error))[:700])
            self.update_transfer(transfer_id, status="cancelled", stage="cancelled", stage_label="Export stopped · partial archive removed", progress=None)
        except Exception as exc:
            if proc and proc.poll() is None:
                self.terminate_process(proc)
            try:
                archive.unlink()
            except OSError:
                pass
            self.update_transfer(transfer_id, status="failed", stage="failed", stage_label="Export failed", error=str(exc)[:700])
        finally:
            self.clear_transfer_process(transfer_id, proc)
            self.remove_transfer_control(transfer_id)
            self.archive_lock.release()

    def valid_name(self, name):
        return bool(NAME_RE.fullmatch(str(name or ""))) and (self.spaces / str(name)).is_dir()

    def names(self):
        try:
            return sorted(p.name for p in self.spaces.iterdir() if p.is_dir() and NAME_RE.fullmatch(p.name))
        except OSError:
            return []

    def password(self):
        try:
            return self.password_file.read_text(encoding="utf-8").strip()
        except OSError:
            return ""

    def run_action(self, action, *values, timeout=1800):
        cmd = ["bash", self.script, "--admin-action", action, *[str(x) for x in values]]
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=os.environ.copy())
        except subprocess.TimeoutExpired:
            raise RuntimeError("Action timed out. Check the Termux logs and available storage.")
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout or "No details returned.").strip()
            raise RuntimeError(detail[-1800:])
        return proc.stdout.strip()

    def code_server_responding(self, name):
        try:
            port = int((self.meta / f"{name}.port").read_text(encoding="utf-8").strip())
            if not 1 <= port <= 65535:
                return False
            with socket.create_connection(("127.0.0.1", port), timeout=1.0) as conn:
                conn.settimeout(1.0)
                conn.sendall(b"GET / HTTP/1.0\r\nHost: localhost\r\nConnection: close\r\n\r\n")
                return conn.recv(64).startswith(b"HTTP/")
        except (OSError, ValueError):
            return False

    def start_action_job(self, owner, action, name, values=(), timeout=1800):
        now = time.time()
        with self.lock:
            if name in self.active_action_names:
                return None
            for job_id, job in list(self.action_jobs.items()):
                if job.get("status") in {"complete", "failed"} and now - float(job.get("updated", now)) > 1800:
                    self.action_jobs.pop(job_id, None)
            job_id = secrets.token_hex(12)
            labels = {
                "create": "Creating Ubuntu filesystem and configuration…",
                "start": "Preparing filesystem, network and proxy…",
                "stop": "Stopping code-server and releasing resources…",
                "delete": "Stopping the codespace and removing its files…",
                "revoke": "Rotating the codespace credential…",
                "ssh-enable": "Preparing SSH-only access…",
                "ssh-only": "Switching to SSH-only mode…",
                "ssh-disable": "Disabling SSH access…",
                "proxy": "Updating the network proxy…",
                "restrict": "Updating network access rules…",
                "quota": "Applying storage quota settings…",
            }
            job = {
                "id": job_id, "owner": owner, "action": action, "name": name,
                "status": "queued", "stage": "queued", "stage_label": labels.get(action, "Queued…"),
                "progress": None, "created": now, "updated": now, "message": "", "error": "",
            }
            self.action_jobs[job_id] = job
            self.active_action_names.add(name)
        worker = threading.Thread(target=self.run_action_job, args=(job_id, action, name, tuple(values), timeout), daemon=True)
        worker.start()
        return {key: value for key, value in job.items() if key != "owner"}

    def get_action_job(self, owner, job_id):
        with self.lock:
            job = self.action_jobs.get(job_id)
            if not job or job.get("owner") != owner:
                return None
            return {key: value for key, value in job.items() if key != "owner"}

    def list_action_jobs(self, owner):
        now = time.time()
        with self.lock:
            jobs = [
                dict(job) for job in self.action_jobs.values()
                if job.get("owner") == owner
                and (job.get("status") not in {"complete", "failed"} or now - float(job.get("updated", now)) <= 1800)
            ]
        jobs.sort(key=lambda item: float(item.get("created", 0)))
        return [{key: value for key, value in job.items() if key not in {"owner", "password", "ssh_password"}} for job in jobs]

    def update_action_job(self, job_id, **updates):
        with self.lock:
            job = self.action_jobs.get(job_id)
            if not job:
                return
            job.update(updates)
            job["updated"] = time.time()

    def run_action_job(self, job_id, action, name, values, timeout):
        proc = None
        try:
            initial = {
                "create": ("creating", "Creating codespace · cloning Ubuntu and applying configuration…"),
                "start": ("preparing", "Preparing filesystem, network and proxy…"),
                "stop": ("stopping", "Stopping code-server and releasing resources…"),
                "delete": ("stopping", "Stopping code-server before removing files…"),
            }.get(action, ("updating", "Applying the requested change…"))
            self.update_action_job(job_id, status="running", stage=initial[0], stage_label=initial[1])
            if action in {"delete", "stop", "revoke"}:
                self.close_space_terminals(name)
            command = ["bash", self.script, "--admin-action", action, name, *[str(value) for value in values]]
            with tempfile.TemporaryFile(mode="w+t", encoding="utf-8") as log:
                proc = subprocess.Popen(command, stdout=log, stderr=log, text=True, env=os.environ.copy(), start_new_session=True)
                started = time.time()
                last_stage_label = initial
                while proc.poll() is None:
                    elapsed = time.time() - started
                    if elapsed > timeout:
                        self.terminate_process(proc)
                        raise RuntimeError(f"{action.title()} operation timed out after {int(timeout)} seconds")
                    stage, label = initial
                    rootfs = self.spaces / name
                    port_file = self.meta / f"{name}.port"
                    pass_file = self.meta / f"{name}.pass"
                    if action in {"start", "create"}:
                        running = self.space_state(name).get("running")
                        responding = self.code_server_responding(name) if port_file.is_file() else False
                        if action == "create" and not (rootfs.exists() and port_file.is_file() and pass_file.is_file()):
                            stage, label = "creating", "Creating codespace · cloning Ubuntu and applying configuration…"
                        elif action == "create" and not running and not responding:
                            stage, label = "created", "Codespace created · launching code-server…"
                        elif responding:
                            stage, label = "ready", "Code-server is live · finishing startup checks…"
                        elif running:
                            stage, label = "starting", "Code-server process is live · waiting for the browser endpoint…"
                        elif action == "start":
                            stage, label = "preparing", "Preparing filesystem, network and proxy…"
                    elif action == "stop":
                        if not self.space_state(name).get("running"):
                            stage, label = "verifying", "Process stopped · verifying the web endpoint and cleanup…"
                    elif action == "delete":
                        if not self.space_state(name).get("running"):
                            stage, label = "deleting", "Codespace stopped · removing its filesystem and metadata…"
                        if not rootfs.exists():
                            stage, label = "deleting", "Filesystem removed · verifying stored metadata…"
                    if label != last_stage_label:
                        last_stage_label = label
                        self.update_action_job(job_id, stage=stage, stage_label=label)
                    time.sleep(0.35)
                if proc.returncode != 0:
                    log.seek(0, 2)
                    end = log.tell()
                    log.seek(max(0, end - 2400))
                    detail = log.read().strip() or f"The {action} command exited with status {proc.returncode}."
                    raise RuntimeError(detail[-1800:])

            if action in {"start", "create"}:
                port_path = self.meta / f"{name}.port"
                port = port_path.read_text(encoding="utf-8").strip() if port_path.exists() else "unknown"
                self.update_action_job(job_id, stage="starting", stage_label=f"Starting code-server · checking port {port}…")
                deadline = time.time() + 60
                ready = False
                while time.time() < deadline:
                    if self.code_server_responding(name):
                        ready = True
                        self.update_action_job(job_id, stage="ready", stage_label="Code-server is live · browser endpoint responded.")
                        break
                    time.sleep(0.5)
                if not ready:
                    raise RuntimeError(f"The code-server process did not become reachable on port {port} within 60 seconds. Check {self.meta / (name + '.log')}.")
            elif action == "stop":
                self.update_action_job(job_id, stage="verifying", stage_label="Verifying the process and web endpoint have stopped…")
                deadline = time.time() + 12
                stopped = False
                while time.time() < deadline:
                    if not self.space_state(name).get("running") and not self.code_server_responding(name):
                        stopped = True
                        break
                    time.sleep(0.4)
                if not stopped:
                    raise RuntimeError("The stop command finished, but the process or code-server web endpoint is still responding.")
            elif action == "delete":
                self.update_action_job(job_id, stage="verifying", stage_label="Verifying the filesystem, metadata and quota image were removed…")
                leftovers = [path.name for path in self.meta.glob(name + ".*") if path.exists() or path.is_symlink()]
                quota_image = self.base / "quota_images" / (name + ".img")
                if (self.spaces / name).exists() or leftovers or quota_image.exists():
                    detail = ", ".join(leftovers[:8])
                    raise RuntimeError("The delete command finished, but files remain" + (f": {detail}" if detail else ". Check the codespace directory and quota image."))
            elif action in {"ssh-enable", "ssh-only"}:
                ssh_state = self.space_state(name)
                if not ssh_state.get("ssh_enabled") or not ssh_state.get("ssh_running") or not ssh_state.get("ssh_port"):
                    raise RuntimeError("SSH was enabled, but the listener did not become ready. SSH log: " + str(self.meta / f"{name}.ssh.log"))
                if not ssh_state.get("ssh_only") or ssh_state.get("running"):
                    raise RuntimeError("SSH started, but the web editor could not be stopped for SSH-only mode. SSH log: " + str(self.meta / f"{name}.ssh.log"))
            elif action == "ssh-disable":
                if self.space_state(name).get("ssh_running"):
                    raise RuntimeError("SSH disable completed, but the listener is still running.")

            if action == "proxy":
                message = f"Proxy turned {values[0]}."
            elif action == "restrict":
                message = f"Network mode set to {values[0]}."
            elif action == "quota":
                message = f"{str(values[1]).title()} quota saved."
            else:
                message = {
                    "create": "Codespace created and code-server is responding.",
                    "start": "Codespace started and code-server is responding.",
                    "stop": "Codespace stopped; its process is no longer running.",
                    "delete": "Codespace deleted; its filesystem is no longer present.",
                    "revoke": "Codespace credential rotated.",
                    "ssh-enable": "SSH-only access is enabled; the web editor is stopped.",
                    "ssh-only": "SSH-only mode is active; the web editor is stopped.",
                    "ssh-disable": "SSH access has been disabled and its port reservation released.",
                }.get(action, "Action completed.")
            complete_label = "Ready · code-server is live." if action in {"create", "start"} else message
            result = {"status": "complete", "stage": "complete", "stage_label": complete_label, "progress": 100, "message": message, "error": ""}
            if action in {"create", "revoke"}:
                pass_file = self.meta / f"{name}.pass"
                if not pass_file.is_file():
                    raise RuntimeError("The action completed, but the codespace credential file is missing.")
                result["password"] = pass_file.read_text(encoding="utf-8").strip()
            if action in {"create", "start"}:
                port_file = self.meta / f"{name}.port"
                result["port"] = port_file.read_text(encoding="utf-8").strip() if port_file.exists() else ""
            self.update_action_job(job_id, **result)
        except Exception as exc:
            with self.lock:
                current = self.action_jobs.get(job_id, {})
                failed_from_stage = current.get("stage", "")
            self.update_action_job(job_id, status="failed", stage="failed", failed_from_stage=failed_from_stage, stage_label=f"{action.title()} failed", progress=None, error=str(exc)[:1800], message="")
        finally:
            with self.lock:
                self.active_action_names.discard(name)
    def space_state(self, name):
        pidfile = self.meta / f"{name}.pid"
        running = False
        try:
            pid = int(pidfile.read_text().strip())
            os.kill(pid, 0)
            cmdline = Path(f"/proc/{pid}/cmdline").read_bytes().replace(b"\0", b" ").decode("utf-8", "replace")
            running = "--rootfs=" + str(self.spaces / name) in cmdline or (self.meta / f"{name}.launcher.sh").name in cmdline or "code-server" in cmdline
        except (OSError, ValueError):
            running = False
        if not running:
            try:
                pidfile.unlink()
            except OSError:
                pass
        def read(suffix, default=""):
            try:
                return (self.meta / f"{name}.{suffix}").read_text(encoding="utf-8").strip()
            except OSError:
                return default
        proxy = read("proxyenabled", "on") == "on"
        quota = read("quota", "0")
        if not quota.isdigit():
            quota = "0"
        quota_mode = read("quota.mode", "soft")
        if quota_mode not in {"soft", "hard"}:
            quota_mode = "soft"
        ssh_port = read("sshport")
        if not ssh_port.isdigit() or not 1024 <= int(ssh_port) <= 65535:
            ssh_port = ""

        # The saved launcher PID can legitimately have a PRoot command line
        # instead of the original shell-script name after exec(). Check the
        # kernel's listening-socket table for the reserved port. This avoids
        # making a dummy SSH connection, which would pollute auth logs with
        # health-check disconnects and look like a failed login attempt.
        ssh_pidfile = self.meta / f"{name}.ssh.pid"
        ssh_pid_alive = False
        try:
            ssh_pid = int(ssh_pidfile.read_text(encoding="utf-8").strip())
            os.kill(ssh_pid, 0)
            ssh_pid_alive = True
        except (OSError, ValueError):
            ssh_pid_alive = False

        ssh_port_listening = False
        if ssh_port:
            try:
                for tcp_line in Path("/proc/net/tcp").read_text(encoding="ascii", errors="replace").splitlines()[1:]:
                    fields = tcp_line.split()
                    if len(fields) < 4 or fields[3] != "0A":
                        continue
                    local_port = int(fields[1].rsplit(":", 1)[1], 16)
                    if local_port == int(ssh_port):
                        ssh_port_listening = True
                        break
            except (OSError, ValueError, IndexError):
                # Fallback only when the kernel socket table cannot be read.
                if ssh_pid_alive:
                    try:
                        cmdline = Path(f"/proc/{ssh_pid}/cmdline").read_bytes().replace(b"\0", b" ").decode("utf-8", "replace")
                        ssh_port_listening = str(self.meta / f"{name}.ssh.launcher.sh") in cmdline or "sshd -D -e -f /etc/ssh/sshd_config.codespace" in cmdline
                    except OSError:
                        ssh_port_listening = False

        # Require the saved launcher process and an actual listener on its
        # reserved port; a random service occupying that port is not SSH.
        ssh_running = bool(ssh_pid_alive and ssh_port_listening)
        if not ssh_pid_alive and not ssh_running:
            try:
                ssh_pidfile.unlink()
            except OSError:
                pass
        return {"name": name, "running": running, "proxy": proxy, "netmode": read("netmode", "open"), "port": read("port"), "quota": int(quota), "quota_mode": quota_mode, "ssh_enabled": read("sshenabled", "off") == "on", "ssh_running": ssh_running, "ssh_port": ssh_port, "ssh_only": read("sshonly", "off") == "on"}

    @staticmethod
    def _terminal_descendants(root_pid):
        children = {}
        start_times = {}
        try:
            entries = list(Path("/proc").iterdir())
        except OSError:
            return []
        for entry in entries:
            if not entry.name.isdigit():
                continue
            try:
                raw = (entry / "stat").read_text(encoding="ascii")
                fields = raw[raw.rfind(")") + 2:].split()
                if len(fields) < 20:
                    continue
                pid = int(entry.name)
                ppid = int(fields[1])
                children.setdefault(ppid, []).append(pid)
                start_times[pid] = fields[19]
            except (OSError, ValueError, IndexError):
                continue
        ordered = []
        stack = [(int(root_pid), False)]
        while stack:
            pid, visited = stack.pop()
            if visited:
                if pid != root_pid:
                    ordered.append((pid, start_times.get(pid, "")))
                continue
            stack.append((pid, True))
            for child in children.get(pid, []):
                stack.append((child, False))
        return ordered

    @staticmethod
    def _terminal_session_members(session_id):
        members = []
        try:
            entries = list(Path("/proc").iterdir())
        except OSError:
            return members
        for entry in entries:
            if not entry.name.isdigit():
                continue
            try:
                raw = (entry / "stat").read_text(encoding="ascii")
                fields = raw[raw.rfind(")") + 2:].split()
                if len(fields) < 20:
                    continue
                pid = int(entry.name)
                sid = int(fields[3])
                if sid == int(session_id):
                    members.append((pid, fields[19]))
            except (OSError, ValueError, IndexError):
                continue
        return members

    @staticmethod
    def _signal_terminal_descendant(pid, start_time, sig):
        try:
            raw = (Path("/proc") / str(pid) / "stat").read_text(encoding="ascii")
            fields = raw[raw.rfind(")") + 2:].split()
            if len(fields) < 20 or (start_time and fields[19] != start_time):
                return
            os.kill(pid, sig)
        except (OSError, ValueError, IndexError):
            pass

    def close_terminal(self, terminal_id):
        term = self.terminals.pop(terminal_id, None)
        if not term:
            return
        proc = term.get("proc")
        if proc:
            leader_running = proc.poll() is None
            descendants = self._terminal_descendants(proc.pid) if leader_running else []
            members = self._terminal_session_members(proc.pid)
            targets = {pid: started for pid, started in descendants + members if pid != os.getpid() and (not leader_running or pid != proc.pid)}
            for pid, started in targets.items():
                self._signal_terminal_descendant(pid, started, signal.SIGTERM)
            if leader_running:
                try:
                    os.killpg(proc.pid, signal.SIGTERM)
                except (OSError, ProcessLookupError):
                    pass
                try:
                    proc.wait(timeout=1.2)
                except subprocess.TimeoutExpired:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except (OSError, ProcessLookupError):
                        pass
                    try:
                        proc.wait(timeout=1.0)
                    except (subprocess.TimeoutExpired, OSError):
                        pass
            for pid, started in targets.items():
                self._signal_terminal_descendant(pid, started, signal.SIGKILL)
        try:
            os.close(term["master"])
        except OSError:
            pass

    def close_user_terminals(self, owner):
        with self.lock:
            for tid, term in list(self.terminals.items()):
                if term.get("owner") == owner:
                    self.close_terminal(tid)

    def close_space_terminals(self, name):
        with self.lock:
            for tid, term in list(self.terminals.items()):
                if term.get("name") == name:
                    self.close_terminal(tid)

    def clean_sessions(self):
        now = time.time()
        with self.lock:
            for sid, session in list(self.sessions.items()):
                if now - session.get("last", now) > SESSION_TTL:
                    self.close_user_terminals(sid)
                    self.sessions.pop(sid, None)

STATE = None

class AdminServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def _archive_relpath(raw):
    if not isinstance(raw, str) or "\x00" in raw or "\\" in raw:
        raise ValueError("Archive contains an invalid path")
    if raw.startswith("/"):
        raise ValueError("Archive contains an absolute path")
    parts = [part for part in raw.split("/") if part not in ("", ".")]
    if not parts or any(part == ".." for part in parts):
        raise ValueError("Archive contains a path traversal entry")
    return "/".join(parts)


def _ensure_real_directories(root, parts):
    current = root
    for part in parts:
        current = current / part
        try:
            st = current.lstat()
            if not stat.S_ISDIR(st.st_mode):
                raise ValueError("Archive path traverses a non-directory entry")
        except FileNotFoundError:
            current.mkdir(mode=0o755)
    return current


def _symlink_stays_inside_rootfs(member_path, linkname, root_name):
    """Check a guest-rooted symlink without following it on the Termux host."""
    if not isinstance(linkname, str) or not linkname or "\x00" in linkname or "\\" in linkname:
        return False
    if linkname.startswith("/"):
        resolved = posixpath.normpath(posixpath.join(root_name, linkname.lstrip("/")))
    else:
        resolved = posixpath.normpath(posixpath.join(posixpath.dirname(member_path), linkname))
    return resolved.startswith(root_name + "/")


def extract_codespace_archive(archive_path, staging_dir, progress_callback=None, cancel_check=None):
    """Validate and extract the existing CLI .tar.gz format without following archive symlinks."""
    staging_dir = Path(staging_dir)
    if cancel_check:
        cancel_check()
    staging_dir.mkdir(mode=0o700, parents=True, exist_ok=False)
    with tarfile.open(archive_path, mode="r:gz") as tf:
        members = tf.getmembers()
        if cancel_check:
            cancel_check()
        if not members or len(members) > MAX_ARCHIVE_MEMBERS:
            raise ValueError("Archive is empty or contains too many entries")
        normalized = []
        roots = set()
        seen = set()
        metadata_member = None
        total_size = 0
        for member in members:
            if cancel_check:
                cancel_check()
            rel = _archive_relpath(member.name)
            if rel in seen:
                raise ValueError("Archive contains duplicate paths")
            seen.add(rel)
            if rel == "codespace.meta":
                if metadata_member is not None or not member.isreg() or member.size > 8192:
                    raise ValueError("Invalid codespace metadata entry")
                metadata_member = member
            else:
                roots.add(rel.split("/", 1)[0])
            if member.isreg():
                total_size += member.size
            elif not (member.isdir() or member.issym() or member.islnk()):
                raise ValueError("Archive contains an unsupported special file")
            normalized.append((member, rel))
        if metadata_member is None or len(roots) != 1:
            raise ValueError("This is not a TermuxCodeSpace export archive")
        original_name = next(iter(roots))
        if not NAME_RE.fullmatch(original_name):
            raise ValueError("Archive contains an invalid codespace name")
        if total_size > shutil.disk_usage(staging_dir.parent).free - 64 * 1024 * 1024:
            raise ValueError("Not enough free storage to extract this archive safely")

        meta_fp = tf.extractfile(metadata_member)
        if meta_fp is None:
            raise ValueError("Codespace metadata is unreadable")
        metadata_raw = meta_fp.read(8193)
        if len(metadata_raw) > 8192:
            raise ValueError("Codespace metadata is too large")
        metadata = {}
        for line in metadata_raw.decode("utf-8", "strict").splitlines():
            key, sep, value = line.partition("=")
            if sep and key in {"name", "port", "pass"}:
                metadata[key] = value
        if metadata.get("name") and not NAME_RE.fullmatch(metadata["name"]):
            raise ValueError("Codespace metadata contains an invalid name")
        if metadata.get("port") and (not metadata["port"].isdigit() or not 1 <= int(metadata["port"]) <= 65535):
            raise ValueError("Codespace metadata contains an invalid port")
        if metadata.get("pass") and not re.fullmatch(r"[A-Za-z0-9_-]{8,256}", metadata["pass"]):
            raise ValueError("Codespace metadata contains an invalid credential")

        if metadata.get("name") != original_name:
            raise ValueError("Codespace metadata name does not match the archive root")
        root_dir = staging_dir / original_name
        root_dir.mkdir(mode=0o755)
        meta_path = staging_dir / "codespace.meta"
        meta_path.write_bytes(metadata_raw)
        hardlinks = []
        extracted_size = 0
        directory_modes = [(root_dir, 0o755)]
        for member, rel in normalized:
            if cancel_check:
                cancel_check()
            if rel == "codespace.meta":
                continue
            parts = rel.split("/")
            if parts[0] != original_name:
                raise ValueError("Archive mixes multiple codespaces")
            if len(parts) == 2 and parts[1] in {".l2s", "data", "dev", "proc", "sys", "storage", "sdcard", "system", "system_ext", "apex", "vendor", "product", "odm", "linkerconfig"}:
                raise ValueError("Archive includes a host-bound directory excluded by the CLI export format")
            subparts = parts[1:]
            if not subparts:
                if not member.isdir():
                    raise ValueError("Codespace archive root must be a directory")
                directory_modes[0] = (root_dir, member.mode & 0o1777 or 0o755)
                continue
            parent = _ensure_real_directories(root_dir, subparts[:-1])
            target = parent / subparts[-1]
            if member.isdir():
                try:
                    existing = target.lstat()
                    if not stat.S_ISDIR(existing.st_mode):
                        raise ValueError("Archive directory conflicts with another entry")
                except FileNotFoundError:
                    target.mkdir(mode=member.mode & 0o777 or 0o755)
                directory_modes.append((target, member.mode & 0o1777 or 0o755))
            elif member.issym():
                if rel == original_name + "/usr/bin/sudo" and not _symlink_stays_inside_rootfs(rel, member.linkname, original_name):
                    raise ValueError("Archive has a sudo symlink that escapes its rootfs")
                if target.exists() or target.is_symlink():
                    raise ValueError("Archive contains duplicate filesystem entries")
                os.symlink(member.linkname, target)
            elif member.islnk():
                link_rel = _archive_relpath(member.linkname)
                if not link_rel.startswith(original_name + "/"):
                    raise ValueError("Archive hard link points outside the codespace")
                hardlinks.append((target, link_rel))
            elif member.isreg():
                source = tf.extractfile(member)
                if source is None:
                    raise ValueError("Archive file data is unreadable")
                flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
                fd = os.open(str(target), flags, member.mode & 0o777 or 0o600)
                with os.fdopen(fd, "wb") as out:
                    while True:
                        if cancel_check:
                            cancel_check()
                        chunk = source.read(1024 * 1024)
                        if not chunk:
                            break
                        out.write(chunk)
                        extracted_size += len(chunk)
                        if progress_callback:
                            progress_callback(extracted_size, total_size)
                try:
                    os.chmod(target, member.mode & 0o777)
                except OSError:
                    pass
        for target, link_rel in hardlinks:
            if cancel_check:
                cancel_check()
            source_parts = link_rel.split("/")[1:]
            source_parent = _ensure_real_directories(root_dir, source_parts[:-1])
            source = source_parent / source_parts[-1]
            try:
                st = source.lstat()
            except FileNotFoundError:
                raise ValueError("Archive hard-link target is missing")
            if not stat.S_ISREG(st.st_mode):
                raise ValueError("Archive hard-link target is not a regular file")
            if target.exists() or target.is_symlink():
                raise ValueError("Archive contains duplicate filesystem entries")
            os.link(source, target)
        # These directories are touched by prepare_codespace_rootfs and
        # write_codeserver_settings; reject links here to prevent writes escaping staging.
        for rel in ("etc", "usr", "root", "tmp", "dev", "proc", "sys", "run"):
            target = root_dir / rel
            if target.exists() or target.is_symlink():
                if not stat.S_ISDIR(target.lstat().st_mode):
                    raise ValueError("Archive has an unsafe rootfs directory: " + rel)
        for rel in ("root/.local", "root/.local/share", "root/.local/share/code-server", "root/.local/share/code-server/User", "root/.config", "root/.config/code-server", "usr/sbin", "usr/bin", "etc/apt"):
            target = root_dir / rel
            if target.exists() or target.is_symlink():
                if not stat.S_ISDIR(target.lstat().st_mode):
                    raise ValueError("Archive has an unsafe rootfs path: " + rel)
        # usr/bin/sudo may be a valid rootfs-local symlink in customized images.
        # Its target is checked during extraction, and the host-side finalizer
        # deliberately does not chmod through that symlink.
        for rel in ("etc/machine-id", "usr/sbin/policy-rc.d", "root/.local/share/code-server/User/settings.json", "root/.config/code-server/config.yaml"):
            target = root_dir / rel
            if target.is_symlink():
                raise ValueError("Archive has an unsafe rootfs file: " + rel)
        for target, mode in reversed(directory_modes):
            try:
                os.chmod(target, mode)
            except OSError:
                pass
        return original_name, metadata


class Handler(BaseHTTPRequestHandler):
    server_version = "TermuxCodeSpaceAdmin/1.0"
    sys_version = ""

    def log_message(self, fmt, *args):
        # Keep credentials and request payloads out of access logs.
        try:
            with open(STATE.meta / "admin.access.log", "a", encoding="utf-8") as f:
                f.write("[{}] {} {}\n".format(time.strftime("%Y-%m-%d %H:%M:%S"), self.client_address[0], fmt % args))
        except OSError:
            pass

    def security_headers(self):
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Permissions-Policy", "camera=(), microphone=(), geolocation=()")
        self.send_header("Cache-Control", "no-store")

    def send_json(self, status, obj, headers=None):
        raw = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.security_headers()
        if headers:
            for key, value in headers.items():
                self.send_header(key, value)
        self.end_headers()
        self.wfile.write(raw)

    def send_html(self):
        raw = HTML.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.security_headers()
        self.send_header("Content-Security-Policy", "default-src 'self'; style-src 'self' 'unsafe-inline' https://cdn.jsdelivr.net https://unpkg.com; script-src 'self' 'unsafe-inline' https://cdn.jsdelivr.net https://unpkg.com; img-src 'self' data:; connect-src 'self' ws: wss:; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'")
        self.end_headers()
        self.wfile.write(raw)

    def host_ok(self):
        host = self.headers.get("Host", "").strip().lower()
        if host in {f"localhost:{STATE.port}", f"127.0.0.1:{STATE.port}"}:
            return True
        # When bound to 0.0.0.0, accept only IPs actually discovered on this
        # device. This preserves Host-header protection without assuming wlan0.
        if host.count(":") != 1:
            return False
        host_ip, host_port = host.rsplit(":", 1)
        return host_port == str(STATE.port) and host_ip in STATE.allowed_hosts

    def cookie_sid(self):
        cookie = http.cookies.SimpleCookie()
        try:
            cookie.load(self.headers.get("Cookie", ""))
            return cookie.get("TCS_ADMIN_SID").value if cookie.get("TCS_ADMIN_SID") else ""
        except Exception:
            return ""

    def session(self):
        STATE.clean_sessions()
        sid = self.cookie_sid()
        with STATE.lock:
            data = STATE.sessions.get(sid)
            if data and data.get("ip") == self.client_address[0]:
                data["last"] = time.time()
                return sid, data
        return "", None

    def require_auth(self):
        sid, session = self.session()
        if not session:
            self.send_json(401, {"error": "Authentication required"})
            return None
        return sid, session

    def read_body(self):
        try:
            size = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            raise ValueError("Invalid Content-Length")
        if size < 0 or size > MAX_BODY:
            raise ValueError("Request body too large")
        raw = self.rfile.read(size)
        try:
            return json.loads(raw.decode("utf-8") or "{}")
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise ValueError("Invalid JSON body")

    def verify_csrf(self, session):
        token = self.headers.get("X-CSRF-Token", "")
        return bool(token) and hmac.compare_digest(token, session.get("csrf", ""))

    def ws_send_frame(self, opcode, payload=b""):
        if isinstance(payload, str):
            payload = payload.encode("utf-8")
        length = len(payload)
        head = bytearray([0x80 | (opcode & 0x0F)])
        if length < 126:
            head.append(length)
        elif length < 65536:
            head.append(126)
            head.extend(struct.pack("!H", length))
        else:
            head.append(127)
            head.extend(struct.pack("!Q", length))
        self.connection.sendall(bytes(head) + payload)

    def resize_terminal(self, term, cols, rows):
        cols = max(20, min(240, int(cols)))
        rows = max(5, min(100, int(rows)))
        fcntl.ioctl(term["master"], termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))

    def handle_terminal_websocket(self, parsed):
        # WebSocket authentication uses the existing HttpOnly session cookie plus
        # a strict Origin allowlist. This blocks cross-site WebSocket hijacking.
        sid, session = self.session()
        if not session:
            self.send_json(401, {"error": "Authentication required"})
            return
        origin = urllib.parse.urlsplit(self.headers.get("Origin", ""))
        origin_host = (origin.hostname or "").lower()
        allowed_origins = set(STATE.allowed_hosts) | {"localhost", "127.0.0.1"}
        if origin.scheme != STATE.public_protocol or origin_host not in allowed_origins or origin.port != STATE.origin_port:
            self.send_json(403, {"error": "WebSocket Origin rejected"})
            return
        if self.headers.get("Upgrade", "").lower() != "websocket" or "upgrade" not in self.headers.get("Connection", "").lower():
            self.send_json(426, {"error": "WebSocket upgrade required"}, {"Upgrade": "websocket"})
            return
        key = self.headers.get("Sec-WebSocket-Key", "")
        try:
            decoded_key = base64.b64decode(key, validate=True)
        except Exception:
            decoded_key = b""
        if len(decoded_key) != 16 or self.headers.get("Sec-WebSocket-Version") != "13":
            self.send_json(400, {"error": "Invalid WebSocket handshake"})
            return
        q = urllib.parse.parse_qs(parsed.query)
        tid = (q.get("id") or [""])[0]
        try:
            output_offset = max(0, int((q.get("offset") or [0])[0]))
        except (TypeError, ValueError):
            output_offset = 0
        with STATE.lock:
            term = STATE.terminals.get(tid)
            if not term or term.get("owner") != sid:
                self.send_json(404, {"error": "Terminal session not found"})
                return
        accept = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode("ascii")).digest()).decode("ascii")
        self.send_response(101, "Switching Protocols")
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", accept)
        self.end_headers()
        self.wfile.flush()
        self.close_connection = True
        sock = self.connection
        sock.settimeout(0.05)
        recv_buffer = bytearray()
        fragment_opcode = None
        fragment_payload = bytearray()
        try:
            while True:
                with STATE.lock:
                    current = STATE.terminals.get(tid)
                    if not current or current.get("owner") != sid:
                        break
                    base = current["base"]
                    output = current["output"]
                    exited = current["proc"].poll() is not None
                    master = current["master"]
                if output_offset < base:
                    output_offset = base
                start = max(0, output_offset - base)
                outgoing = output[start:]
                if outgoing:
                    self.ws_send_frame(2, outgoing.encode("utf-8", "replace"))
                    output_offset = base + len(output)
                if exited:
                    self.ws_send_frame(8, struct.pack("!H", 1000) + b"shell exited")
                    break
                try:
                    packet = sock.recv(65536)
                except socket.timeout:
                    continue
                if not packet:
                    break
                recv_buffer.extend(packet)
                while len(recv_buffer) >= 2:
                    b1, b2 = recv_buffer[0], recv_buffer[1]
                    fin = bool(b1 & 0x80)
                    opcode = b1 & 0x0F
                    masked = bool(b2 & 0x80)
                    length = b2 & 0x7F
                    pos = 2
                    if length == 126:
                        if len(recv_buffer) < 4: break
                        length = struct.unpack("!H", recv_buffer[2:4])[0]; pos = 4
                    elif length == 127:
                        if len(recv_buffer) < 10: break
                        length = struct.unpack("!Q", recv_buffer[2:10])[0]; pos = 10
                    if length > 1024 * 1024:
                        self.ws_send_frame(8, struct.pack("!H", 1009) + b"frame too large")
                        return
                    if not masked:
                        self.ws_send_frame(8, struct.pack("!H", 1002) + b"client frame must be masked")
                        return
                    if len(recv_buffer) < pos + 4 + length: break
                    mask = recv_buffer[pos:pos + 4]; pos += 4
                    payload = bytes(value ^ mask[i % 4] for i, value in enumerate(recv_buffer[pos:pos + length]))
                    del recv_buffer[:pos + length]
                    if opcode == 8:
                        try: self.ws_send_frame(8, payload[:125])
                        except OSError: pass
                        return
                    if opcode == 9:
                        self.ws_send_frame(10, payload[:125])
                        continue
                    if opcode == 10:
                        continue
                    if opcode in (1, 2):
                        if fragment_opcode is not None:
                            self.ws_send_frame(8, struct.pack("!H", 1002) + b"nested fragment")
                            return
                        if not fin:
                            fragment_opcode = opcode
                            fragment_payload.extend(payload)
                            continue
                    elif opcode == 0:
                        if fragment_opcode is None:
                            self.ws_send_frame(8, struct.pack("!H", 1002) + b"unexpected continuation")
                            return
                        fragment_payload.extend(payload)
                        if len(fragment_payload) > 1024 * 1024:
                            self.ws_send_frame(8, struct.pack("!H", 1009) + b"message too large")
                            return
                        if not fin:
                            continue
                        opcode = fragment_opcode
                        payload = bytes(fragment_payload)
                        fragment_opcode = None
                        fragment_payload.clear()
                    else:
                        self.ws_send_frame(8, struct.pack("!H", 1003) + b"unsupported opcode")
                        return
                    if opcode == 1:
                        try:
                            message = payload.decode("utf-8")
                            control = json.loads(message)
                        except (UnicodeDecodeError, json.JSONDecodeError):
                            control = None
                        if isinstance(control, dict) and control.get("type") == "resize":
                            try:
                                with STATE.lock:
                                    current = STATE.terminals.get(tid)
                                    if current and current.get("owner") == sid:
                                        self.resize_terminal(current, control.get("cols", 80), control.get("rows", 24))
                            except (ValueError, OSError, TypeError):
                                pass
                            continue
                    if payload:
                        with STATE.lock:
                            current = STATE.terminals.get(tid)
                            if not current or current.get("owner") != sid:
                                return
                            view = memoryview(payload)
                            while view:
                                written = os.write(current["master"], view)
                                view = view[written:]
        except (OSError, ValueError, socket.timeout):
            pass

    def handle_import_upload(self):
        auth = self.require_auth()
        if not auth:
            return
        if not self.verify_csrf(auth[1]):
            self.send_json(403, {"error": "Invalid CSRF token"})
            return
        name = self.headers.get("X-Codespace-Name", "").strip()
        content_type = self.headers.get("Content-Type", "").split(";", 1)[0].strip().lower()
        transfer_id = self.headers.get("X-Transfer-ID", "")
        if not re.fullmatch(r"[a-f0-9]{24}", transfer_id):
            transfer_id = secrets.token_hex(12)
        if not NAME_RE.fullmatch(name):
            self.send_json(400, {"error": "Choose a name using 1–48 letters, numbers, underscores or hyphens."})
            return
        if content_type not in {"application/gzip", "application/x-gzip", "application/octet-stream"}:
            self.send_json(415, {"error": "Upload a .tar.gz or .tgz archive."})
            return
        try:
            size = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            size = 0
        if size <= 0 or size > MAX_IMPORT_BYTES:
            self.send_json(413, {"error": "Archive size is invalid or exceeds the 4 GiB upload limit."})
            return
        if not STATE.import_name_available(name):
            self.send_json(409, {"error": "A codespace or saved metadata with that name already exists."})
            return
        if not STATE.archive_lock.acquire(blocking=False):
            self.send_json(409, {"error": "Another import or export is already running."})
            return
        temp_dir = None
        STATE.add_transfer({"id": transfer_id, "type": "import", "name": name, "status": "running", "stage": "uploading", "stage_label": "Uploading archive", "progress": 0, "bytes_done": 0, "bytes_total": size, "created": time.time(), "updated": time.time()})
        STATE.set_transfer_socket(transfer_id, self.connection)
        try:
            STATE.check_transfer_cancelled(transfer_id)
            free = shutil.disk_usage(STATE.base).free
            if size > free - 64 * 1024 * 1024:
                raise ValueError("Not enough free storage for this upload.")
            temp_dir = Path(tempfile.mkdtemp(prefix=".admin-import-", dir=str(STATE.base)))
            archive = temp_dir / "upload.tar.gz"
            remaining = size
            uploaded = 0
            self.connection.settimeout(300)
            with archive.open("xb") as output:
                while remaining:
                    STATE.check_transfer_cancelled(transfer_id)
                    chunk = self.rfile.read(min(1024 * 1024, remaining))
                    if not chunk:
                        STATE.check_transfer_cancelled(transfer_id)
                        raise ValueError("Upload ended before the full archive arrived")
                    output.write(chunk)
                    uploaded += len(chunk)
                    remaining -= len(chunk)
                    STATE.update_transfer(transfer_id, bytes_done=uploaded, progress=min(60, int(uploaded * 60 / size)), stage="uploading", stage_label="Uploading archive")
            STATE.set_transfer_socket(transfer_id, None)
            STATE.check_transfer_cancelled(transfer_id)
            STATE.update_transfer(transfer_id, stage="validating", stage_label="Validating archive", progress=63)
            def extraction_progress(done, total):
                STATE.check_transfer_cancelled(transfer_id)
                pct = 92 if total <= 0 else 64 + int(28 * min(1, done / total))
                STATE.update_transfer(transfer_id, stage="extracting", stage_label="Validating and extracting files", progress=pct, extract_done=done, extract_total=total)
            original_name, metadata = extract_codespace_archive(archive, temp_dir / "extract", extraction_progress, lambda: STATE.check_transfer_cancelled(transfer_id))
            STATE.check_transfer_cancelled(transfer_id)
            if not STATE.import_name_available(name):
                raise ValueError("A codespace with that name already exists.")
            STATE.update_transfer(transfer_id, stage="finalizing", stage_label="Finalizing imported codespace", progress=95)
            STATE.run_action_for_transfer(transfer_id, "import-staged", str(temp_dir / "extract"), name, timeout=3600)
            STATE.check_transfer_cancelled(transfer_id)
            port_file = STATE.meta / f"{name}.port"
            port = port_file.read_text(encoding="utf-8").strip() if port_file.exists() else ""
            STATE.complete_transfer(transfer_id, status="complete", stage="complete", stage_label="Import complete", progress=100, bytes_done=size)
            try:
                self.send_json(200, {"ok": True, "name": name, "original_name": original_name, "port": port, "message": "Codespace imported. Its archived password was preserved."})
            except OSError:
                pass
        except (TransferCancelled, OSError, ValueError, tarfile.TarError, RuntimeError, UnicodeError, EOFError, zlib.error) as exc:
            if STATE.transfer_cancelled(transfer_id) or isinstance(exc, TransferCancelled):
                with STATE.lock:
                    current_task = STATE.transfer_tasks.get(transfer_id, {})
                    finalization_started = current_task.get("stage") == "finalizing"
                if finalization_started:
                    STATE.cleanup_partial_import(name)
                STATE.update_transfer(transfer_id, status="cancelled", stage="cancelled", stage_label="Import cancelled · temporary files removed", error="")
                try:
                    self.send_json(409, {"error": "Import cancelled"})
                except OSError:
                    pass
            else:
                with STATE.lock:
                    current_task = STATE.transfer_tasks.get(transfer_id, {})
                    finalization_started = current_task.get("stage") == "finalizing"
                if finalization_started:
                    STATE.cleanup_partial_import(name)
                STATE.update_transfer(transfer_id, status="failed", stage="failed", stage_label="Import failed", error=str(exc)[:700])
                try:
                    self.send_json(400, {"error": str(exc)[:700]})
                except OSError:
                    pass
        finally:
            STATE.set_transfer_socket(transfer_id, None)
            STATE.clear_transfer_process(transfer_id)
            if temp_dir is not None:
                shutil.rmtree(temp_dir, ignore_errors=True)
            STATE.remove_transfer_control(transfer_id)
            STATE.archive_lock.release()

    def do_GET(self):
        if not self.host_ok():
            self.send_json(421, {"error": "Invalid Host header"})
            return
        parsed = urllib.parse.urlsplit(self.path)
        if parsed.path == "/ws/terminal":
            self.handle_terminal_websocket(parsed)
            return
        if parsed.path == "/":
            self.send_html()
            return
        if parsed.path == "/api/session":
            _, s = self.session()
            self.send_json(200, {"authenticated": bool(s), "csrf": s["csrf"] if s else ""})
            return
        auth = self.require_auth()
        if not auth:
            return
        if parsed.path == "/api/action/jobs":
            self.send_json(200, {"jobs": STATE.list_action_jobs(auth[0])})
            return
        if parsed.path == "/api/action/status":
            q = urllib.parse.parse_qs(parsed.query)
            job_id = (q.get("id") or [""])[0]
            if not re.fullmatch(r"[a-f0-9]{24}", job_id):
                self.send_json(400, {"error": "Invalid action identifier"})
                return
            job = STATE.get_action_job(auth[0], job_id)
            if not job:
                self.send_json(404, {"error": "Action not found or no longer available"})
                return
            self.send_json(200, job)
            return
        if parsed.path == "/api/state":
            spaces = [STATE.space_state(n) for n in STATE.names()]
            self.send_json(200, {"spaces": spaces, "view_hosts": STATE.view_hosts})
            return
        if parsed.path == "/api/ssh-info":
            q = urllib.parse.parse_qs(parsed.query)
            name = (q.get("name") or [""])[0]
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            state = STATE.space_state(name)
            if not state.get("ssh_enabled"):
                self.send_json(409, {"error": "SSH sharing is disabled for this codespace"})
                return
            password_file = STATE.meta / f"{name}.sshpass"
            try:
                password = password_file.read_text(encoding="utf-8").strip()
            except OSError:
                password = ""
            port = state.get("ssh_port", "")
            if not password or not port:
                self.send_json(409, {"error": "SSH credentials or the reserved port are missing. Disable and re-enable SSH sharing."})
                return
            saved_bind = ""
            try:
                saved_bind = (STATE.meta / f"{name}.sshbindip").read_text(encoding="utf-8").strip()
            except OSError:
                pass
            fallback_hosts = [h for h in STATE.view_hosts if re.fullmatch(r"[0-9.]{7,15}", h)]
            host = saved_bind if re.fullmatch(r"[0-9.]{7,15}", saved_bind) else (fallback_hosts[0] if fallback_hosts else "127.0.0.1")
            # sshd listens on 0.0.0.0; this concrete address is only the client connection target.
            self.send_json(200, {"name": name, "host": host, "hosts": [host], "bind_address": "0.0.0.0", "port": int(port), "user": "root", "password": password, "running": state.get("ssh_running", False), "ssh_only": state.get("ssh_only", False), "web_running": state.get("running", False)})
            return
        if parsed.path == "/api/transfers":
            with STATE.lock:
                tasks = [dict(task) for task in STATE.transfer_tasks.values()]
            tasks.sort(key=lambda item: float(item.get("created", 0)), reverse=True)
            self.send_json(200, {"tasks": tasks[:60], "exports": STATE.list_exports()})
            return
        if parsed.path == "/api/exports/download":
            q = urllib.parse.parse_qs(parsed.query)
            export_id = (q.get("id") or [""])[0]
            transfer_id = (q.get("transfer_id") or [""])[0]
            if not re.fullmatch(r"[a-f0-9]{24}", export_id) or not re.fullmatch(r"[a-f0-9]{24}", transfer_id):
                self.send_json(400, {"error": "Invalid export or transfer identifier"})
                return
            archive = STATE.export_dir / (export_id + ".tar.gz")
            try:
                meta = json.loads((STATE.export_dir / (export_id + ".json")).read_text(encoding="utf-8"))
                if meta.get("status") != "complete" or not archive.is_file() or archive.is_symlink():
                    raise FileNotFoundError
                size = archive.stat().st_size
                name = str(meta.get("name", "codespace"))
                if not NAME_RE.fullmatch(name):
                    raise FileNotFoundError
            except FileNotFoundError:
                self.send_json(404, {"error": "Saved export not found"})
                return
            except (OSError, ValueError, json.JSONDecodeError):
                self.send_json(500, {"error": "Could not read saved export"})
                return
            task = {"id": transfer_id, "type": "download", "export_id": export_id, "name": name, "status": "running", "stage": "downloading", "stage_label": "Sending archive to browser", "progress": 0, "bytes_done": 0, "bytes_total": size, "created": time.time(), "updated": time.time()}
            STATE.add_transfer(task)
            self.send_response(200)
            self.send_header("Content-Type", "application/gzip")
            self.send_header("Content-Length", str(size))
            self.send_header("Content-Disposition", f'attachment; filename="{name}.tar.gz"')
            self.security_headers()
            self.end_headers()
            sent = 0
            try:
                with archive.open("rb") as source:
                    while True:
                        chunk = source.read(1024 * 1024)
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                        sent += len(chunk)
                        STATE.update_transfer(transfer_id, bytes_done=sent, progress=min(99, int(sent * 100 / size)), stage="downloading", stage_label="Sending archive to browser")
                STATE.update_transfer(transfer_id, status="complete", stage="complete", stage_label="Download sent to browser", progress=100, bytes_done=size)
            except (OSError, BrokenPipeError) as exc:
                STATE.update_transfer(transfer_id, status="failed", stage="failed", stage_label="Browser download interrupted", error=str(exc)[:300])
            return
        if parsed.path == "/api/policy":
            q = urllib.parse.parse_qs(parsed.query)
            name = (q.get("name") or [""])[0]
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            def read_lines(suffix):
                try:
                    return [line.strip() for line in (STATE.meta / f"{name}.{suffix}").read_text(encoding="utf-8", errors="replace").splitlines() if line.strip()]
                except OSError:
                    return []
            mode = "open"
            try:
                mode = (STATE.meta / f"{name}.netmode").read_text(encoding="utf-8").strip()
            except OSError:
                pass
            if mode not in {"open", "restricted"}:
                mode = "open"
            self.send_json(200, {"name": name, "mode": mode, "blocked": read_lines("blocklist"), "allowed": read_lines("allowlist")})
            return
        if parsed.path == "/api/logs":
            q = urllib.parse.parse_qs(parsed.query)
            name = (q.get("name") or [""])[0]
            category = (q.get("type") or ["all"])[0]
            try:
                limit = max(1, min(500, int((q.get("limit") or [250])[0])))
            except ValueError:
                limit = 250
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return

            log_map = {
                "proxy": [("Proxy traffic", f"{name}.netlog"), ("Proxy runtime", f"{name}.proxy.log")],
                "ssh": [("SSH daemon", f"{name}.ssh.log")],
                "codespace": [("Codespace / code-server", f"{name}.log")],
                "file-explorer": [("File Explorer PHP", f"{name}.fm.log"), ("File Explorer transport", f"{name}.fmproxy.log")],
                "quota": [("Quota manager", f"{name}.quota.log")],
            }
            if category == "all":
                selected = sum(log_map.values(), [])
            elif category == "ssh-auth":
                selected = [("SSH login attempts (filtered from SSH daemon log)", f"{name}.ssh.log")]
            elif category in log_map:
                selected = log_map[category]
            else:
                self.send_json(400, {"error": "Unknown log category"})
                return

            auth_pattern = re.compile(
                r"(failed password|accepted password|invalid user|authentication failure|"
                r"maximum authentication attempts|disconnected from authenticating user|"
                r"connection closed by authenticating user|break-in attempt|userauth)",
                re.IGNORECASE,
            )
            combined = []
            paths = []
            for label, filename in selected:
                log_path = STATE.meta / filename
                paths.append({"label": label, "path": str(log_path), "exists": log_path.is_file()})
                try:
                    with log_path.open("r", encoding="utf-8", errors="replace") as handle:
                        if category == "ssh-auth":
                            source_lines = deque((line for line in handle if auth_pattern.search(line)), maxlen=limit)
                        else:
                            source_lines = deque(handle, maxlen=limit)
                except OSError:
                    source_lines = deque()
                if category == "all":
                    combined.extend(f"[{label}] {line.rstrip()}\n" for line in source_lines)
                else:
                    combined.extend(source_lines)
            content = "".join(combined)
            state = STATE.space_state(name)
            self.send_json(200, {
                "lines": content,
                "proxy": state["proxy"],
                "category": category,
                "paths": paths,
                "ssh_running": state.get("ssh_running", False),
                "message": "No matching SSH login attempts recorded yet." if category == "ssh-auth" and not content else "",
            })
            return
        if parsed.path == "/api/terminal/list":
            with STATE.lock:
                sessions = [
                    {"id": tid, "name": term.get("name", ""), "started": term.get("started", 0), "closed": term["proc"].poll() is not None}
                    for tid, term in STATE.terminals.items() if term.get("owner") == auth[0]
                ]
            sessions.sort(key=lambda item: float(item.get("started", 0)))
            self.send_json(200, {"sessions": sessions})
            return
        if parsed.path == "/api/terminal/poll":
            q = urllib.parse.parse_qs(parsed.query)
            tid = (q.get("id") or [""])[0]
            try:
                offset = max(0, int((q.get("offset") or [0])[0]))
            except ValueError:
                offset = 0
            with STATE.lock:
                term = STATE.terminals.get(tid)
                if not term or term.get("owner") != auth[0]:
                    self.send_json(404, {"error": "Terminal session not found"})
                    return
                base = term["base"]
                data = term["output"]
                if offset < base:
                    offset = base
                start = max(0, offset - base)
                chunk = data[start:]
                next_offset = base + len(data)
                closed = term["proc"].poll() is not None
            self.send_json(200, {"output": chunk, "next": next_offset, "closed": closed})
            return
        self.send_json(404, {"error": "Not found"})

    def do_POST(self):
        if not self.host_ok():
            self.send_json(421, {"error": "Invalid Host header"})
            return
        parsed = urllib.parse.urlsplit(self.path)
        if parsed.path == "/api/import":
            self.handle_import_upload()
            return
        try:
            body = self.read_body()
        except ValueError as exc:
            self.send_json(400, {"error": str(exc)})
            return
        if not isinstance(body, dict):
            self.send_json(400, {"error": "JSON object required"})
            return

        if parsed.path == "/api/login":
            client = self.client_address[0]
            now = time.time()
            count, until = STATE.failures.get(client, (0, 0))
            if now < until:
                self.send_json(429, {"error": "Too many attempts. Wait before trying again."})
                return
            supplied = str(body.get("password", ""))
            stored = STATE.password()
            ok = bool(stored) and hmac.compare_digest(supplied.encode(), stored.encode())
            if not ok:
                count += 1
                STATE.failures[client] = (0, now + 60) if count >= 5 else (count, 0)
                self.send_json(401, {"error": "Invalid credential"})
                return
            STATE.failures.pop(client, None)
            sid = secrets.token_urlsafe(32)
            csrf = secrets.token_urlsafe(32)
            with STATE.lock:
                STATE.sessions[sid] = {"csrf": csrf, "last": now, "ip": client}
            cookie = "TCS_ADMIN_SID={}; Path=/; HttpOnly; SameSite=Strict; Max-Age={}".format(sid, SESSION_TTL)
            if STATE.secure_cookies:
                cookie += "; Secure"
            self.send_json(200, {"ok": True, "csrf": csrf}, {"Set-Cookie": cookie})
            return

        auth = self.require_auth()
        if not auth:
            return
        if not self.verify_csrf(auth[1]):
            self.send_json(403, {"error": "Invalid CSRF token"})
            return

        if parsed.path == "/api/file-explorer":
            name = str(body.get("name", ""))
            scheme = str(body.get("scheme", "https")).lower()
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            if scheme not in {"http", "https"}:
                self.send_json(400, {"error": "File Explorer transport must be http or https"})
                return
            try:
                scheme_file = STATE.meta / f"{name}.fm.scheme"
                scheme_file.write_text(scheme + "\n", encoding="utf-8")
                try:
                    os.chmod(scheme_file, 0o600)
                except OSError:
                    pass
                STATE.run_action("filemanager-start", name, timeout=120)
                url_file = STATE.meta / f"{name}.fm.url"
                url = url_file.read_text(encoding="utf-8").strip() if url_file.is_file() else ""
                if not url.startswith(("http://", "https://")):
                    raise RuntimeError("The File Explorer started without a valid network URL. Check the codespace file-manager log.")
                fingerprint_file = STATE.meta / f"{name}.fm.fingerprint"
                fingerprint = fingerprint_file.read_text(encoding="utf-8").strip() if fingerprint_file.is_file() else ""
                auth_file = STATE.meta / f"{name}.fm.auth"
                file_auth = auth_file.read_text(encoding="utf-8").strip() if auth_file.is_file() else "code-server"
                self.send_json(200, {"ok": True, "name": name, "url": url, "fingerprint": fingerprint, "auth": file_auth, "message": "File Explorer is ready."})
            except (RuntimeError, OSError, ValueError) as exc:
                log_paths = [str(STATE.meta / f"{name}.fm.log"), str(STATE.meta / f"{name}.fmproxy.log")]
                self.send_json(400, {"error": (str(exc) + "\nFile Explorer logs: " + " | ".join(log_paths))[:1200]})
            return

        if parsed.path == "/api/transfer/cancel":
            transfer_id = str(body.get("id", ""))
            if not re.fullmatch(r"[a-f0-9]{24}", transfer_id):
                self.send_json(400, {"error": "Invalid transfer identifier"})
                return
            ok, message = STATE.cancel_transfer(transfer_id)
            if not ok:
                self.send_json(409, {"error": message})
                return
            self.send_json(202, {"ok": True, "id": transfer_id, "status": "cancelling", "message": message})
            return

        if parsed.path == "/api/transfer/delete-failed-import":
            transfer_id = str(body.get("id", ""))
            if not re.fullmatch(r"[a-f0-9]{24}", transfer_id):
                self.send_json(400, {"error": "Invalid transfer identifier"})
                return
            ok, message = STATE.delete_failed_import(transfer_id)
            if not ok:
                self.send_json(409, {"error": message})
                return
            self.send_json(200, {"ok": True, "id": transfer_id, "message": message})
            return

        if parsed.path == "/api/exports/delete-all":
            result = STATE.delete_all_exports()
            self.send_json(200, {"ok": True, **result})
            return

        if parsed.path == "/api/export":
            name = str(body.get("name", ""))
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            if not STATE.archive_lock.acquire(blocking=False):
                self.send_json(409, {"error": "Another import or export is already running."})
                return
            export_id = secrets.token_hex(12)
            filename = name + ".tar.gz"
            archive = STATE.export_dir / (export_id + ".tar.gz")
            task = {"id": export_id, "type": "export", "name": name, "filename": filename, "status": "running", "stage": "queued", "stage_label": "Queued for export", "progress": 1, "bytes_written": 0, "size_bytes": 0, "created": time.time(), "updated": time.time(), "error": ""}
            STATE.add_transfer(task)
            STATE.save_export_meta(task)
            worker = threading.Thread(target=STATE.run_export_job, args=(export_id, name, archive, filename), daemon=True)
            worker.start()
            self.send_json(202, {"ok": True, "id": export_id, "name": name, "status": "running"})
            return

        if parsed.path == "/api/logout":
            STATE.close_user_terminals(auth[0])
            with STATE.lock:
                STATE.sessions.pop(auth[0], None)
            clear_cookie = "TCS_ADMIN_SID=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0" + ("; Secure" if STATE.secure_cookies else "")
            self.send_json(200, {"ok": True}, {"Set-Cookie": clear_cookie})
            return

        if parsed.path == "/api/reveal-credential":
            name = str(body.get("name", ""))
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            credential_file = STATE.meta / f"{name}.pass"
            try:
                password = credential_file.read_text(encoding="utf-8").strip()
            except OSError:
                self.send_json(404, {"error": "No stored credential found for this codespace"})
                return
            if not password:
                self.send_json(404, {"error": "Stored credential is empty"})
                return
            self.send_json(200, {"ok": True, "name": name, "password": password})
            return

        if parsed.path == "/api/domain-policy":
            name = str(body.get("name", ""))
            operation = str(body.get("operation", ""))
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            try:
                if operation == "mode":
                    mode = str(body.get("mode", ""))
                    if mode not in {"open", "restricted"}:
                        raise ValueError("Mode must be open or restricted")
                    STATE.run_action("restrict", name, mode)
                elif operation in {"block-add", "allow-add"}:
                    domain = str(body.get("domain", "")).strip()
                    if not domain or len(domain) > 253:
                        raise ValueError("Enter a valid domain name")
                    kind = "block" if operation.startswith("block-") else "allow"
                    STATE.run_action("domain-rule", name, "add", kind, domain)
                elif operation in {"block-remove", "allow-remove"}:
                    try:
                        index = int(body.get("index", -1))
                    except (TypeError, ValueError):
                        raise ValueError("Invalid domain-list entry")
                    if index < 0 or index > 10000:
                        raise ValueError("Invalid domain-list entry")
                    kind = "block" if operation.startswith("block-") else "allow"
                    STATE.run_action("domain-rule", name, "remove", kind, index + 1)
                else:
                    raise ValueError("Unsupported domain-policy operation")
                self.send_json(200, {"ok": True, "message": "Domain policy updated"})
                return
            except (RuntimeError, ValueError, OSError) as exc:
                self.send_json(400, {"error": str(exc)})
                return

        if parsed.path == "/api/action":
            action = str(body.get("action", ""))
            name = str(body.get("name", ""))
            if action not in {"create", "delete", "start", "stop", "revoke", "proxy", "restrict", "quota", "ssh-enable", "ssh-only", "ssh-disable"}:
                self.send_json(400, {"error": "Unsupported action"})
                return
            if action == "create":
                if not NAME_RE.fullmatch(name):
                    self.send_json(400, {"error": "Use 1–48 letters, numbers, underscores or hyphens."})
                    return
                if STATE.import_name_reserved(name):
                    self.send_json(409, {"error": "An import for that codespace name is already running."})
                    return
                if (STATE.spaces / name).exists():
                    self.send_json(409, {"error": "That codespace already exists."})
                    return
                try:
                    quota = int(body.get("quota", 0))
                except (TypeError, ValueError):
                    self.send_json(400, {"error": "Quota must be a whole number."})
                    return
                if quota < 0 or quota > 100000:
                    self.send_json(400, {"error": "Quota must be between 0 and 100000 MB."})
                    return
                values = (quota,)
                timeout = 1800
            else:
                if not STATE.valid_name(name):
                    self.send_json(400, {"error": "Unknown codespace"})
                    return
                if action == "proxy":
                    desired = str(body.get("enabled", ""))
                    if desired not in {"on", "off"}:
                        self.send_json(400, {"error": "Proxy state must be on or off"})
                        return
                    values, timeout = (desired,), 240
                elif action == "restrict":
                    mode = str(body.get("mode", ""))
                    if mode not in {"open", "restricted"}:
                        self.send_json(400, {"error": "Network mode must be open or restricted"})
                        return
                    values, timeout = (mode,), 1800
                elif action == "quota":
                    try:
                        quota = int(body.get("quota", 0))
                    except (TypeError, ValueError):
                        self.send_json(400, {"error": "Quota must be a whole number"})
                        return
                    mode = str(body.get("mode", "soft"))
                    if quota < 0 or quota > 100000 or mode not in {"soft", "hard"}:
                        self.send_json(400, {"error": "Invalid quota settings"})
                        return
                    values, timeout = (quota, mode), 900
                elif action in {"ssh-enable", "ssh-only", "ssh-disable"}:
                    values = ()
                    timeout = 900 if action in {"ssh-enable", "ssh-only"} else 120
                else:
                    values = ()
                    timeout = {"start": 240, "stop": 90, "delete": 1800, "revoke": 240}[action]
            job = STATE.start_action_job(auth[0], action, name, values, timeout)
            if not job:
                self.send_json(409, {"error": f"Another operation for '{name}' is already running."})
                return
            self.send_json(202, {"ok": True, **job})
            return

        if parsed.path == "/api/revoke-admin":
            new_password = secrets.token_urlsafe(36)
            tmp = STATE.password_file.with_suffix(".tmp")
            fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.write(new_password + "\n")
            os.chmod(tmp, 0o600)
            os.replace(tmp, STATE.password_file)
            with STATE.lock:
                for tid in list(STATE.terminals):
                    STATE.close_terminal(tid)
                STATE.sessions.clear()
            clear_cookie = "TCS_ADMIN_SID=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0" + ("; Secure" if STATE.secure_cookies else "")
            self.send_json(200, {"ok": True, "password": new_password}, {"Set-Cookie": clear_cookie})
            return

        if parsed.path == "/api/terminal/start":
            name = str(body.get("name", ""))
            if not STATE.valid_name(name):
                self.send_json(400, {"error": "Unknown codespace"})
                return
            with STATE.lock:
                if len(STATE.terminals) >= MAX_TERMINALS:
                    self.send_json(429, {"error": "Terminal session limit reached (8)"})
                    return
            try:
                STATE.run_action("prepare-terminal", name, timeout=90)
                rootfs = STATE.spaces / name
                proxy_on = (STATE.meta / f"{name}.proxyenabled").read_text().strip() == "on"
                env = os.environ.copy()
                env.pop("LD_PRELOAD", None)
                env.update({"HOME": "/root", "USER": "root", "SHELL": "/bin/bash", "TERM": "xterm-256color", "LANG": "C.UTF-8", "PROOT_L2S_DIR": str(rootfs / ".l2s"), "PATH": "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"})
                env.pop("http_proxy", None); env.pop("https_proxy", None); env.pop("HTTP_PROXY", None); env.pop("HTTPS_PROXY", None)
                if proxy_on:
                    port = (STATE.meta / f"{name}.proxyport").read_text().strip()
                    for key in ("http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY"):
                        env[key] = f"http://127.0.0.1:{port}"
                    env["no_proxy"] = "localhost,127.0.0.1,::1"
                    env["NO_PROXY"] = env["no_proxy"]
                os.makedirs(str(Path(STATE.prefix) / "tmp"), exist_ok=True)
                cols = max(40, min(240, int(body.get("cols", 100))))
                rows = max(10, min(80, int(body.get("rows", 28))))
                master, slave = pty.openpty()
                fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))
                cmd = [STATE.proot, "--kill-on-exit", "--link2symlink", "--sysvipc", "-L", "--change-id=0:0", "--kernel-release=6.17.0-PRoot-Distro", f"--rootfs={rootfs}", "--cwd=/root", "--bind=/dev", "--bind=/proc", "--bind=/sys", "--bind=/dev/urandom:/dev/random", f"--bind={rootfs}/tmp:/dev/shm", f"--bind={STATE.prefix}/tmp:/tmp", "/bin/bash", "--login", "-i"]
                proc = subprocess.Popen(cmd, stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True, start_new_session=True)
                os.close(slave)
                tid = secrets.token_urlsafe(18)
                term = {"id": tid, "owner": auth[0], "name": name, "proc": proc, "master": master, "output": "", "base": 0, "decoder": codecs.getincrementaldecoder("utf-8")("replace"), "started": time.time()}
                with STATE.lock:
                    STATE.terminals[tid] = term
                threading.Thread(target=terminal_reader, args=(STATE, tid), daemon=True).start()
                self.send_json(200, {"id": tid, "name": name})
            except Exception as exc:
                self.send_json(500, {"error": "Could not open terminal: " + str(exc)[:500]})
            return

        if parsed.path == "/api/terminal/input":
            tid = str(body.get("id", ""))
            data = str(body.get("data", ""))
            if len(data) > 16384:
                self.send_json(400, {"error": "Input too large"})
                return
            with STATE.lock:
                term = STATE.terminals.get(tid)
                if not term or term.get("owner") != auth[0]:
                    self.send_json(404, {"error": "Terminal session not found"})
                    return
                try:
                    os.write(term["master"], data.encode("utf-8", "replace"))
                except OSError:
                    self.send_json(410, {"error": "Terminal is closed"})
                    return
            self.send_json(200, {"ok": True})
            return

        if parsed.path == "/api/terminal/resize":
            tid = str(body.get("id", ""))
            try:
                cols = int(body.get("cols", 80)); rows = int(body.get("rows", 24))
            except (TypeError, ValueError):
                self.send_json(400, {"error": "Invalid terminal dimensions"})
                return
            with STATE.lock:
                term = STATE.terminals.get(tid)
                if not term or term.get("owner") != auth[0]:
                    self.send_json(404, {"error": "Terminal session not found"})
                    return
                try:
                    self.resize_terminal(term, cols, rows)
                except OSError:
                    self.send_json(410, {"error": "Terminal is closed"})
                    return
            self.send_json(200, {"ok": True, "cols": max(20, min(240, cols)), "rows": max(5, min(100, rows))})
            return

        if parsed.path == "/api/terminal/stop":
            tid = str(body.get("id", ""))
            with STATE.lock:
                term = STATE.terminals.get(tid)
                if not term or term.get("owner") != auth[0]:
                    self.send_json(404, {"error": "Terminal session not found"})
                    return
                STATE.close_terminal(tid)
            self.send_json(200, {"ok": True})
            return

        self.send_json(404, {"error": "Not found"})

    def do_HEAD(self):
        if not self.host_ok():
            self.send_response(421); self.end_headers(); return
        self.send_response(200); self.end_headers()

    def do_OPTIONS(self):
        self.send_json(405, {"error": "Method not allowed"})


def terminal_reader(state, tid):
    while True:
        with state.lock:
            term = state.terminals.get(tid)
            if not term:
                return
            fd = term["master"]
            proc = term["proc"]
        try:
            chunk = os.read(fd, 4096)
            if not chunk:
                break
            with state.lock:
                current = state.terminals.get(tid)
                if not current:
                    return
                text = current["decoder"].decode(chunk, final=False)
                current["output"] += text
                if len(current["output"]) > TERMINAL_BUFFER_LIMIT:
                    drop = len(current["output"]) - TERMINAL_BUFFER_LIMIT
                    current["output"] = current["output"][drop:]
                    current["base"] += drop
        except OSError:
            break
    # Flush any final partial UTF-8 sequence before the browser observes process exit.
    try:
        with state.lock:
            current = state.terminals.get(tid)
            if current:
                tail = current["decoder"].decode(b"", final=True)
                current["output"] += tail
    except Exception:
        pass
    try:
        proc.poll()
    except Exception:
        pass


def main():
    global STATE
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-dir", required=True)
    parser.add_argument("--script", required=True)
    parser.add_argument("--prefix", required=True)
    parser.add_argument("--proot", required=True)
    parser.add_argument("--bind", required=True)
    parser.add_argument("--allowed-hosts", required=True)
    parser.add_argument("--view-hosts", default="")
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--origin-port", type=int, required=True)
    parser.add_argument("--public-protocol", choices=("http", "https"), required=True)
    parser.add_argument("--secure-cookies", choices=("0", "1"), default="0")
    args = parser.parse_args()
    STATE = PanelState(args)
    if not STATE.password():
        raise SystemExit("Admin credential file is missing")
    server = AdminServer((args.bind, args.port), Handler)
    print("READY http://{}:{} (browser transport: {})".format(args.bind, args.port, args.public_protocol), flush=True)
    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        with STATE.lock:
            for tid in list(STATE.terminals):
                STATE.close_terminal(tid)
        server.server_close()

if __name__ == "__main__":
    main()
ADMINPYEOF
    chmod 700 "$ADMIN_SERVER_SCRIPT" 2>/dev/null || true
    touch "$marker"
}

is_admin_panel_running() {
    local pidfile="$META_DIR/admin.pid" pid cmdline
    [[ -f "$pidfile" ]] || return 1
    pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
    [[ -n "$pid" ]] || { rm -f "$pidfile"; return 1; }
    kill -0 "$pid" 2>/dev/null || { rm -f "$pidfile"; return 1; }
    if [[ -r "/proc/$pid/cmdline" ]]; then
        cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)
        [[ "$cmdline" == *"admin_panel.py"* ]] || { rm -f "$pidfile"; return 1; }
    fi
    return 0
}

stop_admin_panel() {
    local pidfile="$META_DIR/admin.pid" pid
    if is_admin_panel_running; then
        pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
        kill_tree "$pid" TERM
        sleep 1
        kill_tree "$pid" KILL
    fi
    rm -f "$pidfile"
}

is_admin_port_free() {
    local port="$1" ip="$2" f value
    for f in "$META_DIR"/*.port "$META_DIR"/*.proxyport "$META_DIR"/*.sshport "$META_DIR"/*.fmport "$META_DIR"/*.fmbackendport; do
        [[ -f "$f" && "$f" != "$META_DIR/admin.port" ]] || continue
        value=$(cat "$f" 2>/dev/null || true)
        [[ "$value" == "$port" ]] && return 1
    done
    if command -v ss >/dev/null 2>&1; then
        ! ss -tlnH 2>/dev/null | grep -Eq "(^|[[:space:]])[^[:space:]]*:${port}([[:space:]]|$)"
    elif command -v netstat >/dev/null 2>&1; then
        ! netstat -tln 2>/dev/null | grep -Eq "(^|[[:space:]])[^[:space:]]*:${port}([[:space:]]|$)"
    else
        ! (echo > "/dev/tcp/$ip/$port") >/dev/null 2>&1
    fi
}

admin_panel_port() {
    local saved="$(cat "$META_DIR/admin.port" 2>/dev/null || true)" port ip="$1"
    if [[ "$saved" =~ ^[0-9]+$ ]] && is_admin_port_free "$saved" "$ip"; then echo "$saved"; return 0; fi
    for ((port=ADMIN_PANEL_PORT_START; port<=ADMIN_PANEL_PORT_END; port++)); do
        if is_admin_port_free "$port" "$ip"; then echo "$port"; return 0; fi
    done
    return 1
}

admin_panel_configure() {
    local records current_protocol current_iface current_https_port choice default_iface_index=0
    local record iface addr i=0 selected_iface="" selected_ip=""
    local -a iface_names=() iface_ips=() iface_records=()

    records=$(device_ipv4_records)
    while IFS= read -r record; do
        [[ -n "$record" ]] || continue
        iface="${record%% *}"; addr="${record#* }"
        [[ -n "$iface" && -n "$addr" ]] || continue
        iface_records+=("$record")
        if [[ ! " ${iface_names[*]} " == *" $iface "* ]]; then
            iface_names+=("$iface")
            iface_ips+=("$addr")
        fi
    done <<< "$records"
    if [[ "${#iface_names[@]}" -eq 0 ]]; then
        echo -e "${YELLOW}[!] No active IPv4 interfaces were found. Enable the phone hotspot or connect Wi-Fi, then retry.${RESET}"
        return 1
    fi

    current_protocol=$(cat "$META_DIR/admin.protocol" 2>/dev/null || echo "http")
    current_iface=$(cat "$META_DIR/admin.interface" 2>/dev/null || echo "all")
    current_https_port=$(cat "$META_DIR/admin.httpsport" 2>/dev/null || echo "8443")

    echo -e "${BOLD}Admin Panel transport${RESET}"
    echo "  1) HTTP  - direct LAN access; no transport encryption"
    echo "  2) HTTPS - use the http2https reverse-proxy tool"
    read -rp "Choose protocol [1/2, Enter keeps $current_protocol]: " choice
    case "$choice" in
        1) current_protocol="http" ;;
        2) current_protocol="https" ;;
        "") [[ "$current_protocol" == "https" ]] || current_protocol="http" ;;
        *) echo -e "${RED}[!] Invalid protocol choice.${RESET}"; return 1 ;;
    esac

    echo
    echo -e "${BOLD}Choose network interface${RESET}"
    echo "  a) All detected interfaces"
    for i in "${!iface_names[@]}"; do
        printf '  %d) %s (%s)\n' "$((i + 1))" "${iface_names[$i]}" "${iface_ips[$i]}"
    done
    read -rp "Select interface [a/$(( ${#iface_names[@]} )) , Enter keeps $current_iface]: " choice
    if [[ -z "$choice" ]]; then
        selected_iface="$current_iface"
    elif [[ "$choice" =~ ^[Aa]$ ]]; then
        selected_iface="all"
    elif [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#iface_names[@]} )); then
        selected_iface="${iface_names[$((choice - 1))]}"
    else
        echo -e "${RED}[!] Invalid interface selection.${RESET}"
        return 1
    fi
    if [[ "$selected_iface" != "all" ]]; then
        local found=0
        for record in "${iface_records[@]}"; do
            iface="${record%% *}"
            if [[ "$iface" == "$selected_iface" ]]; then found=1; break; fi
        done
        if [[ "$found" -ne 1 ]]; then
            echo -e "${YELLOW}[!] Saved interface '$selected_iface' is not active. Select an active interface.${RESET}"
            return 1
        fi
    fi

    if [[ "$current_protocol" == "https" ]]; then
        echo
        read -rp "HTTPS proxy port for http2https [$current_https_port]: " choice
        [[ -n "$choice" ]] && current_https_port="$choice"
        if [[ ! "$current_https_port" =~ ^[0-9]+$ ]] || (( current_https_port < 1024 || current_https_port > 65535 )); then
            echo -e "${RED}[!] HTTPS proxy port must be between 1024 and 65535.${RESET}"
            return 1
        fi
        if [[ "$(cat "$META_DIR/admin.port" 2>/dev/null || true)" == "$current_https_port" ]] || ! is_admin_port_free "$current_https_port" "127.0.0.1"; then
            echo -e "${RED}[!] That HTTPS port is already in use or conflicts with the Admin Panel backend. Choose another port.${RESET}"
            return 1
        fi
        printf '%s\n' "$current_https_port" > "$META_DIR/admin.httpsport"
        chmod 600 "$META_DIR/admin.httpsport" 2>/dev/null || true
    fi

    printf '%s\n' "$current_protocol" > "$META_DIR/admin.protocol"
    printf '%s\n' "$selected_iface" > "$META_DIR/admin.interface"
    chmod 600 "$META_DIR/admin.protocol" "$META_DIR/admin.interface" 2>/dev/null || true
    echo -e "${GREEN}[+] Saved: protocol=$current_protocol interface=$selected_iface${RESET}"
    return 0
}

start_admin_panel() {
    local quiet="${1:-}" ip="0.0.0.0" bind_ip="0.0.0.0" port password_created=0 pass
    local protocol iface_choice https_port secure_cookies="0" records="" record iface addr selected_record="" allowed_hosts="" view_hosts="" mode_key old_mode check_ip
    local -a iface_records=() selected_records=()
    command -v python3 >/dev/null 2>&1 || { [[ "$quiet" != "--quiet" ]] && echo -e "${RED}[!] Python 3 is required for the admin panel.${RESET}"; return 1; }
    protocol=$(cat "$META_DIR/admin.protocol" 2>/dev/null || echo "http")
    iface_choice=$(cat "$META_DIR/admin.interface" 2>/dev/null || echo "all")
    https_port=$(cat "$META_DIR/admin.httpsport" 2>/dev/null || echo "8443")
    [[ "$protocol" == "http" || "$protocol" == "https" ]] || { echo -e "${RED}[!] Invalid saved admin protocol. Reconfigure the panel.${RESET}"; return 1; }
    records=$(device_ipv4_records)
    while IFS= read -r record; do [[ -n "$record" ]] && iface_records+=("$record"); done <<< "$records"
    if [[ "${#iface_records[@]}" -eq 0 ]]; then
        [[ "$quiet" != "--quiet" ]] && echo -e "${YELLOW}[!] No active non-loopback IPv4 interface was found. Connect the hotspot or Wi-Fi and retry.${RESET}"
        return 1
    fi
    if [[ "$iface_choice" == "all" ]]; then
        selected_records=("${iface_records[@]}")
    else
        for record in "${iface_records[@]}"; do
            iface="${record%% *}"
            [[ "$iface" == "$iface_choice" ]] && selected_records+=("$record")
        done
    fi
    if [[ "${#selected_records[@]}" -eq 0 ]]; then
        [[ "$quiet" != "--quiet" ]] && echo -e "${YELLOW}[!] Saved interface '$iface_choice' is not active. Disable/re-enable the panel and select an active interface.${RESET}"
        return 1
    fi
    for record in "${selected_records[@]}"; do
        addr="${record#* }"
        [[ -n "$view_hosts" ]] && view_hosts+="," 
        view_hosts+="$addr"
    done

    if [[ "$protocol" == "https" ]]; then
        # http2https forwards to localhost and rewrites Host to 127.0.0.1:<internal-port>.
        bind_ip="127.0.0.1"
        allowed_hosts="127.0.0.1"
        secure_cookies="1"
    elif [[ "$iface_choice" == "all" ]]; then
        bind_ip="0.0.0.0"
        for record in "${selected_records[@]}"; do
            addr="${record#* }"
            [[ -n "$allowed_hosts" ]] && allowed_hosts+="," 
            allowed_hosts+="$addr"
        done
    else
        # Bind only to the selected interface's first discovered IPv4 address.
        selected_record="${selected_records[0]}"
        bind_ip="${selected_record#* }"
        allowed_hosts="$bind_ip"
        selected_records=("$selected_record")
    fi

    ensure_admin_server_script
    if [[ ! -s "$META_DIR/.admin.pass" ]]; then
        pass=$(python3 -c 'import secrets; print(secrets.token_urlsafe(36))') || return 1
        printf '%s\n' "$pass" > "$META_DIR/.admin.pass"
        chmod 600 "$META_DIR/.admin.pass" 2>/dev/null || true
        password_created=1
    fi
    chmod 600 "$META_DIR/.admin.pass" 2>/dev/null || true
    # The CLI is the local trusted console: show the current credential on
    # every interactive start, even when it was generated in an earlier run.
    pass=$(<"$META_DIR/.admin.pass")
    if [[ -z "$pass" ]]; then
        echo -e "${RED}[!] Admin credential file is empty. Rotate the credential and retry.${RESET}"
        return 1
    fi

    mode_key="$protocol|$iface_choice|$bind_ip|$allowed_hosts|$view_hosts|$https_port"
    if is_admin_panel_running; then
        old_mode=$(cat "$META_DIR/admin.runmode" 2>/dev/null || true)
        if [[ "$old_mode" == "$mode_key" ]]; then
            if [[ "$quiet" != "--quiet" ]]; then
                echo -e "${GREEN}[+] Admin Panel is already running (port $(cat "$META_DIR/admin.port" 2>/dev/null)).${RESET}"
                echo -e "  Admin credential: ${BOLD}$pass${RESET}"
                echo -e "  Stored privately in: $META_DIR/.admin.pass"
            fi
            return 0
        fi
        stop_admin_panel
    fi

    port=$(admin_panel_port "127.0.0.1") || { echo -e "${RED}[!] No free admin panel port in $ADMIN_PANEL_PORT_START-$ADMIN_PANEL_PORT_END.${RESET}"; return 1; }
    echo "$port" > "$META_DIR/admin.port"
    echo "$bind_ip" > "$META_DIR/admin.ip"
    printf '%s\n' "$allowed_hosts" > "$META_DIR/admin.addresses"
    printf '%s\n' "$mode_key" > "$META_DIR/admin.runmode"
    origin_port="$port"
    [[ "$protocol" != "https" ]] || origin_port="$https_port"
    if command -v setsid >/dev/null 2>&1; then
        nohup setsid python3 -u "$ADMIN_SERVER_SCRIPT" \
            --base-dir "$BASE_DIR" --script "$SCRIPT_PATH" --prefix "$PREFIX" --proot "$PROOT_BIN" \
            --bind "$bind_ip" --allowed-hosts "$allowed_hosts" --view-hosts "$view_hosts" --port "$port" --origin-port "$origin_port" \
            --public-protocol "$protocol" --secure-cookies "$secure_cookies" \
            </dev/null > "$META_DIR/admin.log" 2>&1 &
    else
        nohup python3 -u "$ADMIN_SERVER_SCRIPT" \
            --base-dir "$BASE_DIR" --script "$SCRIPT_PATH" --prefix "$PREFIX" --proot "$PROOT_BIN" \
            --bind "$bind_ip" --allowed-hosts "$allowed_hosts" --view-hosts "$view_hosts" --port "$port" --origin-port "$origin_port" \
            --public-protocol "$protocol" --secure-cookies "$secure_cookies" \
            </dev/null > "$META_DIR/admin.log" 2>&1 & disown
    fi
    echo $! > "$META_DIR/admin.pid"
    check_ip="$bind_ip"
    [[ "$bind_ip" == "0.0.0.0" ]] && check_ip="127.0.0.1"
    local ready=0 i
    for ((i=0; i<30; i++)); do
        if is_admin_panel_running && (exec 3<>"/dev/tcp/$check_ip/$port"; exec 3>&-; exec 3<&-) >/dev/null 2>&1; then ready=1; break; fi
        sleep 0.2
    done
    if [[ "$ready" -ne 1 ]]; then
        echo -e "${RED}[!] Admin panel did not become ready. Check $META_DIR/admin.log${RESET}"
        stop_admin_panel
        return 1
    fi
    echo "on" > "$META_DIR/admin.enabled"
    if [[ "$quiet" != "--quiet" ]]; then
        echo -e "${GREEN}${BOLD}[+] Admin Web Panel backend is online${RESET}"
        if [[ "$protocol" == "http" ]]; then
            for record in "${selected_records[@]}"; do
                iface="${record%% *}"; addr="${record#* }"
                echo -e "  URL ($iface): http://$addr:$port"
            done
            echo -e "  Bind: $bind_ip:$port"
            echo -e "  ${YELLOW}HTTP is unencrypted. Use only on a trusted private home LAN.${RESET}"
        else
            echo -e "  Internal backend: http://127.0.0.1:$port"
            echo -e "  HTTPS proxy port: $https_port"
            echo -e "  Set up ${CYAN}http2https${RESET}: https://github.com/giriaryan694-a11y/http2https"
            echo -e "  In its prompts, enter internal HTTP port: ${BOLD}$port${RESET}"
            echo -e "  Enter HTTPS proxy port: ${BOLD}$https_port${RESET}"
            echo -e "  Domains/IPs to secure:"
            for record in "${selected_records[@]}"; do
                iface="${record%% *}"; addr="${record#* }"
                echo -e "    $addr ($iface)"
            done
            echo -e "  Then open:"
            for record in "${selected_records[@]}"; do
                addr="${record#* }"
                echo -e "    https://$addr:$https_port"
            done
            echo -e "  ${YELLOW}The current http2https listener binds all interfaces; interface selection here identifies the LAN address/certificate SAN to use, but does not restrict that proxy listener.${RESET}"
        fi
        if [[ "$password_created" -eq 1 ]]; then
            echo -e "  New admin credential: ${BOLD}$pass${RESET}"
        else
            echo -e "  Admin credential: ${BOLD}$pass${RESET}"
        fi
        echo -e "  Stored privately in: $META_DIR/.admin.pass"
        echo -e "  Press ${BOLD}r${RESET} in the main menu to revoke it and generate a replacement."
        echo -e "  Keep the panel disabled when you are not using it. Do not use router port forwarding."
    fi
}

admin_panel_toggle() {
    clear; banner
    if admin_panel_enabled; then
        stop_admin_panel
        echo "off" > "$META_DIR/admin.enabled"
        echo -e "${YELLOW}Admin Web Panel is OFF. Its credential is retained.${RESET}"
    else
        if ! admin_panel_configure; then
            press_any_key
            return
        fi
        if ! start_admin_panel; then
            echo "off" > "$META_DIR/admin.enabled"
        fi
    fi
    press_any_key
}

reveal_admin_credential() {
    local pass
    clear; banner
    if [[ ! -s "$META_DIR/.admin.pass" ]]; then
        echo -e "${YELLOW}[!] No Admin Web Panel credential has been generated yet.${RESET}"
    else
        chmod 600 "$META_DIR/.admin.pass" 2>/dev/null || true
        pass=$(<"$META_DIR/.admin.pass")
        echo -e "${GREEN}Admin Web Panel credential:${RESET}"
        echo -e "${BOLD}$pass${RESET}"
        echo
        echo "Stored privately in: $META_DIR/.admin.pass"
        echo "This displays the existing credential; it does not rotate it."
    fi
    press_any_key
}

revoke_admin_credential() {
    local pass was_enabled=0
    admin_panel_enabled && was_enabled=1
    [[ -f "$META_DIR/.admin.pass" ]] || mkdir -p "$META_DIR"
    pass=$(python3 -c 'import secrets; print(secrets.token_urlsafe(36))' 2>/dev/null) || { echo -e "${RED}Python 3 is required to generate a secure credential.${RESET}"; press_any_key; return 1; }
    stop_admin_panel
    printf '%s\n' "$pass" > "$META_DIR/.admin.pass"
    chmod 600 "$META_DIR/.admin.pass" 2>/dev/null || true
    if [[ "$was_enabled" -eq 1 ]]; then start_admin_panel --quiet || echo -e "${RED}[!] The panel credential changed, but the panel could not restart.${RESET}"; fi
    clear; banner
    echo -e "${GREEN}[+] Previous admin credential revoked.${RESET}"
    echo -e "New admin credential: ${BOLD}$pass${RESET}"
    echo "Save it now. Existing browser sessions were invalidated by restarting the panel."
    press_any_key
}

revoke_codespace_credential() {
    local name="$1" was_running=0 pass rootfs
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || return 1
    rootfs="$CODESPACES_DIR/$name"
    is_running "$name" && was_running=1
    stop_filemanager "$name" 2>/dev/null || true
    [[ "$was_running" -eq 1 ]] && stop_codespace "$name" --no-fm
    pass=$(random_password)
    mkdir -p "$rootfs/root/.config/code-server"
    cat > "$rootfs/root/.config/code-server/config.yaml" <<CFG
bind-addr: 0.0.0.0:$(cat "$META_DIR/$name.port" 2>/dev/null)
auth: password
password: ${pass}
cert: false
CFG
    printf '%s\n' "$pass" > "$META_DIR/$name.pass"
    chmod 600 "$META_DIR/$name.pass" 2>/dev/null || true
    if [[ "$was_running" -eq 1 ]]; then
        start_codespace "$name" --quiet || { echo -e "${RED}[!] Password changed, but '$name' failed to restart.${RESET}"; return 1; }
    fi
    clear; banner
    echo -e "${GREEN}[+] Previous credentials for '$name' revoked.${RESET}"
    echo -e "New code-server / recovery-manager credential: ${BOLD}$pass${RESET}"
    [[ "$was_running" -eq 0 ]] && echo "The codespace was stopped; the new credential applies on its next start."
    press_any_key
}

ensure_proxy_script() {
    cat > "$NETPROXY_SCRIPT" << 'PYEOF'
#!/usr/bin/env python3
import argparse
import datetime
import http.client
import select
import socket
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

LOG_LOCK = threading.Lock()
HOP_BY_HOP = {
    "connection", "keep-alive", "proxy-authenticate", "proxy-authorization",
    "proxy-connection", "te", "trailer", "transfer-encoding", "upgrade",
}


def normalize_host(value):
    value = (value or "").strip().lower().rstrip(".")
    if value.startswith("[") and value.endswith("]"):
        value = value[1:-1]
    try:
        return value.encode("idna").decode("ascii")
    except (UnicodeError, UnicodeDecodeError):
        return value


def normalize_domain_rule(value):
    value = (value or "").strip()
    if not value or value.startswith("#"):
        return ""

    value = value.lstrip(".")
    try:
        parsed = urlsplit(value if "://" in value else "//" + value)
        return normalize_host(parsed.hostname or "")
    except ValueError:
        return ""


def format_authority(host, port):
    shown = "[{}]".format(host) if ":" in host else host
    return "{}:{}".format(shown, port)


def log_line(logfile, verdict, scheme, method, host, port):
    ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = "[{}] {:5} {:5} {:8} {}\n".format(
        ts, verdict, scheme.upper(), method.upper(), format_authority(host, port)
    )
    try:
        with LOG_LOCK, open(logfile, "a", encoding="utf-8") as f:
            f.write(line)
            f.flush()
    except OSError:
        pass


def read_domain_list(path):
    domains = []
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                domain = normalize_domain_rule(line)
                if domain:
                    domains.append(domain)
    except OSError:
        pass
    return domains


def read_mode(path):
    try:
        with open(path, encoding="utf-8") as f:
            mode = f.read().strip().lower()
            if mode in ("open", "restricted"):
                return mode
    except OSError:
        pass
    return "open"


def host_matches(host, pattern):
    host = normalize_host(host)
    pattern = normalize_domain_rule(pattern)
    return bool(pattern) and (host == pattern or host.endswith("." + pattern))


def is_allowed(host, args):
    host = normalize_host(host)
    mode = read_mode(args.mode_file)
    blocklist = read_domain_list(args.blocklist)
    if any(host_matches(host, pattern) for pattern in blocklist):
        return False, mode
    if mode == "restricted":
        allowlist = read_domain_list(args.allowlist)
        return any(host_matches(host, pattern) for pattern in allowlist), mode
    return True, mode


def parse_authority(authority, require_port=False, default_port=None):
    try:
        parsed = urlsplit("//" + authority)
        host = normalize_host(parsed.hostname or "")
        port = parsed.port
    except ValueError as exc:
        raise ValueError("invalid authority") from exc

    if not host:
        raise ValueError("missing host")
    if port is None:
        if require_port:
            raise ValueError("missing port")
        port = default_port
    if not isinstance(port, int) or not 1 <= port <= 65535:
        raise ValueError("invalid port")
    return host, port


class ProxyHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    args = None

    def log_message(self, fmt, *args):
        pass

    def _send_simple(self, status, message):
        body = (message + "\n").encode("utf-8", "replace")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Connection", "close")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)
        self.close_connection = True

    def _plain_target(self):
        parsed = urlsplit(self.path)
        if parsed.scheme and parsed.hostname:
            scheme = parsed.scheme.lower()
            if scheme not in ("http", "https"):
                raise ValueError("unsupported URL scheme")
            host = normalize_host(parsed.hostname)
            port = parsed.port or (443 if scheme == "https" else 80)
            path = parsed.path or "/"
            if parsed.query:
                path += "?" + parsed.query
            return scheme, host, port, path

        host_header = self.headers.get("Host", "")
        host, port = parse_authority(host_header, default_port=80)
        path = self.path if self.path.startswith("/") else "/" + self.path
        return "http", host, port, path

    def do_CONNECT(self):
        try:
            host, port = parse_authority(self.path, require_port=True)
        except ValueError:
            self._send_simple(400, "Bad CONNECT target")
            return

        allowed, _ = is_allowed(host, self.args)
        log_line(self.args.log, "ALLOW" if allowed else "DENY", "https", "CONNECT", host, port)
        if not allowed:
            self._send_simple(403, "Domain blocked by codespace proxy")
            return

        try:
            upstream = socket.create_connection((host, port), timeout=20)
        except OSError as exc:
            self._send_simple(502, "Upstream connection failed: {}".format(exc))
            return

        # CONNECT switches this socket from HTTP to a raw bidirectional tunnel.
        # Do not add a response body or a content-length header here.
        self.send_response_only(200, "Connection Established")
        self.end_headers()
        self.wfile.flush()
        self.close_connection = True
        self._relay(self.connection, upstream)

    def _handle_plain(self, method):
        try:
            scheme, host, port, path = self._plain_target()
        except ValueError as exc:
            self._send_simple(400, "Bad proxy request: {}".format(exc))
            return

        allowed, _ = is_allowed(host, self.args)
        log_line(self.args.log, "ALLOW" if allowed else "DENY", scheme, method, host, port)
        if not allowed:
            self._send_simple(403, "Domain blocked by codespace proxy")
            return

        if "chunked" in self.headers.get("Transfer-Encoding", "").lower():
            self._send_simple(501, "Chunked request bodies are not supported")
            return

        try:
            length = int(self.headers.get("Content-Length", "0") or "0")
        except ValueError:
            self._send_simple(400, "Invalid Content-Length")
            return

        body = self.rfile.read(length) if length else None
        headers = {}
        for key, value in self.headers.items():
            if key.lower() in HOP_BY_HOP or key.lower() == "host":
                continue
            headers[key] = value
        headers["Host"] = format_authority(host, port) if port not in (80, 443) else host
        headers["Connection"] = "close"

        connection_class = http.client.HTTPSConnection if scheme == "https" else http.client.HTTPConnection
        upstream = connection_class(host, port, timeout=30)
        try:
            upstream.request(method, path, body=body, headers=headers)
            response = upstream.getresponse()
            self.send_response(response.status, response.reason)
            has_length = False
            for key, value in response.getheaders():
                lower = key.lower()
                if lower in HOP_BY_HOP:
                    continue
                if lower == "content-length":
                    has_length = True
                self.send_header(key, value)
            if not has_length:
                self.send_header("Connection", "close")
                self.close_connection = True
            self.end_headers()

            if method != "HEAD":
                while True:
                    chunk = response.read(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
        except (OSError, http.client.HTTPException) as exc:
            if not self.wfile.closed:
                try:
                    self._send_simple(502, "Upstream request failed: {}".format(exc))
                except OSError:
                    pass
        finally:
            upstream.close()

    def do_GET(self): self._handle_plain("GET")
    def do_POST(self): self._handle_plain("POST")
    def do_PUT(self): self._handle_plain("PUT")
    def do_DELETE(self): self._handle_plain("DELETE")
    def do_HEAD(self): self._handle_plain("HEAD")
    def do_OPTIONS(self): self._handle_plain("OPTIONS")
    def do_PATCH(self): self._handle_plain("PATCH")

    @staticmethod
    def _relay(client, upstream):
        sockets = [client, upstream]
        try:
            while True:
                readable, _, exceptional = select.select(sockets, [], sockets, 300)
                if exceptional or not readable:
                    break
                for current in readable:
                    other = upstream if current is client else client
                    data = current.recv(65536)
                    if not data:
                        return
                    other.sendall(data)
        except OSError:
            pass
        finally:
            for current in (client, upstream):
                try:
                    current.close()
                except OSError:
                    pass


class ProxyServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--log", required=True)
    parser.add_argument("--mode-file", required=True)
    parser.add_argument("--blocklist", required=True)
    parser.add_argument("--allowlist", required=True)
    args = parser.parse_args()

    ProxyHandler.args = args
    server = ProxyServer(("127.0.0.1", args.port), ProxyHandler)
    print("READY codespace proxy listening on 127.0.0.1:{}".format(args.port), flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
PYEOF
    chmod 700 "$NETPROXY_SCRIPT" 2>/dev/null || true
}
ensure_network_files() {
    local name="$1"
    [[ -f "$META_DIR/$name.netmode" ]]   || echo "open" > "$META_DIR/$name.netmode"
    [[ -f "$META_DIR/$name.blocklist" ]] || : > "$META_DIR/$name.blocklist"
    [[ -f "$META_DIR/$name.allowlist" ]] || : > "$META_DIR/$name.allowlist"
    [[ -f "$META_DIR/$name.netlog" ]]    || : > "$META_DIR/$name.netlog"
    [[ -f "$META_DIR/$name.proxyenabled" ]] || echo "on" > "$META_DIR/$name.proxyenabled"
}

ensure_quota_files() {
    local name="$1"
    [[ -f "$META_DIR/$name.quota" ]] || echo "$DEFAULT_QUOTA_MB" > "$META_DIR/$name.quota"
    [[ -f "$META_DIR/$name.quota.mode" ]] || echo "soft" > "$META_DIR/$name.quota.mode"
    [[ -f "$META_DIR/$name.quota.log" ]] || : > "$META_DIR/$name.quota.log"
}

get_quota_mb() {
    local name="$1"; ensure_quota_files "$name"
    local v; v=$(cat "$META_DIR/$name.quota" 2>/dev/null)
    [[ "$v" =~ ^[0-9]+$ ]] || v=0; echo "$v"
}
set_quota_mb() { local name="$1" mb="$2"; ensure_quota_files "$name"; echo "$mb" > "$META_DIR/$name.quota"; }
get_quota_mode() { local name="$1"; ensure_quota_files "$name"; local m; m=$(cat "$META_DIR/$name.quota.mode" 2>/dev/null); [[ "$m" == "hard" ]] && echo "hard" || echo "soft"; }
is_hard_quota() { [[ "$(get_quota_mode "$1")" == "hard" ]]; }
quota_image_path() { echo "$QUOTA_IMAGES_DIR/$1.img"; }

is_quota_image_mounted() {
    local name="$1"; local rootfs="$CODESPACES_DIR/$name"
    [[ -d "$rootfs" ]] || return 1
    if command -v mountpoint >/dev/null 2>&1; then mountpoint -q "$rootfs" 2>/dev/null
    else grep -qs " $(printf '%s' "$rootfs") " /proc/mounts 2>/dev/null; fi
}

get_codespace_size_mb() {
    local name="$1"; local rootfs="$CODESPACES_DIR/$name"
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then
        local img; img=$(quota_image_path "$name")
        [[ -f "$img" ]] || { echo 0; return; }
        du -sm "$img" 2>/dev/null | awk '{print $1}' | head -n1; return
    fi
    [[ -d "$rootfs" ]] || { echo 0; return; }
    local du_excludes=() p
    for p in "${PROOT_BIND_EXCLUDES[@]}"; do du_excludes+=(--exclude="$p"); done
    local out; out=$(du -sm "${du_excludes[@]}" "$rootfs" 2>/dev/null)
    if [[ -z "$out" ]]; then out=$(du -sm "$rootfs" 2>/dev/null); fi
    echo "$out" | awk '{print $1}' | head -n1
}

# The management menu only needs a quick, approximate display value. A fresh
# `du` over a large rootfs can take several seconds on Android storage, so keep
# the last measured size and refresh it in the background. Quota enforcement
# and other correctness-sensitive callers continue to use get_codespace_size_mb.
cached_codespace_size_mb() {
    local name="$1" cache="$META_DIR/$1.sizecache" cached_at cached_size
    if [[ -f "$cache" ]]; then
        read -r cached_at cached_size < "$cache" || true
        if [[ "${cached_size:-}" =~ ^[0-9]+$ ]]; then
            echo "$cached_size"
            return 0
        fi
    fi
    echo "?"
}

refresh_codespace_size_cache_async() {
    local lock_dir="$META_DIR/.size-cache-refresh.lock" lock_pid

    # A directory lock works on a minimal Termux install without requiring
    # flock. Recover stale locks left behind by a killed refresh process.
    if ! mkdir "$lock_dir" 2>/dev/null; then
        lock_pid=$(cat "$lock_dir/pid" 2>/dev/null || true)
        if [[ "$lock_pid" =~ ^[0-9]+$ ]] && kill -0 "$lock_pid" 2>/dev/null; then
            return 0
        fi
        rm -rf "$lock_dir" 2>/dev/null || return 0
        mkdir "$lock_dir" 2>/dev/null || return 0
    fi

    (
        printf '%s\n' "$BASHPID" > "$lock_dir/pid"
        trap 'rm -rf "$lock_dir"' EXIT

        local name size cache_tmp
        while IFS= read -r name; do
            [[ -n "$name" && -d "$CODESPACES_DIR/$name" ]] || continue
            size=$(get_codespace_size_mb "$name" 2>/dev/null) || continue
            [[ "$size" =~ ^[0-9]+$ ]] || continue

            cache_tmp="$META_DIR/$name.sizecache.tmp.$BASHPID"
            if printf '%s %s\n' "$(date +%s)" "$size" > "$cache_tmp" 2>/dev/null; then
                mv -f "$cache_tmp" "$META_DIR/$name.sizecache" 2>/dev/null || rm -f "$cache_tmp"
            fi
        done < <(list_codespaces)
    ) </dev/null >/dev/null 2>&1 &
}

format_quota_usage() {
    local name="$1"; local used quota mode
    used=$(get_codespace_size_mb "$name"); quota=$(get_quota_mb "$name"); mode=$(get_quota_mode "$name")
    if [[ "$quota" -eq 0 ]]; then echo "${used:-0} MB / unlimited"
    elif [[ "$mode" == "hard" ]]; then echo "${used:-0} MB / ${quota} MB (hard)"
    elif command -v inotifywait >/dev/null 2>&1; then echo "${used:-0} MB / ${quota} MB (soft, event-driven)"
    else echo "${used:-0} MB / ${quota} MB (soft, polled)"; fi
}

is_quota_watchdog_running() {
    local name="$1"; local pidfile="$META_DIR/$name.quota.pid"
    [[ -f "$pidfile" ]] || return 1
    local pid; pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
    if [[ -z "$pid" ]] || ! kill -0 "$pid" 2>/dev/null; then rm -f "$pidfile"; return 1; fi
    if [[ -r "/proc/$pid/environ" ]]; then
        if tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | grep -Fxq "TCS_QUOTA_WATCHDOG=$name"; then
            return 0
        fi
        rm -f "$pidfile"; return 1
    fi
    return 0
}

quota_usage_exceeded() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" quota used avail
    quota=$(get_quota_mb "$name")
    [[ "$quota" -gt 0 ]] || return 1
    if is_hard_quota "$name"; then
        avail=$(df -Pk "$rootfs" 2>/dev/null | awk 'NR==2 {print $4; exit}')
        if [[ "$avail" =~ ^[0-9]+$ ]]; then
            (( avail <= 8192 )) && return 0
            return 1
        fi
        used=$(get_codespace_size_mb "$name")
        [[ "$used" =~ ^[0-9]+$ ]] && (( used >= quota ))
        return $?
    fi
    used=$(get_codespace_size_mb "$name")
    [[ "$used" =~ ^[0-9]+$ ]] && (( used > quota ))
}

start_quota_watchdog() {
    local name="$1"; ensure_quota_files "$name"
    local quota; quota=$(get_quota_mb "$name")
    [[ "$quota" -eq 0 ]] && return 0
    is_quota_watchdog_running "$name" && return 0
    local rootfs="$CODESPACES_DIR/$name"
    local events_file="$META_DIR/$name.quota.events"
    : > "$events_file"

    _quota_check_once() {
        [[ -d "$rootfs" ]] || return 2
        local web_live=0 ssh_live=0 fm_live=0 used q ts resume saved_sshonly
        is_running "$name" && web_live=1
        is_ssh_running "$name" && ssh_live=1
        is_filemanager_running "$name" && fm_live=1
        [[ -f "$META_DIR/$name.quota.exceeded" ]] || {
            [[ "$web_live" -eq 1 || "$ssh_live" -eq 1 || "$fm_live" -eq 1 ]] || return 2
        }
        q=$(get_quota_mb "$name")
        [[ "$q" -eq 0 ]] && return 2
        used=$(get_codespace_size_mb "$name")

        if quota_usage_exceeded "$name"; then
            if [[ ! -f "$META_DIR/$name.quota.exceeded" ]]; then
                ts=$(date "+%Y-%m-%d %H:%M:%S")
                echo "[$ts] QUOTA EXCEEDED: ${used:-unknown}MB / ${q}MB" >> "$META_DIR/$name.quota.log"
                resume=no
                if [[ "$web_live" -eq 1 ]]; then
                    resume=web
                    [[ "$(cat "$META_DIR/$name.sshonly" 2>/dev/null || true)" == on ]] && resume=ssh-only
                elif [[ "$ssh_live" -eq 1 ]]; then
                    resume=ssh-only
                fi
                printf '%s\n' "$resume" > "$META_DIR/$name.quota.resume"
                chmod 600 "$META_DIR/$name.quota.resume" 2>/dev/null || true
                touch "$META_DIR/$name.quota.exceeded"
                write_quota_gate_state "$name" 1 || true

                # Stop the web IDE but retain the SSH daemon. Its ForceCommand
                # gate permits authentication only to display this recovery notice.
                stop_codespace "$name" --no-fm --keep-ssh
                if is_ssh_running "$name"; then
                    # Restart the listener to disconnect sessions established before
                    # the quota event; new sessions will hit the quota gate.
                    stop_codespace_ssh "$name" --keep-mount
                    start_codespace_ssh "$name" || true
                fi
                start_filemanager "$name" || echo "[$ts] File explorer failed to start" >> "$META_DIR/$name.quota.log"
                write_quota_gate_state "$name" 1 || true
            elif ! is_filemanager_running "$name"; then
                start_filemanager "$name" || true
                write_quota_gate_state "$name" 1 || true
            fi
            return 0
        fi

        if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then
            ts=$(date "+%Y-%m-%d %H:%M:%S")
            echo "[$ts] QUOTA RECOVERED: ${used:-unknown}MB / ${q}MB" >> "$META_DIR/$name.quota.log"
            resume=$(cat "$META_DIR/$name.quota.resume" 2>/dev/null || echo no)
            rm -f "$META_DIR/$name.quota.exceeded" "$META_DIR/$name.quota.resume"
            write_quota_gate_state "$name" 0 || true
            stop_filemanager "$name" 2>/dev/null || true
            case "$resume" in
                web)
                    start_codespace "$name" --quiet || true
                    ;;
                ssh-only)
                    if [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == on ]]; then
                        switch_codespace_to_ssh_only "$name" >/dev/null 2>&1 || true
                    fi
                    ;;
            esac
            return 0
        fi
        return 0
    }

    local previous_watchdog_name="${TCS_QUOTA_WATCHDOG:-}"
    export TCS_QUOTA_WATCHDOG="$name"
    (
        local iw_pid=""
        if command -v inotifywait >/dev/null 2>&1; then
            inotifywait -m -r -q -e close_write,create,moved_to,delete,modify \
                --exclude '/(proc|sys|dev|tmp|run)(/|$)' "$rootfs" \
                >> "$events_file" 2>>"$META_DIR/$name.quota.log" &
            iw_pid=$!
            sleep 1
            if ! kill -0 "$iw_pid" 2>/dev/null; then iw_pid=""; fi
        fi
        if [[ -n "$iw_pid" ]]; then
            while kill -0 "$iw_pid" 2>/dev/null; do
                _quota_check_once; local rc=$?
                [[ "$rc" -ne 0 ]] && break
                if [[ -s "$events_file" ]]; then : > "$events_file"; fi
                sleep "$QUOTA_DEBOUNCE_SECONDS"
            done
            kill "$iw_pid" 2>/dev/null
        else
            while true; do
                sleep "$QUOTA_CHECK_INTERVAL_FAST"
                _quota_check_once; local rc=$?
                [[ "$rc" -ne 0 ]] && break
            done
        fi
        rm -f "$events_file"
    ) &
    local watchdog_pid=$!
    if [[ -n "$previous_watchdog_name" ]]; then export TCS_QUOTA_WATCHDOG="$previous_watchdog_name"; else unset TCS_QUOTA_WATCHDOG; fi
    printf '%s\n' "$watchdog_pid" > "$META_DIR/$name.quota.pid"
    chmod 600 "$META_DIR/$name.quota.pid" 2>/dev/null || true
}

stop_quota_watchdog() {
    local name="$1"; local pidfile="$META_DIR/$name.quota.pid"
    if is_quota_watchdog_running "$name"; then
        local pid; pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
        kill_tree "$pid" TERM; sleep 1; kill_tree "$pid" KILL
    fi
    rm -f "$pidfile" "$META_DIR/$name.quota.events"
    if command -v pkill >/dev/null 2>&1; then pkill -f "inotifywait.*${CODESPACES_DIR}/${name}\$" 2>/dev/null || true; fi
}

quota_gate_reconcile() {
    local name="$1" quota resume web_live=0 ssh_live=0 ts
    quota=$(get_quota_mb "$name")

    if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then
        if [[ "$quota" -gt 0 ]] && quota_usage_exceeded "$name"; then
            write_quota_gate_state "$name" 1 || true
            start_filemanager "$name" || true
            start_quota_watchdog "$name"
            return 0
        fi

        resume=$(cat "$META_DIR/$name.quota.resume" 2>/dev/null || echo no)
        rm -f "$META_DIR/$name.quota.exceeded" "$META_DIR/$name.quota.resume"
        write_quota_gate_state "$name" 0 || true
        stop_filemanager "$name" 2>/dev/null || true
        case "$resume" in
            web) start_codespace "$name" --quiet || true ;;
            ssh-only)
                [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == on ]] && switch_codespace_to_ssh_only "$name" >/dev/null 2>&1 || true
                ;;
        esac
    elif [[ "$quota" -gt 0 ]] && quota_usage_exceeded "$name"; then
        is_running "$name" && web_live=1
        is_ssh_running "$name" && ssh_live=1
        resume=no
        if [[ "$web_live" -eq 1 ]]; then
            resume=web
            [[ "$(cat "$META_DIR/$name.sshonly" 2>/dev/null || true)" == on ]] && resume=ssh-only
        elif [[ "$ssh_live" -eq 1 ]]; then
            resume=ssh-only
        fi
        printf '%s\n' "$resume" > "$META_DIR/$name.quota.resume"
        chmod 600 "$META_DIR/$name.quota.resume" 2>/dev/null || true
        touch "$META_DIR/$name.quota.exceeded"
        write_quota_gate_state "$name" 1 || true
        ts=$(date "+%Y-%m-%d %H:%M:%S")
        echo "[$ts] QUOTA LIMIT CHANGED: access locked at $(get_codespace_size_mb "$name")MB / ${quota}MB" >> "$META_DIR/$name.quota.log"
        # Disconnect existing sessions and leave only the forced-command SSH gate.
        stop_codespace "$name" --no-fm --keep-ssh
        if [[ "$ssh_live" -eq 1 ]]; then
            stop_codespace_ssh "$name" --keep-mount
            start_codespace_ssh "$name" || true
        fi
        start_filemanager "$name" || true
        write_quota_gate_state "$name" 1 || true
    fi

    if [[ "$quota" -eq 0 ]]; then
        stop_quota_watchdog "$name"
    elif is_running "$name" || is_ssh_running "$name" || is_filemanager_running "$name"; then
        start_quota_watchdog "$name"
    fi
    return 0
}
hard_quota_supported() {
    if [[ -f "$HARD_QUOTA_CAPABILITY_FILE" ]]; then [[ "$(cat "$HARD_QUOTA_CAPABILITY_FILE" 2>/dev/null)" == "yes" ]]; return; fi
    local result="no"
    if command -v mount >/dev/null 2>&1 && command -v umount >/dev/null 2>&1 && command -v mkfs.ext4 >/dev/null 2>&1 && [[ "$(id -u)" -eq 0 ]]; then
        local test_img test_mnt
        test_img=$(mktemp -u "${QUOTA_IMAGES_DIR}/.cap_test.XXXXXX.img")
        test_mnt=$(mktemp -d "${QUOTA_IMAGES_DIR}/.cap_test.XXXXXX.mnt")
        if truncate -s 8M "$test_img" 2>/dev/null && mkfs.ext4 -q -F "$test_img" >/dev/null 2>&1 && mount -o loop "$test_img" "$test_mnt" >/dev/null 2>&1; then
            umount "$test_mnt" >/dev/null 2>&1; result="yes"
        fi
        rm -f "$test_img"; rmdir "$test_mnt" 2>/dev/null
    fi
    echo "$result" > "$HARD_QUOTA_CAPABILITY_FILE"
    [[ "$result" == "yes" ]]
}

mount_hard_quota() {
    local name="$1"; local rootfs="$CODESPACES_DIR/$name"; local img
    img=$(quota_image_path "$name")
    is_quota_image_mounted "$name" && return 0
    [[ -f "$img" ]] || { echo -e "${RED}Hard-quota image missing.${RESET}"; return 1; }
    mkdir -p "$rootfs"
    mount -o loop "$img" "$rootfs" >/dev/null 2>&1 || { echo -e "${RED}Mount failed.${RESET}"; return 1; }
    return 0
}

unmount_hard_quota() {
    local name="$1"; local rootfs="$CODESPACES_DIR/$name"
    is_quota_image_mounted "$name" || return 0
    sync 2>/dev/null
    umount "$rootfs" >/dev/null 2>&1 || { sleep 1; umount "$rootfs" >/dev/null 2>&1; }
}

enable_hard_quota() {
    local name="$1" quota_mb="$2"; local rootfs="$CODESPACES_DIR/$name"; local img
    img=$(quota_image_path "$name")
    hard_quota_supported || { echo -e "${RED}Hard quotas unsupported.${RESET}"; return 1; }
    [[ "$quota_mb" -lt 64 ]] && { echo -e "${RED}Min 64MB.${RESET}"; return 1; }
    local was_running=0
    if is_running "$name"; then was_running=1; stop_filemanager "$name" 2>/dev/null || true; stop_codespace "$name" --no-fm; fi
    unmount_hard_quota "$name"
    local current_used_mb; current_used_mb=$(du -sm "$rootfs" 2>/dev/null | awk '{print $1}')
    if [[ -n "$current_used_mb" && "$current_used_mb" -gt 0 ]]; then
        local headroom_mb=$(( current_used_mb + current_used_mb / 5 + 32 ))
        [[ "$quota_mb" -lt "$headroom_mb" ]] && { echo -e "${RED}Too small.${RESET}"; return 1; }
    fi
    truncate -s "${quota_mb}M" "$img" 2>/dev/null || { echo -e "${RED}Alloc failed.${RESET}"; return 1; }
    mkfs.ext4 -q -F "$img" >/dev/null 2>&1 || { rm -f "$img"; return 1; }
    local staging; staging=$(mktemp -d "${QUOTA_IMAGES_DIR}/.mount.${name}.XXXXXX")
    mount -o loop "$img" "$staging" >/dev/null 2>&1 || { rm -f "$img"; rmdir "$staging"; return 1; }
    cp -a "$rootfs/." "$staging/" 2>/dev/null || { umount "$staging"; rmdir "$staging"; rm -f "$img"; return 1; }
    umount "$staging"; rmdir "$staging"
    local backup_dir="${rootfs}.pre-hardquota"
    rm -rf "$backup_dir"; mv "$rootfs" "$backup_dir"; mkdir -p "$rootfs"
    mount -o loop "$img" "$rootfs" >/dev/null 2>&1 || { rmdir "$rootfs"; mv "$backup_dir" "$rootfs"; rm -f "$img"; return 1; }
    rm -rf "$backup_dir"
    echo "hard" > "$META_DIR/$name.quota.mode"
    set_quota_mb "$name" "$quota_mb"
    rm -f "$META_DIR/$name.quota.exceeded"
    stop_quota_watchdog "$name"
    [[ "$was_running" -eq 1 ]] && start_codespace "$name"
    return 0
}

disable_hard_quota() {
    local name="$1"; local rootfs="$CODESPACES_DIR/$name"; local img
    img=$(quota_image_path "$name")
    local was_running=0
    if is_running "$name"; then was_running=1; stop_filemanager "$name" 2>/dev/null || true; stop_codespace "$name" --no-fm; fi
    mount_hard_quota "$name" || return 1
    local plain_dir="${rootfs}.plain"; rm -rf "$plain_dir"; mkdir -p "$plain_dir"
    cp -a "$rootfs/." "$plain_dir/" 2>/dev/null || { rm -rf "$plain_dir"; return 1; }
    unmount_hard_quota "$name"; rmdir "$rootfs"; mv "$plain_dir" "$rootfs"; rm -f "$img"
    echo "soft" > "$META_DIR/$name.quota.mode"
    [[ "$was_running" -eq 1 ]] && start_codespace "$name"
    return 0
}

resize_hard_quota() {
    local name="$1" new_mb="$2"; local img; img=$(quota_image_path "$name")
    local cur_mb; cur_mb=$(get_quota_mb "$name")
    [[ "$new_mb" -le "$cur_mb" ]] && return 1
    truncate -s "${new_mb}M" "$img" 2>/dev/null || return 1
    if is_quota_image_mounted "$name"; then resize2fs "$img" >/dev/null 2>&1
    else
        if command -v losetup >/dev/null 2>&1; then
            local dev; dev=$(losetup -f --show "$img" 2>/dev/null)
            if [[ -n "$dev" ]]; then resize2fs "$dev" >/dev/null 2>&1; losetup -d "$dev" >/dev/null 2>&1; fi
        fi
    fi
    set_quota_mb "$name" "$new_mb"; return 0
}

set_quota_interactive() {
    local name="$1"; ensure_quota_files "$name"; clear; banner
    echo -e "${BOLD}Storage quota: $name${RESET}"
    echo -e "  Current usage: $(format_quota_usage "$name")"
    local mode; mode=$(get_quota_mode "$name")
    local hq_ok=0; hard_quota_supported && hq_ok=1
    if [[ "$hq_ok" -eq 1 ]]; then
        echo "  1) Set soft limit  2) Set hard limit  3) Grow hard  4) Disable hard  0) Cancel"
        read -rp "> " menu_choice
        case "$menu_choice" in
            1) read -rp "Soft MB (0=unlim): " q; [[ "$q" =~ ^[0-9]+$ ]] && { [[ "$mode" == "hard" ]] && disable_hard_quota "$name"; set_quota_mb "$name" "$q"; [[ "$q" -eq 0 ]] && stop_quota_watchdog "$name" || { is_running "$name" && start_quota_watchdog "$name"; }; } ;;
            2) read -rp "Hard MB: " q; [[ "$q" =~ ^[0-9]+$ ]] && enable_hard_quota "$name" "$q" ;;
            3) [[ "$mode" == "hard" ]] && { read -rp "New MB: " q; [[ "$q" =~ ^[0-9]+$ ]] && resize_hard_quota "$name" "$q"; } ;;
            4) [[ "$mode" == "hard" ]] && disable_hard_quota "$name" ;;
        esac
    else
        read -rp "Soft MB (0=unlim, blank=keep): " q
        if [[ -n "$q" && "$q" =~ ^[0-9]+$ ]]; then
            set_quota_mb "$name" "$q"
            [[ "$q" -eq 0 ]] && stop_quota_watchdog "$name" || { is_running "$name" && start_quota_watchdog "$name"; }
        fi
    fi
    quota_gate_reconcile "$name"
    press_any_key
}

is_proxy_enabled() { local name="$1"; local state; state=$(cat "$META_DIR/$name.proxyenabled" 2>/dev/null || echo "on"); [[ "$state" == "on" ]]; }


proxy_status_plain() {
    local name="$1" port
    ensure_network_files "$name"
    if ! is_proxy_enabled "$name"; then
        echo "proxy:off"
    elif is_proxy_running "$name"; then
        port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
        echo "proxy:on:${port:-?}"
    elif is_running "$name"; then
        echo "proxy:on:error"
    else
        echo "proxy:on"
    fi
}

proxy_status_colored() {
    local name="$1" port
    ensure_network_files "$name"
    if ! is_proxy_enabled "$name"; then
        echo -e "${RED}OFF${RESET} (press p to enable)"
    elif is_proxy_running "$name"; then
        port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
        echo -e "${GREEN}ON${RESET} (running on 127.0.0.1:${port:-?})"
    elif is_running "$name"; then
        echo -e "${RED}ON but proxy failed to start${RESET}"
    else
        echo -e "${YELLOW}ON${RESET} (starts automatically with the codespace)"
    fi
}

recent_domains() {
    local name="$1" limit="${2:-20}" logf="$META_DIR/$name.netlog"
    [[ -f "$logf" ]] || return 0
    awk 'NF { print $NF }' "$logf" 2>/dev/null \
        | sed -E 's/:([0-9]+)$//; s/^\[//; s/\]$//' \
        | awk 'NF && !seen[$0]++' \
        | tail -n "$limit"
}

normalize_domain_input() {
    local raw="$1"
    python3 - "$raw" <<'PYEOF'
import sys
from urllib.parse import urlsplit
raw = sys.argv[1].strip().lstrip(".")
try:
    parsed = urlsplit(raw if "://" in raw else "//" + raw)
    host = (parsed.hostname or "").strip().lower().rstrip(".")
    if host:
        print(host.encode("idna").decode("ascii"))
except (ValueError, UnicodeError):
    pass
PYEOF
}

proxy_pid_alive() {
    local name="$1" pidfile="$META_DIR/$1.proxy.pid" pid
    [[ -f "$pidfile" ]] || return 1
    pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
    [[ -n "$pid" ]] || { rm -f "$pidfile"; return 1; }
    kill -0 "$pid" 2>/dev/null || { rm -f "$pidfile"; return 1; }
    return 0
}

proxy_port_is_listening() {
    local port="$1"
    [[ "$port" =~ ^[0-9]+$ ]] || return 1
    (exec 3<>"/dev/tcp/127.0.0.1/$port"; exec 3>&-; exec 3<&-) >/dev/null 2>&1
}

is_proxy_running() {
    local name="$1" port
    proxy_pid_alive "$name" || return 1
    port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
    proxy_port_is_listening "$port"
}

wait_for_proxy_ready() {
    local name="$1" attempts="${2:-50}" port i
    port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
    for ((i=0; i<attempts; i++)); do
        proxy_pid_alive "$name" || return 1
        proxy_port_is_listening "$port" && return 0
        sleep 0.1
    done
    return 1
}

start_network_proxy() {
    local name="$1" proxy_port="" pid logf
    ensure_network_files "$name"
    is_proxy_enabled "$name" || return 1

    if ! command -v python3 >/dev/null 2>&1; then
        echo -e "${RED}[!] python3 is not installed in Termux.${RESET}" >&2
        echo -e "${YELLOW}    Install it with: pkg install python${RESET}" >&2
        return 1
    fi

    ensure_proxy_script
    is_proxy_running "$name" && return 0

    # Kill a stale process recorded in the PID file before starting another one.
    if proxy_pid_alive "$name"; then stop_network_proxy "$name"; fi

    if [[ -f "$META_DIR/$name.proxyport" ]]; then
        proxy_port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
        is_proxy_port_free "$proxy_port" "$name" || proxy_port=""
    fi
    [[ -z "$proxy_port" ]] && proxy_port=$(find_free_proxy_port "$name")
    if [[ -z "$proxy_port" ]]; then
        echo -e "${RED}[!] No free proxy port in $PROXY_PORT_RANGE_START-$PROXY_PORT_RANGE_END.${RESET}" >&2
        return 1
    fi

    echo "$proxy_port" > "$META_DIR/$name.proxyport"
    logf="$META_DIR/$name.proxy.log"
    : > "$logf"

    if command -v setsid >/dev/null 2>&1; then
        nohup setsid python3 -u "$NETPROXY_SCRIPT" \
            --port "$proxy_port" \
            --log "$META_DIR/$name.netlog" \
            --mode-file "$META_DIR/$name.netmode" \
            --blocklist "$META_DIR/$name.blocklist" \
            --allowlist "$META_DIR/$name.allowlist" \
            </dev/null >"$logf" 2>&1 &
    else
        nohup python3 -u "$NETPROXY_SCRIPT" \
            --port "$proxy_port" \
            --log "$META_DIR/$name.netlog" \
            --mode-file "$META_DIR/$name.netmode" \
            --blocklist "$META_DIR/$name.blocklist" \
            --allowlist "$META_DIR/$name.allowlist" \
            </dev/null >"$logf" 2>&1 &
    fi
    pid=$!
    echo "$pid" > "$META_DIR/$name.proxy.pid"

    if ! wait_for_proxy_ready "$name" 50; then
        echo -e "${RED}[!] Proxy failed to become ready.${RESET}" >&2
        echo -e "${YELLOW}    Python: $(python3 --version 2>&1)${RESET}" >&2
        echo -e "${YELLOW}    Script: $NETPROXY_SCRIPT${RESET}" >&2
        echo -e "${YELLOW}    PID: $pid   Port: $proxy_port${RESET}" >&2
        if [[ -s "$logf" ]]; then
            echo -e "${YELLOW}---- proxy log ----${RESET}" >&2
            tail -n 30 "$logf" >&2
            echo -e "${YELLOW}-------------------${RESET}" >&2
        else
            echo -e "${YELLOW}    Proxy log is empty.${RESET}" >&2
        fi
        stop_network_proxy "$name"
        return 1
    fi
    return 0
}

stop_network_proxy() {
    local name="$1" pidfile="$META_DIR/$1.proxy.pid" pid
    if [[ -f "$pidfile" ]]; then
        pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
        if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
            kill_tree "$pid" TERM
            sleep 1
            kill -0 "$pid" 2>/dev/null && kill_tree "$pid" KILL
        fi
    fi
    rm -f "$pidfile"
}

reconcile_codespace_proxy() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" proxy_port=""
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$rootfs" ]] || { echo "Unknown codespace '$name'" >&2; return 1; }
    ensure_network_files "$name"
    if is_proxy_enabled "$name"; then
        start_network_proxy "$name" || { echo "Proxy is enabled but the listener could not start for '$name'." >&2; return 1; }
        proxy_port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
        [[ "$proxy_port" =~ ^[0-9]{1,5}$ ]] && (( proxy_port >= 1 && proxy_port <= 65535 )) || { echo "Invalid proxy port for '$name'." >&2; return 1; }
        write_apt_proxy_conf "$rootfs" "$proxy_port" on
        write_shell_proxy_conf "$rootfs" "$proxy_port" on
    else
        stop_network_proxy "$name"
        write_apt_proxy_conf "$rootfs" "" off
        write_shell_proxy_conf "$rootfs" "" off
    fi
    return 0
}

FILEMANAGER_SCRIPT="$BASE_DIR/filemanager.php"
FILEMANAGER_PROXY_SCRIPT="$BASE_DIR/filemanager_proxy.py"

ensure_filemanager_script() {
    local marker="$BASE_DIR/.filemanager_v9"

    if [[ -f "$FILEMANAGER_SCRIPT" && -f "$marker" ]]; then
        return 0
    fi

    cat > "$FILEMANAGER_SCRIPT" << 'FM_PHPEOF'
<?php
date_default_timezone_set('UTC');

if (!defined('SCANDIR_SORT_NONE')) {
    define('SCANDIR_SORT_NONE', 1);
}

$cookieSecure =
    (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ||
    (($_SERVER['REMOTE_ADDR'] ?? '') === '127.0.0.1' &&
     (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https'));

ini_set('session.use_strict_mode', '1');
ini_set('session.use_only_cookies', '1');
ini_set('session.cookie_httponly', '1');

if ($cookieSecure) {
    ini_set('session.cookie_secure', '1');
}

session_name('FM_RECOVERY_SESSID');

if (PHP_VERSION_ID >= 70300) {
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'domain' => '',
        'secure' => $cookieSecure,
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
} else {
    session_set_cookie_params(0, '/', '', $cookieSecure, true);
}

session_start();

header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: DENY');
header('Referrer-Policy: same-origin');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Pragma: no-cache');

$rootfs = getenv('FM_ROOTFS') ?: '/';
$passFile = getenv('FM_PASS_FILE') ?: '';
$shareFile = getenv('FM_SHARE_FILE') ?: (__DIR__ . '/shares.json');
$publicBaseUrl = rtrim((string)(getenv('FM_PUBLIC_URL') ?: ''), '/');
$csName = getenv('FM_NAME') ?: 'codespace';

$authPass = '';
if ($passFile !== '' && is_file($passFile)) {
    $authPass = trim((string)file_get_contents($passFile));
}

define('FM_CREDIT', 'Made By Aryan Giri | giriaryan694-a11y');

$rootReal = realpath($rootfs);
if ($rootReal === false) {
    http_response_code(500);
    exit('Invalid FM_ROOTFS.');
}

if (!function_exists('str_starts_with')) {
    function str_starts_with($haystack, $needle) {
        $haystack = (string)$haystack;
        $needle = (string)$needle;

        if ($needle === '') {
            return true;
        }

        return strncmp($haystack, $needle, strlen($needle)) === 0;
    }
}

function csrf_token() {
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }

    return $_SESSION['csrf'];
}

function check_csrf($token) {
    return !empty($_SESSION['csrf']) && is_string($token) && hash_equals($_SESSION['csrf'], $token);
}

function h($value) {
    return htmlspecialchars((string)$value, ENT_QUOTES, 'UTF-8');
}

function human_size($bytes) {
    $bytes = max(0, (int)$bytes);

    if ($bytes < 1024) {
        return $bytes . ' B';
    }

    if ($bytes < 1048576) {
        return round($bytes / 1024, 1) . ' KB';
    }

    if ($bytes < 1073741824) {
        return round($bytes / 1048576, 1) . ' MB';
    }

    return round($bytes / 1073741824, 2) . ' GB';
}

function fm_url($params = []) {
    $script = isset($_SERVER['SCRIPT_NAME']) ? (string)$_SERVER['SCRIPT_NAME'] : '/';

    if ($script === '') {
        $script = '/';
    }

    $query = http_build_query($params, '', '&');

    if ($query === '') {
        return $script;
    }

    return $script . '?' . $query;
}

function dir_url($dirRel, $page = null) {
    $params = [];

    $dirRel = (string)$dirRel;

    if ($dirRel !== '') {
        $params['dir'] = $dirRel;
    }

    if ($page !== null && $page > 1) {
        $params['page'] = $page;
    }

    return fm_url($params);
}

function path_prefix($root) {
    return $root === '/' ? '/' : $root . '/';
}

function safe_path($rel, $rootfs, $allowSymlink = false) {
    $root = realpath($rootfs);

    if ($root === false) {
        return null;
    }

    $rel = str_replace(["\0", '\\'], ['', '/'], (string)$rel);
    $rel = trim($rel);

    if ($rel === '' || $rel === '.' || $rel === '/') {
        return $root;
    }

    $rel = ltrim($rel, '/');

    $parts = [];

    foreach (explode('/', $rel) as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }

        if ($part === '..') {
            if (!$parts) {
                return null;
            }

            array_pop($parts);
            continue;
        }

        $parts[] = $part;
    }

    if (!$parts) {
        return $root;
    }

    $base = rtrim($root, '/');
    $logical = ($base === '' ? '/' : $base . '/') . implode('/', $parts);

    if (is_link($logical)) {
        return $allowSymlink ? $logical : null;
    }

    if (!file_exists($logical)) {
        return null;
    }

    $real = realpath($logical);

    if ($real === false) {
        return null;
    }

    if ($real === $root) {
        return $real;
    }

    if (!str_starts_with($real, path_prefix($root))) {
        return null;
    }

    return $real;
}

function parent_rel($rel) {
    $rel = str_replace(["\0", '\\'], ['', '/'], (string)$rel);
    $rel = trim($rel);
    $rel = trim($rel, '/');

    if ($rel === '') {
        return '';
    }

    $parts = explode('/', $rel);
    array_pop($parts);

    return implode('/', $parts);
}

function rel_from_root($path, $root) {
    if ($path === $root) {
        return '';
    }

    $rel = substr($path, strlen($root));

    return trim(str_replace('\\', '/', $rel), '/');
}

function verify_password($input, $stored) {
    $stored = trim((string)$stored);
    $input = (string)$input;

    if ($stored === '') {
        return false;
    }

    if (function_exists('password_get_info')) {
        $info = password_get_info($stored);

        if (!empty($info['algo'])) {
            return password_verify($input, $stored);
        }
    }

    return hash_equals($stored, $input);
}

function fm_rate_limit($result = 'check') {
    $dir = __DIR__ . '/rate-limit';
    if (!is_dir($dir) && !@mkdir($dir, 0700, true) && !is_dir($dir)) {
        return ['locked' => false, 'retry_after' => 0];
    }

    $ip = (string)($_SERVER['REMOTE_ADDR'] ?? 'unknown');
    $file = $dir . '/' . hash('sha256', $ip) . '.json';
    $fp = @fopen($file, 'c+');
    if ($fp === false) {
        return ['locked' => false, 'retry_after' => 0];
    }

    @chmod($file, 0600);
    $state = ['attempts' => 0, 'locked_until' => 0];
    if (@flock($fp, LOCK_EX)) {
        rewind($fp);
        $raw = stream_get_contents($fp);
        $saved = json_decode((string)$raw, true);
        if (is_array($saved)) {
            $state['attempts'] = max(0, (int)($saved['attempts'] ?? 0));
            $state['locked_until'] = max(0, (int)($saved['locked_until'] ?? 0));
        }

        $now = time();
        if ($result === 'success') {
            $state = ['attempts' => 0, 'locked_until' => 0];
        } elseif ($result === 'failure' && $now >= $state['locked_until']) {
            $state['attempts']++;
            if ($state['attempts'] >= 8) {
                $state['attempts'] = 0;
                $state['locked_until'] = $now + 300;
            }
        }

        ftruncate($fp, 0);
        rewind($fp);
        fwrite($fp, json_encode($state));
        fflush($fp);
        flock($fp, LOCK_UN);
    }
    fclose($fp);

    $retry = max(0, (int)$state['locked_until'] - time());
    return ['locked' => $retry > 0, 'retry_after' => $retry];
}

function del_tree($path) {
    if (is_link($path)) {
        return @unlink($path);
    }

    if (!is_dir($path)) {
        return @unlink($path);
    }

    $stack = [$path];
    $removeDirs = [];

    while ($stack) {
        $current = array_pop($stack);

        $items = @scandir($current);

        if ($items === false) {
            return false;
        }

        foreach ($items as $name) {
            if ($name === '.' || $name === '..') {
                continue;
            }

            $p = $current . '/' . $name;

            if (is_link($p)) {
                if (!@unlink($p)) {
                    return false;
                }
                continue;
            }

            if (is_dir($p)) {
                $stack[] = $p;
                continue;
            }

            if (!@unlink($p)) {
                return false;
            }
        }

        $removeDirs[] = $current;
    }

    foreach (array_reverse($removeDirs) as $dir) {
        if (!@rmdir($dir)) {
            return false;
        }
    }

    return true;
}

function share_store_read_locked($fp) {
    rewind($fp);
    $raw = stream_get_contents($fp);
    $decoded = json_decode((string)$raw, true);
    return is_array($decoded) ? $decoded : [];
}

function share_store_write_locked($fp, $data) {
    $json = json_encode($data, JSON_UNESCAPED_SLASHES);
    if (!is_string($json)) {
        return false;
    }
    rewind($fp);
    if (!ftruncate($fp, 0)) {
        return false;
    }
    $written = fwrite($fp, $json);
    fflush($fp);
    return $written === strlen($json);
}

function stream_shared_file($rel, $rootfs, $rootReal) {
    $target = safe_path($rel, $rootfs, false);
    if ($target === null || !is_file($target) || is_link($target)) {
        http_response_code(404);
        exit('Shared file not found or no longer available.');
    }
    $targetReal = realpath($target);
    if ($targetReal === false ||
        ($targetReal !== $rootReal && !str_starts_with($targetReal, path_prefix($rootReal)))) {
        http_response_code(404);
        exit('Shared file not found.');
    }
    $handle = @fopen($targetReal, 'rb');
    if ($handle === false) {
        http_response_code(404);
        exit('Shared file not available.');
    }
    $opened = @fstat($handle);
    clearstatcache(true, $targetReal);
    $pathStat = @lstat($targetReal);
    $regular = is_array($opened) && is_array($pathStat) &&
        (($opened['mode'] & 0170000) === 0100000) &&
        (($pathStat['mode'] & 0170000) === 0100000) &&
        (string)$opened['dev'] === (string)$pathStat['dev'] &&
        (string)$opened['ino'] === (string)$pathStat['ino'];
    if (!$regular) {
        fclose($handle);
        http_response_code(404);
        exit('Shared file not available.');
    }
    $filename = basename($targetReal);
    $fallback = preg_replace('/[^A-Za-z0-9._-]/', '_', $filename);
    if ($fallback === '' || $fallback === '.' || $fallback === '..') {
        $fallback = 'download';
    }
    header('Content-Type: application/octet-stream');
    header('Content-Disposition: attachment; filename="' . $fallback . '"; filename*=UTF-8\'\'' . rawurlencode($filename));
    header('Content-Length: ' . (string)max(0, (int)$opened['size']));
    header('X-Content-Type-Options: nosniff');
    header('Cache-Control: no-store');
    header('Referrer-Policy: no-referrer');
    fpassthru($handle);
    fclose($handle);
    exit;
}

function php_function_disabled($name) {
    static $disabled = null;

    if ($disabled === null) {
        $disabled = array_map('trim', explode(',', (string)ini_get('disable_functions')));
    }

    return !function_exists($name) || in_array($name, $disabled, true);
}

function shell_run($cmd) {
    if (!php_function_disabled('shell_exec')) {
        $out = @shell_exec($cmd);
        if ($out !== null && $out !== false) {
            return $out;
        }
    }

    if (!php_function_disabled('exec')) {
        $lines = [];
        @exec($cmd, $lines);
        if ($lines) {
            return implode("\n", $lines) . "\n";
        }
    }

    if (!php_function_disabled('popen')) {
        $fp = @popen($cmd, 'r');
        if ($fp) {
            $data = stream_get_contents($fp);
            pclose($fp);
            if ($data !== false && $data !== '') {
                return $data;
            }
        }
    }

    if (!php_function_disabled('proc_open')) {
        $descriptors = [1 => ['pipe', 'w'], 2 => ['pipe', 'w']];
        $pipes = [];
        $proc = @proc_open($cmd, $descriptors, $pipes);
        if (is_resource($proc)) {
            $data = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            fclose($pipes[2]);
            proc_close($proc);
            if ($data !== false && $data !== '') {
                return $data;
            }
        }
    }

    return null;
}

function dir_sizes_via_du($dir) {
    $escaped = escapeshellarg($dir);
    $timeoutOut = shell_run('command -v timeout 2>/dev/null');
    $cmd = (trim((string)$timeoutOut) !== '')
        ? "timeout 12 du -sb --max-depth=1 $escaped 2>/dev/null"
        : "du -sb --max-depth=1 $escaped 2>/dev/null";

    $out = shell_run($cmd);

    if ($out === null || trim($out) === '') {
        return null;
    }

    $sizes = [];

    foreach (explode("\n", trim($out)) as $line) {
        if ($line === '') {
            continue;
        }

        $parts = preg_split('/\s+/', $line, 2);

        if (count($parts) < 2 || !ctype_digit($parts[0])) {
            continue;
        }

        $sizes[$parts[1]] = (int)$parts[0];
    }

    return $sizes ?: null;
}

function dir_size_native($dir, $deadline) {
    $total = 0;
    $stack = [$dir];
    $timedOut = false;

    while ($stack) {
        $current = array_pop($stack);
        $items = @scandir($current, SCANDIR_SORT_NONE);

        if ($items === false) {
            continue;
        }

        foreach ($items as $name) {
            if ($name === '.' || $name === '..') {
                continue;
            }

            $path = $current . '/' . $name;
            $st = @lstat($path);

            if ($st === false) {
                continue;
            }

            $mode = $st['mode'] & 0170000;

            if ($mode === 0120000) {
                continue;
            }

            if ($mode === 0040000) {
                $stack[] = $path;
            } else {
                $total += (int)($st['size'] ?? 0);
            }
        }

        if (microtime(true) > $deadline) {
            $timedOut = true;
            break;
        }
    }

    return [$total, $timedOut];
}

function scan_fast($dir, $rel) {
    $items = @scandir($dir, SCANDIR_SORT_NONE);

    if ($items === false) {
        return [];
    }

    $dirSizes = dir_sizes_via_du($dir);
    $nativeDeadline = microtime(true) + 8;

    $out = [];

    foreach ($items as $name) {
        if ($name === '.' || $name === '..') {
            continue;
        }

        $path = $dir . '/' . $name;
        $entryRel = ($rel === '' ? $name : $rel . '/' . $name);

        $st = @lstat($path);

        if ($st === false) {
            $out[] = [
                'name' => $name,
                'rel' => $entryRel,
                'is_dir' => false,
                // Treat unreadable or externally-targeted entries as links/inaccessible.
                // This fails closed: the UI will not offer a download action.
                'is_link' => true,
                'size' => 0,
                'size_human' => '-',
                'mtime' => 0,
            ];
            continue;
        }

        $mode = $st['mode'] & 0170000;

        $isLink = ($mode === 0120000);
        $isDir = (!$isLink && $mode === 0040000);

        if ($isDir) {
            if ($dirSizes !== null && isset($dirSizes[$path])) {
                $size = $dirSizes[$path];
                $sizeHuman = human_size($size);
            } elseif ($dirSizes === null && microtime(true) < $nativeDeadline) {
                list($size, $timedOut) = dir_size_native($path, $nativeDeadline);
                $sizeHuman = human_size($size) . ($timedOut ? '+' : '');
            } else {
                $size = 0;
                $sizeHuman = '—';
            }
        } else {
            $size = (int)($st['size'] ?? 0);
            $sizeHuman = human_size($size);
        }

        $out[] = [
            'name' => $name,
            'rel' => $entryRel,
            'is_dir' => $isDir,
            'is_link' => $isLink,
            'size' => $size,
            'size_human' => $sizeHuman,
            'mtime' => (int)($st['mtime'] ?? 0),
        ];
    }

    return $out;
}




if (!isset($_SESSION['attempts'])) {
    $_SESSION['attempts'] = 0;
}

if (!isset($_SESSION['lockuntil'])) {
    $_SESSION['lockuntil'] = 0;
}

$err = null;

if ($_SERVER['REQUEST_METHOD'] === 'GET' && array_key_exists('share', $_GET)) {
    $token = is_string($_GET['share']) ? $_GET['share'] : '';
    if (!preg_match('/^[a-f0-9]{64}$/', $token)) {
        http_response_code(404);
        exit('Share link is invalid or expired.');
    }
    $fp = @fopen($shareFile, 'c+');
    if ($fp === false || !@flock($fp, LOCK_EX)) {
        if (is_resource($fp)) fclose($fp);
        http_response_code(503);
        exit('Share service is temporarily unavailable.');
    }
    @chmod($shareFile, 0600);
    $shares = share_store_read_locked($fp);
    $now = time();
    foreach ($shares as $key => $entry) {
        if (!is_array($entry) || (int)($entry['expires'] ?? 0) <= $now || (int)($entry['remaining'] ?? 0) <= 0) {
            unset($shares[$key]);
        }
    }
    $key = hash('sha256', $token);
    $entry = $shares[$key] ?? null;
    if (!is_array($entry) || (int)($entry['expires'] ?? 0) <= $now || (int)($entry['remaining'] ?? 0) <= 0) {
        share_store_write_locked($fp, $shares);
        flock($fp, LOCK_UN);
        fclose($fp);
        http_response_code(404);
        exit('Share link is invalid or expired.');
    }
    $entry['remaining'] = max(0, (int)$entry['remaining'] - 1);
    if ($entry['remaining'] <= 0) unset($shares[$key]);
    else $shares[$key] = $entry;
    share_store_write_locked($fp, $shares);
    flock($fp, LOCK_UN);
    fclose($fp);
    stream_shared_file((string)($entry['path'] ?? ''), $rootfs, $rootReal);
}

if ($_SERVER['REQUEST_METHOD'] === 'GET' && array_key_exists('download', $_GET)) {
    if (empty($_SESSION['authed'])) {
        http_response_code(403);
        exit('Authentication required.');
    }

    $rel = is_string($_GET['download']) ? $_GET['download'] : '';
    if ($rel === '' || strlen($rel) > 4096) {
        http_response_code(400);
        exit('Invalid download path.');
    }

    // Do not follow symbolic links. Open the canonical in-root path, then
    // compare the opened inode with lstat() before sending any bytes.
    $target = safe_path($rel, $rootfs, false);
    if ($target === null || !is_file($target) || is_link($target)) {
        http_response_code(404);
        exit('File not found.');
    }

    $targetReal = realpath($target);
    if ($targetReal === false ||
        ($targetReal !== $rootReal && !str_starts_with($targetReal, path_prefix($rootReal)))) {
        http_response_code(404);
        exit('File not found.');
    }

    $handle = @fopen($targetReal, 'rb');
    if ($handle === false) {
        http_response_code(404);
        exit('File not available.');
    }

    $opened = @fstat($handle);
    clearstatcache(true, $targetReal);
    $pathStat = @lstat($targetReal);
    $regular = is_array($opened) && is_array($pathStat) &&
        (($opened['mode'] & 0170000) === 0100000) &&
        (($pathStat['mode'] & 0170000) === 0100000) &&
        (string)$opened['dev'] === (string)$pathStat['dev'] &&
        (string)$opened['ino'] === (string)$pathStat['ino'];

    if (!$regular) {
        fclose($handle);
        http_response_code(404);
        exit('File not available.');
    }

    $filename = basename($targetReal);
    $fallback = preg_replace('/[^A-Za-z0-9._-]/', '_', $filename);
    if ($fallback === '' || $fallback === '.' || $fallback === '..') {
        $fallback = 'download';
    }

    header('Content-Type: application/octet-stream');
    header('Content-Disposition: attachment; filename="' . $fallback . '"; filename*=UTF-8\'\'' . rawurlencode($filename));
    header('Content-Length: ' . (string)max(0, (int)$opened['size']));
    header('X-Content-Type-Options: nosniff');
    header('Cache-Control: no-store');
    fpassthru($handle);
    fclose($handle);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $action = $_POST['action'] ?? '';

    if ($action === 'login') {
        if (!check_csrf($_POST['csrf'] ?? null)) {
            $err = 'Invalid session token.';
        } elseif (time() < $_SESSION['lockuntil']) {
            http_response_code(429);
            exit('Locked. Wait ' . (int)($_SESSION['lockuntil'] - time()) . 's.');
        } elseif (($rate = fm_rate_limit('check'))['locked']) {
            http_response_code(429);
            header('Retry-After: ' . (int)$rate['retry_after']);
            exit('Too many sign-in attempts. Wait ' . (int)$rate['retry_after'] . ' seconds.');
        } else {
            $ok = ($authPass !== '') && verify_password((string)($_POST['password'] ?? ''), $authPass);

            if ($ok) {
                fm_rate_limit('success');
                session_regenerate_id(true);

                $_SESSION = [];
                $_SESSION['authed'] = true;
                $_SESSION['csrf'] = bin2hex(random_bytes(32));

                header('Location: ' . fm_url([]));
                exit;
            }

            fm_rate_limit('failure');
            if (++$_SESSION['attempts'] >= 5) {
                $_SESSION['lockuntil'] = time() + 60;
                $_SESSION['attempts'] = 0;
            }

            $err = 'Bad pass.';
        }
    } elseif ($action === 'logout') {
        if (!empty($_SESSION['authed'])) {
            $_SESSION = [];

            if (ini_get('session.use_cookies')) {
                $params = session_get_cookie_params();

                setcookie(
                    session_name(),
                    '',
                    time() - 42000,
                    $params['path'],
                    $params['domain'],
                    $params['secure'],
                    $params['httponly']
                );
            }

            session_destroy();
        }

        header('Location: ' . fm_url([]));
        exit;
    } elseif ($action === 'delete') {
        if (empty($_SESSION['authed']) || !check_csrf($_POST['csrf'] ?? null)) {
            http_response_code(403);
            exit('Forbidden');
        }

        $rel = (string)($_POST['path'] ?? '');
        $target = safe_path($rel, $rootfs, true);

        if (!$target || $target === $rootReal) {
            http_response_code(400);
            exit('Bad path');
        }

        if (!is_link($target) && !file_exists($target)) {
            http_response_code(404);
            exit('Not found');
        }

        $ok = del_tree($target);

        if (!$ok) {
            http_response_code(500);
            exit('Delete failed');
        }

        $parent = parent_rel($rel);

        if ($parent !== '' && safe_path($parent, $rootfs, false) === null) {
            $parent = '';
        }

        header('Location: ' . dir_url($parent));
        exit;
    } elseif ($action === 'share') {
        if (empty($_SESSION['authed']) || !check_csrf($_POST['csrf'] ?? null)) {
            http_response_code(403);
            exit('Forbidden');
        }
        $rel = (string)($_POST['path'] ?? '');
        $target = safe_path($rel, $rootfs, false);
        if (!$target || !is_file($target) || is_link($target) || $target === $rootReal) {
            http_response_code(400);
            exit('Choose a regular file to share.');
        }
        $token = bin2hex(random_bytes(32));
        $fp = @fopen($shareFile, 'c+');
        if ($fp === false || !@flock($fp, LOCK_EX)) {
            if (is_resource($fp)) fclose($fp);
            http_response_code(503);
            exit('Share service is temporarily unavailable.');
        }
        @chmod($shareFile, 0600);
        $shares = share_store_read_locked($fp);
        $now = time();
        foreach ($shares as $key => $entry) {
            if (!is_array($entry) || (int)($entry['expires'] ?? 0) <= $now || (int)($entry['remaining'] ?? 0) <= 0) {
                unset($shares[$key]);
            }
        }
        // Bound registry growth even when users repeatedly create links.
        if (count($shares) >= 200) {
            uasort($shares, function ($a, $b) {
                return (int)($a['expires'] ?? 0) <=> (int)($b['expires'] ?? 0);
            });
            while (count($shares) >= 200) {
                $oldest = array_key_first($shares);
                if ($oldest === null) break;
                unset($shares[$oldest]);
            }
        }
        $shares[hash('sha256', $token)] = [
            'path' => rel_from_root($target, $rootReal),
            'expires' => $now + 900,
            'remaining' => 10,
        ];
        if (!share_store_write_locked($fp, $shares)) {
            flock($fp, LOCK_UN);
            fclose($fp);
            http_response_code(500);
            exit('Could not create the share link.');
        }
        flock($fp, LOCK_UN);
        fclose($fp);
        $_SESSION['share_notice_url'] = ($publicBaseUrl !== '' ? $publicBaseUrl : '') . fm_url(['share' => $token]);
        $_SESSION['share_notice_name'] = basename($target);
        header('Location: ' . dir_url(parent_rel($rel)));
        exit;
    }
}

if (empty($_SESSION['authed'])) {
    $loginCsrf = csrf_token();
?>
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<meta name="author" content="<?=h(FM_CREDIT)?>">
<title>CodeSpace File Explorer</title>
<style>
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#111827;color:#e5e7eb;font-family:system-ui}
.card{width:min(380px,92vw);padding:28px;background:#1f2937;border-radius:14px}
h1{font-size:1.1rem;text-align:center;color:#f87171}
input,button{width:100%;padding:11px;border-radius:8px;font:inherit;margin-top:10px}
input{background:#111827;border:1px solid #374151;color:#fff}
button{border:0;background:#dc2626;color:#fff;cursor:pointer}
button:hover{background:#ef4444}
.error{color:#f87171;text-align:center}
.credit{margin-top:14px;font-size:.72rem;color:#9ca3af;text-align:center}
</style>
</head>
<body>
<main class="card">
<h1>CodeSpace File Explorer</h1>
<form method="post" action="<?=h(fm_url([]))?>">
<input type="hidden" name="action" value="login">
<input type="hidden" name="csrf" value="<?=h($loginCsrf)?>">
<input type="password" name="password" placeholder="Recovery password" autofocus required>
<p class="credit">During quota recovery, use the SSH password if the SSH listener was active; otherwise use the codespace password.</p>
<button>Unlock</button>
</form>
<?php if ($err): ?>
<p class="error"><?=h($err)?></p>
<?php endif; ?>
<footer class="credit"><?=h(FM_CREDIT)?></footer>
</main>
</body>
</html>
<?php
    exit;
}

$dirRelRaw = (string)($_GET['dir'] ?? '');
$dirPath = safe_path($dirRelRaw, $rootfs, false);

if ($dirPath === null || !is_dir($dirPath) || is_link($dirPath)) {
    $dirPath = $rootReal;
}

$dirRel = rel_from_root($dirPath, $rootReal);
$displayPath = '/' . $dirRel;

$crumbs = [['name' => '/', 'rel' => '']];

if ($dirRel !== '') {
    $acc = '';

    foreach (explode('/', $dirRel) as $part) {
        if ($part === '') {
            continue;
        }

        $acc .= '/' . $part;

        $crumbs[] = [
            'name' => $part,
            'rel' => ltrim($acc, '/'),
        ];
    }
}

$entries = scan_fast($dirPath, $dirRel);

usort($entries, function ($a, $b) {
    if ($a['is_dir'] !== $b['is_dir']) {
        return $a['is_dir'] ? -1 : 1;
    }

    if ($a['is_link'] !== $b['is_link']) {
        return $a['is_link'] ? 1 : -1;
    }

    return strcasecmp($a['name'], $b['name']);
});

$total = count($entries);

$perPage = (int)(getenv('FM_PER_PAGE') ?: 500);

if ($perPage < 100) {
    $perPage = 100;
}

if ($perPage > 2000) {
    $perPage = 2000;
}

$page = max(1, (int)($_GET['page'] ?? 1));
$pages = max(1, (int)ceil($total / $perPage));

if ($page > $pages) {
    $page = $pages;
}

$entries = array_slice($entries, ($page - 1) * $perPage, $perPage);
$csrf = csrf_token();
$shareNoticeUrl = (string)($_SESSION['share_notice_url'] ?? '');
$shareNoticeName = (string)($_SESSION['share_notice_name'] ?? '');
unset($_SESSION['share_notice_url'], $_SESSION['share_notice_name']);
?>
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<meta name="author" content="<?=h(FM_CREDIT)?>">
<title>CodeSpace File Explorer</title>
<style>
*{box-sizing:border-box}
body{margin:0;padding:16px;background:#111827;color:#e5e7eb;font-family:system-ui}
.share-notice{margin:12px 0;padding:14px;background:#132d2b;border:1px solid #25675a;border-radius:10px;color:#d1fae5}.share-notice p{font-size:.8rem;color:#a7c9bf}.share-row{display:flex;gap:8px;flex-wrap:wrap}.share-row input{flex:1;min-width:200px;background:#0b1716;border:1px solid #28594e;border-radius:7px;color:#e5e7eb;padding:9px}.share-row button{border:1px solid #287b67;background:#164e42;color:#e5e7eb;border-radius:7px;padding:8px 12px}
.wrap{max-width:1200px;margin:auto}
.header{display:flex;justify-content:space-between;gap:12px;background:#1f2937;padding:16px;border-radius:12px 12px 0 0}
.title{font-weight:700;color:#f87171}
.meta{font-size:.75rem;color:#9ca3af}
.credit{font-size:.72rem;color:#9ca3af}
.footer{margin-top:12px;text-align:center}
.logout,.del-btn,.download-btn{background:transparent;border:1px solid #ef4444;color:#f87171;border-radius:7px;padding:7px 10px;cursor:pointer}
.logout:hover,.del-btn:hover{background:#dc2626;color:#fff}.file-actions{display:flex;gap:7px;align-items:center;flex-wrap:wrap}.download-btn{display:inline-block;border:1px solid #2563eb;color:#bfdbfe;border-radius:7px;padding:7px 10px;text-decoration:none}.download-btn:hover{background:#1d4ed8;color:#fff}
.notice{margin:12px 0;padding:12px;background:#3f1d1d;border:1px solid #7f1d1d;border-radius:8px;color:#fca5a5}
.crumbs{display:flex;flex-wrap:wrap;gap:6px;padding:10px 12px;background:#172554}
.crumbs a{color:#bfdbfe;text-decoration:none}
.pager{display:flex;flex-wrap:wrap;gap:10px;align-items:center;justify-content:space-between;padding:10px 12px;background:#1f2937}
.pager a{color:#bfdbfe;text-decoration:none}
.table-wrap{overflow:auto;background:#1f2937;border-radius:0 0 12px 12px}
table{width:100%;border-collapse:collapse}
th,td{text-align:left;padding:10px 12px;border-bottom:1px solid #374151;font-size:.82rem}
th{font-size:.7rem;text-transform:uppercase;color:#9ca3af}
.name a{color:#bfdbfe;text-decoration:none}
.size{text-align:right}
.empty{text-align:center;color:#6b7280;padding:30px}
</style>
</head>
<body>
<main class="wrap">
<header class="header">
<div>
<div class="title">CodeSpace File Explorer</div>
<div class="meta">Codespace: <?=h($csName)?> · Path: <?=h($displayPath)?></div>
<div class="credit"><?=h(FM_CREDIT)?></div>
</div>
<form method="post" action="<?=h(fm_url([]))?>">
<input type="hidden" name="action" value="logout">
<button class="logout">Logout</button>
</form>
</header>

<div class="notice">
Browse the codespace workspace, download files, create temporary share links, or delete items to recover storage. Share links expire after 15 minutes or 10 downloads. Symbolic links are never followed.
</div>
<?php if ($shareNoticeUrl !== ''): ?>
<div class="share-notice" role="status">
<strong>Temporary share link created for <?=h($shareNoticeName)?>.</strong>
<p>Anyone with this link can download the file for 15 minutes, up to 10 times. Share it only with the intended recipient on a trusted network.</p>
<div class="share-row"><input id="shareUrl" type="text" readonly value="<?=h($shareNoticeUrl)?>"><button type="button" onclick="copyShareUrl()">Copy link</button></div>
</div>
<?php endif; ?>

<nav class="crumbs">
<?php foreach ($crumbs as $i => $crumb): ?>
<?php if ($i > 0): ?><span>/</span><?php endif; ?>
<a href="<?=h(dir_url($crumb['rel']))?>"><?=h($crumb['name'])?></a>
<?php endforeach; ?>
</nav>

<?php if ($pages > 1): ?>
<div class="pager">
<div>
<?php if ($page > 1): ?>
<a href="<?=h(dir_url($dirRel, $page - 1))?>">Prev</a>
<?php endif; ?>
<?php if ($page < $pages): ?>
<a href="<?=h(dir_url($dirRel, $page + 1))?>">Next</a>
<?php endif; ?>
</div>
<span>Page <?=h($page)?> / <?=h($pages)?> · <?=h($total)?> items</span>
</div>
<?php endif; ?>

<div class="table-wrap">
<table>
<thead>
<tr>
<th>Name</th>
<th>Size</th>
<th>Modified</th>
<th>Action</th>
</tr>
</thead>
<tbody>
<?php if (!$entries): ?>
<tr>
<td colspan="4" class="empty">Empty or unreadable.</td>
</tr>
<?php endif; ?>

<?php foreach ($entries as $entry): ?>
<tr>
<td class="name">
<?php if ($entry['is_dir']): ?>
<a href="<?=h(dir_url($entry['rel']))?>"><?=h($entry['name'])?>/</a>
<?php elseif ($entry['is_link']): ?>
<span title="Symbolic link"><?=h($entry['name'])?>@</span>
<?php else: ?>
<?=h($entry['name'])?>
<?php endif; ?>
</td>
<td class="size"><?=h($entry['size_human'])?></td>
<td>
<?php if ($entry['mtime']): ?>
<?=h(date('Y-m-d H:i', $entry['mtime']))?>
<?php else: ?>
-
<?php endif; ?>
</td>
<td>
<div class="file-actions">
<?php if (!$entry['is_dir'] && !$entry['is_link']): ?>
<a class="download-btn" href="<?=h(fm_url(['download' => $entry['rel']]))?>">Download</a>
<form method="post" onsubmit="return confirm('Create a temporary share link for this file?')">
<input type="hidden" name="action" value="share">
<input type="hidden" name="csrf" value="<?=h($csrf)?>">
<input type="hidden" name="path" value="<?=h($entry['rel'])?>">
<button class="download-btn" type="submit">Share link</button>
</form>
<?php endif; ?>
<form method="post" onsubmit="return confirm('Delete this item permanently?')">
<input type="hidden" name="action" value="delete">
<input type="hidden" name="csrf" value="<?=h($csrf)?>">
<input type="hidden" name="path" value="<?=h($entry['rel'])?>">
<button class="del-btn">Delete</button>
</form>
</div>
</td>
</tr>
<?php endforeach; ?>
</tbody>
</table>
</div>

<footer class="credit.footer"><?=h(FM_CREDIT)?></footer>
</main>
<script>
function copyShareUrl(){const input=document.getElementById('shareUrl');if(!input)return;input.focus();input.select();try{if(navigator.clipboard&&window.isSecureContext){navigator.clipboard.writeText(input.value).then(()=>alert('Share link copied.')).catch(()=>alert('Select and copy the link manually.'));}else{document.execCommand('copy');alert('Share link copied.');}}catch(e){alert('Select and copy the link manually.');}}
</script>
</body>
</html>
FM_PHPEOF

    chmod 644 "$FILEMANAGER_SCRIPT" 2>/dev/null || true

    rm -f "$BASE_DIR/.filemanager_v5" "$BASE_DIR/.filemanager_v6" "$BASE_DIR/.filemanager_v7" "$BASE_DIR/.filemanager_v8" 2>/dev/null || true
    touch "$marker" 2>/dev/null || true
}

ensure_filemanager_proxy_script() {
    local marker="$BASE_DIR/.filemanager_proxy_v2"
    [[ -f "$FILEMANAGER_PROXY_SCRIPT" && -f "$marker" ]] && return 0
    cat > "$FILEMANAGER_PROXY_SCRIPT" << 'FMPROXYPYEOF'
#!/usr/bin/env python3
"""Small loopback-PHP front end for the TermuxCodeSpace recovery explorer."""
import argparse
import http.client
import ssl
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOP_BY_HOP = {
    "connection", "keep-alive", "proxy-authenticate", "proxy-authorization",
    "te", "trailer", "transfer-encoding", "upgrade", "host",
    "x-forwarded-proto", "x-forwarded-for",
}
MAX_REQUEST_BODY = 1024 * 1024


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"
    server_version = "TCS-File-Explorer"
    sys_version = ""

    def log_message(self, fmt, *args):
        # Avoid logging query strings, which can contain file names or tokens.
        sys.stderr.write("%s %s\n" % (self.client_address[0], self.command))

    def do_GET(self):
        self.forward()

    def do_HEAD(self):
        self.forward()

    def do_POST(self):
        self.forward()

    def forward(self):
        try:
            length = int(self.headers.get("Content-Length", "0") or "0")
        except ValueError:
            self.send_error(400, "Invalid Content-Length")
            return
        if length < 0 or length > MAX_REQUEST_BODY:
            self.send_error(413, "Request body too large")
            return

        body = self.rfile.read(length) if length else None
        headers = {}
        for key, value in self.headers.items():
            if key.lower() not in HOP_BY_HOP:
                headers[key] = value
        headers["Host"] = "127.0.0.1:%d" % self.server.backend_port
        headers["X-Forwarded-Proto"] = self.server.scheme
        headers["X-Forwarded-For"] = self.client_address[0]

        conn = http.client.HTTPConnection("127.0.0.1", self.server.backend_port, timeout=60)
        try:
            conn.request(self.command, self.path, body=body, headers=headers)
            response = conn.getresponse()
            self.send_response(response.status, response.reason)
            for key, value in response.getheaders():
                if key.lower() not in HOP_BY_HOP:
                    self.send_header(key, value)
            self.send_header("Connection", "close")
            self.end_headers()
            if self.command != "HEAD":
                while True:
                    chunk = response.read(64 * 1024)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
            self.wfile.flush()
        except (OSError, http.client.HTTPException) as exc:
            try:
                self.send_error(502, "File manager backend unavailable")
            except OSError:
                pass
            sys.stderr.write("backend error: %s\n" % type(exc).__name__)
        finally:
            conn.close()
            self.close_connection = True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--listen", default="0.0.0.0")
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--backend-port", type=int, required=True)
    parser.add_argument("--scheme", choices=("http", "https"), required=True)
    parser.add_argument("--cert")
    parser.add_argument("--key")
    args = parser.parse_args()

    server = ThreadingHTTPServer((args.listen, args.port), Handler)
    server.daemon_threads = True
    server.backend_port = args.backend_port
    server.scheme = args.scheme
    if args.scheme == "https":
        if not args.cert or not args.key:
            parser.error("HTTPS requires --cert and --key")
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.options |= getattr(ssl, "OP_NO_COMPRESSION", 0)
        context.load_cert_chain(args.cert, args.key)
        server.socket = context.wrap_socket(server.socket, server_side=True)

    try:
        server.serve_forever(poll_interval=0.5)
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
FMPROXYPYEOF
    chmod 700 "$FILEMANAGER_PROXY_SCRIPT" 2>/dev/null || true
    touch "$marker" 2>/dev/null || true
}

find_filemanager_backend_port() {
    local name="$1" port
    rm -f "$META_DIR/$name.fmbackendport"
    for (( port=PORT_RANGE_START; port<=PORT_RANGE_END; port++ )); do
        if is_port_free "$port"; then
            printf '%s\n' "$port" > "$META_DIR/$name.fmbackendport"
            chmod 600 "$META_DIR/$name.fmbackendport" 2>/dev/null || true
            printf '%s\n' "$port"
            return 0
        fi
    done
    return 1
}

filemanager_url() {
    local name="$1" scheme host port
    scheme=$(cat "$META_DIR/$name.fm.scheme" 2>/dev/null || echo https)
    [[ "$scheme" == https ]] || scheme=http
    port=$(cat "$META_DIR/$name.fmport" 2>/dev/null || true)
    host=$(ssh_bind_ip 2>/dev/null || true)
    [[ -n "$host" ]] || host=$(device_ip 2>/dev/null || true)
    [[ -n "$host" ]] || host=127.0.0.1
    printf '%s://%s:%s/\n' "$scheme" "$host" "$port"
}

write_quota_gate_state() {
    local name="$1" exceeded="$2" rootfs="$CODESPACES_DIR/$1" url fingerprint auth=code-server
    [[ -d "$rootfs" ]] || return 0
    url=$(filemanager_url "$name")
    fingerprint=$(cat "$META_DIR/$name.fm.fingerprint" 2>/dev/null || true)
    if [[ "$exceeded" == 1 ]]; then
        auth=$(cat "$META_DIR/$name.fm.auth" 2>/dev/null || echo code-server)
        [[ "$auth" == ssh ]] || auth=code-server
    fi
    mkdir -p "$rootfs/etc/codespace" 2>/dev/null || return 1
    local tmp="$rootfs/etc/codespace/quota.status.tmp.$BASHPID"
    printf 'EXCEEDED=%s\nFILE_MANAGER_URL=%s\nFILE_MANAGER_CERT_SHA256=%s\nFILE_MANAGER_AUTH=%s\n' "$exceeded" "$url" "$fingerprint" "$auth" > "$tmp" || return 1
    chmod 644 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$rootfs/etc/codespace/quota.status"
}

is_filemanager_running() {
    local name="$1" pid cmdline php_ok=0 proxy_ok=0
    local php_pidfile="$META_DIR/$name.fm.pid" proxy_pidfile="$META_DIR/$name.fmproxy.pid"

    if [[ -f "$php_pidfile" ]]; then
        pid=$(cat "$php_pidfile" 2>/dev/null | tr -cd '0-9')
        if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
            cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
            [[ "$cmdline" == *"$BASE_DIR/fm-runtime/$name/index.php"* ]] && php_ok=1
        fi
        [[ "$php_ok" -eq 1 ]] || rm -f "$php_pidfile"
    fi

    if [[ -f "$proxy_pidfile" ]]; then
        pid=$(cat "$proxy_pidfile" 2>/dev/null | tr -cd '0-9')
        if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
            cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
            [[ "$cmdline" == *"$FILEMANAGER_PROXY_SCRIPT"* ]] && proxy_ok=1
        fi
        [[ "$proxy_ok" -eq 1 ]] || rm -f "$proxy_pidfile"
    fi

    [[ "$php_ok" -eq 1 && "$proxy_ok" -eq 1 ]]
}

start_filemanager() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" workspace="$CODESPACES_DIR/$1/root" port pass scheme backend bind_ip runtime cert key fingerprint running_scheme running_auth fm_log proxy_log openssl_conf openssl_bin san_output
    # Refuse symlinked roots. Otherwise a changed /root symlink could redirect
    # the host-side PHP process outside the codespace before open_basedir helps.
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$rootfs" && ! -L "$rootfs" && -d "$workspace" && ! -L "$workspace" ]] || return 1
    # File Explorer runs beside code-server, including during normal use, so it
    # must never reuse the codespace's editor port.
    port=$(reserve_filemanager_public_port "$name") || return 1
    pass="$META_DIR/$name.pass"
    local fm_auth=code-server
    if [[ -f "$META_DIR/$name.quota.exceeded" && "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == on && -s "$META_DIR/$name.sshpass" ]] && is_ssh_running "$name"; then
        pass="$META_DIR/$name.sshpass"
        fm_auth=ssh
    fi
    [[ "$port" =~ ^[0-9]{1,5}$ && -s "$pass" ]] || return 1
    printf '%s\n' "$fm_auth" > "$META_DIR/$name.fm.auth"
    chmod 600 "$META_DIR/$name.fm.auth" 2>/dev/null || true

    scheme=$(cat "$META_DIR/$name.fm.scheme" 2>/dev/null || echo https)
    [[ "$scheme" == https ]] || scheme=http
    printf '%s\n' "$scheme" > "$META_DIR/$name.fm.scheme"
    chmod 600 "$META_DIR/$name.fm.scheme" 2>/dev/null || true

    runtime="$BASE_DIR/fm-runtime/$name"
    fm_log="$META_DIR/$name.fm.log"
    proxy_log="$META_DIR/$name.fmproxy.log"
    touch "$fm_log" "$proxy_log" || { echo "Cannot create File Explorer logs: $fm_log and $proxy_log" >&2; return 1; }
    chmod 600 "$fm_log" "$proxy_log" 2>/dev/null || true
    printf '[%s] File Explorer startup requested (transport: %s)\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" "$scheme" >> "$fm_log"
    command -v php >/dev/null 2>&1 || { echo "PHP is required for the file explorer (pkg install php). Log: $fm_log" >&2; return 1; }
    command -v python3 >/dev/null 2>&1 || { echo "Python 3 is required for the file explorer front end. Log: $proxy_log" >&2; return 1; }
    ensure_filemanager_script
    ensure_filemanager_proxy_script
    local proxy_hash running_proxy_hash
    proxy_hash=$(sha256sum "$FILEMANAGER_PROXY_SCRIPT" 2>/dev/null | awk '{print $1}')
    [[ "$proxy_hash" =~ ^[a-f0-9]{64}$ ]] || { echo "Could not verify the file explorer proxy script." >&2; return 1; }

    if is_filemanager_running "$name"; then
        running_scheme=$(cat "$META_DIR/$name.fm.running.scheme" 2>/dev/null || true)
        running_auth=$(cat "$META_DIR/$name.fm.running.auth" 2>/dev/null || true)
        running_proxy_hash=$(cat "$META_DIR/$name.fm.running.proxy.sha256" 2>/dev/null || true)
        if [[ -s "$runtime/password" && "$running_scheme" == "$scheme" && "$running_auth" == "$fm_auth" && "$running_proxy_hash" == "$proxy_hash" ]] && \
           cmp -s "$pass" "$runtime/password" && cmp -s "$FILEMANAGER_SCRIPT" "$runtime/index.php"; then
            return 0
        fi
    fi
    stop_filemanager "$name" >/dev/null 2>&1 || true

    mkdir -p "$runtime/sessions" || return 1
    chmod 700 "$BASE_DIR/fm-runtime" "$BASE_DIR/fm-runtime/$name" "$runtime/sessions" 2>/dev/null || true
    cp -f "$FILEMANAGER_SCRIPT" "$runtime/index.php" || return 1
    cp -f "$pass" "$runtime/password" || return 1
    chmod 600 "$runtime/index.php" "$runtime/password" 2>/dev/null || true

    backend=$(find_filemanager_backend_port "$name") || { echo "No free loopback backend port for the file explorer." >&2; return 1; }

    if [[ "$scheme" == https ]]; then
        openssl_bin=$(command -v openssl 2>/dev/null || true)
        [[ -n "$openssl_bin" && -x "$openssl_bin" ]] || {
            echo "OpenSSL is required for HTTPS (pkg install openssl). Checked PATH: $PATH. Log: $fm_log" >&2
            printf '[%s] ERROR: openssl executable was not found in PATH=%s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" "$PATH" >> "$fm_log"
            return 1
        }
        printf '[%s] OpenSSL: %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" "$($openssl_bin version 2>&1 | head -n 1)" >> "$fm_log"
        bind_ip=$(ssh_bind_ip 2>/dev/null || true)
        [[ -n "$bind_ip" ]] || bind_ip=$(device_ip 2>/dev/null || true)
        [[ "$bind_ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || bind_ip=127.0.0.1
        cert="$META_DIR/$name.fm.crt"
        key="$META_DIR/$name.fm.key"
        openssl_conf="$META_DIR/$name.fm.openssl.cnf"
        local regenerate=0
        [[ -s "$cert" && -s "$key" ]] || regenerate=1
        if [[ "$regenerate" -eq 0 ]]; then
            san_output=$("$openssl_bin" x509 -in "$cert" -noout -ext subjectAltName 2>>"$fm_log" || true)
            [[ "$san_output" == *"IP Address:$bind_ip"* ]] || regenerate=1
            "$openssl_bin" x509 -in "$cert" -noout -checkend 0 >> "$fm_log" 2>&1 || regenerate=1
            "$openssl_bin" pkey -in "$key" -noout -check >> "$fm_log" 2>&1 || regenerate=1
        fi
        if [[ "$regenerate" -eq 1 ]]; then
            rm -f "$cert" "$key"
            cat > "$openssl_conf" <<OSSL_EOF
[req]
prompt = no
default_md = sha256
distinguished_name = distinguished_name
x509_extensions = v3_server

[distinguished_name]
CN = $bind_ip

[v3_server]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names

[alt_names]
IP.1 = $bind_ip
IP.2 = 127.0.0.1
DNS.1 = localhost
OSSL_EOF
            chmod 600 "$openssl_conf" 2>/dev/null || true
            printf '[%s] Generating a local self-signed certificate for %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" "$bind_ip" >> "$fm_log"
            if ! "$openssl_bin" req -x509 -newkey rsa:2048 -nodes -sha256 -days 365 \
                -keyout "$key" -out "$cert" -config "$openssl_conf" -extensions v3_server -batch \
                >> "$fm_log" 2>&1; then
                echo "OpenSSL certificate generation failed. Full log: $fm_log" >&2
                tail -40 "$fm_log" >&2 2>/dev/null || true
                return 1
            fi
            chmod 600 "$key"; chmod 644 "$cert"
            if ! "$openssl_bin" x509 -in "$cert" -noout -checkend 0 >> "$fm_log" 2>&1 || \
               ! "$openssl_bin" pkey -in "$key" -noout -check >> "$fm_log" 2>&1; then
                echo "OpenSSL created an invalid certificate or private key. Full log: $fm_log" >&2
                tail -40 "$fm_log" >&2 2>/dev/null || true
                return 1
            fi
        fi
        fingerprint=$("$openssl_bin" x509 -in "$cert" -noout -fingerprint -sha256 2>>"$fm_log" | cut -d= -f2)
        if [[ -z "$fingerprint" ]]; then
            echo "Could not read the File Explorer certificate fingerprint. Full log: $fm_log" >&2
            tail -40 "$fm_log" >&2 2>/dev/null || true
            return 1
        fi
        printf '%s\n' "$fingerprint" > "$META_DIR/$name.fm.fingerprint"
    else
        cert=""; key=""
        rm -f "$META_DIR/$name.fm.fingerprint"
    fi

    local php_disable='exec,shell_exec,system,passthru,popen,proc_open,pcntl_exec' public_url
    public_url=$(filemanager_url "$name" | tr -d '\n')
    # The recovery browser is intentionally confined to the codespace user's
    # home/workspace, not the entire Ubuntu root filesystem.
    nohup env FM_ROOTFS="$workspace" FM_PASS_FILE="$runtime/password" FM_SHARE_FILE="$runtime/shares.json" FM_PUBLIC_URL="$public_url" FM_NAME="$name" \
        php -d "open_basedir=$workspace:$runtime" \
            -d "session.save_path=$runtime/sessions" \
            -d "disable_functions=$php_disable" \
            -S "127.0.0.1:$backend" "$runtime/index.php" \
            >> "$META_DIR/$name.fm.log" 2>&1 </dev/null &
    echo $! > "$META_DIR/$name.fm.pid"
    chmod 600 "$META_DIR/$name.fm.pid" 2>/dev/null || true
    sleep 1

    if [[ "$scheme" == https ]]; then
        nohup python3 "$FILEMANAGER_PROXY_SCRIPT" --listen 0.0.0.0 --port "$port" \
            --backend-port "$backend" --scheme https --cert "$cert" --key "$key" \
            >> "$proxy_log" 2>&1 </dev/null &
    else
        nohup python3 "$FILEMANAGER_PROXY_SCRIPT" --listen 0.0.0.0 --port "$port" \
            --backend-port "$backend" --scheme http \
            >> "$proxy_log" 2>&1 </dev/null &
    fi
    echo $! > "$META_DIR/$name.fmproxy.pid"
    chmod 600 "$META_DIR/$name.fmproxy.pid" "$META_DIR/$name.fmproxy.log" 2>/dev/null || true
    sleep 1

    if ! is_filemanager_running "$name"; then
        echo "File Explorer failed to start. Logs: $fm_log and $proxy_log" >&2
        tail -30 "$fm_log" "$proxy_log" 2>/dev/null >&2 || true
        stop_filemanager "$name" >/dev/null 2>&1 || true
        return 1
    fi

    filemanager_url "$name" > "$META_DIR/$name.fm.url"
    printf '%s\n' "$scheme" > "$META_DIR/$name.fm.running.scheme"
    printf '%s\n' "$fm_auth" > "$META_DIR/$name.fm.running.auth"
    printf '%s\n' "$proxy_hash" > "$META_DIR/$name.fm.running.proxy.sha256"
    chmod 600 "$META_DIR/$name.fm.url" "$META_DIR/$name.fm.running.scheme" "$META_DIR/$name.fm.running.auth" "$META_DIR/$name.fm.running.proxy.sha256" 2>/dev/null || true
    [[ -f "$META_DIR/$name.quota.exceeded" ]] && write_quota_gate_state "$name" 1 || true
    return 0
}

stop_filemanager() {
    local name="$1" pidfile pid cmdline
    for pidfile in "$META_DIR/$name.fmproxy.pid" "$META_DIR/$name.fm.pid"; do
        [[ -f "$pidfile" ]] || continue
        pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
        if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
            cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
            if [[ "$pidfile" == *fmproxy.pid && "$cmdline" == *"$FILEMANAGER_PROXY_SCRIPT"* ]] ||
               [[ "$pidfile" == *fm.pid && "$cmdline" == *"$BASE_DIR/fm-runtime/$name/index.php"* ]]; then
                kill_tree "$pid" TERM; sleep 1; kill_tree "$pid" KILL
            fi
        fi
        rm -f "$pidfile"
    done
    rm -f "$META_DIR/$name.fmbackendport" "$META_DIR/$name.fm.running.scheme" "$META_DIR/$name.fm.running.auth" "$META_DIR/$name.fm.running.proxy.sha256"
}

admin_set_proxy_state() {
    local name="$1" desired="$2" rootfs="$CODESPACES_DIR/$1" was_running=0 ssh_live=0
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$rootfs" ]] || { echo "Unknown codespace" >&2; return 1; }
    [[ "$desired" == "on" || "$desired" == "off" ]] || { echo "Proxy state must be on or off" >&2; return 1; }
    ensure_network_files "$name"
    local current=off; is_proxy_enabled "$name" && current=on
    [[ "$current" == "$desired" ]] || printf '%s\n' "$desired" > "$META_DIR/$name.proxyenabled"
    is_running "$name" && was_running=1
    is_ssh_running "$name" && ssh_live=1

    if [[ "$was_running" -eq 1 ]]; then
        stop_codespace "$name" --no-fm
        if ! start_codespace "$name" --quiet; then
            echo "Proxy preference saved, but '$name' could not restart. Check its startup log." >&2
            return 1
        fi
    else
        # SSH-only instances do not pass through start_codespace(). Reconcile
        # the proxy and both APT/profile settings without stopping their daemon.
        if ! reconcile_codespace_proxy "$name"; then
            echo "Proxy preference saved, but its listener/configuration could not be reconciled." >&2
            return 1
        fi
        if [[ "$ssh_live" -eq 1 && "$desired" == "on" ]]; then
            echo "Proxy is live. New SSH login shells will inherit its environment."
        fi
    fi
    return 0
}

toggle_proxy_enabled() {
    local name="$1" desired=on
    is_proxy_enabled "$name" && desired=off
    clear; banner
    if admin_set_proxy_state "$name" "$desired"; then
        echo -e "${GREEN}[+] Proxy preference is now ${desired^^}.${RESET}"
    else
        echo -e "${RED}[!] Proxy change failed. Check the codespace and proxy logs.${RESET}"
    fi
    echo -e "  Proxy: $(proxy_status_colored "$name")"
    press_any_key
}
view_network_log() {
    local name="$1"; ensure_network_files "$name"; clear; banner
    echo -e "${BOLD}Network domains: $name${RESET}"
    echo -e "  Proxy: $(proxy_status_colored "$name")"
    echo -e "${YELLOW}HTTP requests and HTTPS CONNECT domains are shown below.${RESET}"
    echo -e "${YELLOW}Press Ctrl+C to return.${RESET}"
    echo
    trap ' ' INT
    tail -n 40 -f "$META_DIR/$name.netlog" & local tail_pid=$!
    trap "kill $tail_pid 2>/dev/null" INT
    wait "$tail_pid" 2>/dev/null
    trap - INT
}

manage_domain_lists() {
    local name="$1" choice d normalized ln mode observed
    ensure_network_files "$name"
    while true; do
        clear; banner
        mode=$(cat "$META_DIR/$name.netmode" 2>/dev/null || echo "open")
        echo -e "${BOLD}Domain policy: $name${RESET}"
        echo -e "  Proxy: $(proxy_status_colored "$name")"
        echo -e "  Mode:  ${CYAN}${mode}${RESET}"
        echo

        echo -e "${BOLD}Observed domains (HTTP + HTTPS):${RESET}"
        observed=$(recent_domains "$name" 30)
        if [[ -n "$observed" ]]; then
            printf '%s\n' "$observed" | nl -ba -w2 -s') '
        else
            echo "  No domains logged yet."
        fi
        echo

        echo -e "${BOLD}Blocked domains:${RESET}"
        if [[ -s "$META_DIR/$name.blocklist" ]]; then nl -ba -w2 -s') ' "$META_DIR/$name.blocklist"
        else echo "  (empty)"; fi
        echo

        echo -e "${BOLD}Allowed domains (used in restricted mode):${RESET}"
        if [[ -s "$META_DIR/$name.allowlist" ]]; then nl -ba -w2 -s') ' "$META_DIR/$name.allowlist"
        else echo "  (empty)"; fi
        echo

        echo -e "${YELLOW}a) block  x) unblock  w) allow  y) remove allow  q) back${RESET}"
        read -rp "> " choice
        case "$choice" in
            a|A)
                read -rp "Domain or URL to block: " d
                normalized=$(normalize_domain_input "$d")
                if [[ -n "$normalized" ]]; then
                    grep -Fqx "$normalized" "$META_DIR/$name.blocklist" 2>/dev/null || echo "$normalized" >> "$META_DIR/$name.blocklist"
                else
                    echo -e "${RED}Invalid domain.${RESET}"; sleep 1
                fi
                ;;
            x|X)
                read -rp "Blocked-list line number: " ln
                [[ "$ln" =~ ^[0-9]+$ ]] && sed -i "${ln}d" "$META_DIR/$name.blocklist"
                ;;
            w|W)
                read -rp "Domain or URL to allow: " d
                normalized=$(normalize_domain_input "$d")
                if [[ -n "$normalized" ]]; then
                    grep -Fqx "$normalized" "$META_DIR/$name.allowlist" 2>/dev/null || echo "$normalized" >> "$META_DIR/$name.allowlist"
                else
                    echo -e "${RED}Invalid domain.${RESET}"; sleep 1
                fi
                ;;
            y|Y)
                read -rp "Allowed-list line number: " ln
                [[ "$ln" =~ ^[0-9]+$ ]] && sed -i "${ln}d" "$META_DIR/$name.allowlist"
                ;;
            q|Q) return ;;
        esac
    done
}
admin_set_network_mode() {
    local name="$1" mode="$2"
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    [[ "$mode" == "open" || "$mode" == "restricted" ]] || { echo "Network mode must be open or restricted" >&2; return 1; }
    ensure_network_files "$name"
    printf '%s\n' "$mode" > "$META_DIR/$name.netmode"
}

admin_update_domain_rule() {
    local name="$1" operation="$2" kind="$3" value="$4" file normalized tmp
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    [[ "$kind" == "block" || "$kind" == "allow" ]] || { echo "Invalid domain-list type" >&2; return 1; }
    ensure_network_files "$name"
    file="$META_DIR/$name.${kind}list"
    case "$operation" in
        add)
            normalized=$(normalize_domain_input "$value")
            [[ -n "$normalized" ]] || { echo "Invalid domain" >&2; return 1; }
            grep -Fqx -- "$normalized" "$file" 2>/dev/null || printf '%s\n' "$normalized" >> "$file"
            chmod 600 "$file" 2>/dev/null || true
            ;;
        remove)
            [[ "$value" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid list index" >&2; return 1; }
            [[ -f "$file" ]] || return 0
            tmp="$file.tmp.$$"
            awk -v n="$value" 'NR != n { print }' "$file" > "$tmp" || { rm -f "$tmp"; return 1; }
            chmod 600 "$tmp" 2>/dev/null || true
            mv "$tmp" "$file"
            ;;
        *) echo "Invalid domain-list operation" >&2; return 1 ;;
    esac
}

admin_set_quota() {
    local name="$1" quota="$2" mode="$3" current_mode current_quota
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    [[ "$quota" =~ ^[0-9]{1,6}$ ]] && (( quota <= 100000 )) || { echo "Quota must be between 0 and 100000 MB" >&2; return 1; }
    [[ "$mode" == "soft" || "$mode" == "hard" ]] || { echo "Quota mode must be soft or hard" >&2; return 1; }
    ensure_quota_files "$name"
    current_mode=$(get_quota_mode "$name")
    current_quota=$(get_quota_mb "$name")
    if [[ "$mode" == "soft" ]]; then
        if [[ "$current_mode" == "hard" ]]; then
            disable_hard_quota "$name" || return 1
        fi
        set_quota_mb "$name" "$quota"
        quota_gate_reconcile "$name"
        return 0
    fi
    [[ "$quota" -ge 64 ]] || { echo "Hard quota requires at least 64 MB" >&2; return 1; }
    hard_quota_supported || { echo "Hard quotas are unsupported on this device" >&2; return 1; }
    if [[ "$current_mode" == "hard" ]]; then
        [[ "$quota" -eq "$current_quota" ]] && return 0
        [[ "$quota" -gt "$current_quota" ]] || { echo "Hard quota can only be increased here; use the CLI quota menu to disable and recreate it at a lower size" >&2; return 1; }
        resize_hard_quota "$name" "$quota" || return 1
    else
        enable_hard_quota "$name" "$quota" || return 1
    fi
    quota_gate_reconcile "$name"
}

toggle_restricted_mode() {
    local name="$1" mode
    mode=$(cat "$META_DIR/$name.netmode" 2>/dev/null || echo "open")
    [[ "$mode" == "restricted" ]] && mode=open || mode=restricted
    clear; banner
    if admin_set_network_mode "$name" "$mode"; then
        echo -e "${GREEN}[+] Network mode is now ${CYAN}${mode}${RESET}"
    fi
    press_any_key
}

fix_l2s_symlinks() {
    local old_rootfs="$1" new_rootfs="$2"
    [[ -d "$new_rootfs/.l2s" ]] || return 0
    while IFS= read -r -d '' link; do
        local target; target=$(readlink "$link" 2>/dev/null) || continue
        if [[ "$target" == "$old_rootfs"* ]]; then ln -sf "${target/"$old_rootfs"/"$new_rootfs"}" "$link"; fi
    done < <(find "$new_rootfs" -type l -print0 2>/dev/null)
}

fix_rootfs_permissions() {
    local rootfs="$1"
    find "$rootfs" -type d ! -readable -exec chmod u+rx {} + 2>/dev/null || true
    find "$rootfs" -type f ! -readable -exec chmod u+r {} + 2>/dev/null || true
}

force_https_apt_sources() {
    local rootfs="$1" f
    for f in "$rootfs"/etc/apt/sources.list "$rootfs"/etc/apt/sources.list.d/*.list "$rootfs"/etc/apt/sources.list.d/*.sources; do
        [[ -f "$f" ]] || continue
        sed -i -E "s#http://(archive\.ubuntu\.com|security\.ubuntu\.com|ports\.ubuntu\.com|old-releases\.ubuntu\.com|[a-z]{2}\.archive\.ubuntu\.com)#https://\1#g" "$f" 2>/dev/null || true
    done
}

write_apt_proxy_conf() {
    local rootfs="$1" proxy_port="$2" enabled="$3"
    local conf_dir="$rootfs/etc/apt/apt.conf.d"; mkdir -p "$conf_dir" 2>/dev/null
    if [[ "$enabled" == "on" && "$proxy_port" =~ ^[0-9]{1,5}$ ]] && (( proxy_port >= 1 && proxy_port <= 65535 )); then
        cat > "$conf_dir/95codespace-proxy" <<CONF
// Managed by TermuxCodeSpace. HTTPS uses an HTTP CONNECT tunnel.
Acquire::http::Proxy "http://127.0.0.1:${proxy_port}/";
Acquire::https::Proxy "http://127.0.0.1:${proxy_port}/";
Acquire::Retries "5";
Acquire::http::Timeout "45";
Acquire::https::Timeout "45";
Acquire::http::Pipeline-Depth "0";
Acquire::ForceIPv4 "true";
CONF
        chmod 644 "$conf_dir/95codespace-proxy" 2>/dev/null || true
    else
        rm -f "$conf_dir/95codespace-proxy" 2>/dev/null
    fi
}

write_shell_proxy_conf() {
    local rootfs="$1" proxy_port="$2" enabled="$3"
    local pdir="$rootfs/etc/profile.d"; mkdir -p "$pdir" 2>/dev/null
    local pfile="$pdir/00-codespace-proxy.sh"
    if [[ "$enabled" == "on" && "$proxy_port" =~ ^[0-9]{1,5}$ ]] && (( proxy_port >= 1 && proxy_port <= 65535 )); then
        cat > "$pfile" <<CONF
# Managed by TermuxCodeSpace. Shared by interactive and SSH login shells.
export http_proxy="http://127.0.0.1:${proxy_port}"
export https_proxy="http://127.0.0.1:${proxy_port}"
export HTTP_PROXY="http://127.0.0.1:${proxy_port}"
export HTTPS_PROXY="http://127.0.0.1:${proxy_port}"
export all_proxy="http://127.0.0.1:${proxy_port}"
export ALL_PROXY="http://127.0.0.1:${proxy_port}"
export no_proxy="localhost,127.0.0.1,::1"
export NO_PROXY="localhost,127.0.0.1,::1"
CONF
        chmod 644 "$pfile" 2>/dev/null || true
    else
        rm -f "$pfile" 2>/dev/null
    fi
}

repair_usrmerge_symlinks() {
    local rootfs="$1"
    local -a mappings=("bin:usr/bin" "sbin:usr/sbin" "lib:usr/lib" "lib32:usr/lib32" "lib64:usr/lib64" "libx32:usr/libx32")
    local entry
    for entry in "${mappings[@]}"; do
        local link="${entry%%:*}" target="${entry#*:}"
        [[ -e "$rootfs/$link" || -L "$rootfs/$link" ]] && continue
        [[ -d "$rootfs/$target" ]] || continue
        ln -s "$target" "$rootfs/$link" 2>/dev/null || true
    done
}

prepare_codespace_rootfs() {
    local rootfs="$1"
    mkdir -p "$rootfs/.l2s" "$rootfs/tmp" "$rootfs/dev/pts" "$rootfs/dev/shm" "$rootfs/run" "$rootfs/proc" "$rootfs/sys"
    chmod 1777 "$rootfs/tmp" 2>/dev/null || true
    repair_usrmerge_symlinks "$rootfs"
    [[ -s "$rootfs/etc/machine-id" ]] || echo "$(cat /proc/sys/kernel/random/uuid | tr -d '-')" > "$rootfs/etc/machine-id"
    [[ -f "$rootfs/usr/sbin/policy-rc.d" ]] || { printf "%s\n" "#!/bin/sh" "exit 101" > "$rootfs/usr/sbin/policy-rc.d"; chmod +x "$rootfs/usr/sbin/policy-rc.d"; }
    [[ ! -L "$rootfs/usr/bin/sudo" && -f "$rootfs/usr/bin/sudo" ]] && chmod u+s "$rootfs/usr/bin/sudo" 2>/dev/null || true
    force_https_apt_sources "$rootfs"
}

write_codeserver_settings() {
    local rootfs="$1"; local settings_dir="$rootfs/root/.local/share/code-server/User"
    mkdir -p "$settings_dir"
    cat > "$settings_dir/settings.json" <<'SETTINGS'
{ "terminal.integrated.defaultProfile.linux": "bash", "terminal.integrated.profiles.linux": { "bash": { "path": "/bin/bash", "args": ["-l"] } } }
SETTINGS
}

prompt_core_count() {
    local total; total=$(nproc --all 2>/dev/null)
    [[ -z "$total" || ! "$total" =~ ^[0-9]+$ || "$total" -lt 1 ]] && total=1
    local chosen; read -rp "CPU cores [detected: $total, Enter = all]: " chosen >&2
    chosen="${chosen:-$total}"
    [[ "$chosen" =~ ^[0-9]+$ && "$chosen" -ge 1 ]] || chosen="$total"
    [[ "$chosen" -gt "$total" ]] && chosen="$total"
    echo "$chosen"
}

prompt_fs_cores() { prompt_core_count; }

parallel_file_task() {
    local operation="$1" src="$2" dst="${3:-}" workers="$4"
    command -v python3 >/dev/null 2>&1 || return 1
    python3 - "$operation" "$src" "$dst" "$workers" <<'PYEOF'
import os, shutil, sys
from concurrent.futures import ThreadPoolExecutor
op = sys.argv[1]; src = os.path.abspath(sys.argv[2]); dst = os.path.abspath(sys.argv[3]) if sys.argv[3] else ""; workers = max(1, int(sys.argv[4]))
def copy_one(item):
    s, d = item
    try:
        if os.path.islink(s):
            os.makedirs(os.path.dirname(d), exist_ok=True)
            if os.path.lexists(d): os.unlink(d)
            os.symlink(os.readlink(s), d)
        else:
            os.makedirs(os.path.dirname(d), exist_ok=True)
            shutil.copy2(s, d, follow_symlinks=False)
        return True
    except OSError: return False
def collect(root):
    files, dirs = [], []
    if os.path.islink(root) or os.path.isfile(root): return [root], []
    dirs.append(root)
    for base, dirnames, filenames in os.walk(root, topdown=True, followlinks=False):
        symlink_dirs = [d for d in dirnames if os.path.islink(os.path.join(base, d))]
        dirnames[:] = [d for d in dirnames if not os.path.islink(os.path.join(base, d))]
        for d in dirnames: dirs.append(os.path.join(base, d))
        for f in filenames: files.append(os.path.join(base, f))
        for s in symlink_dirs: files.append(os.path.join(base, s))
    return files, dirs
def parallel_copy():
    if os.path.islink(src) or os.path.isfile(src): return copy_one((src, dst))
    files, dirs = collect(src); os.makedirs(dst, exist_ok=True)
    for d in dirs:
        rel = os.path.relpath(d, src); os.makedirs(dst if rel == "." else os.path.join(dst, rel), exist_ok=True)
    jobs = [(f, os.path.join(dst, os.path.relpath(f, src))) for f in files]
    ok = True
    with ThreadPoolExecutor(max_workers=workers) as pool:
        for result in pool.map(copy_one, jobs): ok = result and ok
    return ok
def parallel_delete():
    files, dirs = collect(src)
    if os.path.islink(src) or os.path.isfile(src):
        try: os.unlink(src); return True
        except OSError: return False
    ok = True
    with ThreadPoolExecutor(max_workers=workers) as pool:
        def _unlink_one(f):
            try:
                if os.path.exists(f) or os.path.islink(f): os.unlink(f)
                return True
            except OSError:
                return False
        for result in pool.map(_unlink_one, files): ok = result and ok
    for d in sorted(dirs, key=lambda x: x.count(os.sep), reverse=True):
        try: os.rmdir(d)
        except OSError: ok = False
    return ok
def parallel_move():
    try:
        if os.stat(src).st_dev == os.stat(os.path.dirname(dst) or ".").st_dev:
            os.makedirs(os.path.dirname(dst), exist_ok=True); os.replace(src, dst); return True
    except OSError: pass
    if not parallel_copy(): return False
    return parallel_delete()
if op == "copy": ok = parallel_copy()
elif op == "delete": ok = parallel_delete()
elif op == "move": ok = parallel_move()
else: ok = False
raise SystemExit(0 if ok else 1)
PYEOF
}

require_pigz() { command -v pigz >/dev/null 2>&1 || { echo -e "${RED}pigz missing${RESET}"; return 1; }; }

export_codespace() {
    local name="$1"; clear; banner
    [[ -d "$CODESPACES_DIR/$name" ]] || { press_any_key; return; }
    require_pigz || { press_any_key; return; }
    if is_running "$name"; then
        read -rp "Stop it first? [Y/n]: " s
        [[ ! "$s" =~ ^[Nn]$ ]] && stop_codespace "$name"
    fi
    read -rp "Path [~/${name}.tar.gz]: " export_path
    export_path="${export_path:-$HOME/${name}.tar.gz}"; export_path="${export_path/#\~/$HOME}"
    [[ -d "$export_path" ]] && export_path="${export_path%/}/${name}.tar.gz"
    [[ "$export_path" != *.tar.gz && "$export_path" != *.tgz ]] && export_path="${export_path}.tar.gz"
    mkdir -p "$(dirname "$export_path")"
    [[ -e "$export_path" ]] && { read -rp "Overwrite? [y/N]: " o; [[ ! "$o" =~ ^[Yy]$ ]] && return; rm -f "$export_path"; }
    local cores; cores=$(prompt_core_count)
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then mount_hard_quota "$name" || return; local unmount=1; else local unmount=0; fi
    fix_rootfs_permissions "$CODESPACES_DIR/$name"
    local tar_excludes=() p; for p in "${PROOT_BIND_EXCLUDES[@]}"; do tar_excludes+=("--exclude=${name}/${p}"); done
    local tmp_meta_dir; tmp_meta_dir=$(mktemp -d)
    { echo "name=$name"; echo "port=$(cat "$META_DIR/$name.port" 2>/dev/null)"; echo "pass=$(cat "$META_DIR/$name.pass" 2>/dev/null)"; } > "$tmp_meta_dir/codespace.meta"
    tar --ignore-failed-read --warning=no-failed-read "${tar_excludes[@]}" -cf - -C "$CODESPACES_DIR" "$name" -C "$tmp_meta_dir" "codespace.meta" | pigz -p "$cores" > "$export_path"
    local pipe_status=("${PIPESTATUS[@]}")
    rm -rf "$tmp_meta_dir"
    [[ "$unmount" -eq 1 ]] && unmount_hard_quota "$name"
    if [[ "${pipe_status[0]}" -ge 2 || "${pipe_status[1]}" -ne 0 || ! -s "$export_path" ]]; then rm -f "$export_path"; else echo -e "${GREEN}Exported to $export_path${RESET}"; fi
    press_any_key
}

import_codespace() {
    clear; banner; require_pigz || { press_any_key; return; }
    read -rp "Archive path: " archive_path; archive_path="${archive_path/#\~/$HOME}"
    [[ -f "$archive_path" ]] || { press_any_key; return; }
    pigz -t "$archive_path" >/dev/null 2>&1 || { press_any_key; return; }
    local cores; cores=$(prompt_core_count)
    local meta name_in_zip port_in_zip pass_in_zip
    meta=$(pigz -dc -p "$cores" "$archive_path" | tar -xO -f - codespace.meta 2>/dev/null) || true
    name_in_zip=$(echo "$meta" | grep '^name=' | cut -d= -f2-)
    port_in_zip=$(echo "$meta" | grep '^port=' | cut -d= -f2-)
    pass_in_zip=$(echo "$meta" | grep '^pass=' | cut -d= -f2-)
    local default_name="${name_in_zip:-imported}"
    read -rp "Name [$default_name]: " new_name; new_name="${new_name:-$default_name}"
    new_name=$(echo "$new_name" | tr -cd 'A-Za-z0-9_-')
    [[ -z "$new_name" ]] && { press_any_key; return; }
    [[ -d "$CODESPACES_DIR/$new_name" ]] && { echo -e "${RED}Exists${RESET}"; press_any_key; return; }
    local tmp_extract; tmp_extract=$(mktemp -d)
    pigz -dc -p "$cores" "$archive_path" | tar -xf - -C "$tmp_extract" 2>/dev/null || { rm -rf "$tmp_extract"; press_any_key; return; }
    local extracted_dir
    if [[ -n "$name_in_zip" && -d "$tmp_extract/$name_in_zip" ]]; then extracted_dir="$tmp_extract/$name_in_zip"
    else extracted_dir=$(find "$tmp_extract" -mindepth 1 -maxdepth 1 -type d | head -n1); fi
    [[ -z "$extracted_dir" || ! -d "$extracted_dir" ]] && { rm -rf "$tmp_extract"; press_any_key; return; }
    local move_cores; move_cores=$(prompt_fs_cores)
    parallel_file_task move "$extracted_dir" "$CODESPACES_DIR/$new_name" "$move_cores" || { rm -rf "$tmp_extract"; press_any_key; return; }
    rm -rf "$tmp_extract"
    [[ -n "$name_in_zip" && "$name_in_zip" != "$new_name" ]] && fix_l2s_symlinks "$CODESPACES_DIR/$name_in_zip" "$CODESPACES_DIR/$new_name"
    prepare_codespace_rootfs "$CODESPACES_DIR/$new_name"
    write_codeserver_settings "$CODESPACES_DIR/$new_name"
    ensure_quota_files "$new_name"
    local req_port="${port_in_zip}"
    local port; port=$(find_free_port "$req_port")
    [[ -z "$port" ]] && { rm -rf "$CODESPACES_DIR/$new_name"; press_any_key; return; }
    local pass="${pass_in_zip:-$(random_password)}"
    mkdir -p "$CODESPACES_DIR/$new_name/root/.config/code-server"
    cat > "$CODESPACES_DIR/$new_name/root/.config/code-server/config.yaml" <<CFG
bind-addr: 0.0.0.0:${port}
auth: password
password: ${pass}
cert: false
CFG
    echo "$port" > "$META_DIR/$new_name.port"
    echo "$pass" > "$META_DIR/$new_name.pass"
    chmod 600 "$META_DIR/$new_name.pass" 2>/dev/null || true
    echo -e "${GREEN}Imported '$new_name' on port $port${RESET}"
    press_any_key
}

create_codespace() {
    clear; banner
    [[ -d "$BASE_ROOTFS" ]] || { press_any_key; return; }
    read -rp "Name: " name; name=$(echo "$name" | tr -cd 'A-Za-z0-9_-')
    [[ -z "$name" || -d "$CODESPACES_DIR/$name" ]] && { press_any_key; return; }
    read -rp "Port (blank=auto): " req_port
    local clone_cores; clone_cores=$(prompt_fs_cores)
    parallel_file_task copy "$BASE_ROOTFS" "$CODESPACES_DIR/$name" "$clone_cores" || { press_any_key; return; }
    fix_l2s_symlinks "$BASE_ROOTFS" "$CODESPACES_DIR/$name"
    prepare_codespace_rootfs "$CODESPACES_DIR/$name"
    write_codeserver_settings "$CODESPACES_DIR/$name"
    ensure_network_files "$name"; ensure_quota_files "$name"
    read -rp "Quota MB (0=unlim): " req_quota
    [[ "$req_quota" =~ ^[0-9]+$ ]] && set_quota_mb "$name" "$req_quota"
    local port; port=$(find_free_port "$req_port")
    [[ -z "$port" ]] && { rm -rf "$CODESPACES_DIR/$name"; press_any_key; return; }
    local pass; pass=$(random_password)
    mkdir -p "$CODESPACES_DIR/$name/root/.config/code-server"
    cat > "$CODESPACES_DIR/$name/root/.config/code-server/config.yaml" <<CFG
bind-addr: 0.0.0.0:${port}
auth: password
password: ${pass}
cert: false
CFG
    echo "$port" > "$META_DIR/$name.port"; echo "$pass" > "$META_DIR/$name.pass"
    chmod 600 "$META_DIR/$name.pass" 2>/dev/null || true
    start_codespace "$name"
}

run_codespace_proot() {
    local rootfs="$1"; shift
    local space_name="" proxy_port=""; local -a proxy_env=()
    unset LD_PRELOAD
    mkdir -p "$PREFIX/tmp" "$rootfs/tmp"

    # Managed codespaces use one authoritative proxy state. This is important
    # for SSH-only startup: it does not pass through the interactive CLI path.
    # Reconcile the listener + APT config + login-shell config before entering
    # the guest, then pass only the proxy variables explicitly needed here.
    if [[ "$rootfs" == "$CODESPACES_DIR/"* ]]; then
        space_name="${rootfs##*/}"
        if [[ "$space_name" =~ ^[A-Za-z0-9_-]{1,48}$ ]]; then
            if ! reconcile_codespace_proxy "$space_name"; then
                return 1
            fi
            if is_proxy_enabled "$space_name"; then
                proxy_port=$(cat "$META_DIR/$space_name.proxyport" 2>/dev/null || true)
                [[ "$proxy_port" =~ ^[0-9]{1,5}$ ]] && (( proxy_port > 0 && proxy_port <= 65535 )) || {
                    echo "Codespace proxy port is invalid for '$space_name'." >&2
                    return 1
                }
                proxy_env=(
                    "http_proxy=http://127.0.0.1:${proxy_port}"
                    "https_proxy=http://127.0.0.1:${proxy_port}"
                    "HTTP_PROXY=http://127.0.0.1:${proxy_port}"
                    "HTTPS_PROXY=http://127.0.0.1:${proxy_port}"
                    "all_proxy=http://127.0.0.1:${proxy_port}"
                    "ALL_PROXY=http://127.0.0.1:${proxy_port}"
                    "no_proxy=localhost,127.0.0.1,::1"
                    "NO_PROXY=localhost,127.0.0.1,::1"
                )
            fi
        fi
    fi

    # Do not leak Termux's host PATH, PREFIX/TMPDIR, Android service
    # variables, or inherited host credentials into Ubuntu.
    env -i HOME=/root USER=root SHELL=/bin/bash TERM="${TERM:-xterm-256color}" LANG=C.UTF-8 \
        PROOT_L2S_DIR="$rootfs/.l2s" \
        PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        "${proxy_env[@]}" \
        "$PROOT_BIN" \
        --kill-on-exit --link2symlink --sysvipc -L --change-id=0:0 \
        --kernel-release="6.17.0-PRoot-Distro" --rootfs="$rootfs" --cwd=/root \
        --bind=/dev --bind=/proc --bind=/sys --bind=/dev/urandom:/dev/random \
        --bind=/proc/self/fd:/dev/fd --bind="$rootfs/tmp:/dev/shm" "$@"
}

is_ssh_running() {
    local name="$1" pidfile="$META_DIR/$1.ssh.pid" pid cmdline launcher="$META_DIR/$1.ssh.launcher.sh"
    [[ -f "$pidfile" ]] || return 1
    pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
    if [[ -z "$pid" ]] || ! kill -0 "$pid" 2>/dev/null; then
        rm -f "$pidfile"
        return 1
    fi
    if [[ -r "/proc/$pid/cmdline" ]]; then
        cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)
        if [[ "$cmdline" == *"$launcher"* || "$cmdline" == *"sshd -D -e -f /etc/ssh/sshd_config.codespace"* ]]; then
            return 0
        fi
        rm -f "$pidfile"
        return 1
    fi
    return 0
}

stop_codespace_ssh() {
    local name="$1" keep_mount="${2:-}" pidfile="$META_DIR/$1.ssh.pid" pid
    if is_ssh_running "$name"; then
        pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
        kill_tree "$pid" TERM
        sleep 1
        kill_tree "$pid" KILL
    fi
    rm -f "$pidfile"
    if [[ "$keep_mount" != "--keep-mount" ]] && is_hard_quota "$name" && ! is_running "$name"; then
        unmount_hard_quota "$name" 2>/dev/null || true
    fi
}

ssh_bind_ip() {
    local records record iface addr
    records=$(device_ipv4_records 2>/dev/null || true)
    while IFS= read -r record; do
        [[ -n "$record" ]] || continue
        iface="${record%% *}"; addr="${record#* }"
        case "$iface" in wlan*|ap*|swlan*|wifi*) [[ -n "$addr" ]] && { printf '%s\n' "$addr"; return 0; } ;; esac
    done <<< "$records"
    return 1
}

start_codespace_ssh() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" port pass bind_ip launcher log="$META_DIR/$1.ssh.log" existing_wildcard=0 existing_guard=0 existing_verbose=0 newly_locked=0
    [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == "on" ]] || return 0
    # Preserve previous authentication events across listener restarts. The
    # daemon uses -e, so startup diagnostics and SSH login attempts are both
    # appended to this per-codespace log.
    touch "$log" || { echo "Cannot create SSH log: $log" >&2; return 1; }
    chmod 600 "$log" 2>/dev/null || true
    printf '[%s] SSH listener startup requested\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" >> "$log"
    [[ -d "$rootfs" ]] || { echo "Unknown codespace '$name'" >&2; return 1; }
    mkdir -p "$rootfs/etc/codespace" "$rootfs/usr/local/sbin" || return 1
    # SSH-only startup bypasses the interactive CLI startup path. Reconcile
    # the proxy listener and its guest APT/login-shell settings before any
    # early return for an already-running sshd, and before apt installs sshd.
    if ! reconcile_codespace_proxy "$name"; then
        echo "SSH was not started because the configured proxy is unavailable." >&2
        return 1
    fi
    if [[ "$(get_quota_mb "$name")" -gt 0 ]] && quota_usage_exceeded "$name" && [[ ! -f "$META_DIR/$name.quota.exceeded" ]]; then
        printf 'ssh-only\n' > "$META_DIR/$name.quota.resume"
        chmod 600 "$META_DIR/$name.quota.resume" 2>/dev/null || true
        touch "$META_DIR/$name.quota.exceeded"
        newly_locked=1
        rm -f "$META_DIR/$name.fm.auth"
        write_quota_gate_state "$name" 1 || true
    fi
    cat > "$rootfs/usr/local/sbin/codespace-ssh-guard" <<'SSHGATEEOF'
#!/bin/bash
set -eu
status_file=/etc/codespace/quota.status
if [[ -r "$status_file" ]] && grep -q '^EXCEEDED=1$' "$status_file"; then
    recovery_url=$(sed -n 's/^FILE_MANAGER_URL=//p' "$status_file" | head -n 1)
    certificate_fp=$(sed -n 's/^FILE_MANAGER_CERT_SHA256=//p' "$status_file" | head -n 1)
    recovery_auth=$(sed -n 's/^FILE_MANAGER_AUTH=//p' "$status_file" | head -n 1)
    printf '\nCodeSpace storage quota reached. SSH shell and SFTP access are temporarily locked.\n' >&2
    if [[ -n "$recovery_url" ]]; then
        printf 'Open the CodeSpace File Explorer: %s\n' "$recovery_url" >&2
        if [[ "$recovery_auth" == ssh ]]; then
            printf 'Sign in with the SSH password you just used.\n' >&2
        else
            printf 'Sign in with the codespace (code-server) password.\n' >&2
        fi
        if [[ -n "$certificate_fp" ]]; then
            printf 'HTTPS certificate SHA-256 fingerprint: %s\n' "$certificate_fp" >&2
            printf 'Verify this fingerprint before accepting the browser certificate warning.\n' >&2
        fi
    fi
    printf 'Delete or download files, free storage below the quota, then reconnect.\n' >&2
    exit 1
fi
case "${SSH_ORIGINAL_COMMAND:-}" in
    internal-sftp|sftp-server)
        if [[ -x /usr/lib/openssh/sftp-server ]]; then
            exec /usr/lib/openssh/sftp-server
        fi
        printf 'SFTP subsystem is unavailable in this image.\n' >&2
        exit 1
        ;;
    "") exec /bin/bash -l ;;
    *) exec /bin/bash -lc "$SSH_ORIGINAL_COMMAND" ;;
esac
SSHGATEEOF
    chmod 755 "$rootfs/usr/local/sbin/codespace-ssh-guard" 2>/dev/null || true
    if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then write_quota_gate_state "$name" 1 || true
    else write_quota_gate_state "$name" 0 || true; fi
    if [[ -f "$rootfs/etc/ssh/sshd_config.codespace" ]]; then
        while IFS= read -r config_line; do
            [[ "$config_line" == "ListenAddress 0.0.0.0" ]] && existing_wildcard=1
            [[ "$config_line" == "ForceCommand /usr/local/sbin/codespace-ssh-guard" ]] && existing_guard=1
            [[ "$config_line" == "LogLevel VERBOSE" ]] && existing_verbose=1
        done < "$rootfs/etc/ssh/sshd_config.codespace"
    fi
    if is_ssh_running "$name"; then
        if [[ "$existing_wildcard" -eq 1 && "$existing_guard" -eq 1 && "$existing_verbose" -eq 1 && "$newly_locked" -eq 0 ]]; then
            write_quota_gate_state "$name" "$( [[ -f "$META_DIR/$name.quota.exceeded" ]] && echo 1 || echo 0 )" || true
            [[ "$(get_quota_mb "$name")" -gt 0 ]] && start_quota_watchdog "$name"
            return 0
        fi
        # Upgrade old listeners so quota gating applies to already-configured codespaces.
        stop_codespace_ssh "$name" --keep-mount
    fi
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then
        mount_hard_quota "$name" || return 1
    fi
    port=$(reserve_ssh_port "$name") || return 1
    pass=$(cat "$META_DIR/$name.sshpass" 2>/dev/null || true)
    if [[ ! "$pass" =~ ^[A-Za-z0-9_-]{24,128}$ ]]; then
        pass=$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))') || return 1
        printf '%s\n' "$pass" > "$META_DIR/$name.sshpass"
        chmod 600 "$META_DIR/$name.sshpass" 2>/dev/null || true
    fi
    bind_ip=$(ssh_bind_ip)
    if [[ ! "$bind_ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ || "$bind_ip" == 127.* || "$bind_ip" == 169.254.* ]]; then
        echo "No usable LAN IPv4 address found. Connect Wi-Fi or enable the phone hotspot before enabling SSH." >&2
        return 1
    fi

    if [[ ! -x "$rootfs/usr/sbin/sshd" ]]; then
        echo "Installing OpenSSH server in '$name'..."
        if ! DEBIAN_FRONTEND=noninteractive run_codespace_proot "$rootfs" /usr/bin/apt-get install -y --no-install-recommends openssh-server >> "$log" 2>&1; then
            echo "Could not install openssh-server. Recent SSH log:" >&2
            tail -30 "$log" >&2 2>/dev/null || true
            return 1
        fi
    fi

    # /var/run is commonly a symlink to /run in Ubuntu. Creating both paths
    # from the host side can fail when the rootfs has a non-directory entry;
    # create the canonical runtime directory from inside PRoot instead.
    if ! run_codespace_proot "$rootfs" /usr/bin/install -d -m 0755 /run/sshd >> "$log" 2>&1; then
        echo "Could not prepare /run/sshd. Recent SSH log:" >&2
        tail -30 "$log" >&2 2>/dev/null || true
        return 1
    fi

    # The OpenSSH daemon requires its privilege-separation account. Some
    # minimal/custom base images omit the postinst-created 'sshd' user, so
    # create it explicitly and idempotently before validating sshd_config.
    if ! run_codespace_proot "$rootfs" /bin/bash -c '
set -e
# Use only Ubuntu utilities, never Termux host binaries. This account is
# required by OpenSSH for privilege separation; it is not an interactive user.
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

account_exists() {
    local wanted="$1" account rest
    while IFS=: read -r account rest; do
        [[ "$account" == "$wanted" ]] && return 0
    done < /etc/passwd
    return 1
}
group_exists() {
    local wanted="$1" group rest
    while IFS=: read -r group rest; do
        [[ "$group" == "$wanted" ]] && return 0
    done < /etc/group
    return 1
}

# Reuse an existing sshd group, or allocate a free system GID using Bash
# builtins. This avoids depending on groupadd/useradd in minimal rootfs images.
if ! group_exists sshd; then
    sshd_gid=""
    for ((candidate=100; candidate<1000; candidate++)); do
        used=0
        while IFS=: read -r group _password gid _rest; do
            if [[ "$gid" == "$candidate" ]]; then used=1; break; fi
        done < /etc/group
        if [[ "$used" == 0 ]]; then sshd_gid="$candidate"; break; fi
    done
    [[ -n "$sshd_gid" ]] || { echo "No free system GID is available for sshd" >&2; exit 1; }
    printf "sshd:x:%s:\n" "$sshd_gid" >> /etc/group
else
    sshd_gid=""
    while IFS=: read -r group _password gid _rest; do
        if [[ "$group" == "sshd" ]]; then sshd_gid="$gid"; break; fi
    done < /etc/group
fi

if ! account_exists sshd; then
    sshd_uid=""
    for ((candidate=100; candidate<1000; candidate++)); do
        used=0
        while IFS=: read -r account _password uid _rest; do
            if [[ "$uid" == "$candidate" ]]; then used=1; break; fi
        done < /etc/passwd
        if [[ "$used" == 0 ]]; then sshd_uid="$candidate"; break; fi
    done
    [[ -n "$sshd_uid" ]] || { echo "No free system UID is available for sshd" >&2; exit 1; }
    nologin=/usr/sbin/nologin
    [[ -x "$nologin" ]] || nologin=/bin/false
    printf "sshd:x:%s:%s:OpenSSH privilege separation:/run/sshd:%s\n" \
        "$sshd_uid" "$sshd_gid" "$nologin" >> /etc/passwd
    if [[ -f /etc/shadow ]]; then
        printf "sshd:!*:0:0:99999:7:::\n" >> /etc/shadow
    fi
fi

account_exists sshd || { echo "sshd account was not written to /etc/passwd" >&2; exit 1; }
' >> "$log" 2>&1; then
        echo "Could not create the OpenSSH privilege-separation user. Recent SSH log:" >&2
        tail -30 "$log" >&2 2>/dev/null || true
        return 1
    fi
    if [[ ! -f "$META_DIR/$name.sshhostkey" ]]; then
        rm -f "$rootfs"/etc/ssh/ssh_host_* 2>/dev/null || true
        run_codespace_proot "$rootfs" /usr/bin/ssh-keygen -A >> "$log" 2>&1 || {
            echo "Could not generate SSH host keys. Recent SSH log:" >&2
            tail -30 "$log" >&2 2>/dev/null || true
            return 1
        }
        printf 'ready\n' > "$META_DIR/$name.sshhostkey"
    else
        run_codespace_proot "$rootfs" /usr/bin/ssh-keygen -A >> "$log" 2>&1 || {
            echo "Could not verify/generate SSH host keys. Recent SSH log:" >&2
            tail -30 "$log" >&2 2>/dev/null || true
            return 1
        }
    fi
    printf 'root:%s\n' "$pass" | run_codespace_proot "$rootfs" /usr/sbin/chpasswd >> "$log" 2>&1 || {
        echo "Could not set the SSH-only root password in '$name'. Recent SSH log:" >&2
        tail -30 "$log" >&2 2>/dev/null || true
        return 1
    }

    cat > "$rootfs/etc/ssh/sshd_config.codespace" <<SSHEOF
Port $port
AddressFamily inet
ListenAddress 0.0.0.0
HostKey /etc/ssh/ssh_host_ed25519_key
PidFile /run/sshd-codespace.pid
PermitRootLogin yes
PasswordAuthentication yes
LogLevel VERBOSE
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
UsePAM no
PermitEmptyPasswords no
StrictModes no
AllowUsers root
PubkeyAuthentication no
AuthenticationMethods password
AllowTcpForwarding no
AllowAgentForwarding no
AllowStreamLocalForwarding no
DisableForwarding yes
PermitOpen none
X11Forwarding no
PermitTunnel no
GatewayPorts no
PermitUserEnvironment no
PermitUserRC no
ForceCommand /usr/local/sbin/codespace-ssh-guard
PrintMotd no
MaxAuthTries 3
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
Subsystem sftp internal-sftp
SSHEOF
    chmod 600 "$rootfs/etc/ssh/sshd_config.codespace" 2>/dev/null || true
    if ! run_codespace_proot "$rootfs" /usr/sbin/sshd -t -f /etc/ssh/sshd_config.codespace >> "$log" 2>&1; then
        echo "OpenSSH configuration validation failed for '$name'. Recent SSH log:" >&2
        tail -30 "$log" >&2 2>/dev/null || true
        return 1
    fi
    printf '%s\n' "$bind_ip" > "$META_DIR/$name.sshbindip"
    chmod 600 "$META_DIR/$name.sshbindip" 2>/dev/null || true

    launcher="$META_DIR/$name.ssh.launcher.sh"
    cat > "$launcher" <<SSHLAUNCHER
#!/data/data/com.termux/files/usr/bin/bash
set -uo pipefail
unset LD_PRELOAD
mkdir -p "$PREFIX/tmp"
exec env -i HOME=/root USER=root SHELL=/bin/bash TERM="${TERM:-xterm-256color}" LANG=C.UTF-8 \
  PROOT_L2S_DIR="$rootfs/.l2s" PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
  "$PROOT_BIN" --kill-on-exit --link2symlink --sysvipc -L --change-id=0:0 \
  --kernel-release="6.17.0-PRoot-Distro" --rootfs="$rootfs" --cwd=/root \
  --bind=/dev --bind=/proc --bind=/sys --bind=/dev/urandom:/dev/random \
  --bind=/proc/self/fd:/dev/fd --bind="$rootfs/tmp:/dev/shm" \
  /usr/sbin/sshd -D -e -f /etc/ssh/sshd_config.codespace
SSHLAUNCHER
    chmod 700 "$launcher"
    nohup bash "$launcher" >> "$log" 2>&1 </dev/null &
    echo $! > "$META_DIR/$name.ssh.pid"
    local i ready=0
    for (( i=0; i<40; i++ )); do
        if is_ssh_running "$name" && (echo > "/dev/tcp/127.0.0.1/$port") >/dev/null 2>&1; then
            ready=1
            break
        fi
        sleep 0.25
    done
    if [[ "$ready" -ne 1 ]]; then
        echo "SSH listener did not become ready on 0.0.0.0:$port (connection address: $bind_ip). Recent log:" >&2
        tail -30 "$log" 2>/dev/null >&2 || true
        stop_codespace_ssh "$name"
        return 1
    fi
    # Start the recovery explorer after the gate is live so it can use the SSH credential.
    if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then
        start_filemanager "$name" || echo "File Explorer could not start; check $META_DIR/$name.fm.log" >> "$log"
        write_quota_gate_state "$name" 1 || true
    fi
    # Monitor SSH-only codespaces too; quota enforcement must not depend on code-server running.
    [[ "$(get_quota_mb "$name")" -gt 0 ]] && start_quota_watchdog "$name"
    return 0
}

switch_codespace_to_ssh_only() {
    local name="$1"
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == "on" ]] || { echo "Enable SSH sharing before switching modes" >&2; return 1; }
    # Start and validate SSH before stopping the web editor, so a failed SSH
    # setup does not leave the codespace without its existing access method.
    start_codespace_ssh "$name" || return 1
    printf 'on\n' > "$META_DIR/$name.sshonly"
    chmod 600 "$META_DIR/$name.sshonly" 2>/dev/null || true
    if is_running "$name"; then
        stop_codespace "$name" --no-fm --keep-ssh
        if is_running "$name"; then
            rm -f "$META_DIR/$name.sshonly"
            echo "Could not stop the web editor; SSH remains available alongside it." >&2
            return 1
        fi
    fi
}

enable_ssh_access() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" pass
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$rootfs" ]] || { echo "Unknown codespace" >&2; return 1; }
    if [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" != "on" ]]; then
        pass=$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))') || return 1
        printf '%s\n' "$pass" > "$META_DIR/$name.sshpass"
        chmod 600 "$META_DIR/$name.sshpass" 2>/dev/null || true
        printf 'on\n' > "$META_DIR/$name.sshenabled"
        chmod 600 "$META_DIR/$name.sshenabled" 2>/dev/null || true
    fi
    switch_codespace_to_ssh_only "$name"
}

disable_ssh_access() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" lock_ok=1
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$rootfs" ]] || { echo "Unknown codespace" >&2; return 1; }
    # Stop accepting SSH sessions first, but keep a hard-quota mount available
    # long enough to lock the root password in the actual codespace filesystem.
    stop_codespace_ssh "$name" --keep-mount
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then
        mount_hard_quota "$name" || return 1
    fi
    if [[ -x "$rootfs/usr/sbin/usermod" ]]; then
        run_codespace_proot "$rootfs" /usr/sbin/usermod -L root >/dev/null 2>&1 || lock_ok=0
    else
        lock_ok=0
    fi
    rm -f "$rootfs/etc/ssh/sshd_config.codespace"
    if ! is_running "$name"; then
        stop_network_proxy "$name"
        if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then
            start_quota_watchdog "$name"
        else
            stop_quota_watchdog "$name"
        fi
    fi
    if is_hard_quota "$name" && ! is_running "$name"; then
        unmount_hard_quota "$name" 2>/dev/null || true
    fi
    rm -f "$META_DIR/$name.sshenabled" "$META_DIR/$name.sshonly" "$META_DIR/$name.sshport" "$META_DIR/$name.sshport.tmp."* \
        "$META_DIR/$name.sshpass" "$META_DIR/$name.sshbindip" "$META_DIR/$name.sshhostkey" \
        "$META_DIR/$name.ssh.pid" "$META_DIR/$name.ssh.launcher.sh"
    if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then
        stop_filemanager "$name" 2>/dev/null || true
        start_filemanager "$name" || true
        write_quota_gate_state "$name" 1 || true
        start_quota_watchdog "$name"
    fi
    if [[ "$lock_ok" -ne 1 ]]; then
        echo "SSH is stopped and its port reservation is released, but the root password could not be locked. Check the codespace filesystem." >&2
        return 1
    fi
}

manage_ssh_access_cli() {
    local name="$1" enabled="$(cat "$META_DIR/$1.sshenabled" 2>/dev/null || true)" ip port pass choice
    clear; banner
    if [[ "$enabled" == "on" ]]; then
        if is_ssh_running "$name"; then
            if is_running "$name" && [[ "$(cat "$META_DIR/$name.sshonly" 2>/dev/null || true)" != "on" ]]; then
                read -rp "Switch to SSH-only mode and stop the web editor? [Y/n]: " choice
                [[ "$choice" =~ ^[Nn]$ ]] || switch_codespace_to_ssh_only "$name"
            fi
            ip=$(cat "$META_DIR/$name.sshbindip" 2>/dev/null || ssh_bind_ip)
            port=$(cat "$META_DIR/$name.sshport" 2>/dev/null || true)
            pass=$(cat "$META_DIR/$name.sshpass" 2>/dev/null || true)
            if [[ "$(cat "$META_DIR/$name.sshonly" 2>/dev/null || true)" == "on" ]]; then
                echo -e "${GREEN}SSH-only mode is active for '$name'.${RESET}"
            else
                echo -e "${GREEN}SSH sharing is active for '$name'.${RESET}"
            fi
            echo "Command: ssh -p $port root@$ip"
            echo -e "Password: ${BOLD}$pass${RESET}"
        else
            echo -e "${YELLOW}SSH sharing is enabled but currently stopped.${RESET}"
            read -rp "Start SSH-only access now? [Y/n]: " choice
            if [[ ! "$choice" =~ ^[Nn]$ ]]; then
                if switch_codespace_to_ssh_only "$name"; then
                    ip=$(cat "$META_DIR/$name.sshbindip" 2>/dev/null || ssh_bind_ip)
                    port=$(cat "$META_DIR/$name.sshport" 2>/dev/null || true)
                    pass=$(cat "$META_DIR/$name.sshpass" 2>/dev/null || true)
                    echo -e "${GREEN}SSH listener started.${RESET}"
                    echo "Command: ssh -p $port root@$ip"
                    echo -e "Password: ${BOLD}$pass${RESET}"
                else
                    echo -e "${RED}Could not start SSH. Check $META_DIR/$name.ssh.log${RESET}"
                fi
            fi
        fi
        if is_ssh_running "$name"; then
            read -rp "Disable and revoke SSH access? [y/N]: " choice
            [[ "$choice" =~ ^[Yy]$ ]] && { disable_ssh_access "$name"; echo -e "${GREEN}SSH access disabled and credentials revoked.${RESET}"; }
        fi
    else
        echo "SSH listens on 0.0.0.0 (all IPv4 interfaces) and opens a root shell inside this PRoot codespace."
        echo "Connect using the detected LAN address shown by the CLI. Any reachable device can attempt login; do not expose this port to the Internet."
        read -rp "Enable SSH-only access for '$name'? [y/N]: " choice
        if [[ "$choice" =~ ^[Yy]$ ]]; then
            if enable_ssh_access "$name"; then
                ip=$(cat "$META_DIR/$name.sshbindip" 2>/dev/null || ssh_bind_ip)
                port=$(cat "$META_DIR/$name.sshport" 2>/dev/null || true)
                pass=$(cat "$META_DIR/$name.sshpass" 2>/dev/null || true)
                echo -e "${GREEN}SSH-only mode is active; the web editor is stopped.${RESET}"
                echo "Command: ssh -p $port root@$ip"
                echo -e "Password: ${BOLD}$pass${RESET}"
            else
                echo -e "${RED}Could not enable SSH. Check the SSH log in $META_DIR/$name.ssh.log${RESET}"
            fi
        fi
    fi
    press_any_key
}

start_codespace() {
    local name="$1" quiet="${2:-}"; local rootfs="$CODESPACES_DIR/$name" quota_lock_preexisting=0 ssh_was_running=0
    local port pass; port=$(cat "$META_DIR/$name.port" 2>/dev/null); pass=$(cat "$META_DIR/$name.pass" 2>/dev/null)
    [[ -z "$port" ]] && { [[ "$quiet" != "--quiet" ]] && press_any_key; return 1; }
    ensure_quota_files "$name"
    if is_hard_quota "$name"; then mount_hard_quota "$name" || { [[ "$quiet" != "--quiet" ]] && press_any_key; return 1; }; fi
    local quota_mb used_mb; quota_mb=$(get_quota_mb "$name")
    if [[ "$quota_mb" -gt 0 ]] && quota_usage_exceeded "$name"; then
        [[ -f "$META_DIR/$name.quota.exceeded" ]] && quota_lock_preexisting=1
        is_ssh_running "$name" && ssh_was_running=1
        printf 'web\n' > "$META_DIR/$name.quota.resume"
        chmod 600 "$META_DIR/$name.quota.resume" 2>/dev/null || true
        touch "$META_DIR/$name.quota.exceeded"
        write_quota_gate_state "$name" 1 || true
        if [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == on ]]; then
            if [[ "$quota_lock_preexisting" -eq 0 && "$ssh_was_running" -eq 1 ]]; then
                stop_codespace_ssh "$name" --keep-mount
            fi
            start_codespace_ssh "$name" || true
        fi
        start_filemanager "$name" || true
        write_quota_gate_state "$name" 1 || true
        start_quota_watchdog "$name"
        [[ "$quiet" != "--quiet" ]] && show_codespace_info "$name"
        return 1
    fi
    stop_filemanager "$name" 2>/dev/null || true
    if is_running "$name"; then echo -e "${YELLOW}Already running.${RESET}"
    else
        prepare_codespace_rootfs "$rootfs"; write_codeserver_settings "$rootfs"; ensure_network_files "$name"
        if is_proxy_enabled "$name"; then
            if ! start_network_proxy "$name"; then
                echo -e "${RED}[!] Codespace was not started because its proxy is enabled but unavailable.${RESET}"
                echo -e "${YELLOW}    Fix the proxy error, or press p to explicitly turn the proxy OFF.${RESET}"
                [[ "$quiet" != "--quiet" ]] && press_any_key
                return 1
            fi
        else
            stop_network_proxy "$name"
        fi
        local proxy_port="" proxy_env=""
        [[ -f "$META_DIR/$name.proxyport" ]] && proxy_port=$(cat "$META_DIR/$name.proxyport")
        if is_proxy_enabled "$name" && is_proxy_running "$name" && [[ -n "$proxy_port" ]]; then
            proxy_env="export http_proxy=\"http://127.0.0.1:${proxy_port}\"; export https_proxy=\"http://127.0.0.1:${proxy_port}\"; export HTTP_PROXY=\"http://127.0.0.1:${proxy_port}\"; export HTTPS_PROXY=\"http://127.0.0.1:${proxy_port}\"; export no_proxy=\"localhost,127.0.0.1,::1\"; export NO_PROXY=\"localhost,127.0.0.1,::1\""
            write_apt_proxy_conf "$rootfs" "$proxy_port" "on"
            write_shell_proxy_conf "$rootfs" "$proxy_port" "on"
        else write_apt_proxy_conf "$rootfs" "" "off"; write_shell_proxy_conf "$rootfs" "" "off"; fi
        local launcher="$META_DIR/$name.launcher.sh"
        cat > "$launcher" <<LAUNCHER_EOF
#!/data/data/com.termux/files/usr/bin/bash
set -uo pipefail; unset LD_PRELOAD; mkdir -p "$PREFIX/tmp"
${proxy_env}
exec env -i HOME=/root USER=root SHELL=/bin/bash TERM="${TERM:-xterm-256color}" LANG=C.UTF-8 \
  PROOT_L2S_DIR="$rootfs/.l2s" PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
  http_proxy="\${http_proxy:-}" https_proxy="\${https_proxy:-}" HTTP_PROXY="\${HTTP_PROXY:-}" HTTPS_PROXY="\${HTTPS_PROXY:-}" \
  no_proxy="\${no_proxy:-localhost,127.0.0.1,::1}" NO_PROXY="\${NO_PROXY:-localhost,127.0.0.1,::1}" \
  "$PROOT_BIN" --kill-on-exit --link2symlink --sysvipc -L --change-id=0:0 --kernel-release="6.17.0-PRoot-Distro" --rootfs="$rootfs" --cwd=/root --bind=/dev --bind=/proc --bind=/sys --bind=/dev/urandom:/dev/random --bind=/proc/self/fd:/dev/fd --bind="$rootfs/tmp:/dev/shm" /bin/sh -c "exec /usr/local/bin/code-server --bind-addr 0.0.0.0:$port --disable-telemetry"
LAUNCHER_EOF
        chmod +x "$launcher"
        nohup bash "$launcher" > "$META_DIR/$name.log" 2>&1 &
        echo $! > "$META_DIR/$name.pid"
        sleep 3
        if ! is_running "$name"; then
            echo -e "${RED}Failed to start. Check log: $META_DIR/$name.log${RESET}"
            tail -10 "$META_DIR/$name.log" 2>/dev/null
            rm -f "$META_DIR/$name.pid"
            press_any_key; return 1
        fi
        rm -f "$META_DIR/$name.quota.exceeded" "$META_DIR/$name.quota.resume"
        write_quota_gate_state "$name" 0 || true
        start_quota_watchdog "$name"
    fi
    rm -f "$META_DIR/$name.sshonly"
    if [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == "on" ]]; then
        if ! start_codespace_ssh "$name"; then
            echo -e "${YELLOW}[!] SSH sharing is enabled, but its listener could not be started. Check $META_DIR/$name.ssh.log${RESET}"
        fi
    fi
    [[ "$quiet" == "--quiet" ]] && return 0

    local ip; ip=$(device_ip)
    echo -e "${GREEN}${BOLD}Codespace '$name' is up.${RESET}"
    echo -e "  Local:    http://127.0.0.1:${port}"
    [[ -n "$ip" ]] && echo -e "  Network:  http://${ip}:${port}"
    echo -e "  Password: ${BOLD}${pass}${RESET}"
    echo -e "  Proxy:    $(proxy_status_colored "$name")"
    press_any_key
}

stop_codespace() {
    local name="$1" skip_fm="${2:-}" keep_ssh="${3:-}"
    local pidfile="$META_DIR/$name.pid"
    if [[ -f "$META_DIR/$name.quota.exceeded" && "$keep_ssh" != "--keep-ssh" ]]; then
        printf 'no\n' > "$META_DIR/$name.quota.resume"
        chmod 600 "$META_DIR/$name.quota.resume" 2>/dev/null || true
    fi
    [[ "$keep_ssh" == "--keep-ssh" ]] || stop_codespace_ssh "$name"
    if is_running "$name"; then
        local pid; pid=$(cat "$pidfile" 2>/dev/null | tr -cd '0-9')
        kill_tree "$pid" TERM; sleep 1; kill_tree "$pid" KILL
        echo -e "${YELLOW}Terminated.${RESET}"
    fi
    rm -f "$pidfile"
    if [[ "$keep_ssh" != "--keep-ssh" ]]; then
        stop_network_proxy "$name"
        if [[ "$skip_fm" != "--no-fm" && -f "$META_DIR/$name.quota.exceeded" ]]; then
            start_filemanager "$name"
        fi
        if [[ -f "$META_DIR/$name.quota.exceeded" ]]; then
            start_quota_watchdog "$name"
        else
            stop_quota_watchdog "$name"
        fi
    fi
    if is_hard_quota "$name" && ! is_ssh_running "$name" && [[ ! -f "$META_DIR/$name.quota.exceeded" ]]; then
        unmount_hard_quota "$name"
    fi
}

delete_codespace() {
    local name="$1"; clear; banner
    read -rp "Delete '$name'? [y/N]: " c
    if [[ "$c" =~ ^[Yy]$ ]]; then
        stop_filemanager "$name" 2>/dev/null || true; stop_codespace "$name" --no-fm
        local del_cores; del_cores=$(prompt_fs_cores)
        parallel_file_task delete "$CODESPACES_DIR/$name" "" "$del_cores"
        if [[ -d "$CODESPACES_DIR/$name" ]]; then
            echo -e "${YELLOW}[!] Parallel delete didn't fully clear it - retrying with rm -rf...${RESET}"
            rm -rf "$CODESPACES_DIR/$name" 2>/dev/null
        fi
        rm -f "$(quota_image_path "$name")" "$META_DIR/$name."*
        if [[ -d "$CODESPACES_DIR/$name" ]]; then
            echo -e "${RED}Failed to delete '$name'. Something is still holding it open${RESET}"
            echo -e "${RED}(often a leftover mount from /dev, /proc, or /sys inside it).${RESET}"
            echo -e "${YELLOW}Try: mount | grep '$name'   -- and umount anything listed, then delete again.${RESET}"
        else
            echo -e "${GREEN}Deleted '$name'.${RESET}"
        fi
    fi
    press_any_key
}

terminate_all() {
    clear; banner
    while IFS= read -r name; do [[ -n "$name" ]] && { stop_filemanager "$name" 2>/dev/null || true; stop_codespace "$name" --no-fm; }; done < <(list_codespaces)
    press_any_key
}

cli_codespace() {
    local name="$1"
    local rootfs="$CODESPACES_DIR/$name"
    local proxy_port=""
    clear
    banner
    ensure_quota_files "$name"

    if is_hard_quota "$name"; then
        mount_hard_quota "$name" || { press_any_key; return 1; }
    fi

    prepare_codespace_rootfs "$rootfs"
    ensure_network_files "$name"

    if is_proxy_enabled "$name"; then
        if ! start_network_proxy "$name"; then
            write_apt_proxy_conf "$rootfs" "" "off"
            write_shell_proxy_conf "$rootfs" "" "off"
            echo -e "${RED}[!] CLI was not opened because the proxy is enabled but unavailable.${RESET}"
            echo -e "${YELLOW}    Fix the proxy error, or press p to explicitly turn the proxy OFF.${RESET}"
            if is_hard_quota "$name" && ! is_running "$name"; then
                unmount_hard_quota "$name"
            fi
            press_any_key
            return 1
        fi

        proxy_port=$(cat "$META_DIR/$name.proxyport" 2>/dev/null || true)
        if [[ -z "$proxy_port" ]] || ! is_proxy_running "$name"; then
            echo -e "${RED}[!] CLI was not opened because proxy readiness could not be verified.${RESET}"
            if is_hard_quota "$name" && ! is_running "$name"; then
                unmount_hard_quota "$name"
            fi
            press_any_key
            return 1
        fi

        write_apt_proxy_conf "$rootfs" "$proxy_port" "on"
        write_shell_proxy_conf "$rootfs" "$proxy_port" "on"
    else
        stop_network_proxy "$name"
        write_apt_proxy_conf "$rootfs" "" "off"
        write_shell_proxy_conf "$rootfs" "" "off"
    fi

    (
        unset LD_PRELOAD
        mkdir -p "$PREFIX/tmp"
        local_proxy_args=()
        if is_proxy_enabled "$name"; then
            local_proxy_args+=("http_proxy=http://127.0.0.1:${proxy_port}" "https_proxy=http://127.0.0.1:${proxy_port}" \
                "HTTP_PROXY=http://127.0.0.1:${proxy_port}" "HTTPS_PROXY=http://127.0.0.1:${proxy_port}" \
                "no_proxy=localhost,127.0.0.1,::1" "NO_PROXY=localhost,127.0.0.1,::1")
        else
            echo -e "${YELLOW}[!] Proxy is explicitly OFF; CLI has direct network access.${RESET}"
            sleep 1
        fi

        exec env -i HOME=/root USER=root SHELL=/bin/bash TERM="${TERM:-xterm-256color}" LANG=C.UTF-8 \
            PROOT_L2S_DIR="$rootfs/.l2s" PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
            "${local_proxy_args[@]}" \
            "$PROOT_BIN" \
            --kill-on-exit \
            --link2symlink \
            --sysvipc \
            -L \
            --change-id=0:0 \
            --kernel-release="6.17.0-PRoot-Distro" \
            --rootfs="$rootfs" \
            --cwd=/root \
            --bind=/dev \
            --bind=/proc \
            --bind=/sys \
            --bind=/dev/urandom:/dev/random \
            --bind="$rootfs/tmp:/dev/shm" \
            /bin/bash
    )

    if is_hard_quota "$name" && ! is_running "$name"; then
        unmount_hard_quota "$name"
    fi
    press_any_key
}

manage_filemanager_protocol() {
    local name="$1" current choice desired was_running=0
    current=$(cat "$META_DIR/$name.fm.scheme" 2>/dev/null || echo https)
    [[ "$current" == https ]] || current=http
    clear; banner
    echo -e "${BOLD}File Explorer transport: $name${RESET}"
    echo "Current setting: $current"
    echo "1) HTTP  (no encryption; use only on a trusted local network)"
    echo "2) HTTPS (self-signed certificate; browser trust warning is expected)"
    read -rp "Choose transport [1/2, Enter keeps current]: " choice
    case "$choice" in
        1) desired=http ;;
        2) desired=https ;;
        "") desired="$current" ;;
        *) echo "Invalid selection."; press_any_key; return 1 ;;
    esac
    printf '%s\n' "$desired" > "$META_DIR/$name.fm.scheme"
    chmod 600 "$META_DIR/$name.fm.scheme" 2>/dev/null || true
    is_filemanager_running "$name" && was_running=1
    if [[ "$was_running" -eq 1 ]]; then
        stop_filemanager "$name" || true
        if ! start_filemanager "$name"; then
            echo -e "${RED}Could not restart the file explorer with $desired.${RESET}"
            press_any_key; return 1
        fi
    fi
    echo -e "${GREEN}File Explorer transport saved: $desired${RESET}"
    if [[ "$desired" == https ]]; then
        echo "HTTPS uses a locally generated self-signed certificate. Verify the SHA-256 fingerprint out of band."
        [[ -f "$META_DIR/$name.fm.fingerprint" ]] && echo "SHA-256: $(cat "$META_DIR/$name.fm.fingerprint")"
    fi
    [[ -f "$META_DIR/$name.quota.exceeded" ]] && echo "The recovery explorer will use this setting while the quota is exceeded."
    press_any_key
}

show_codespace_info() {
    local name="$1" domains mode
    clear; banner; ensure_network_files "$name"
    echo -e "${BOLD}Codespace: $name${RESET}"
    local port pass; port=$(cat "$META_DIR/$name.port" 2>/dev/null); pass=$(cat "$META_DIR/$name.pass" 2>/dev/null)
    echo -e "  Port: ${port:-?}  Pass: ${pass:-?}"
    is_running "$name" && echo -e "  Status: ${GREEN}RUNNING${RESET}" || echo -e "  Status: ${RED}STOPPED${RESET}"
    echo -e "  Storage: $(format_quota_usage "$name")"
    local quota_mb used_mb over_quota=0
    quota_mb=$(get_quota_mb "$name")
    if [[ "$quota_mb" -gt 0 ]]; then
        used_mb=$(get_codespace_size_mb "$name")
        [[ -n "$used_mb" && "$used_mb" -gt "$quota_mb" ]] && over_quota=1
    fi
    if is_filemanager_running "$name"; then
        local fm_url; fm_url=$(cat "$META_DIR/$name.fm.url" 2>/dev/null || filemanager_url "$name")
        echo -e "  File Explorer: ${GREEN}RUNNING${RESET} (recovery mode - ${fm_url})"
    elif [[ "$over_quota" -eq 1 ]]; then
        if command -v php >/dev/null 2>&1; then
            echo -e "  File Explorer: ${RED}NOT RUNNING${RESET} (over quota, but it failed to start - check $META_DIR/$name.fm.log)"
        else
            echo -e "  File Explorer: ${RED}NOT RUNNING${RESET} (over quota, but 'php' is not installed - run: pkg install php)"
        fi
    fi
    echo -e "  Proxy:   $(proxy_status_colored "$name")"
    if [[ "$(cat "$META_DIR/$name.sshenabled" 2>/dev/null || true)" == "on" ]]; then
        local ssh_port ssh_ip
        ssh_port=$(cat "$META_DIR/$name.sshport" 2>/dev/null || true)
        ssh_ip=$(cat "$META_DIR/$name.sshbindip" 2>/dev/null || true)
        if is_ssh_running "$name"; then echo -e "  SSH:     ${GREEN}SHARING${RESET} · bind 0.0.0.0 · connect ${ssh_ip}:${ssh_port}"
        else echo -e "  SSH:     ${YELLOW}ENABLED · STOPPED${RESET} · port ${ssh_port}"; fi
        [[ "$(cat "$META_DIR/$name.sshonly" 2>/dev/null || true)" == "on" ]] && echo -e "  Access:  ${CYAN}SSH-only mode${RESET} (web editor stopped)"
    else
        echo -e "  SSH:     disabled"
    fi
    mode=$(cat "$META_DIR/$name.netmode" 2>/dev/null || echo "open")
    echo -e "  Network policy: ${CYAN}${mode}${RESET}"

    domains=$(recent_domains "$name" 20)
    if [[ -n "$domains" ]]; then
        echo
        echo -e "${BOLD}Domains seen through the proxy (HTTP + HTTPS):${RESET}"
        while IFS= read -r domain; do [[ -n "$domain" ]] && echo -e "  ${CYAN}- $domain${RESET}"; done <<< "$domains"
    else
        echo -e "  Domains seen (HTTP + HTTPS): ${YELLOW}none yet${RESET}"
    fi
    press_any_key
}
manage_codespaces_menu() {
    while true; do
        local names=()
        while IFS= read -r n; do [[ -n "$n" ]] && names+=("$n"); done < <(list_codespaces)
        refresh_codespace_size_cache_async
        local options=()
        for n in "${names[@]}"; do
            local status_tag size_tag proxy_tag
            ensure_network_files "$n"
            is_running "$n" && status_tag="[running]" || status_tag="[stopped]"
            proxy_tag="[$(proxy_status_plain "$n")]"
            size_tag="$(cached_codespace_size_mb "$n") MB"
            options+=("$n  $status_tag  $proxy_tag  ($size_tag)")
        done
        options+=("+ Create New Codespace" "Import Codespace")
        arrow_menu "Manage Codespaces" "${options[@]}"
        local action="${ARROW_MENU_RESULT%%:*}" idx="${ARROW_MENU_RESULT##*:}"
        case "$action" in
            back) return ;;
            cli) [[ $idx -lt ${#names[@]} ]] && cli_codespace "${names[$idx]}" ;;
            ssh) [[ $idx -lt ${#names[@]} ]] && manage_ssh_access_cli "${names[$idx]}" ;;
            fmprotocol) [[ $idx -lt ${#names[@]} ]] && manage_filemanager_protocol "${names[$idx]}" ;;
            select)
                if [[ $idx -eq ${#names[@]} ]]; then create_codespace
                elif [[ $idx -eq $(( ${#names[@]} + 1 )) ]]; then import_codespace
                else is_running "${names[$idx]}" && show_codespace_info "${names[$idx]}" || start_codespace "${names[$idx]}"; fi ;;
            netlog) [[ $idx -lt ${#names[@]} ]] && view_network_log "${names[$idx]}" ;;
            revoke) [[ $idx -lt ${#names[@]} ]] && revoke_codespace_credential "${names[$idx]}" ;;
            domains) [[ $idx -lt ${#names[@]} ]] && manage_domain_lists "${names[$idx]}" ;;
            restrict) [[ $idx -lt ${#names[@]} ]] && toggle_restricted_mode "${names[$idx]}" ;;
            toggleproxy) [[ $idx -lt ${#names[@]} ]] && toggle_proxy_enabled "${names[$idx]}" ;;
            quota) [[ $idx -lt ${#names[@]} ]] && set_quota_interactive "${names[$idx]}" ;;
            delete) [[ $idx -lt ${#names[@]} ]] && delete_codespace "${names[$idx]}" ;;
            terminate) [[ $idx -lt ${#names[@]} ]] && { stop_codespace "${names[$idx]}"; press_any_key; } ;;
            export) [[ $idx -lt ${#names[@]} ]] && export_codespace "${names[$idx]}" ;;
            import) import_codespace ;;
        esac
    done
}


admin_create_codespace() {
    local name="$1" quota="${2:-0}" rootfs="$CODESPACES_DIR/$1" port pass
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ ]] || { echo "Invalid codespace name" >&2; return 1; }
    [[ ! -e "$rootfs" ]] || { echo "Codespace already exists" >&2; return 1; }
    [[ -d "$BASE_ROOTFS" ]] || { echo "Base image is unavailable" >&2; return 1; }
    [[ "$quota" =~ ^[0-9]+$ ]] || { echo "Invalid quota" >&2; return 1; }
    parallel_file_task copy "$BASE_ROOTFS" "$rootfs" 4 || { rm -rf "$rootfs"; return 1; }
    fix_l2s_symlinks "$BASE_ROOTFS" "$rootfs"
    prepare_codespace_rootfs "$rootfs"
    write_codeserver_settings "$rootfs"
    ensure_network_files "$name"
    ensure_quota_files "$name"
    set_quota_mb "$name" "$quota"
    port=$(find_free_port)
    [[ -n "$port" ]] || { rm -rf "$rootfs"; echo "No free code-server port" >&2; return 1; }
    pass=$(random_password)
    mkdir -p "$rootfs/root/.config/code-server"
    cat > "$rootfs/root/.config/code-server/config.yaml" <<CFG
bind-addr: 0.0.0.0:${port}
auth: password
password: ${pass}
cert: false
CFG
    echo "$port" > "$META_DIR/$name.port"
    printf '%s\n' "$pass" > "$META_DIR/$name.pass"
    chmod 600 "$META_DIR/$name.pass" 2>/dev/null || true
    start_codespace "$name" --quiet
}

admin_delete_codespace() {
    local name="$1"
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    stop_filemanager "$name" 2>/dev/null || true
    stop_codespace "$name" --no-fm
    rm -rf "$CODESPACES_DIR/$name" "$(quota_image_path "$name")"
    rm -f "$META_DIR/$name."*
    [[ ! -e "$CODESPACES_DIR/$name" ]] || { echo "Codespace deletion failed" >&2; return 1; }
}

admin_export_codespace() {
    local name="$1" export_path="$2" cores tmp_meta_dir unmount=0 was_running=0
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    [[ "$export_path" == "$BASE_DIR"/admin-exports/*.tar.gz && "${export_path##*/}" =~ ^[a-f0-9]{24}\.tar\.gz$ ]] || { echo "Invalid export destination" >&2; return 1; }
    command -v pigz >/dev/null 2>&1 || { echo "pigz is required for export" >&2; return 1; }
    [[ ! -e "$export_path" ]] || { echo "Export destination already exists" >&2; return 1; }
    if is_running "$name"; then
        was_running=1
        stop_codespace "$name" --no-fm || { echo "Could not stop codespace for a consistent export" >&2; return 1; }
    fi
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then
        mount_hard_quota "$name" || { [[ "$was_running" -eq 1 ]] && start_codespace "$name" --quiet >/dev/null 2>&1 || true; return 1; }
        unmount=1
    fi
    fix_rootfs_permissions "$CODESPACES_DIR/$name"
    cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
    [[ "$cores" =~ ^[0-9]+$ ]] || cores=2
    (( cores < 1 )) && cores=1
    (( cores > 8 )) && cores=8
    tmp_meta_dir=$(mktemp -d "$BASE_DIR/.admin-export-meta.XXXXXX") || { [[ "$unmount" -eq 1 ]] && unmount_hard_quota "$name"; [[ "$was_running" -eq 1 ]] && start_codespace "$name" --quiet >/dev/null 2>&1 || true; return 1; }
    { printf 'name=%s\n' "$name"; printf 'port=%s\n' "$(cat "$META_DIR/$name.port" 2>/dev/null)"; printf 'pass=%s\n' "$(cat "$META_DIR/$name.pass" 2>/dev/null)"; } > "$tmp_meta_dir/codespace.meta"
    chmod 600 "$tmp_meta_dir/codespace.meta" 2>/dev/null || true
    local tar_excludes=() p
    for p in "${PROOT_BIND_EXCLUDES[@]}"; do tar_excludes+=("--exclude=${name}/${p}"); done
    tar --ignore-failed-read --warning=no-failed-read "${tar_excludes[@]}" -cf - -C "$CODESPACES_DIR" "$name" -C "$tmp_meta_dir" "codespace.meta" | pigz -p "$cores" > "$export_path"
    local pipe_status=("${PIPESTATUS[@]}")
    rm -rf "$tmp_meta_dir"
    [[ "$unmount" -eq 1 ]] && unmount_hard_quota "$name"
    local ok=1
    if [[ "${pipe_status[0]}" -ge 2 || "${pipe_status[1]}" -ne 0 || ! -s "$export_path" ]]; then rm -f "$export_path"; ok=0; fi
    if [[ "$was_running" -eq 1 ]]; then start_codespace "$name" --quiet >/dev/null 2>&1 || { echo "Export finished, but the codespace could not be restarted" >&2; ok=0; }; fi
    [[ "$ok" -eq 1 ]] || { echo "Codespace export failed" >&2; return 1; }
    echo "Export created"
}

admin_import_staged() {
    local stage_root="$1" new_name="$2" meta name_in_zip port_in_zip pass_in_zip extracted_dir req_port port pass
    [[ "$new_name" =~ ^[A-Za-z0-9_-]{1,48}$ ]] || { echo "Invalid codespace name" >&2; return 1; }
    [[ "$stage_root" == "$BASE_DIR"/.admin-import-*/extract ]] || { echo "Invalid import staging directory" >&2; return 1; }
    [[ -f "$stage_root/codespace.meta" ]] || { echo "Codespace metadata is missing" >&2; return 1; }
    [[ ! -e "$CODESPACES_DIR/$new_name" ]] || { echo "Codespace already exists" >&2; return 1; }
    meta=$(cat "$stage_root/codespace.meta" 2>/dev/null) || return 1
    name_in_zip=$(printf '%s\n' "$meta" | sed -n 's/^name=//p' | head -n1)
    port_in_zip=$(printf '%s\n' "$meta" | sed -n 's/^port=//p' | head -n1)
    pass_in_zip=$(printf '%s\n' "$meta" | sed -n 's/^pass=//p' | head -n1)
    [[ "$name_in_zip" =~ ^[A-Za-z0-9_-]{1,48}$ ]] || { echo "Invalid archived codespace name" >&2; return 1; }
    extracted_dir="$stage_root/$name_in_zip"
    [[ -d "$extracted_dir" ]] || { echo "Archived root filesystem is missing" >&2; return 1; }
    if [[ -n "$port_in_zip" && ! "$port_in_zip" =~ ^[0-9]{1,5}$ ]]; then port_in_zip=""; fi
    if [[ -n "$port_in_zip" ]] && (( port_in_zip < 1 || port_in_zip > 65535 )); then port_in_zip=""; fi
    parallel_file_task move "$extracted_dir" "$CODESPACES_DIR/$new_name" 4 || { echo "Could not move imported root filesystem" >&2; return 1; }
    [[ "$name_in_zip" != "$new_name" ]] && fix_l2s_symlinks "$CODESPACES_DIR/$name_in_zip" "$CODESPACES_DIR/$new_name"
    prepare_codespace_rootfs "$CODESPACES_DIR/$new_name"
    write_codeserver_settings "$CODESPACES_DIR/$new_name"
    ensure_quota_files "$new_name"
    ensure_network_files "$new_name"
    req_port="$port_in_zip"
    port=$(find_free_port "$req_port")
    [[ -n "$port" ]] || { rm -rf "$CODESPACES_DIR/$new_name"; echo "No free code-server port" >&2; return 1; }
    if [[ "$pass_in_zip" =~ ^[A-Za-z0-9_-]{8,256}$ ]]; then pass="$pass_in_zip"; else pass=$(random_password); fi
    mkdir -p "$CODESPACES_DIR/$new_name/root/.config/code-server"
    cat > "$CODESPACES_DIR/$new_name/root/.config/code-server/config.yaml" <<CFG
bind-addr: 0.0.0.0:${port}
auth: password
password: ${pass}
cert: false
CFG
    printf '%s\n' "$port" > "$META_DIR/$new_name.port"
    printf '%s\n' "$pass" > "$META_DIR/$new_name.pass"
    chmod 600 "$META_DIR/$new_name.pass" 2>/dev/null || true
    echo "Imported '$new_name' on port $port"
}

admin_prepare_terminal() {
    local name="$1"
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$CODESPACES_DIR/$name" ]] || { echo "Unknown codespace" >&2; return 1; }
    ensure_quota_files "$name"
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then mount_hard_quota "$name" || return 1; fi
    prepare_codespace_rootfs "$CODESPACES_DIR/$name"
    ensure_network_files "$name"
    if is_proxy_enabled "$name"; then start_network_proxy "$name" || return 1; else stop_network_proxy "$name"; fi
}

admin_start_filemanager() {
    local name="$1" rootfs="$CODESPACES_DIR/$1" url
    [[ "$name" =~ ^[A-Za-z0-9_-]{1,48}$ && -d "$rootfs" && ! -L "$rootfs" ]] || { echo "Unknown or unsafe codespace" >&2; return 1; }
    ensure_quota_files "$name"
    if is_hard_quota "$name" && ! is_quota_image_mounted "$name"; then
        mount_hard_quota "$name" || { echo "Could not mount the codespace quota filesystem" >&2; return 1; }
    fi
    start_filemanager "$name" || { echo "Could not start File Explorer. Check $META_DIR/$name.fm.log and $META_DIR/$name.fmproxy.log" >&2; return 1; }
    url=$(cat "$META_DIR/$name.fm.url" 2>/dev/null || filemanager_url "$name")
    [[ "$url" == http://* || "$url" == https://* ]] || { echo "File Explorer URL is invalid" >&2; return 1; }
    printf '%s
' "$url"
}

admin_action_dispatch() {
    local action="${2:-}" name="${3:-}"
    case "$action" in
        create) admin_create_codespace "$name" "${4:-0}" ;;
        delete) admin_delete_codespace "$name" ;;
        start) start_codespace "$name" --quiet ;;
        stop) stop_codespace "$name" --no-fm ;;
        revoke) revoke_codespace_credential "$name" ;;
        ssh-enable) enable_ssh_access "$name" ;;
        ssh-only) switch_codespace_to_ssh_only "$name" ;;
        ssh-disable) disable_ssh_access "$name" ;;
        proxy) admin_set_proxy_state "$name" "${4:-}" ;;
        restrict) admin_set_network_mode "$name" "${4:-}" ;;
        domain-rule) admin_update_domain_rule "$name" "${4:-}" "${5:-}" "${6:-}" ;;
        quota) admin_set_quota "$name" "${4:-}" "${5:-soft}" ;;
        export) admin_export_codespace "$name" "${4:-}" ;;
        import-staged) admin_import_staged "$name" "${4:-}" ;;
        prepare-terminal) admin_prepare_terminal "$name" ;;
        filemanager-start) admin_start_filemanager "$name" ;;
        *) echo "Unknown admin action" >&2; return 2 ;;
    esac
}

if [[ "${1:-}" == "--admin-action" ]]; then
    admin_action_dispatch "$@"
    exit $?
fi

migrate_legacy_base || exit 1
if ! base_is_ready; then
    if [[ -d "$BASE_ROOTFS" ]]; then
        clear; banner
        read -rp "Rebuild incomplete base? [Y/n]: " r
        [[ ! "$r" =~ ^[Nn]$ ]] && { rm -rf "$BASE_IMAGE_DIR"; rm -f "$STATE_FILE"; } || exit 1
    fi
    run_initial_setup || exit 1
fi

if admin_panel_enabled; then start_admin_panel --quiet || echo -e "${YELLOW}[!] Admin panel is enabled but could not start. Check $META_DIR/admin.log.${RESET}"; fi

main_menu() {
    while true; do
        local admin_label="Admin Web Panel: OFF"
        admin_panel_enabled && admin_label="Admin Web Panel: ON"
        arrow_menu "Termux CodeSpace" "Manage Codespaces" "$admin_label" "Terminate All" "Cleanup Everything" "Exit"
        local action="${ARROW_MENU_RESULT%%:*}" idx="${ARROW_MENU_RESULT##*:}"
        [[ "$action" == "back" ]] && { clear; exit 0; }
        if [[ "$action" == "revoke" ]]; then revoke_admin_credential; continue; fi
        if [[ "$action" == "reveal" ]]; then reveal_admin_credential; continue; fi
        case "$idx" in
            0) manage_codespaces_menu ;;
            1) admin_panel_toggle ;;
            2) terminate_all ;;
            3) cleanup_all ;;
            4) clear; exit 0 ;;
        esac
    done
}
main_menu
