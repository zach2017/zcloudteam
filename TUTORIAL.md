# The Complete Tutorial — Docker, Compose & Ansible, Explained Line by Line

This document is a teaching companion to the `devops-stack` project. It assumes you can use a terminal but have never really understood *what Docker is doing* or *why the playbooks are written the way they are*. By the end you'll be able to read every file in the project and explain it to someone else.

It's organized in three parts:

1. **Part 1 — Background:** what containers and Docker actually are, why we use them, pros and cons, and how the pieces relate.
2. **Part 2 — Line by line:** every file in the project, explained.
3. **Part 3 — Making it better:** best practices, hardening, and features to grow into.

---

# PART 1 — Background: What Docker Is and Why We Use It

## 1.1 The problem Docker solves

Before containers, shipping software meant one of two painful options:

- **"Works on my machine."** You build an app on your laptop, it runs. You hand it to a colleague or a server, and it breaks — a different Python version, a missing system library, a different OS. The *environment* was never part of what you shipped.
- **Full virtual machines (VMs).** You could ship an entire guest operating system (a `.vmdk` or `.ova` image) to guarantee the environment. But each VM boots a whole kernel, takes gigabytes of disk, minutes to start, and a big slice of RAM. Running ten of them on a laptop is rough.

**Containers** are the middle path. A container packages your app *together with* its dependencies, libraries, and config — everything except the OS kernel. It shares the host's kernel but is otherwise isolated. So you get the "ship the environment" guarantee of a VM, at a fraction of the size and startup time.

```
   VIRTUAL MACHINES                     CONTAINERS
 ┌───────┐ ┌───────┐ ┌───────┐       ┌───────┐ ┌───────┐ ┌───────┐
 │ App A │ │ App B │ │ App C │       │ App A │ │ App B │ │ App C │
 ├───────┤ ├───────┤ ├───────┤       ├───────┤ ├───────┤ ├───────┤
 │Bins/  │ │Bins/  │ │Bins/  │       │Bins/  │ │Bins/  │ │Bins/  │
 │Libs   │ │Libs   │ │Libs   │       │Libs   │ │Libs   │ │Libs   │
 ├───────┤ ├───────┤ ├───────┤       └───┬───┘ └───┬───┘ └───┬───┘
 │Guest  │ │Guest  │ │Guest  │           │         │         │
 │ OS    │ │ OS    │ │ OS    │       ┌───┴─────────┴─────────┴───┐
 ├───────┴─┴───────┴─┴───────┤       │   Docker Engine            │
 │      Hypervisor            │       ├───────────────────────────┤
 ├───────────────────────────┤       │      Host OS (kernel)      │
 │      Host OS / Hardware    │       ├───────────────────────────┤
 └───────────────────────────┘       │         Hardware           │
                                      └───────────────────────────┘
   Heavy: each box has a full OS       Light: one shared kernel
```

## 1.2 Key terms, precisely

- **Image:** a read-only template — a frozen filesystem plus metadata (what command to run, which ports it expects). Think of it as a *class* in programming. Example: `rockylinux:9`.
- **Container:** a running (or stopped) *instance* of an image — the *object* created from the class. You can start many containers from one image.
- **Dockerfile:** a plain-text recipe of instructions (`FROM`, `RUN`, `COPY`, `CMD`…) that Docker reads top-to-bottom to **build** an image.
- **Layer:** each instruction in a Dockerfile creates a filesystem layer. Layers are cached and shared between images, which is why rebuilds are fast and disk use is efficient.
- **Registry:** a server that stores images. Docker Hub is the default public one; `rockylinux:9` is pulled from there.
- **Volume / bind mount:** a way to put files from the host *into* a container (or persist container data outside it), so data isn't lost when the container is removed.
- **Docker Engine / daemon:** the background service (`dockerd`) that actually builds images and runs containers. The `docker` CLI talks to it.
- **Docker Compose:** a tool that reads one YAML file describing *multiple* containers, networks, and volumes, and brings them all up together with one command.

## 1.3 How an image becomes a running container

```
  Dockerfile  ──(docker build)──▶  Image  ──(docker run)──▶  Container
   (recipe)                       (template)                  (running app)
```

In this project, **Docker Compose** does both steps for four services at once (`docker compose up --build`): it builds images from our Dockerfiles, then runs a container from each, wires them onto a shared network, and maps ports to your host.

## 1.4 Why we use Docker *in this project specifically*

We want to teach Ansible provisioning **three RHEL-like servers** without making you rent three real machines or hand-build three VMs. Containers give us:

- **Three disposable "servers"** (node1/2/3) that boot in seconds and run `sshd`, so Ansible can treat them exactly like real Linux hosts.
- **A repeatable lab.** `docker compose down && docker compose up` resets everything to a known state — perfect for learning, where you *want* to break things and start over.
- **Isolation.** The Java JDK on node1 never touches the Python install on node2.
- **Identical behavior across Windows/macOS/Linux**, because the containers carry their own userland.

## 1.5 Pros and cons of Docker (the honest version)

**Pros**

- **Consistency:** the same image runs identically on a laptop, a CI runner, and production. Kills "works on my machine."
- **Speed & density:** containers start in milliseconds-to-seconds and are far lighter than VMs, so you can run many on modest hardware.
- **Isolation:** dependencies and processes are sandboxed from each other and (largely) from the host.
- **Reproducibility:** the Dockerfile is version-controlled, so the environment is code you can review and roll back.
- **Ecosystem:** huge library of pre-built images (databases, languages, tools) on Docker Hub.
- **Great fit for microservices & CI/CD:** each service ships in its own image; pipelines build/test/deploy images uniformly.

**Cons / caveats**

