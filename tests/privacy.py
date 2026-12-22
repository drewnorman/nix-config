"""Exercise both privacy gates using a disposable Git repository and fake data."""

import os
import random
import string
from pathlib import Path
import subprocess as sp
import sys
import tempfile

script = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as tmp:
    os.chdir(tmp)
    env = dict(PATH=os.environ["PATH"], HOME=tmp, GIT_CONFIG_NOSYSTEM="1")

    def git(*args):
        sp.run(["git", *args], check=True, env=env, capture_output=True)

    def scan(*args, expected=()):
        result = sp.run([sys.executable, "-I", script, *args], env=env, capture_output=True)
        assert result.returncode == int(bool(expected)), result.stderr
        for label in expected:
            assert label in result.stderr, result.stderr
        assert all(value not in result.stderr + result.stdout for value in private)

    git("init", "-q")
    git("config", "user.name", "Fixture")
    git("config", "user.email", "123+test@users.noreply.github.com")
    tracked = Path("config")
    tracked.write_text("public\n")
    git("add", "config")
    git("commit", "-qm", "baseline")
    git("tag", "base")
    private = [
        b":".join([b"02", b"00", b"01", b"02", b"03", b"04"]),
        b"abcdefgh" + b".default",
        b"latitude = " + b'"12.3"',
        b"private@" + b"synthetic.invalid",
        b"ghp_" + "".join(random.Random(12).choices(string.ascii_letters + string.digits, k=36)).encode(),
    ]
    scan()
    tracked.write_bytes(b"\n".join(private))
    reasons = (b"Bluetooth identifier", b"Firefox directory", b"coordinates", b"email address", b"Gitleaks")
    scan(expected=reasons)
    git("add", "config")
    tracked.write_text("public\n")
    scan(expected=reasons)
    git("-c", "user.email=test@example.org", "commit", "-qm", "temporary")
    git("add", "config")
    git("commit", "-qm", "remove temporary contents")
    scan()
    scan("--publish", "base", expected=(*reasons, b"non-noreply commit identity"))
    scan("--publish", "HEAD~1")
    # Sway historically called its public layout config.local too.
    sway = Path("sway/config.local")
    sway.parent.mkdir()
    sway.write_text("workspace 1 output example\n")
    git("add", "sway")
    scan()
    ssh = Path(".ssh/config.local")
    ssh.parent.mkdir()
    ssh.write_text("Host special\n")
    git("add", ".ssh")
    scan(expected=(b"private file",))
    git("rm", "-q", "-f", ".ssh/config.local")
    secrets = Path("secrets")
    secrets.mkdir()
    sample = secrets / "sample.yaml"
    sample.write_text("token: plain\nsops: {}\n")
    git("add", "secrets")
    scan(expected=(b"plaintext secret file",))
    sample.write_text("sops: {}\ninvalid: [")
    scan(expected=(b"plaintext secret file",))
