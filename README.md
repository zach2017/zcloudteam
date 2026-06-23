# DevOps Demo Stack — Docker Compose + Ansible + Microservices

A self-contained demo that provisions **three RHEL-like servers** (Rocky Linux 9, using `dnf`) plus an **Ansible control host**, all via Docker Compose. Ansible then:

1. Updates every node with `dnf`.
2. Drops a couple of test files to prove file delivery.
3. Installs a **Java API** on `node1`.
4. Installs a **Python (Flask) API** on `node2`.
5. Serves a **Tailwind-styled HTML dashboard** on `node3` that calls both APIs and shows the results.

```
                 ┌──────────────┐
                 │   control    │  Ansible runs here
                 └──────┬───────┘
        ssh (key-based) │
        ┌───────────────┼────────────────┐
        ▼               ▼                ▼
   ┌─────────┐    ┌─────────┐      ┌─────────┐
   │  node1  │    │  node2  │      │  node3  │
   │ Java API│    │ Py API  │      │ nginx + │
   │  :8080  │    │  :5000  │      │  HTML   │
   └─────────┘    └─────────┘      └─────────┘
   host :8081     host :8082       host :8080
```

## Project layout

```
devops-stack/
├── docker-compose.yml
├── docker/
│   ├── Dockerfile.control        # Ansible control host
│   └── Dockerfile.node           # Rocky Linux managed node (sshd)
├── ssh_keys/
│   ├── ansible_key               # private key (mounted into control)
│   └── ansible_key.pub           # baked into each node's authorized_keys
└── ansible/
    ├── ansible.cfg
    ├── inventory/hosts.yml
    ├── files/                    # test files + app source
    ├── templates/                # systemd units + Jinja2 HTML
    └── playbooks/
        ├── site.yml              # master playbook (runs all)
        ├── common.yml            # dnf update + test files
        ├── java-api.yml
        ├── python-api.yml
        └── web.yml
```

---

## Prerequisites

You need **Docker** and **Docker Compose v2**. Setup differs by OS — see the matching section below.

> The SSH keypair in `ssh_keys/` is already generated and wired up. If you'd rather generate your own, see [Regenerating the SSH keys](#regenerating-the-ssh-keys).

---

## Setup on Windows

You have two solid options. **WSL 2 is recommended** because the playbooks and host paths behave exactly like Linux.

### Option A — Docker Desktop + WSL 2 (recommended)

1. **Install WSL 2** (PowerShell as Administrator):
   ```powershell
   wsl --install
   ```
   Reboot when prompted. This installs Ubuntu by default.

2. **Install Docker Desktop for Windows**
   Download from <https://www.docker.com/products/docker-desktop/>, run the installer, and in **Settings → General** make sure *"Use the WSL 2 based engine"* is checked. Under **Settings → Resources → WSL Integration**, enable your Ubuntu distro.

3. **Clone/copy the project _inside_ the WSL filesystem**, not on the Windows C: drive. Open the Ubuntu terminal:
   ```bash
   cd ~
   # copy the devops-stack folder here, e.g. via:
   #   cp -r /mnt/c/Users/<you>/Downloads/devops-stack .
   cd devops-stack
   ```
   > Keeping files in `~` (the Linux ext4 filesystem) avoids permission and line-ending problems. Avoid running from `/mnt/c/...`.

4. **Fix the private key permissions** (Windows clones often reset these):
   ```bash
   chmod 600 ssh_keys/ansible_key
   ```

