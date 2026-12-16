#!/usr/bin/env python3
"""Run a command against this worktree's app, starting the app first when it is not running.

    python3 with-app.py <folder> [--config <name>] -- <command> [args...]

Used for ticket pictures. Run it from the product repo's worktree. <folder> is the campaign
folder the ticket touches (frontend, landing, src). The command gets the app's address in
APP_URL, and its exit code is this script's exit code.

- The app already runs from this worktree: it is used as it is, and left running.
- It does not: the worktree's own .claude/launch.json configuration is started on a free port,
  and stopped again when the command ends, fails or is interrupted. Only the processes this
  script started are stopped, never anyone else's.
- An app whose settings name a database address that is not on this machine is never started
  or used.

README.md in this folder has the details.
"""
import json
import os
import re
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlparse

READY_SECONDS = 240
LOCAL_HOSTS = ("localhost", "127.0.0.1", "::1", "0.0.0.0", "host.docker.internal")
# Later files lose to earlier ones, and the shell's own variables win over all of them.
ENV_FILES = (".env.development.local", ".env.local", ".env.development", ".env")


class Stop(Exception):
    """A plain message for the person or lane running this."""


def output(*command, cwd=None):
    return subprocess.run(command, cwd=cwd, capture_output=True, text=True).stdout


def is_local(host):
    return host in LOCAL_HOSTS or host.endswith(".localhost")


def check_database_is_local(top, folder):
    """Refuse when the app would talk to a database that is not on this machine."""
    for place in {top, top / folder}:
        settings = {}
        for name in ENV_FILES:
            path = place / name
            if not path.is_file():
                continue
            for line in path.read_text(errors="ignore").splitlines():
                found = re.match(r"\s*(?:export\s+)?(\w+)\s*=\s*[\"']?([^\"'\s#]*)", line)
                if found:
                    settings.setdefault(found[1], found[2])
        settings.update(os.environ)
        for key, value in settings.items():
            if not re.search(r"(SUPABASE|DATABASE|POSTGRES).*URL$", key) or not value:
                continue
            host = urlparse(value).hostname or ""
            if not is_local(host):
                raise Stop(f"{key} points at {host or 'an address I cannot read'}, not this machine. The app was not started.")


def pick_config(top, folder, wanted):
    path = top / ".claude" / "launch.json"
    if not path.is_file():
        raise Stop(f"No .claude/launch.json in {top}, so there is no app to start.")
    configs = [c for c in json.loads(path.read_text()).get("configurations", []) if c.get("runtimeExecutable")]
    names = ", ".join(c["name"] for c in configs) or "none"
    if wanted:
        found = [c for c in configs if c["name"] == wanted]
    else:
        found = [c for c in configs if c["name"] == folder] or [
            c for c in configs if folder in " ".join([c["name"], *c.get("runtimeArgs", [])])
        ]
        if not found and len(configs) == 1:
            found = configs
    if len(found) != 1:
        raise Stop(f"No single configuration for \"{wanted or folder}\" in .claude/launch.json (it has: {names}). Name one with --config.")
    return found[0]


def answers(url):
    """True when a web page answers there."""
    try:
        with urllib.request.urlopen(url, timeout=60) as reply:
            return "html" in reply.headers.get("content-type", "")
    except (urllib.error.URLError, OSError, ValueError):
        return False


def already_running(top, folder):
    """The address of an app already served from this worktree, or None."""
    home = top / folder if (top / folder / "package.json").is_file() else top
    pid = None
    for line in output("lsof", "-nP", "-iTCP", "-sTCP:LISTEN", "-Fpn").splitlines():
        if line.startswith("p"):
            pid = line[1:]
        elif line.startswith("n") and pid:
            port = line.rsplit(":", 1)[-1]
            cwd = output("lsof", "-a", "-p", pid, "-d", "cwd", "-Fn")
            if f"n{home}" in cwd.splitlines() and answers(f"http://localhost:{port}/"):
                return f"http://localhost:{port}"
    return None


def port_is_free(port):
    for family, host in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
        with socket.socket(family, socket.SOCK_STREAM) as probe:
            if probe.connect_ex((host, port)) == 0:
                return False
    return True