- **Shared kernel = weaker isolation than a VM.** A kernel-level exploit can cross the container boundary. For hostile multi-tenant workloads, VMs or extra sandboxing (gVisor, Kata, Firecracker) are safer.
- **Linux-centric.** Containers share the *host kernel*; on Windows/macOS, Docker Desktop quietly runs a Linux VM to provide one. That's an extra layer to understand.
- **Stateful data needs care.** Containers are ephemeral; if you don't use volumes, data vanishes when a container is removed.
- **Networking & storage have a learning curve.** Bridge networks, published ports, named volumes, and bind mounts trip up beginners (and this tutorial spends real time on them).
- **"One process per container" mindset.** Containers are designed to run a single foreground process; running a full init system / multiple services in one container (as we partially do for teaching) is an anti-pattern in production.
- **Image bloat & drift.** Careless Dockerfiles produce huge images full of build tools and secrets if you're not deliberate.

## 1.6 Where Ansible fits

Docker gets the *machines* running. **Ansible configures what's on them.** Ansible is an agentless automation tool: from one control machine it SSHes into the others and makes them match a desired state described in YAML "playbooks." It's *idempotent* — running a playbook twice doesn't double-apply changes; it only changes what isn't already correct.

So the division of labor in this project is:

| Tool | Responsibility |
|------|----------------|
| **Docker / Compose** | Create and network the 4 machines (1 control + 3 nodes) |
| **Ansible** | Update packages, deploy files, install & configure the Java/Python/web apps |

That's the whole picture. Part 2 now walks every file.

---

# PART 2 — Every File, Line by Line

The project has four kinds of files: **Dockerfiles** (build the machines), the **Compose file** (orchestrate them), **Ansible files** (configure them), and the **application source** (Java/Python/HTML). We go in the order Docker itself uses them: build → orchestrate → provision.

---

## 2.1 `docker/Dockerfile.node` — the RHEL-like managed nodes

This recipe builds the image used for all three nodes Ansible will manage. Each becomes a tiny Rocky Linux server running an SSH daemon.

```dockerfile
FROM rockylinux:9
```
**`FROM`** sets the base image — every Dockerfile starts with one. `rockylinux:9` pulls Rocky Linux 9 from Docker Hub. Rocky is a free, bug-for-bug rebuild of Red Hat Enterprise Linux (RHEL), so it uses the same `dnf` package manager and `systemd` that you'd meet on a real RHEL server. The `:9` is the **tag** (the major version). Pinning a tag means you don't get silently upgraded to Rocky 10 later.