5. Continue at [Running the stack](#running-the-stack).

### Option B — Docker Desktop with Git Bash / PowerShell (no WSL)

1. Install Docker Desktop (same link as above). On the Hyper-V backend it still works.
2. Use **Git Bash** (ships with Git for Windows) rather than `cmd.exe`, so the `chmod` and path syntax in this guide work.
3. **Line endings:** make sure the repo keeps LF endings. If you used Git, run once:
   ```bash
   git config --global core.autocrlf input
   ```
   If files were saved with CRLF, the shell scripts inside the containers can fail. Convert with:
   ```bash
   sed -i 's/\r$//' docker/*.* ansible/files/*.* ansible/templates/*.*
   ```
4. Set key permissions in Git Bash:
   ```bash
   chmod 600 ssh_keys/ansible_key
   ```
5. Continue at [Running the stack](#running-the-stack).

> **Windows firewall:** the first time you `docker compose up`, Windows may prompt to allow Docker through the firewall — accept it so the published ports (8080–8082) are reachable from your browser.

---

## Setup on macOS

Works on both Apple Silicon (M1/M2/M3/M4) and Intel Macs.

1. **Install Docker Desktop for Mac**
   Download the correct chip build from <https://www.docker.com/products/docker-desktop/> (Apple Silicon vs Intel), open the `.dmg`, and drag Docker to Applications. Launch it once and let it finish starting (whale icon in the menu bar).

   *Homebrew alternative:*
   ```bash
   brew install --cask docker
   open -a Docker
   ```

2. **Apple Silicon note (important):** the base image is `rockylinux:9`, an `x86_64`/`arm64` multi-arch image, so it runs natively on M-series. If you ever swap in an image that is `amd64`-only, force emulation by adding this under each service in `docker-compose.yml`:
   ```yaml
       platform: linux/amd64
   ```
   The provided images do **not** need this.

3. **Get the project and set key permissions** (Terminal):
   ```bash
   cd ~/Downloads/devops-stack    # or wherever you put it
   chmod 600 ssh_keys/ansible_key
   ```

4. Continue at [Running the stack](#running-the-stack).

---

## Setup on Linux

1. Install Docker Engine + Compose plugin (Fedora/RHEL example):
   ```bash
   sudo dnf -y install docker docker-compose-plugin
   sudo systemctl enable --now docker
   sudo usermod -aG docker "$USER"   # then log out/in
   ```
   Debian/Ubuntu: follow <https://docs.docker.com/engine/install/> and install `docker-compose-plugin`.

2. Set key permissions:
   ```bash
   cd devops-stack
   chmod 600 ssh_keys/ansible_key
   ```

3. Continue below.

---

## Running the stack

From the `devops-stack/` directory (commands are identical on every OS once Docker is running):

```bash
# 1. Build images and start all four containers
docker compose up -d --build

# 2. Confirm they're running
docker compose ps
```

You should see `control`, `node1`, `node2`, `node3` all *Up*.

### Run the Ansible playbooks

Exec into the control host and run the master playbook:

```bash
# Open a shell in the control container
docker compose exec control bash

# (inside control) verify Ansible can reach every node
ansible all -m ping

# Run everything end-to-end
ansible-playbook playbooks/site.yml
```

`ansible all -m ping` should return a green `SUCCESS`/`pong` for node1, node2, and node3. Then `site.yml` runs the dnf update, drops the test files, and installs all three apps.

> Prefer one service at a time? Run any of:
> ```bash
> ansible-playbook playbooks/common.yml
> ansible-playbook playbooks/java-api.yml
> ansible-playbook playbooks/python-api.yml
> ansible-playbook playbooks/web.yml
> ```

### Open the dashboard

Once `site.yml` finishes, open your browser on the **host machine**:

| What            | URL                                |
|-----------------|------------------------------------|
| **Dashboard**   | <http://localhost:8080>            |
| Java API direct | <http://localhost:8081/api/java/hello>   |
| Python API direct| <http://localhost:8082/api/python/hello> |

Click **Call Both APIs** on the dashboard — both cards should fill with JSON returned from the respective servers.

---

## How the ports fit together

| Container | App     | Container port | Host port | Why                              |
|-----------|---------|----------------|-----------|----------------------------------|
| node1     | Java    | 8080           | **8081**  | API reachable + browser-testable |
| node2     | Python  | 5000           | **8082**  | API reachable + browser-testable |
| node3     | nginx   | 80             | **8080**  | serves the dashboard             |
| node1-3   | sshd    | 22             | 2221-2223 | optional direct SSH for debugging|

The browser loads the page from `node3` but calls the APIs at `localhost:8081`/`8082`, so the HTML template injects those **host-published** URLs (not the internal docker names). That's why the APIs send permissive CORS headers.

### Optional: SSH directly into a node for debugging

```bash
ssh -i ssh_keys/ansible_key -p 2221 ansible@localhost   # node1
ssh -i ssh_keys/ansible_key -p 2222 ansible@localhost   # node2
ssh -i ssh_keys/ansible_key -p 2223 ansible@localhost   # node3
```

---

## Verifying the test files

After `common.yml` (or `site.yml`) runs, check the files Ansible delivered:

```bash
docker compose exec node1 ls -l /opt/ansible-test
docker compose exec node1 cat /opt/ansible-test/test-marker.txt
```

---

## Regenerating the SSH keys

If you want a fresh keypair:

```bash
# Linux / macOS / WSL / Git Bash
ssh-keygen -t ed25519 -f ssh_keys/ansible_key -N "" -C "ansible@control"
chmod 600 ssh_keys/ansible_key
docker compose up -d --build      # rebuild so nodes pick up the new public key
```

The public key is copied into each node's `authorized_keys` at build time, so you must rebuild the node images after changing it.

---

## Tearing it down

```bash
docker compose down            # stop & remove containers
docker compose down --rmi all  # also remove the built images
```

---

## Troubleshooting

| Symptom | Fix |
|--------|-----|
| `ansible all -m ping` fails with permission denied | `chmod 600 ssh_keys/ansible_key`, then `docker compose restart control` |
| Dashboard loads but API cards show "error" | Make sure `site.yml` finished, and that host ports 8081/8082 aren't blocked by a firewall |
| Windows: container shell scripts fail oddly | CRLF line endings — run the `sed -i 's/\r$//' ...` command in the Windows section |
| Apple Silicon: image fails to start | Add `platform: linux/amd64` under the service (only if you changed the base image) |
| Port already in use | Another process owns 8080/8081/8082 — edit the `ports:` in `docker-compose.yml` |
| `dnf` step is slow on first run | It's updating the whole base image; subsequent runs are cached |

---

## What each piece teaches

- **Dockerfile.node** — building a RHEL-family node with `sshd` + key-based auth, the realistic target for Ansible.
- **inventory/hosts.yml** — grouping hosts (`java_servers`, `python_servers`, `web_servers`) and setting connection vars.
- **common.yml** — idempotent `dnf` updates and `copy` for file delivery.
- **java-api.yml / python-api.yml** — installing runtimes, deploying code, and templating systemd units.
- **web.yml + index.html.j2** — rendering config from variables so the frontend always points at the right API URLs.