def pick_port(config):
    if config.get("autoPort"):
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            return probe.getsockname()[1]
    port = int(config.get("port", 0))
    if not port:
        raise Stop(f"The \"{config['name']}\" configuration names no port.")
    if not port_is_free(port):
        raise Stop(f"Port {port} is taken by another program, and \"{config['name']}\" always uses it. Nothing was started.")
    return port


def family(pid):
    """The process and everything under it. A helper the start script hands off to the system
    on purpose (a proxy other worktrees share) is no longer under it, so it is not included."""
    children = {}
    for line in output("ps", "-axo", "pid=,ppid=").splitlines():
        child, parent = map(int, line.split())
        children.setdefault(parent, []).append(child)
    found, queue = [], [pid]
    while queue:
        current = queue.pop()
        found.append(current)
        queue += children.get(current, [])
    return found


def alive(pid):
    state = output("ps", "-o", "stat=", "-p", str(pid)).strip()
    return bool(state) and not state.startswith("Z")


def stop(app):
    pids = family(app.pid)
    for sig, seconds in ((signal.SIGTERM, 10), (signal.SIGKILL, 5)):
        for pid in pids:
            if alive(pid):
                try:
                    os.kill(pid, sig)
                except ProcessLookupError:
                    pass
        end = time.time() + seconds
        while time.time() < end:
            app.poll()
            if not any(alive(pid) for pid in pids):
                return True
            time.sleep(0.3)
    return False


def start(top, config, port, log):
    # PORTLESS=0 runs the app without a shared .localhost name: pictures need only the port, and
    # the name may belong to the user's own app.
    env = dict(os.environ, PORT=str(port), BROWSER="none", PORTLESS="0")
    app = subprocess.Popen(
        [config["runtimeExecutable"], *config.get("runtimeArgs", [])],
        cwd=top, env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True,
    )
    return app


def wait_until_ready(app, url, log_path):
    end = time.time() + READY_SECONDS
    while time.time() < end:
        if answers(url + "/"):
            return
        if app.poll() is not None:
            break
        time.sleep(1)
    last = "\n".join(Path(log_path).read_text(errors="ignore").splitlines()[-15:])
    why = "stopped by itself" if app.poll() is not None else f"did not answer within {READY_SECONDS} seconds"
    raise Stop(f"The app {why}. Its last lines:\n{last}")


def main():
    args = sys.argv[1:]
    if "--" not in args or not args[args.index("--") + 1:]:
        raise Stop("Usage: with-app.py <folder> [--config <name>] -- <command> [args...]")
    split = args.index("--")
    options, command = args[:split], args[split + 1:]
    wanted = None
    if "--config" in options:
        at = options.index("--config")
        wanted = (options[at + 1:at + 2] or [None])[0]
        del options[at:at + 2]
    if len(options) != 1:
        raise Stop("Name one folder, such as frontend, landing or src.")
    folder = options[0].strip("/")
    top_text = output("git", "rev-parse", "--show-toplevel").strip()
    if not top_text:
        raise Stop("Run this from inside the product repo.")
    top = Path(top_text).resolve()

    # An interruption ends the run through the same clean-up as everything else.
    def interrupted(*_):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)

    check_database_is_local(top, folder)
    url = already_running(top, folder)
    if url:
        print(f"Using the app already running from this worktree: {url}", flush=True)
        return subprocess.run(command, env=dict(os.environ, APP_URL=url)).returncode

    config = pick_config(top, folder, wanted)
    port = pick_port(config)
    url = f"http://localhost:{port}"
    app = None
    with tempfile.NamedTemporaryFile("w", prefix="with-app-", suffix=".log", delete=False) as log:
        try:
            print(f"Starting \"{config['name']}\" on {url}", flush=True)
            app = start(top, config, port, log)
            wait_until_ready(app, url, log.name)
            print("The app answers.", flush=True)
            return subprocess.run(command, env=dict(os.environ, APP_URL=url)).returncode
        finally:
            for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
                signal.signal(sig, signal.SIG_IGN)
            if app:
                if stop(app):
                    print("Stopped the app this run started.", flush=True)
                else:
                    print(f"Some of the app this run started is still running (first process {app.pid}).", flush=True)
            os.unlink(log.name)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Stop as message:
        print(message, file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        print("Interrupted.", file=sys.stderr)
        sys.exit(130)
