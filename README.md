# DevOps Demo Stack — Docker Compose + Ansible + Microservices

A self-contained demo that provisions **three RHEL-like servers** (Rocky Linux 10, using `dnf`) plus an **Ansible control host**, all via Docker Compose. Ansible then:

1. Updates every node with `dnf`.
2. Drops a couple of test files to prove file delivery.
3. Installs a **Java API** (OpenJDK 21) on `node1`.
4. Installs a **Python (Flask) API** on `node2`.
5. Serves a **Tailwind-styled HTML dashboard** on `node3` that calls both APIs and shows the results.

> This guide covers **macOS only** (Apple Silicon and Intel).

```
                 ┌──────────────┐
                 │   control    │  Ansible runs here (or run it from your Mac)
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
│   ├── Dockerfile.control        # Ansible control host (latest ansible-core)
│   └── Dockerfile.node           # Rocky Linux 10 managed node (sshd)
├── ssh_keys/
│   ├── ansible_key               # private key
│   └── ansible_key.pub           # baked into each node's authorized_keys
└── ansible/
    ├── ansible.cfg
    ├── inventory/
    │   ├── from_control.yml      # used when running INSIDE the control container
    │   ├── from_host.yml         # used when running from your Mac
    │   └── group_vars/all.yml    # app config shared by every host
    ├── files/                    # test files + app source + nginx.conf
    ├── templates/                # systemd units + Jinja2 HTML
    └── playbooks/
        ├── site.yml              # master playbook (runs all)
        ├── common.yml            # dnf update + test files
        ├── java-api.yml
        ├── python-api.yml
        └── web.yml
```

---

## Prerequisites (macOS)

You need **Docker Desktop**. If you want to run Ansible *directly from your Mac* (the second workflow below), you also need **Ansible** on the host.

1. **Install Docker Desktop for Mac.**
   Download the build matching your chip from <https://www.docker.com/products/docker-desktop/> (Apple Silicon vs Intel), open the `.dmg`, drag Docker to Applications, then launch it once and wait for the whale icon in the menu bar to settle.

   *Homebrew alternative:*
   ```bash
   brew install --cask docker
   open -a Docker
   ```

2. **(Optional) Install Ansible on the Mac** — only needed for the "run from host" workflow:
   ```bash
   brew install ansible
   ```

3. **Set the private-key permissions.** SSH refuses a world-readable key, so this step is required:
   ```bash
   cd ~/Downloads/devops-stack    # or wherever you unzipped it
   chmod 600 ssh_keys/ansible_key
   ```

> **Apple Silicon note:** the base image (`rockylinux/rockylinux:10`) is multi-arch and runs natively on M-series Macs. If you ever swap in an `amd64`-only image, force emulation by adding `platform: linux/amd64` under each service in `docker-compose.yml`. The provided images do **not** need this.

---

## Step 1 — Bring up the containers

From the `devops-stack/` directory:

```bash
# Build images and start all four containers
docker compose up -d --build

# Confirm they're running
docker compose ps
```

You should see `control`, `node1`, `node2`, `node3` all *Up*. The node SSH ports are published to your Mac as `2221`/`2222`/`2223`, and the app ports as `8080`/`8081`/`8082`.

---

## Step 2 — Run Ansible (two supported workflows)

The project ships **two inventories** so you can run the exact same playbooks either way.

| | From the **control node** | From your **Mac (host)** |
|---|---|---|
| Inventory | `inventory/from_control.yml` (the default) | `inventory/from_host.yml` |
| How nodes are reached | docker DNS names `node1/2/3` on port 22 | `127.0.0.1` on ports `2221/2222/2223` |
| Needs Ansible installed on the Mac? | No | Yes (`brew install ansible`) |

### Option A — Run from the control node

```bash
# Open a shell inside the control container
docker compose exec control bash

# (inside control) from_control.yml is the default inventory, so no -i needed.
ansible all -m ping
ansible-playbook playbooks/site.yml
```

### Option B — Run from your Mac

```bash
# From the devops-stack/ansible directory on your Mac
cd ansible

# Point at the host inventory (localhost + published SSH ports)
ansible -i inventory/from_host.yml all -m ping
ansible-playbook -i inventory/from_host.yml playbooks/site.yml
```

Either way, `ansible ... -m ping` should return a green `SUCCESS`/`pong` for all three nodes, and `site.yml` then runs the `dnf` update, drops the test files, and installs all three apps.

> **Run one service at a time** by swapping `site.yml` for `common.yml`, `java-api.yml`, `python-api.yml`, or `web.yml`. Remember to add `-i inventory/from_host.yml` when running from the Mac.

---

## Step 3 — Open the dashboard

Once the playbook finishes, open your browser on the Mac:

| What             | URL                                       |
|------------------|-------------------------------------------|
| **Dashboard**    | <http://localhost:8080>                   |
| Java API direct  | <http://localhost:8081/api/java/hello>    |
| Python API direct| <http://localhost:8082/api/python/hello>  |

Click **Call Both APIs** — both cards should fill with JSON returned from the respective servers.

---

## How the ports fit together

| Container | App     | Container port | Host port | Why                              |
|-----------|---------|----------------|-----------|----------------------------------|
| node1     | Java    | 8080           | **8081**  | API reachable + browser-testable |
| node2     | Python  | 5000           | **8082**  | API reachable + browser-testable |
| node3     | nginx   | 80             | **8080**  | serves the dashboard             |
| node1-3   | sshd    | 22             | 2221-2223 | direct SSH + host-based Ansible  |

The browser loads the page from `node3` but calls the APIs at `localhost:8081`/`8082`, so the HTML template injects those **host-published** URLs (not the internal docker names). That's why the APIs send permissive CORS headers, and why nginx is configured to listen on `0.0.0.0:80` so the published port actually reaches it.

### SSH directly into a node for debugging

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
| `ansible ... -m ping` fails with permission denied | `chmod 600 ssh_keys/ansible_key`; from the control node also try `docker compose restart control` |
| Host-based ping fails to connect | Make sure the containers are up (`docker compose ps`) and you're using `-i inventory/from_host.yml` |
| Dashboard loads but API cards show "error" | Make sure the playbook finished, and that host ports 8081/8082 aren't blocked |
| Dashboard not reachable at `localhost:8080` | Re-run `web.yml`; nginx is set to listen on `0.0.0.0:80`. Check `docker compose logs node3` |
| Apple Silicon: image fails to start | Only if you changed the base image — add `platform: linux/amd64` under the service |
| Port already in use | Another process owns 8080/8081/8082 — edit the `ports:` in `docker-compose.yml` |
| `dnf` step is slow on first run | It's updating the whole base image; subsequent runs are cached |

---

## What each piece teaches

- **Dockerfile.node** — building a RHEL-family node with `sshd` + key-based auth, the realistic target for Ansible.
- **The two inventories** — the same playbooks run from inside the control node (docker DNS) or from your Mac (published SSH ports).
- **group_vars/all.yml** — shared variables, with internal vs host-published ports kept separate.
- **common.yml** — idempotent `dnf` updates and `copy` for file delivery.
- **java-api.yml / python-api.yml** — installing runtimes, deploying code (Python into a venv), and templating systemd units.
- **web.yml + index.html.j2 + nginx.conf** — rendering config from variables and binding nginx on all interfaces so the dashboard is reachable.