```dockerfile
RUN dnf -y update && \
    dnf -y install openssh-server sudo python3 passwd procps-ng && \
    dnf clean all
```
**`RUN`** executes a shell command *at build time* and bakes the result into a new image layer.
- `dnf -y update` refreshes all base packages. `-y` auto-answers "yes" to prompts (there's no human during a build).
- `dnf -y install …` installs exactly what a managed node needs: `openssh-server` (so Ansible can connect), `sudo` (privilege escalation), `python3` (Ansible's modules run Python *on the target*), `passwd` (user-account utilities), `procps-ng` (gives us `ps`/`pkill`, used later to restart app processes).
- `dnf clean all` deletes the package cache so it doesn't bloat the image.
- The `&& \` chaining matters: combining commands into **one** `RUN` produces **one** layer instead of three, and guarantees the cache cleanup happens in the same layer that created the cache (otherwise the cache would persist in an earlier layer). This is a core best practice.

```dockerfile
RUN ssh-keygen -A
```
Generates the **host keys** the SSH daemon needs to identify itself on startup. `-A` creates all the default key types. Without this, `sshd` refuses to start.

```dockerfile
RUN useradd -m -s /bin/bash ansible && \
    echo "ansible ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ansible && \
    chmod 0440 /etc/sudoers.d/ansible && \
    mkdir -p /home/ansible/.ssh && \
    chmod 700 /home/ansible/.ssh && \
    chown -R ansible:ansible /home/ansible/.ssh
```
Creates the login account Ansible will use.
- `useradd -m -s /bin/bash ansible` makes a user named `ansible`, with a home directory (`-m`) and Bash as its shell (`-s`).
- The `echo … > /etc/sudoers.d/ansible` line writes a sudoers rule letting `ansible` run any command via `sudo` **without a password** (`NOPASSWD:ALL`). Ansible needs this to `become: true` (escalate to root) non-interactively.
- `chmod 0440` sets the exact permissions sudo demands on sudoers files (readable by root/group, writable by none) — sudo *ignores* the file and errors if permissions are looser.
- The last three commands create `~/.ssh` with `700` (owner-only access, which SSH requires) and make `ansible` own it.

```dockerfile
COPY ssh_keys/ansible_key.pub /home/ansible/.ssh/authorized_keys
RUN chmod 600 /home/ansible/.ssh/authorized_keys && \
    chown ansible:ansible /home/ansible/.ssh/authorized_keys
```
**`COPY`** copies a file from the *build context* (your project folder on the host) *into the image*. Here we place our Ansible **public** key into `authorized_keys`. SSH grants login to anyone holding the matching **private** key — which only the control host has. `chmod 600` (owner read/write only) is mandatory; SSH rejects an `authorized_keys` that others can write to.

```dockerfile
RUN sed -i 's/#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config && \
    sed -i 's/#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config && \
    sed -i 's/#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
```
Hardens the SSH server by editing its config in place with `sed`.
- `PasswordAuthentication no` — disables password logins entirely (keys only). This is the single biggest SSH hardening win; it makes password brute-forcing impossible.
- `PermitRootLogin no` — nobody logs in directly as root; you log in as `ansible` and `sudo`.
- `PubkeyAuthentication yes` — explicitly enables key-based auth.
- The regex `#\?` matches the line whether or not it's commented out (`#`), so we flip the setting regardless of the default state. `-i` means "edit the file in place."

```dockerfile
EXPOSE 22
```
**`EXPOSE`** is *documentation*, not a port mapping. It records that the container listens on port 22 (SSH). It does **not** publish the port to your host — that's done in the Compose file. Think of it as a label for humans and tools.

```dockerfile
CMD ["/usr/sbin/sshd", "-D", "-e"]
```
**`CMD`** defines the *default process* a container runs. A container lives exactly as long as this process runs.
- `sshd` is the SSH daemon.
- `-D` keeps it in the **foreground** (no daemonizing). This is critical: if the main process forks into the background and exits, the container stops. Containers need one long-lived foreground process.
- `-e` logs to stderr so `docker logs` shows SSH activity.
- The **exec form** (JSON array) is preferred over a plain string because it runs the binary directly without wrapping it in a shell, so signals like `docker stop` reach the process cleanly.

---

## 2.2 `docker/Dockerfile.control` — the Ansible control host

```dockerfile
FROM rockylinux:9

RUN dnf -y update && \
    dnf -y install ansible-core openssh-clients python3 python3-pip sshpass which && \
    dnf clean all
```
Same Rocky base, but this machine *runs* Ansible rather than being managed by it. It installs `ansible-core` (the engine), `openssh-clients` (the `ssh` command Ansible uses to connect out), `python3`/`pip`, `sshpass` (for password-based SSH if ever needed), and `which`.

```dockerfile
RUN ansible-galaxy collection install ansible.posix community.general >/dev/null 2>&1 || true
```
Ansible ships a small core; extra modules live in **collections** distributed via Ansible Galaxy. This pulls two commonly useful ones. The `>/dev/null 2>&1` hides the noisy output, and `|| true` means "don't fail the build if Galaxy is unreachable" — a pragmatic choice so an offline build still succeeds.

```dockerfile
WORKDIR /ansible
```
**`WORKDIR`** sets the default directory for later instructions and for the running container. We'll mount our Ansible project here, so commands run from the right place.

```dockerfile
CMD ["sleep", "infinity"]
```
The control host has no long-running service of its own — we just want it to *stay up* so we can `docker compose exec control bash` into it and run playbooks. `sleep infinity` is the idiomatic "do nothing forever" command that keeps the container alive without burning CPU.

---

## 2.3 `docker-compose.yml` — orchestrating all four containers

Compose turns four separate `docker build` + `docker run` invocations into one declarative file.

```yaml
version: "3.8"
```
Declares the Compose file-format version. (Newer Docker Compose ignores this field, but it's harmless and aids compatibility.)

```yaml
networks:
  devops_net:
    driver: bridge
```
Defines a **user-defined bridge network**. The key benefit over the default network: containers on it can reach each other **by service name** (`node1`, `node2`, …) via Docker's built-in DNS. That's why the inventory can target `node1` and it just resolves.

```yaml
services:
  control:
    build:
      context: .
      dockerfile: docker/Dockerfile.control
    container_name: control
    hostname: control
    networks:
      - devops_net
```
A **service** is one container (or a scalable set). 
- `build.context: .` tells Compose the build context is the project root, so `COPY` paths in the Dockerfile are relative to it.
- `build.dockerfile:` points at the specific Dockerfile (since we have several).
- `container_name`/`hostname` give the container a stable, predictable name.
- `networks:` attaches it to our bridge.

```yaml
    volumes:
      - ./ansible:/ansible
      - ./ssh_keys/ansible_key:/ansible/ansible_key:ro
```
**Bind mounts** map host paths into the container.
- `./ansible:/ansible` mounts your whole Ansible project into the container's working dir. Edit a playbook on your host and the change is *instantly* visible inside — no rebuild. This is the core of the fast edit/run loop.
- `./ssh_keys/ansible_key:/ansible/ansible_key:ro` mounts the **private** key, `:ro` = read-only so the container can't alter it. This is how the control host authenticates to the nodes.

```yaml
    depends_on:
      - node1
      - node2
      - node3
```
**`depends_on`** controls *startup order* — Compose starts the nodes before the control host. (Caveat: it waits for them to *start*, not to be *ready*; true readiness is handled by Ansible's retry loops later.)

```yaml
  node1:
    build:
      context: .
      dockerfile: docker/Dockerfile.node
    container_name: node1
    hostname: node1
    networks:
      - devops_net
    ports:
      - "8081:8080"
      - "2221:22"
```
The three nodes share the same Dockerfile. The interesting part is **`ports`** — this *publishes* container ports to your host (the thing `EXPOSE` did **not** do). Format is `"HOST:CONTAINER"`:
- `8081:8080` — traffic to `localhost:8081` on your machine is forwarded to port 8080 inside node1 (where the Java API listens). This is how your browser reaches the API.
- `2221:22` — lets you SSH straight to node1 with `ssh -p 2221` for debugging.

`node2` (`8082:5000`, `2222:22`) and `node3` (`8080:80`, `2223:22`) follow the identical pattern for the Python API and the nginx-served web page. Note **node3 publishes host port 8080 → container 80**, which is why the dashboard lives at `http://localhost:8080`.


---

## 2.4 `ansible/ansible.cfg` — Ansible's settings

This file tunes Ansible's default behavior so we don't have to pass flags every time.

```ini
[defaults]
inventory = inventory/hosts.yml
host_key_checking = False
private_key_file = ./ansible_key
remote_user = ansible
retry_files_enabled = False
stdout_callback = yaml
interpreter_python = /usr/bin/python3
```
- `inventory` — where the list of hosts lives, so `ansible-playbook` finds it automatically.
- `host_key_checking = False` — normally SSH prompts "are you sure you want to connect?" on first contact and records the host fingerprint. In a disposable lab where containers are recreated constantly, that prompt would block automation, so we disable it. **In production you'd leave this on.**
- `private_key_file` — the key mounted from the host; saves typing `--private-key` each run.
- `remote_user = ansible` — log in as the `ansible` account we created in the Dockerfile.
- `retry_files_enabled = False` — stops Ansible from littering `.retry` files on failure.
- `stdout_callback = yaml` — formats output as readable YAML instead of dense JSON.
- `interpreter_python` — tells Ansible exactly which Python to use on targets, silencing a discovery warning.

```ini
[privilege_escalation]
become = True
become_method = sudo
become_user = root
```
Turns on privilege escalation globally: every task runs through `sudo` to become `root`. This is why our passwordless-sudo setup in the Dockerfile was necessary.

---

## 2.5 `ansible/inventory/hosts.yml` — the list of machines

The inventory declares *what* Ansible manages and *how* to connect.

```yaml
all:
  children:
    java_servers:
      hosts:
        node1:
          ansible_host: node1
    python_servers:
      hosts:
        node2:
          ansible_host: node2
    web_servers:
      hosts:
        node3:
          ansible_host: node3
```
Hosts are organized into **groups** (`java_servers`, `python_servers`, `web_servers`), each containing one node. Groups let a playbook target a *role* ("all web servers") rather than a specific machine — so you could add `node4` to `web_servers` later and the web playbook would configure it too with no other changes. `ansible_host: node1` is the address to connect to; because we're on the Docker bridge network, the service name `node1` resolves via DNS.

```yaml
  vars:
    ansible_port: 22
    ansible_user: ansible
    ansible_ssh_private_key_file: ./ansible_key
    ansible_ssh_common_args: "-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
```
Variables under `all: vars:` apply to **every** host: connect on port 22, as user `ansible`, with our key. `ansible_ssh_common_args` passes extra flags straight to SSH — here disabling strict host-key checking and pointing known-hosts at `/dev/null` (a black hole), again because containers are recreated so often their fingerprints keep changing.

```yaml
    java_api_port: 8080
    python_api_port: 5000
    public_host: localhost
    java_api_public_port: 8081
    python_api_public_port: 8082
```
Application variables shared across playbooks. Crucially these separate the **internal** ports the apps bind to *inside* the containers (`8080`, `5000`) from the **public** host-published ports the browser uses (`8081`, `8082`). The web template uses the public ones; the apps and health checks use the internal ones. Centralizing them here means changing a port is a one-line edit.

---

## 2.6 `ansible/playbooks/common.yml` — update + test files (runs on every node)

A **playbook** is a YAML file listing **plays**; each play maps a group of hosts to a list of **tasks**. Tasks call **modules** (`dnf`, `copy`, `file`…), the reusable units of work.

```yaml
- name: Common setup for all nodes
  hosts: all
  become: true
  tasks:
```
One play. `hosts: all` targets every machine in the inventory. `become: true` runs tasks as root. `name:` is a human label shown in the output.

```yaml
    - name: Update all packages with dnf
      ansible.builtin.dnf:
        name: "*"
        state: latest
        update_cache: true
```
The `dnf` module is the *idempotent* equivalent of typing `dnf update`. `name: "*"` means all packages; `state: latest` means "ensure newest version"; `update_cache: true` refreshes metadata first. Idempotence is the magic: if everything's already current, Ansible reports `ok` and changes nothing; only out-of-date packages are touched.

```yaml
    - name: Ensure the test directory exists
      ansible.builtin.file:
        path: /opt/ansible-test
        state: directory
        mode: "0755"
```
The `file` module manages filesystem objects. `state: directory` creates the folder if missing (and does nothing if it already exists). `0755` = owner can write, everyone can read/enter.

```yaml
    - name: Copy test marker file
      ansible.builtin.copy:
        src: files/test-marker.txt
        dest: /opt/ansible-test/test-marker.txt
        mode: "0644"

    - name: Copy sample settings file
      ansible.builtin.copy:
        src: files/app-settings.conf
        dest: /opt/ansible-test/app-settings.conf
        mode: "0644"
```
The `copy` module pushes a file from the control host (`src`, relative to the playbook) to the target (`dest`). This is the literal proof-of-delivery the project asked for: if these land on the nodes, file distribution works. `copy` is also idempotent — it compares checksums and only re-copies if the content differs.

```yaml
    - name: Show that the files landed
      ansible.builtin.command: ls -l /opt/ansible-test
      register: ls_out
      changed_when: false

    - name: Print directory listing
      ansible.builtin.debug:
        var: ls_out.stdout_lines
```
`command` runs an arbitrary command on the target. `register: ls_out` captures its output into a variable. `changed_when: false` tells Ansible this task never "changes" anything (it's just a read), so it doesn't show as yellow/changed. The `debug` module then prints the captured `stdout_lines` so you can see the files in the run output.

---

## 2.7 `ansible/playbooks/java-api.yml` — build & run the Java API on node1

```yaml
- name: Deploy Java API
  hosts: java_servers
  become: true
  tasks:

    - name: Install Java (OpenJDK 17 headless)
      ansible.builtin.dnf:
        name: java-17-openjdk-devel
        state: present
```
Targets only the `java_servers` group. Installs the JDK (`-devel` because we need `javac` to compile, not just run). `state: present` = "make sure it's installed" (vs `latest` which would also upgrade it).

```yaml
    - name: Create app directory
      ansible.builtin.file:
        path: /opt/java-api
        state: directory
        mode: "0755"

    - name: Copy Java source
      ansible.builtin.copy:
        src: files/JavaApi.java
        dest: /opt/java-api/JavaApi.java
        mode: "0644"
      register: java_src
```
Make the app folder and copy the single-file Java program into it. We `register: java_src` so the next task can check whether the source actually changed.

```yaml
    - name: Compile Java source
      ansible.builtin.command:
        cmd: javac JavaApi.java
        chdir: /opt/java-api
      when: java_src.changed
```
Compiles the `.java` into a `.class`. `chdir` runs the command in the app dir. **`when: java_src.changed`** is a conditional: recompile *only* if the source was updated this run. On repeat runs with unchanged source, compilation is skipped — efficient and idempotent-ish.

```yaml
    - name: Install systemd service
      ansible.builtin.template:
        src: templates/java-api.service.j2
        dest: /etc/systemd/system/java-api.service
        mode: "0644"
      register: java_unit
```
The `template` module is like `copy` but first renders the file through the **Jinja2** templating engine, substituting `{{ variables }}`. Here it turns `java-api.service.j2` into a real systemd unit with the actual port filled in. (On real VMs you'd then `systemctl enable --now` it.)

```yaml
    - name: Start Java API (container-friendly background launch)
      ansible.builtin.shell: |
        pkill -f 'java -cp /opt/java-api' || true
        JAVA_API_PORT={{ java_api_port }} nohup java -cp /opt/java-api JavaApi \
          > /var/log/java-api.log 2>&1 &
      args:
        executable: /bin/bash
      changed_when: true
```
Here's the one *teaching compromise* in the project, and it's commented as such. In a real RHEL VM, **systemd** (PID 1) would manage the service. But a basic container doesn't run systemd as PID 1, so `systemctl start` won't work. Instead we launch the app directly:
- `pkill … || true` stops any previous instance (the `|| true` prevents an error when none is running).
- `JAVA_API_PORT={{ … }}` injects the port as an environment variable (Jinja2 fills the value).
- `nohup … &` runs the JVM detached and in the background so it survives the SSH session ending; output is redirected to a log file.
- The `shell` module (vs `command`) is used because we need shell features (`|`, `&`, redirection, env vars). `changed_when: true` marks it as always-changing since we can't easily detect state.

```yaml
    - name: Wait for the Java API to answer
      ansible.builtin.uri:
        url: "http://localhost:{{ java_api_port }}/api/java/health"
        status_code: 200
      register: java_health
      retries: 10
      delay: 2
      until: java_health.status == 200
```
The `uri` module makes an HTTP request — here a health check against the app we just started. The **`retries`/`delay`/`until`** trio is a polling loop: try up to 10 times, waiting 2 seconds between attempts, until the endpoint returns HTTP 200. This elegantly solves the "service needs a moment to boot" race condition without guessing a fixed sleep.

```yaml
    - name: Report Java API health
      ansible.builtin.debug:
        msg: "Java API is UP on port {{ java_api_port }}"
```
Friendly confirmation in the output once the health check passes.

---

## 2.8 `ansible/playbooks/python-api.yml` — install & run the Flask API on node2

Structurally identical to the Java playbook; only the runtime differs.

```yaml
    - name: Install Python and pip
      ansible.builtin.dnf:
        name:
          - python3
          - python3-pip
        state: present
```
A `name:` list installs several packages in one task.

```yaml
    - name: Install Flask and Flask-CORS
      ansible.builtin.pip:
        name:
          - flask
          - flask-cors
        executable: pip3
```
The `pip` module installs Python libraries. `flask` is the web framework; `flask-cors` adds the CORS headers the browser needs to call this API from a different origin (the dashboard). `executable: pip3` picks the right pip.

```yaml
    - name: Copy Flask app
      ansible.builtin.copy:
        src: files/app.py
        dest: /opt/python-api/app.py
        mode: "0644"
```
Deploys the application code (after a `file` task creates `/opt/python-api`, same as before).

```yaml
    - name: Start Python API
      ansible.builtin.shell: |
        pkill -f '/opt/python-api/app.py' || true
        PYTHON_API_PORT={{ python_api_port }} nohup python3 /opt/python-api/app.py \
          > /var/log/python-api.log 2>&1 &
      args:
        executable: /bin/bash
      changed_when: true
```
Same container-friendly background-launch pattern as the Java node, running `app.py` with the port injected as an env var.

```yaml
    - name: Wait for the Python API to answer
      ansible.builtin.uri:
        url: "http://localhost:{{ python_api_port }}/api/python/health"
        status_code: 200
      register: py_health
      retries: 10
      delay: 2
      until: py_health.status == 200
```
Identical health-poll, against the Python endpoint.

---

## 2.9 `ansible/playbooks/web.yml` — nginx + the dashboard on node3

```yaml
    - name: Install nginx
      ansible.builtin.dnf:
        name: nginx
        state: present
```
Installs the nginx web server, which will serve the static dashboard.

```yaml
    - name: Render and deploy the dashboard
      ansible.builtin.template:
        src: templates/index.html.j2
        dest: /usr/share/nginx/html/index.html
        mode: "0644"
```
**This is the key line that ties the whole system together.** It renders `index.html.j2` through Jinja2, substituting the *public* API URLs (`localhost:8081`, `localhost:8082`) into the page, then drops it in nginx's web root. Because the substitution happens at deploy time, the page always points at the correct, current ports.

```yaml
    - name: Start nginx
      ansible.builtin.shell: |
        nginx -t && (pkill nginx || true) && nginx
      args:
        executable: /bin/bash
      changed_when: true
```
`nginx -t` validates the config first (a good habit), and only if valid does it restart nginx. Same container-friendly direct launch as the APIs.

```yaml
    - name: Wait for nginx to serve the page
      ansible.builtin.uri:
        url: "http://localhost:80/"
        status_code: 200
      register: web_check
      retries: 10
      delay: 2
      until: web_check.status == 200
```
Polls the web root until nginx answers 200, confirming the page is live.

---

## 2.10 `ansible/playbooks/site.yml` — the master playbook

```yaml
- name: Common base configuration
  ansible.builtin.import_playbook: common.yml

- name: Java API
  ansible.builtin.import_playbook: java-api.yml

- name: Python API
  ansible.builtin.import_playbook: python-api.yml

- name: Web frontend
  ansible.builtin.import_playbook: web.yml
```
`import_playbook` stitches the four playbooks into one run, in order: update everything → Java → Python → web. So `ansible-playbook playbooks/site.yml` provisions the entire stack end to end. Splitting them also lets you run any single piece in isolation while developing.


---

## 2.11 `ansible/files/JavaApi.java` — the Java API

A deliberately dependency-free HTTP server using only the JDK, so it needs no Maven/Gradle — just `javac` and `java`.

```java
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
```
Imports. `com.sun.net.httpserver` is a lightweight HTTP server **built into the JDK** — most people don't know it exists, but it's perfect for a tiny API with zero external libraries. The rest are standard utilities for I/O, networking, character encoding, and timestamps.

```java
public class JavaApi {
    private static final int PORT =
            Integer.parseInt(System.getenv().getOrDefault("JAVA_API_PORT", "8080"));
```
Reads the port from the `JAVA_API_PORT` environment variable (the one Ansible injects), defaulting to `8080` if unset. Reading config from the environment is a **twelve-factor app** best practice — the same artifact runs on any port without recompiling.

```java
    public static void main(String[] args) throws IOException {
        HttpServer server = HttpServer.create(new InetSocketAddress(PORT), 0);
        server.createContext("/api/java/hello", JavaApi::handleHello);
        server.createContext("/api/java/health", JavaApi::handleHealth);
        server.setExecutor(null);
        server.start();
        System.out.println("Java API listening on port " + PORT);
    }
```
`main` is the entry point. It creates a server on the chosen port, registers two **routes** (each mapped to a handler method via a `::` method reference), uses the default thread executor (`null`), starts listening, and logs a line. The backlog `0` means "use the system default queue size."

```java
    private static void handleHello(HttpExchange ex) throws IOException {
        String body = "{"
                + "\"service\":\"java-api\","
                + "\"message\":\"Hello from the Java API running on Rocky Linux!\","
                + "\"language\":\"Java\","
                + "\"timestamp\":\"" + Instant.now() + "\""
                + "}";
        send(ex, 200, body);
    }
```
The `/hello` handler hand-builds a small JSON string (no JSON library needed for something this simple), stamping the current time with `Instant.now()`, then delegates to the `send` helper with status 200.

```java
    private static void handleHealth(HttpExchange ex) throws IOException {
        String body = "{\"service\":\"java-api\",\"status\":\"UP\"}";
        send(ex, 200, body);
    }
```
The `/health` handler returns a tiny status object — this is exactly what the Ansible `uri` health-check polls.

```java
    private static void send(HttpExchange ex, int status, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        ex.getResponseHeaders().add("Content-Type", "application/json");
        ex.getResponseHeaders().add("Access-Control-Allow-Origin", "*");
        ex.getResponseHeaders().add("Access-Control-Allow-Methods", "GET, OPTIONS");
        ex.sendResponseHeaders(status, bytes.length);
        try (OutputStream os = ex.getResponseBody()) {
            os.write(bytes);
        }
    }
}
```
A shared helper that writes any response. It encodes the body as UTF-8, sets the JSON content type, and — importantly — adds **CORS** headers (`Access-Control-Allow-Origin: *`). Without those, a browser loading the dashboard from `localhost:8080` would refuse to read a response from `localhost:8081` (different origin). `sendResponseHeaders` writes status + length, and the try-with-resources block streams the bytes and auto-closes the stream.

---

## 2.12 `ansible/files/app.py` — the Python API

The same two endpoints, expressed far more concisely thanks to Flask.

```python
import os
from datetime import datetime, timezone
from flask import Flask, jsonify
from flask_cors import CORS
```
Imports: `os` to read env vars, `datetime` for the timestamp, `Flask`/`jsonify` for the framework and JSON responses, and `CORS` to handle the cross-origin headers automatically.

```python
app = Flask(__name__)
CORS(app)
PORT = int(os.environ.get("PYTHON_API_PORT", "5000"))
```
Creates the Flask application, wraps it with `CORS(app)` so *every* response gets the right cross-origin headers (one line replaces the manual header-setting we did in Java), and reads the port from the environment — same twelve-factor pattern, defaulting to `5000`.

```python
@app.route("/api/python/hello")
def hello():
    return jsonify(
        service="python-api",
        message="Hello from the Python API running on Rocky Linux!",
        language="Python",
        timestamp=datetime.now(timezone.utc).isoformat(),
    )
```
The `@app.route(...)` **decorator** binds a URL to a function. `jsonify` turns the keyword arguments into a proper JSON response with the correct content type — no manual string building. The timestamp is timezone-aware UTC.

```python
@app.route("/api/python/health")
def health():
    return jsonify(service="python-api", status="UP")
```
The health endpoint the Ansible poller checks.

```python
if __name__ == "__main__":
    app.run(host="0.0.0.0", port=PORT)
```
Runs the dev server when the file is executed directly. **`host="0.0.0.0"`** is essential: it binds to *all* network interfaces, not just loopback, so requests arriving via the container's published port are accepted. (Binding to `127.0.0.1` would make it unreachable from outside the container.)

---

## 2.13 The systemd templates (`*.service.j2`)

```ini
[Unit]
Description=Demo Java API
After=network.target

[Service]
Type=simple
Environment=JAVA_API_PORT={{ java_api_port }}
ExecStart=/usr/bin/java -cp /opt/java-api JavaApi
Restart=always
RestartSec=3
User=root

[Install]
WantedBy=multi-user.target
```
These are standard **systemd unit files**, templated so `{{ java_api_port }}` becomes the real port at deploy time. Even though our containers launch the apps directly (no systemd as PID 1), these files are installed so the project works *unchanged* on real VMs:
- `After=network.target` — start after networking is up.
- `Type=simple` — the process started by `ExecStart` *is* the service.
- `Environment=` — sets the port env var.
- `Restart=always` / `RestartSec=3` — auto-restart the app 3 seconds after any crash. This is exactly the production resilience our manual `nohup` launch lacks.
- `WantedBy=multi-user.target` — enables it at normal multi-user boot.

The Python unit is identical except it runs `python3 /opt/python-api/app.py`.

---

## 2.14 `ansible/templates/index.html.j2` — the dashboard

This is the page nginx serves on node3. It's a single self-contained HTML file styled with Tailwind. We'll cover the meaningful parts.

```html
<script src="https://cdn.tailwindcss.com"></script>
<script>
  const JAVA_API   = "http://{{ public_host }}:{{ java_api_public_port }}/api/java/hello";
  const PYTHON_API = "http://{{ public_host }}:{{ python_api_public_port }}/api/python/hello";
</script>
```
- The Tailwind **CDN** script lets us use Tailwind's utility classes without a build step — ideal for a demo (in production you'd compile Tailwind to strip unused classes).
- The two `const`s contain `{{ }}` Jinja2 placeholders. When Ansible's `template` task renders this, they become real URLs like `http://localhost:8081/api/java/hello`. **This is the bridge between Ansible's variables and the browser** — the page is configured at deploy time.

```html
<body class="min-h-screen bg-slate-900 text-slate-100 antialiased">
```
Tailwind **utility classes** do all styling inline: `min-h-screen` (full viewport height), `bg-slate-900` (dark background), `text-slate-100` (near-white text), `antialiased` (smoother fonts). Tailwind's approach is to compose many tiny single-purpose classes rather than write separate CSS.

```html
<div class="inline-flex items-center gap-2 px-3 py-1 mb-4 rounded-full bg-slate-800 border border-slate-700 text-xs font-medium text-emerald-400">
  <span class="w-2 h-2 rounded-full bg-emerald-400 animate-pulse"></span>
  Provisioned by Ansible
</div>
```
A status "pill." Note how layout (`inline-flex`, `items-center`, `gap-2`), spacing (`px-3 py-1 mb-4`), shape (`rounded-full`), color (`bg-slate-800`, `text-emerald-400`), and even animation (`animate-pulse` on the little dot) are all expressed as classes. This is idiomatic Tailwind.

```html
<h1 class="text-4xl font-bold tracking-tight bg-gradient-to-r from-sky-400 to-emerald-400 bg-clip-text text-transparent">
  Microservices Dashboard
</h1>
```
A gradient-text heading: `bg-gradient-to-r` plus `bg-clip-text text-transparent` is the standard Tailwind trick to paint text with a gradient (sky→emerald).

```html
<pre id="java-output" class="...">Click "Call API" to fetch data…</pre>
<button onclick="callApi('java')" class="...">Call Java API</button>
```
Each card has a `<pre>` block (where the JSON response will be shown) and a button whose `onclick` calls the `callApi('java')` function. The Python card mirrors this with `callApi('python')`, and a third button calls both.

```javascript
const endpoints = { java: JAVA_API, python: PYTHON_API };

async function callApi(which) {
  const out    = document.getElementById(which + "-output");
  const status = document.getElementById(which + "-status");

  status.textContent = "loading…";
  status.className   = "text-xs px-2 py-1 rounded-full bg-amber-500/20 text-amber-400";
  out.textContent    = "Requesting…";

  try {
    const res  = await fetch(endpoints[which]);
    const data = await res.json();
    out.textContent  = JSON.stringify(data, null, 2);
    status.textContent = "200 OK";
    status.className   = "text-xs px-2 py-1 rounded-full bg-emerald-500/20 text-emerald-400";
  } catch (err) {
    out.textContent  = "Error: " + err.message +
      "\n\nIs the API container up and the port reachable?";
    status.textContent = "error";
    status.className   = "text-xs px-2 py-1 rounded-full bg-red-500/20 text-red-400";
  }
}
```
The client logic:
- `endpoints` maps a name to its URL.
- `callApi(which)` grabs the relevant output and status elements by id.
- It sets an amber "loading" state, then uses the browser's **`fetch`** API (with `async`/`await`) to call the endpoint and parse the JSON.
- On success it pretty-prints the JSON (`JSON.stringify(data, null, 2)`) and flips the status to a green "200 OK."
- On failure the `catch` block shows the error and a hint to check the container/port, flipping the status to red.

This is the moment the whole stack pays off: a page served from **node3** fetches live JSON from **node1** and **node2**, proving the Docker network, the published ports, the CORS headers, and the Ansible deployment all work together.


---

# PART 3 — How It All Flows, Best Practices & Making It Better

## 3.1 End-to-end: what happens when you run the project

Putting every piece together, here's the full sequence from zero to a working dashboard:

```
1. docker compose up -d --build
   ├─ Docker reads docker-compose.yml
   ├─ Builds the control image (Dockerfile.control) — installs Ansible
   ├─ Builds the node image (Dockerfile.node) — installs sshd, bakes in the public key
   ├─ Creates the devops_net bridge network
   ├─ Starts node1, node2, node3 (each runs sshd in the foreground)
   └─ Starts control (sleeps forever, waiting for you)

2. docker compose exec control bash   →  you're now inside the control host
   └─ ansible all -m ping             →  Ansible SSHes to each node using the
                                          mounted private key; nodes accept it
                                          because their authorized_keys holds the
                                          matching public key  →  "pong" ×3

3. ansible-playbook playbooks/site.yml
   ├─ common.yml    : dnf update on all 3 nodes + copy the 2 test files
   ├─ java-api.yml  : install JDK → copy+compile JavaApi.java → launch → health-poll :8080
   ├─ python-api.yml: install python/pip → pip install flask → copy app.py → launch → poll :5000
   └─ web.yml       : install nginx → render index.html.j2 (injects :8081/:8082 URLs) → launch → poll :80

4. Browser → http://localhost:8080   (host 8080 → node3 container 80)
   ├─ nginx serves the rendered dashboard
   └─ JavaScript fetch() calls:
        http://localhost:8081/api/java/hello   (host 8081 → node1 container 8080)
        http://localhost:8082/api/python/hello (host 8082 → node2 container 5000)
      Both APIs reply with JSON (+CORS headers) → cards fill in → done.
```

The two "halves" — **Docker** building/networking the machines, **Ansible** configuring them — meet at the SSH key (Docker bakes the public key in; Ansible authenticates with the private key) and at the ports (Docker publishes them; the rendered HTML and health checks use them).

## 3.2 Best practices this project already follows

- **One concern per Dockerfile instruction group**, with related commands chained in a single `RUN` to minimize layers and clean the package cache in the same layer.
- **Pinned base image tag** (`rockylinux:9`) rather than `latest`, so builds are reproducible.
- **Key-based SSH only**, with password auth and root login disabled — the baseline of SSH hardening.
- **Least-privilege intent**: a dedicated `ansible` user rather than logging in as root.
- **Idempotent configuration** via Ansible modules (`dnf`, `copy`, `file`, `template`) instead of raw shell wherever possible.
- **Config via environment variables** (`JAVA_API_PORT`, `PYTHON_API_PORT`) — the apps don't hard-code ports.
- **Centralized variables** in the inventory, separating internal vs public ports so a change is one edit.
- **Readiness polling** (`uri` + `retries`/`until`) instead of brittle fixed `sleep`s.
- **Config validation before reload** (`nginx -t &&`).
- **Templated, not duplicated**: the dashboard and systemd units are rendered from variables.

## 3.3 Where this project takes shortcuts (and why)

Because it's a *teaching lab*, a few things are deliberately simplified. Knowing them is part of learning:

| Shortcut | Why it's here | What you'd do in production |
|---|---|---|
| Apps launched with `nohup &`, not systemd | Containers don't run systemd as PID 1 | One service **per container** with the app as the container's `CMD`, restarts handled by Docker/orchestrator; or real VMs where the included `.service` files are enabled |
| `host_key_checking = False`, known-hosts → `/dev/null` | Containers are recreated constantly, changing fingerprints | Keep host-key checking **on**; manage known fingerprints |
| Tailwind via CDN | Zero build step for a demo | Compile Tailwind so unused classes are purged (tiny CSS file) |
| CORS `Access-Control-Allow-Origin: *` | Simplicity across origins | Restrict to the exact frontend origin |
| Private key committed in `ssh_keys/` | So the lab runs out of the box | **Never commit secrets**; generate per-environment, use a secrets manager / Ansible Vault |
| Flask dev server | Fine for a demo | A production WSGI server (gunicorn/uWSGI) behind nginx |
| Multiple processes per node (sshd + app) | Mirrors a "server" for Ansible practice | Single-process containers; SSH is usually not even present |

## 3.4 Features and improvements to grow into

These are natural next steps once the basics click:

**Make the containers production-shaped**
- Drop SSH entirely and give each app its **own** Dockerfile with the app as `CMD`. Let the orchestrator (Compose/Kubernetes) handle restarts and health. This is the real microservices pattern; Ansible would then provision *hosts* or build *images* rather than configure live containers.
- Add a Docker **`HEALTHCHECK`** instruction so Docker itself knows when a container is healthy.

**Shrink and harden the images**
- Use **multi-stage builds**: compile the Java in a JDK stage, copy only the `.class`/`.jar` into a small JRE (or `distroless`) runtime stage. Smaller image, smaller attack surface.
- Run the app as a **non-root user** inside the container (`USER appuser`).
- Add a **`.dockerignore`** so build context stays lean and secrets never sneak in.

**Strengthen Ansible**
- Refactor the per-service playbooks into **roles** (the `roles/` folder is already scaffolded) for reusability and clarity.
- Move secrets into **Ansible Vault**; generate SSH keys per environment instead of committing them.
- Add **handlers** (e.g. "restart nginx" triggered only when the config template changes) instead of always-restart shell tasks.
- Add a **`--check` (dry-run) + `--diff`** habit to preview changes before applying.
- Tag tasks so you can run subsets (`--tags deploy`).

**Operational maturity**
- Put the APIs behind nginx as a **reverse proxy** so everything is same-origin (CORS disappears) and you get TLS termination in one place.
- Add **TLS/HTTPS** with real certs (or self-signed for the lab).
- Centralize **logging** (the apps already log to `/var/log/*.log`) and add metrics/health dashboards.
- Add a **CI pipeline** that lints the Dockerfiles (hadolint), runs `ansible-lint`, builds the images, and smoke-tests the `/health` endpoints.
- Introduce **named volumes** for any data you need to persist across container recreation.
- For real scale, move from Compose to **Kubernetes** (Deployments, Services, Ingress) — the concepts you've learned (images, ports, health checks, declarative config) map directly.

**Security checklist to internalize**
- No secrets in images or git. Scan images (Trivy/Grype) for known CVEs.
- Pin versions (base images *and* pip/maven deps) for reproducible, auditable builds.
- Least privilege everywhere: non-root containers, minimal sudo, minimal exposed ports.
- Keep host-key checking on outside throwaway labs.

## 3.5 The mental model to walk away with

If you remember nothing else:

- A **Dockerfile** is a recipe; **building** it yields an **image**; **running** the image yields a **container**. A container lives as long as its one foreground process.
- **Compose** declares many containers + their network + port mappings in one file, so `up`/`down` manages the whole system.
- **EXPOSE documents** a port; **`ports:` publishes** it to your host. Containers talk to each other by **service name** on a user-defined network.
- **Ansible** is agentless, SSH-based, idempotent configuration-as-code: playbooks → plays → tasks → modules, targeting groups from an inventory, with variables and templates keeping things DRY.
- The **glue** in this project is the SSH keypair (image holds the public key, Ansible holds the private one) and the **ports** (Docker publishes them; the templated HTML and health checks consume them).

That's the entire stack, end to end. Open the files alongside this document, change one thing at a time, and re-run — that loop is the fastest way to make all of it permanent.
