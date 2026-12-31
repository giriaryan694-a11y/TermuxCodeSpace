# TermuxCodeSpace

<div align="center">

**Multiple isolated Ubuntu codespaces for Termux, powered by proot**

[![Platform](https://img.shields.io/badge/platform-Termux%20%28Android%29-green)](https://termux.dev)
[![Shell](https://img.shields.io/badge/shell-Bash-blue)](https://www.gnu.org/software/bash/)
[![License](https://img.shields.io/badge/license-Apache%202.0-orange)](LICENSE)

</div>

---

## Overview

TermuxCodeSpace is a single-file Bash script that lets you create **multiple isolated Ubuntu environments** on Android through Termux.

Each codespace runs its own [code-server](https://github.com/coder/code-server) instance, giving you VS Code in a browser with separate ports, configurations, and filesystem clones. Each codespace can also run its own lightweight network proxy, so you can inspect the domains it contacts and optionally restrict them, or turn the proxy off and use direct networking.

Codespaces can additionally be shared over **SSH**. Each SSH listener has its own available unprivileged port and password, and binds to `0.0.0.0` so it can accept IPv4 connections through the phone's reachable interfaces. SSH can run on its own in **SSH-only mode**, or alongside the web editor after the codespace is started normally.

Think of it as **local Codespaces on your phone**.

```text
┌─────────────────────────────────────────────────────────────┐
│                       Termux (Android)                      │
│                                                             │
│   ┌──────────────┐  ┌──────────────┐  ┌──────────────┐       │
│   │ Ubuntu #1    │  │ Ubuntu #2    │  │ Ubuntu #3    │       │
│   │ web 2000     │  │ web 2001     │  │ web 2002     │       │
│   │ proxy 8000   │  │ proxy 8001   │  │ proxy 8002   │       │
│   │ SSH 22000    │  │ SSH 22001    │  │ SSH 22002    │       │
│   └──────────────┘  └──────────────┘  └──────────────┘       │
│         proot             proot             proot            │
└─────────────────────────────────────────────────────────────┘
```

The port numbers above are illustrative. The script checks existing listeners and reservations and selects available ports; it does not assume that every codespace will receive those exact numbers.

## Why use this?

When you develop directly on your main machine, project dependencies, libraries, and extra packages can slowly mess up your system. Different projects often need different versions of the same tools, and that can turn into conflicts quickly.

TermuxCodeSpace gives each project its own Ubuntu filesystem. It is useful because:

- Your main Termux environment stays cleaner.
- Every project gets separate packages and libraries.
- You can test different setups without changing other codespaces.
- It runs directly on a phone with Termux.
- It is portable and does not require Android root.
- You can inspect and optionally restrict proxied network traffic.
- You can reach a codespace through its browser editor, the local CLI, or an SSH client on another device.

## Features

- One-command setup and base Ubuntu image preparation.
- Multiple isolated Ubuntu filesystem clones through PRoot.
- Automatic port selection for code-server, proxy, and SSH.
- Unique code-server password per codespace and separate SSH password when SSH sharing is enabled.
- Per-codespace SSH listeners on unique unprivileged ports in the `22000–22999` allocation range.
- SSH listeners bind to `0.0.0.0` (all IPv4 interfaces); the CLI and dashboard show a detected LAN address to use as the connection target.
- SSH-only mode, which stops the web editor while keeping SSH access available.
- Normal codespace start can run the web editor and enabled SSH service together.
- Arrow-key CLI menu, with create, start, stop, delete, import, export, and terminate controls.
- Background execution with `nohup` for codespace services.
- Recovery file manager for quota-exceeded codespaces (delete-only).
- Parallel filesystem scanning with file/directory sizes and permissions.
- Recursive directory size calculation with a PHP fallback when the Python scanner is unavailable.
- Per-codespace HTTP and HTTPS proxy activity logs.
- Per-codespace domain block/allow lists and restricted (default-deny) network mode.
- Per-codespace proxy on/off switch for direct, unlogged traffic.
- Optional Wi-Fi LAN Admin Web Panel with a responsive dashboard.
- Codespace management, credential rotation, SSH management, network logs, and quota controls from another device.
- Interactive browser terminal backed by a PTY inside the selected PRoot codespace.
- Export archive library, browser downloads, import uploads, live transfer progress, and cancellation controls.
- Random admin credential, authenticated sessions, CSRF checks, login throttling, and selectable HTTP or HTTPS transport.
- `apt` traffic is configured to use the local proxy when enabled, and Ubuntu mirror URLs are rewritten to `https://`.

## Requirements

- Termux from [F-Droid](https://f-droid.org/packages/com.termux/) or GitHub Releases.
- Android 7.0 or newer.
- Around 2 GB free storage per codespace (actual requirements depend on installed packages and projects).
- `python3` on the Termux host for network logging/filtering and the Admin Web Panel.
- A reachable Wi-Fi or phone-hotspot IPv4 address when enabling SSH sharing.
- An SSH client on the device that will connect. Linux and macOS commonly include one; Windows can use its OpenSSH client, and Android can use Termux with the `openssh` package.

> **Important:** Do not use the Play Store version of Termux. It is outdated and may not work correctly.

OpenSSH server is installed inside an individual Ubuntu codespace when SSH sharing is enabled; it is not required to be installed manually in the Termux host.

## Installation

```bash
apt update && apt upgrade -y
apt install proot proot-distro pigz git python -y

git clone https://github.com/giriaryan694-a11y/TermuxCodeSpace.git
cd TermuxCodeSpace

chmod +x codespace.sh
```

## Usage

Start the tool with:

```bash
./codespace.sh
```

On first run, the script will:

1. Install a base Ubuntu image with `proot-distro`.
2. Rewrite its `apt` sources to use `https://` mirrors instead of `http://`.
3. Install the required packages.
4. Install `code-server`.
5. Prepare the base environment for cloning.

New codespaces are cloned from the prepared base root filesystem.

## Main Menu

```text
> Manage Codespaces
> Admin Web Panel: OFF
> Terminate All
> Cleanup Everything
> Exit
```

Select **Admin Web Panel: OFF** to enable the LAN dashboard. Its state is retained across normal script exits; selecting it again turns the server off.

## Creating and Managing Codespaces

Example codespace list:

```text
> myproject     [running]
  backend-api   [stopped]
  + Create New Codespace
  Import Codespace
```

### Controls

| Key | Action |
| --- | --- |
| `UP` / `DOWN` | Navigate |
| `Enter` | Select or start a codespace |
| `c` | Connect to the codespace shell locally |
| `h` | Manage SSH sharing for the selected codespace |
| `n` | View live network activity log |
| `b` | Manage domain block/allow lists |
| `r` | Revoke and regenerate the selected codespace's code-server password |
| `R` | Toggle restricted network mode (press again for open mode) |
| `p` | Turn the network proxy on/off for that codespace |
| `s` | Open storage quota settings |
| `d` | Delete a codespace |
| `t` | Stop a codespace |
| `q` | Go back |
| `i` | Import a codespace |
| `e` | Export a codespace |

When creating a codespace, you will be asked for:

- **Name:** letters, numbers, hyphens, or underscores.
- **Port:** leave blank for automatic assignment, or enter a preferred web port if available.

The script generates a unique code-server password, writes the code-server configuration, and starts the server automatically. It also starts that codespace's network proxy unless the proxy has been turned off with `p`.

## SSH Sharing

SSH sharing provides terminal access to an individual Ubuntu PRoot codespace from another device. It does not provide a shell on the Android host. The SSH daemon runs inside the selected codespace root filesystem, and its launcher does not bind the Termux `$PREFIX` tree into that remote session.

### Enable SSH from the CLI

1. Connect the client device to a trusted private Wi-Fi network or the phone hotspot.
2. Start `./codespace.sh` on the phone.
3. Open **Manage Codespaces**, highlight the target codespace, and press lowercase `h`.
4. Confirm **Enable SSH-only access**.
5. The script installs/configures OpenSSH server inside that codespace, starts the SSH listener, and prints the connection command and SSH password.

Enabling SSH for the first time selects **SSH-only mode**: the SSH listener is started and checked before the web editor is stopped. If SSH setup fails, the script does not deliberately stop the existing web editor first.

Example CLI output:

```text
SSH-only mode is active; the web editor is stopped.
Command: ssh -p 22000 root@192.168.1.42
Password: <generated-ssh-password>
```

The address and port above are examples. Use the actual values printed by your device.

### Connect from another device

Run the generated SSH command on the client device:

```bash
ssh -p <ssh-port> root@<phone-lan-ip>
```

Enter the separately generated SSH password when prompted. The remote login opens a root shell **inside the selected PRoot Ubuntu codespace**. It is not Android root access.

`0.0.0.0` is the server's bind address, not a destination address to put in the SSH client command. Use the phone's reachable LAN IPv4 address printed by Termux or shown in the dashboard.

### Port allocation and binding

- SSH ports are selected from the unprivileged range `22000–22999`.
- Each codespace has its own saved SSH port reservation.
- The allocator checks active listeners and saved code-server, proxy, and SSH reservations. A lock protects concurrent SSH port allocation.
- A saved SSH port is reused when it is still available; otherwise another free port is selected.
- The OpenSSH daemon listens on `0.0.0.0` with IPv4 enabled, so it can accept connections arriving through any IPv4 interface that can reach the phone.
- The phone's detected Wi-Fi/hotspot IPv4 address is shown as the client connection target. That address can change when the network changes.

The listener's `0.0.0.0` binding does **not** mean the SSH port is encrypted by the admin panel's HTTPS proxy. SSH uses its own encrypted SSH protocol.

### SSH-only mode and web + SSH mode

SSH-only mode stops the code-server web editor but leaves SSH available. This is useful when you only need a terminal connection.

If SSH sharing remains enabled, starting the codespace normally starts the web editor and SSH together. In the dashboard, the start action for an SSH-only codespace is labelled **Start web + SSH**. In the CLI, use the normal codespace start action to return to the browser-editor workflow while retaining SSH sharing.

To switch a running codespace from web + SSH to SSH-only, open its SSH details in the dashboard and select **Switch to SSH-only**. The web editor is stopped after SSH is confirmed ready.

### Manage SSH from the Admin Web Panel

In the **Codespaces** table, use the SSH action for the selected codespace:

- **Share SSH:** enable SSH and start in SSH-only mode.
- **Start SSH:** restart an enabled but stopped SSH listener.
- **SSH details:** view the connection command, detected LAN address, port, and SSH password.
- **Switch to SSH-only:** stop the web editor while keeping SSH active.
- **Disable SSH:** stop the listener, revoke the SSH password, remove the SSH configuration, and release its port reservation.

SSH details are fetched only after admin authentication and a CSRF check. The SSH password is separate from the code-server password and is not included in the general dashboard state response.

### SSH credentials and revocation

- Each codespace has a separately generated SSH password.
- The SSH password is stored privately on the phone in `~/.termux-codespace/meta/<name>.sshpass` with restrictive file permissions.
- The Ubuntu `root` account password inside that codespace is set to the SSH password for SSH authentication.
- Disabling SSH stops the listener, locks the codespace's root password, removes SSH metadata/configuration, and releases the SSH port reservation.
- Re-enabling SSH generates a new password after the previous credentials have been revoked.

The SSH server configuration permits password authentication for the codespace's `root` account and disables TCP forwarding, agent forwarding, X11 forwarding, stream-local forwarding, and tunnel access. Host-key checking remains part of the SSH protocol; clients may ask you to trust the server's host key the first time you connect.

### SSH security warning

SSH grants root-equivalent control **inside the PRoot filesystem**. PRoot is userspace isolation, not a hardened container or Android security boundary. The server binds to `0.0.0.0`, which means every reachable IPv4 interface can receive connection attempts. Use a trusted private network, keep the SSH password private, and do not configure router port forwarding or expose the listener to the public Internet. Disable SSH when it is not needed.

## Admin Web Panel (Wi-Fi LAN)

The Admin Web Panel lets you manage TermuxCodeSpace from a laptop, tablet, or another phone connected through the phone hotspot, Wi-Fi, USB tethering, or another reachable private LAN interface. You do not need to open Termux for routine codespace management.

### Enable and configure it

1. Connect the client device to the phone hotspot or the same trusted private Wi-Fi/LAN.
2. Run `./codespace.sh` on the phone and select **Admin Web Panel: OFF**.
3. Choose the transport:
   - **HTTP:** direct access to the panel. No TLS setup is required.
   - **HTTPS:** the panel backend stays on `127.0.0.1`; use the [`http2https`](https://github.com/giriaryan694-a11y/http2https) reverse-proxy tool for browser-facing TLS.
4. Choose **All detected interfaces** or one discovered interface, such as `ap0` (phone hotspot) or `wlan0` (Wi-Fi). Addresses are detected with `ifconfig -a`, with `ip` as a fallback.
5. Enter the randomly generated admin credential printed by Termux whenever the panel is enabled from the CLI. If the panel was automatically restarted quietly at launch, press lowercase `v` in the main menu to reveal the saved credential again.

The admin credential is retained across panel off/on cycles and stored in `~/.termux-codespace/meta/.admin.pass` with restrictive permissions. Press lowercase `r` in the main menu to revoke it and generate a replacement.

The selected panel settings are saved in `~/.termux-codespace/meta/` and reused when the panel is automatically restarted. Disable the panel from the main menu when you are done.

### HTTP mode

HTTP mode binds either to the selected interface's IPv4 address or to `0.0.0.0` when **All detected interfaces** is selected. Termux prints the matching URL(s), for example:

```text
http://192.168.43.1:8787
```

**Security:** HTTP is plaintext. The admin password, session cookie, terminal keystrokes/output, and dashboard data are not encrypted in transit. Use HTTP only on a trusted private LAN where you trust every connected device. Do not use it on public/guest Wi-Fi, and do not expose the port with router port forwarding. A random password and CSRF protection do not encrypt network traffic.

### HTTPS mode with http2https

TermuxCodeSpace does not generate a self-signed certificate for the Admin Panel. Instead, it runs the panel backend on `127.0.0.1:<internal-port>` and prints the values needed by [`http2https`](https://github.com/giriaryan694-a11y/http2https).

Set up the tool on the phone:

```bash
git clone https://github.com/giriaryan694-a11y/http2https.git
cd http2https
pkg install python python-cryptography
pip install pyfiglet termcolor colorama requests
python main.py
```

When `http2https` asks for configuration, enter:

- **Certificate title:** `TermuxCodeSpace Admin`
- **Domains/IPs to secure:** the interface IP address(es) printed by Termux for your selected interface
- **Internal HTTP port:** the Admin Panel's printed `127.0.0.1` backend port
- **HTTPS port:** the HTTPS proxy port selected in TermuxCodeSpace

Then open `https://<selected-LAN-IP>:<HTTPS-port>` from the laptop or other client device. Install/trust the generated certificate on that client device using the instructions in the `http2https` repository; otherwise the browser will warn that the certificate is not trusted.

The current `http2https` implementation binds its HTTPS listener to `0.0.0.0`. In HTTPS mode, choosing an interface in TermuxCodeSpace selects the intended address(es) and certificate SANs, but does **not** restrict the `http2https` listener to that interface. The Admin Panel's own HTTP backend remains loopback-only. Keep the proxy on a trusted network and do not configure router port forwarding.

### Dashboard features

- Create a codespace, set an optional storage quota, and start it.
- A **View** link appears only while a codespace is running. It opens `http://<same-host-as-admin-panel>:<codespace-port>/` in a new tab, using the exact IP/hostname used to reach the dashboard. If the dashboard is opened through `localhost` or a loopback address on the phone itself, it falls back to the first active IPv4 address from the selected interface list.
- The code-server listener uses plain HTTP (`bind-addr 0.0.0.0:<port>`). **View opens HTTP even when the Admin Panel itself uses HTTPS through `http2https`**; that HTTPS proxy is configured for the panel backend only. Use this direct code-server URL on a trusted private LAN, and do not expose its port through router port forwarding.
- Export any codespace from its action row; the archive is compressed in the background and automatically downloaded by the browser when ready.
- Track export compression, browser downloads, import uploads, and archive extraction in the **Exports & imports** tab.
- Use **Stop** on an active export or **Cancel** on an active import; cancellation is handled by the server and cleans up partial output.
- Use **Delete all exports** to remove saved archives and their metadata from the phone; currently running exports are skipped.
- Re-download previous exports from the saved-export list; archives remain in the phone's private `~/.termux-codespace/admin-exports/` directory until manually removed.
- Import `.tar.gz` / `.tgz` archives by choosing a file or dragging and dropping it into the import area, then choose a new codespace name.
- Start and stop codespaces; a **View** action appears only while a codespace is running.
- Permanently delete selected codespaces.
- View the selected codespace's HTTP and HTTPS proxy log.
- Edit block/allow domain rules, switch open/restricted network mode, and toggle its proxy.
- View and change soft or hard storage quotas from the dashboard (hard quotas depend on device support).
- Reveal the currently stored code-server password from its **Password** action. Passwords are fetched only after admin authentication and a CSRF check; they are not included in the dashboard state response. Revealing a password does not rotate it.
- Manage SSH sharing from each codespace row. View the SSH command and separate password, start an enabled listener, switch to SSH-only mode, or disable/revoke SSH access.
- Open an xterm.js browser terminal backed by a real PTY inside a selected PRoot codespace.
- Revoke and regenerate a codespace password; the same new password is used by code-server and the recovery manager.
- Revoke and regenerate the admin panel credential from **Settings**.

### Codespace import and export

The dashboard's **Export** action uses the same archive layout as the existing Termux CLI export: a compressed `.tar.gz` containing the codespace root filesystem and a top-level `codespace.meta` file with its original name, code-server port, and code-server password. If the codespace is running, the panel stops it to create a consistent filesystem snapshot, then attempts to start it again after the export completes. Any browser PTY sessions attached to that codespace are closed before export.

Web Panel exports run as background jobs. The **Exports & imports** tab shows the current compression stage and the amount of compressed data written, then tracks bytes sent during the browser download. Compression uses an animated progress bar with a written-byte counter because gzip does not expose a reliable final compressed-size percentage while the archive is being created. Once compression finishes, the browser automatically downloads the archive to the device running the browser (normally its Downloads folder). A private copy is also retained on the phone in `~/.termux-codespace/admin-exports/`, so it can be downloaded again from **Saved exports** without recompressing the codespace. These archives consume phone storage until removed. The **Delete all exports** action removes saved archives and their metadata in one operation; active exports are left untouched.

Import from the **Exports & imports** tab. Choose a `.tar.gz` / `.tgz` file or drag it into the drop area, then choose the destination name. The tab tracks upload progress and extraction progress. The panel refuses to overwrite an existing codespace, validates archive paths and filesystem entry types before extraction, checks available storage, and preserves the password stored in the archive. Imported codespaces are created stopped; start them from the dashboard when ready. The compressed upload limit is 4 GiB, subject to available storage. While an import is active, use **Cancel** in the Active transfers section to stop its upload, extraction, or finalization. Temporary staging files and any partially created destination codespace are removed.

For an active export, use **Stop** in Active transfers. The partial archive is removed, and if the codespace was running before export, the panel attempts to start it again after stopping the export process. Cancellation of an already-started browser download is controlled by the browser download UI.

**Archive contents are sensitive.** The export contains the code-server password in `codespace.meta` and in the code-server configuration inside the root filesystem. Store it privately and do not send it to people or upload it to a public repository. The current CLI archive format does not include separate Termux metadata such as network logs, domain allow/block lists, proxy state, SSH enablement/credentials, or quota settings; those remain local to the source device and are initialized to defaults on import. SSH private credentials are not included as separate export metadata.

### Browser terminal: xterm.js + PTY

The Admin Panel terminal uses [xterm.js](https://xtermjs.org/) as the browser-side terminal emulator and launches an interactive Bash process through a real pseudo-terminal (PTY) inside the selected PRoot codespace. This is fundamentally different from a command textbox: keystrokes are forwarded to the PTY, and the PTY output (including ANSI control sequences) is rendered by xterm.js.

- Backspace is sent as the terminal's configured erase character and is handled by the shell/PTY line discipline.
- Enter, Tab, Escape, arrows, Home/End, Page Up/Down, and Ctrl combinations are forwarded as terminal input. A mobile extra-key bar provides keys that are awkward to type on a phone keyboard.
- ANSI colors, cursor movement, interactive prompts, terminal resizing, selection, and browser copy/paste are supported by the terminal emulator. Full-screen applications should be substantially more usable than in the previous textarea-based interface, although Android/PRoot compatibility varies by application.
- In direct **HTTP** mode, the browser uses an authenticated WebSocket for a low-latency, bidirectional PTY stream.
- In **HTTPS** mode, the current `http2https` proxy does not tunnel WebSocket upgrade connections. The browser therefore uses authenticated HTTP input/output polling (140 ms interval) while retaining xterm.js rendering and PTY resize. This is functional but less responsive than WebSocket, especially for full-screen interactive programs.
- The xterm.js and fit-addon libraries are loaded from jsDelivr, with an unpkg fallback. The browser needs internet access to load these libraries. No external terminal service receives shell input; the CDN provides the client-side JavaScript libraries only.
- Disconnecting the terminal, signing out, expiring the admin session, or stopping the panel closes the PTY session. This build does not yet provide Cloud-Shell-style `tmux` persistence across browser reconnects.

Google Cloud Shell documents browser terminal features such as keyboard shortcuts, copy/paste, multiple terminal sessions, and terminal preferences. TermuxCodeSpace adopts the browser-terminal/PTY model, but it is not a drop-in recreation of Cloud Shell's session-management infrastructure.

### Credential revocation shortcuts

- In the **main menu**, press lowercase `v` to display the saved admin panel credential in the Termux CLI.
- In the **main menu**, press lowercase `r` to revoke the admin panel credential. The new credential is printed immediately; existing browser and terminal sessions are invalidated.
- In **Manage Codespaces**, select a codespace and press lowercase `r` to rotate that codespace's code-server credential. If it was running, it is restarted so the old password stops working.
- In **Manage Codespaces**, press lowercase `h` to manage SSH sharing and its separate credential.
- Uppercase `R` remains the network restricted-mode shortcut. Case matters here.

Turning the panel off stops its backend but retains its credential and selected transport/interface settings. In HTTPS mode, stop the separate `http2https` process with Ctrl+C in the terminal where it is running as well; TermuxCodeSpace does not own that external proxy process. Cleanup Everything stops the panel and removes its stored settings. Exiting the menu does not turn the panel off.

> **Security note:** The Admin Panel can delete codespaces and provides a shell inside a selected PRoot environment. PRoot is userspace isolation, not a hardened container or Android security boundary. Use the panel only on a trusted private network, disable it when finished, and do not expose it through router port forwarding or use it on untrusted/public networks.

## Recovery File Manager

If a codespace is stopped because it exceeds its storage quota, TermuxCodeSpace can launch a **delete-only recovery file manager** so you can free storage without starting the full codespace.

The recovery manager provides:

- Browse the codespace filesystem.
- File sizes and recursive directory sizes.
- Full symbolic permissions such as `drwxr-xr-x`.
- Octal permissions such as `0755`.
- Modification timestamps.
- Delete files or directories.
- Parallel filesystem scanning for faster browsing.
- A PHP filesystem fallback if the Python scanner cannot be executed.
- No file creation, uploads, edits, or renames.

The recovery manager is intentionally restricted to deletion so it can be used to recover space safely after a quota stop.

Example:

```text
Recovery File Manager for 'myproject' is up.
  This codespace exceeded its storage quota and was stopped.
  Browse to it to delete files and free up space:
  Local:    http://127.0.0.1:2000
  Password: same as the code-server password for this codespace
  Delete-only - no create, write, or upload.
```

## Direct Shell Access

For quick work on your phone, select a running codespace and press `c`. You will enter the isolated Ubuntu environment directly from the Termux terminal.

```text
Connecting to "myproject"...

root@myproject:~#
```

When finished, run `exit` or press **Ctrl+D** to return to the TermuxCodeSpace manager.

This provides a lightweight workflow for package management, Git operations, compiling code, and other terminal-based tasks without requiring a browser or large display. CLI sessions go through the same network proxy as code-server when the proxy is enabled, so commands such as `curl`, `git clone`, `apt install`, and `pip install` appear in the network log when they use the configured proxy.

## Accessing code-server

Once a codespace is running, the terminal will show something like this:

```text
Codespace 'myproject' is up.
  Local:    http://127.0.0.1:2000
  Network:  http://192.168.1.42:2000
  Password: <generated-code-server-password>
```

Use it like this:

- On the same device: open `http://127.0.0.1:<port>`.
- On another device in the same network: open `http://<device-ip>:<port>`.
- Enter the generated code-server password shown in the terminal.

Passwords are also stored in:

```bash
~/.termux-codespace/meta/<name>.pass
```

## Network Logging & Filtering

Every codespace can have its own forward proxy that starts and stops alongside it. The launcher points the container's `http_proxy` / `https_proxy` at it, so code-server, `c` shell sessions, and `apt` route through it automatically when the proxy is enabled.

```text
┌──────────────┐   http_proxy   ┌──────────────────┐        ┌────────────┐
│ codespace    │   https_proxy  │ per-codespace    │───────▶│ internet   │
│ (proot)      │───────────────▶│ proxy (Termux,   │        │            │
│              │◀──────────────│ no root)         │◀───────│            │
└──────────────┘                └──────────────────┘        └────────────┘
                                        │
                                        ▼
                              ~/.termux-codespace/meta/
                                <name>.netlog
```

**What it can do:**

- Log requests with timestamp, allow/deny verdict, method, host, and port for plain HTTP and HTTPS `CONNECT` traffic.
- Block or unblock individual domains with the `b` menu.
- Switch a codespace into restricted mode with `R` (default-deny); only explicitly allowed domains can be reached. Press `R` again to return to open mode.
- Turn the proxy off with `p` for direct, unlogged, unfiltered networking.
- Route `apt update` / `apt install` through the same proxy as everything else, via an `Acquire::http::Proxy` / `Acquire::https::Proxy` configuration written into the codespace.
- Rewrite Ubuntu `apt` sources to use `https://` mirrors.

**What it cannot do (by design):**

- It is a domain-level filter, not deep packet inspection. HTTPS is tunnelled via `CONNECT` and not decrypted, so only the hostname is visible, not the path, headers, or body.
- It only sees traffic that respects the `http_proxy` / `https_proxy` environment variables (or, for `apt`, its own `Acquire::*::Proxy` settings). A process using raw sockets, a custom DNS resolver, or hardcoded IPs can bypass it.
- It runs as a normal, unprivileged process on the Termux host. It does not use `iptables`, root, or network namespace tricks. It is a cooperative proxy, not a transparent firewall.

### Viewing the log

Select a codespace and press `n`:

```text
Network log: myproject
  Proxy:  running on 127.0.0.1:8000
  Mode:   open

[2026-08-12 10:14:02] ALLOW CONNECT   github.com:443
[2026-08-12 10:14:03] ALLOW GET       raw.githubusercontent.com:443
[2026-08-12 10:14:04] ALLOW CONNECT   archive.ubuntu.com:443
[2026-08-12 10:14:11] DENY  CONNECT   ads.example.com:443
```

If the proxy is off for that codespace (`p`), this screen shows `Proxy: disabled` and the log will not receive new entries.

Press `Ctrl+C` to return to the menu.

### Managing block/allow lists

Select a codespace and press `b`:

```text
Domain policy: myproject
  Mode: open (default-allow)

Blocklist (always denied, both modes):
  1  ads.example.com

Allowlist (only consulted in restricted mode):
  (empty)

a) block a domain      x) unblock (remove from blocklist)
w) allow a domain      y) remove from allowlist
q) back
```

- Domains can be exact (`example.com`) or match all subdomains with a leading dot (`.example.com`).
- The blocklist is always enforced, in both modes.
- The allowlist only matters once restricted mode is on.
- Changes apply immediately; no restart is needed.
- This policy only has anything to enforce while the proxy itself is on (`p`). With the proxy off, traffic goes direct and bypasses block/allow lists.

### Restricted mode

Press `R` on a codespace to switch it into restricted (default-deny) mode. Only domains on its allowlist will be reachable; everything else receives a `403` from the proxy. Press `R` again to return to open mode (blocklist-only).

### Turning the proxy on/off

Press `p` on a codespace to turn its network proxy off or back on:

```text
Network proxy for 'myproject' turned OFF.
Traffic will go direct (unlogged, unfiltered) until you turn it back on.
```

A few things worth knowing:

- This is separate from restricted mode (`R`). Restricted mode needs the proxy running to enforce its policy. Turning the proxy off with `p` bypasses logging and filtering, regardless of `R`.
- If the codespace is currently running, toggling `p` will not rewire an already-open shell or code-server session. Restart the codespace (`t`, then start it again) for the change to fully apply.
- The state is remembered per codespace in `~/.termux-codespace/meta/<name>.proxyenabled`.

### `apt` and HTTPS

Two things happen automatically so `apt` behaves consistently with everything else in a codespace:

1. **Sources are rewritten to `https://`.** Standard Ubuntu mirrors, including `archive.ubuntu.com`, `security.ubuntu.com`, `ports.ubuntu.com`, and country-code mirrors, are switched from `http://` to `https://` in both classic `sources.list` and newer deb822 `*.sources` files. This happens on the base image and on every codespace clone.
2. **`apt` is pointed at the local proxy.** While the codespace proxy is on (`p`), an `Acquire::http::Proxy` / `Acquire::https::Proxy` config is written into `/etc/apt/apt.conf.d/95codespace-proxy`. Turning the proxy off removes this file and `apt` falls back to a direct HTTPS connection.

## How It Works

```text
First run:
  proot-distro install ubuntu
        │
        ▼
  Base Ubuntu rootfs, apt sources switched to https://
        │
        │ cp -a
        ▼
  ~/.termux-codespace/codespaces/
    ├── project-a/
    ├── project-b/
    └── project-c/
        │
        ├── code-server on a unique web port
        ├── optional proxy on a unique proxy port
        └── optional sshd on a unique SSH port (0.0.0.0)
```

Each codespace is an independent Ubuntu filesystem. Changes made in one environment do not affect the others. Each codespace's network proxy, log, domain policy, SSH enablement, and quota settings are managed independently.

## File Structure

```text
~/.termux-codespace/
├── proxy_server.py
├── admin_panel.py
├── admin-panel.crt
├── admin-panel.key
├── codespaces/
│   ├── myproject/
│   │   ├── bin/
│   │   ├── usr/
│   │   ├── etc/
│   │   │   ├── apt/
│   │   │   │   ├── sources.list
│   │   │   │   └── apt.conf.d/95codespace-proxy
│   │   │   └── ssh/sshd_config.codespace
│   │   ├── root/.config/code-server/config.yaml
│   │   ├── .l2s/
│   │   └── tmp/
│   └── backend-api/
└── meta/
    ├── .admin.pass
    ├── admin.enabled
    ├── admin.ip
    ├── admin.port
    ├── admin.pid
    ├── admin.log
    ├── myproject.port
    ├── myproject.pass
    ├── myproject.pid
    ├── myproject.log
    ├── myproject.launcher.sh
    ├── myproject.proxyport
    ├── myproject.proxyenabled
    ├── myproject.proxy.pid
    ├── myproject.proxy.log
    ├── myproject.netlog
    ├── myproject.netmode
    ├── myproject.blocklist
    ├── myproject.allowlist
    ├── myproject.sshenabled
    ├── myproject.sshonly
    ├── myproject.sshport
    ├── myproject.sshpass
    ├── myproject.sshbindip
    ├── myproject.ssh.pid
    └── myproject.ssh.log
```

The tree is representative. Some files are created only when the corresponding feature is enabled. SSH state and credentials are kept in Termux metadata and are not part of the normal codespace archive metadata.

## Troubleshooting

### `proot error: can't chmod .../tmp/proot-...`

```bash
mkdir -p "$PREFIX/tmp"
unset LD_PRELOAD
```

### `the program is a foreign binary but qemu was not specified`

This usually means `LD_PRELOAD` is interfering with `proot`.

```bash
unset LD_PRELOAD
proot-distro login ubuntu
```

### `env: unknown error: execvp failed`

Do not use `env -i` when launching `proot`. Use the full binary path instead.

```bash
export HOME=/root
exec "$PREFIX/bin/proot" ...
```

### `code-server` will not start

Check the log:

```bash
cat ~/.termux-codespace/meta/<name>.log
```

You can also run the launcher manually:

```bash
bash ~/.termux-codespace/meta/<name>.launcher.sh
```

### SSH will not start

Check the per-codespace SSH log:

```bash
cat ~/.termux-codespace/meta/<name>.ssh.log
```

Confirm that the phone is connected to Wi-Fi or that its hotspot is enabled, and that Termux can detect a usable LAN IPv4 address. The daemon binds to `0.0.0.0`, but the CLI needs a detected LAN address to print a practical client connection command.

Check whether the selected SSH port is listening and whether another service is using it:

```bash
ss -tln | grep ':<ssh-port>'
```

The SSH allocator normally selects a free port in `22000–22999` and checks saved codespace reservations. Do not manually assign the same port to multiple services.

If a client reports a changed host key after you deliberately recreated the SSH host keys, remove the old host entry on that client with:

```bash
ssh-keygen -R '[<phone-lan-ip>]:<ssh-port>'
```

Only remove a saved host key after verifying that the server was intentionally re-created or its host key legitimately changed. Do not blindly accept an unexpected host-key change.

### Network log is empty / requests are not showing up

- Check whether the proxy is turned on for that codespace. On the codespace info screen, `Proxy:` should say `running`, not `disabled`. If it says `disabled`, press `p` to turn it back on.
- Check that `python3` is installed on the **Termux host** (not inside the codespace): `command -v python3`. Without it the proxy is skipped and the codespace runs with unfiltered, unlogged networking.
- Check that the proxy actually started: `cat ~/.termux-codespace/meta/<name>.proxy.log`.
- Some tools ignore `http_proxy` / `https_proxy`; those requests will not appear.

### A codespace cannot reach anything after enabling restricted mode

That is expected: restricted mode is default-deny. Press `b` on that codespace and add the domains it needs (for example `.githubusercontent.com`, `pypi.org`, `.npmjs.org`, `archive.ubuntu.com`, and `security.ubuntu.com`) to its allowlist, or press `R` again to return to open mode.

### `apt update` fails or times out after turning the proxy on/off

If you toggled `p` while the codespace was already running, its current shell or code-server session is still using the old environment. Stop the codespace (`t`) and start it again. The launcher regenerates the `http_proxy` / `https_proxy` exports and `apt` proxy config from the current state each time it starts.

### Reset everything

```bash
rm -rf ~/.termux-codespace
proot-distro remove ubuntu
./codespace.sh
```

This permanently removes all local codespaces, their data, credentials, logs, and settings. Back up anything important first.

## Auto-installed Dependencies

The script checks for and uses:

- `proot`
- `proot-distro`
- `bash`
- `coreutils`
- `findutils`
- `python3` (host-side, for the network log/filter proxy and Admin Web Panel)
- Ubuntu packages installed into the base image and/or individual codespaces as required, including `openssh-server` when SSH sharing is enabled

## License

This project is licensed under the **Apache License 2.0**. See the `LICENSE` file for details.

## Author

**Made By Aryan Giri** — [giriaryan694-a11y](https://github.com/giriaryan694-a11y)

---

<div align="center">

**Built for Termux. Powered by proot. No root required.**

</div>
