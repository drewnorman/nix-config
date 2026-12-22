"""Review the index and tracked files, or every tree in a publication range."""

import argparse
from collections import Counter
import os
from pathlib import Path
import re
import subprocess as sp
import sys
import tempfile

import yaml


RULES = {
    "Bluetooth identifier": rb"(?i)(?<![0-9a-f])(?:[0-9a-f]{2}[:_]){5}[0-9a-f]{2}(?![0-9a-f])",
    "Firefox directory": rb"(?i)\b[a-z0-9]{8}\.(?:default|profile)\b",
    "coordinates": rb"(?i)\b(?:lat|lon|latitude|longitude)\s*[:=]\s*['\"]?-?(?!0\.0\b)\d+\.\d+",
    "wireless network name": rb'(?i)\bssid\s*=\s*"[^"]+"',
    "private key": rb"-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----|AGE-SECRET-KEY-1[A-Z0-9]{20,}",
}
EMAIL = re.compile(rb"(?i)\b[\w.+-]+@([a-z0-9][a-z0-9.-]*\.[a-z]{2,})\b")
NOREPLY = rb"[\w+-]+@users\.noreply\.github\.com"
PRIVATE_FILE = re.compile(
    r"(?i)(?:^|/)(?:\.env(?:\..*)?|id_(?:rsa|ed25519)|keys\.txt|\.gitconfig\.local|"
    r"\.ssh/config\.local|[^/]+\.(?:sqlite|pem|p12|key|har|pcap|kdbx|log))$"
)
CIPHER = re.compile(r"ENC\[AES256_GCM,data:[^,\]]+,iv:[^,\]]+,tag:[^,\]]+,type:str\]")


def encrypted(data):
    # The host uses flat string values. Check the envelope without decrypting.
    try:
        doc = yaml.compose(data, Loader=yaml.SafeLoader)
        if not isinstance(doc, yaml.MappingNode):
            return False
        fields = {key.value: value for key, value in doc.value}
        metadata = fields.pop("sops", None)
        return (isinstance(metadata, yaml.MappingNode) and bool(fields)
                and len(fields) + 1 == len(doc.value)
                and all(isinstance(v, yaml.ScalarNode) and CIPHER.fullmatch(v.value)
                        for v in fields.values()))
    except (yaml.YAMLError, TypeError, UnicodeError):
        return False


def inspect(path, data):
    if PRIVATE_FILE.search(path):
        yield "private file"
    if path.startswith("home/") and path.endswith(".nix") and re.search(rb'(?m)^\s*(?:header|host) = "(?:Host )?\* !', data):
        yield "private SSH exceptions"
    if path.startswith("home/") and path.endswith(".nix") and re.search(rb'(?m)^\s*condition = "gitdir:~/code/', data):
        yield "private Git include"
    if path.startswith("secrets/") and path != "secrets/README.md":
        if not path.endswith(".yaml") or not encrypted(data):
            yield "unexpected or plaintext secret file"
    for label, pattern in RULES.items():
        if re.search(pattern, data):
            yield label
    if b"\0" in data:
        return
    for match in EMAIL.finditer(data):
        address = match[0].lower()
        # An upstream package deprecation notice includes its maintainer's contact.
        if path == "tools/ags/package-lock.json" and match[1].lower() == b"izs.me":
            continue
        if (re.fullmatch(NOREPLY, address) or address in (b"git@github.com", b"git@bitbucket.org")
                or match[1].lower() in (b"example.invalid", b"example.org", b"example.com", b"example.net")
                or re.fullmatch(rb"\d+\.service", match[1])):
            continue
        yield "email address"
        break


def git(*args):
    return sp.check_output(["git", *args], stderr=sp.DEVNULL)


def entries(records):
    for line in records.rstrip(b"\0").split(b"\0"):
        if line:
            header, path = line.split(b"\t", 1)
            yield header.split(), os.fsdecode(path)


def history(base):
    if git("status", "--porcelain", "--untracked-files=no"):
        sys.exit("Commit or set aside tracked changes before checking publication.")
    if git("rev-parse", "--is-shallow-repository").strip() != b"false":
        sys.exit("A complete checkout is required to check outgoing history.")
    revision = "HEAD"
    if base != "full":
        oid = git("rev-parse", "--verify", "--end-of-options", base + "^{commit}").strip()
        git("merge-base", "--is-ancestor", oid, "HEAD")
        revision = oid.decode() + "..HEAD"
    seen = set()
    for commit in git("rev-list", "--reverse", revision).splitlines():
        where = commit[:10].decode()
        yield where, None, git("cat-file", "commit", commit)
        for (_, kind, oid), path in entries(git("ls-tree", "-rz", commit)):
            if kind != b"blob":
                sys.exit("Unsupported nested repository in publication candidate.")
            if (path, oid) not in seen:
                seen.add((path, oid))
                yield where, path, git("cat-file", "blob", oid)


def tracked():
    for (mode, oid, stage), path in entries(git("ls-files", "--stage", "-z")):
        if stage != b"0" or mode == b"160000":
            sys.exit("Resolve conflicts or review nested repositories before scanning.")
        staged = git("cat-file", "blob", oid)
        yield "index " + path, path, staged
        file = Path(path)
        if file.parent.resolve() != file.parent.absolute():
            sys.exit("Review a symlinked parent directory before scanning.")
        if file.is_symlink():
            current = os.fsencode(file.readlink())
        elif file.is_file():
            current = file.read_bytes()
        else:
            continue
        if current != staged:
            yield "working tree " + path, path, current


def check(base):
    findings = Counter()
    first = {}
    contents = set()
    for where, path, data in history(base) if base else tracked():
        if b"\0" not in data:
            contents.add(data)
        if path is None:
            header, _, data = data.partition(b"\n\n")
            emails = re.findall(rb"(?m)^(?:author|committer) .* <([^>]*)>", header)
            if len(emails) != 2 or not all(re.fullmatch(NOREPLY, v) for v in emails):
                findings["non-noreply commit identity"] += 1
                first.setdefault("non-noreply commit identity", where)
        for rule in inspect(path or "", data):
            findings[rule] += 1
            first.setdefault(rule, where)

    # Keep Gitleaks independent of local ignore files and suppress matched lines.
    if contents:
        with tempfile.TemporaryDirectory() as tmp:
            result = sp.run(["gitleaks", "stdin", "--no-banner", "--redact=100"],
                            input=b"\n\n".join(sorted(contents)), cwd=tmp, capture_output=True,
                            env={"PATH": os.environ["PATH"], "HOME": tmp})
        if result.returncode == 1:
            findings["Gitleaks"] += 1
            first["Gitleaks"] = "content scan"
        elif result.returncode:
            sys.exit("Gitleaks failed to scan the candidate.")
    for rule, count in sorted(findings.items()):
        print(f"{rule} ({count}), first in {first[rule]}", file=sys.stderr)
    if findings:
        sys.exit("Privacy review required. Matched lines are suppressed.")
    print(f"Privacy checks passed for {len(contents)} distinct payloads.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--publish", metavar="BASE", help="check BASE..HEAD or 'full' for all HEAD history")
    try:
        check(parser.parse_args().publish)
    except (sp.CalledProcessError, OSError):
        sys.exit("Unable to scan all files. Check the Git base, permissions and tools.")
