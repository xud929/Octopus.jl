"""Public documents, portable heading references and reproducible inventory."""
import collections
import hashlib
import io
import posixpath
import re
import subprocess
import tarfile
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
BASE = "9276e1193ec95666096aad17feef7c8fc8433466"
LEDGER = "157e138387393d3856429f158133a22b75fbce03"


def git(*args, root=ROOT, binary=False):
    result = subprocess.check_output(["git", "--no-optional-locks", *args], cwd=root)
    return result if binary else result.decode().rstrip("\n")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(data):
    return hashlib.sha256(data.encode() if isinstance(data, str) else data).hexdigest()


def tracked():
    files = git("ls-files", "-z").split("\0")[:-1]
    require(not any(f.startswith("local/") for f in files), "private files staged or tracked")
    return frozenset(files)


def read(path):
    file = ROOT / path
    require(file.resolve() == file and file.is_file(), f"missing or redirected file {path}")
    return file.read_text()


def markdown(rev=None):
    if rev is None:
        return {p: read(p) for p in sorted(tracked()) if p.endswith(".md")}
    data = git("archive", rev, "*.md", binary=True)
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        return {f.name: archive.extractfile(f).read().decode() for f in archive if f.isfile()}


def slug(title):
    clean = re.sub(r"\[([^]]+)\]\([^)]+\)", r"\1", title).strip().lower()
    return re.sub(r"[^\w -]", "", clean).replace(" ", "-")


def prose(text):
    fence = ""
    for line, s in enumerate(text.splitlines(), 1):
        if fence:
            if re.fullmatch(r" {0,3}" + fence + fence[0] + r"*\s*", s):
                fence = ""
        elif m := re.match(r" {0,3}([~]{3,}|[\x60]{3,})", s):
            fence = m[1]
        else:
            yield line, s


def headings(text):
    seen = collections.Counter()
    for line, s in prose(text):
        if m := re.match(r" {0,3}(#{1,6})\s+(.+)", s):
            title = m[2].strip()
            key = slug(title)
            suffix = seen[key]
            seen[key] += 1
            yield line, len(m[1]), title, key + (f"-{suffix}" if suffix else "")


LEGACY = {"docs/history/todo_ledger_archive.md", "docs/history/comprehensive_audit_2026_10_18.md"}


def links(path, text):
    for line, s in prose(text):
        s = re.sub(r"`[^`]*`", "", s)
        for target in re.findall(r"\]\(([^)\s]+)\)", s):
            if re.match(r"(?:[a-z]+:|//)", target):
                continue
            file, _, fragment = unquote(target).partition("#")
            dest = posixpath.normpath(posixpath.join(posixpath.dirname(path), file)) if file else path
            yield line, dest, fragment


def references(docs, files):
    anchors = {
        p: {h[3] for h in headings(t)} | set(re.findall(r'<a id="([^"]+)"', t)) for p, t in docs.items()
    }
    paths = set(files)
    for p in files:
        paths.update(map(str, Path(p).parents))
    for path, text in docs.items():
        for line, dest, anchor in links(path, text):
            kind = "links"
            if path in LEGACY and dest not in paths and dest.startswith("docs/history/"):
                dest = dest.replace("docs/history/", "docs/", 1)
                kind = "legacy"
            if dest not in paths or (
                anchor
                and dest in docs
                and anchor not in anchors[dest]
                and not re.fullmatch(r"L\d+(-L\d+)?", anchor)
            ):
                kind = "broken"
            yield kind, path, line, dest, anchor


def inspect(docs, files):
    refs = list(references(docs, files))
    incoming = collections.Counter(r[3] for r in refs)
    broken = [r for r in refs if r[0] == "broken"]
    summary = dict(
        documents=len(docs),
        headings=sum(1 for t in docs.values() for _ in headings(t)),
        legacy=sum(r[0] == "legacy" for r in refs),
        references=sum(incoming.values()),
        unresolved=len(broken),
        incoming_lessons=incoming["docs/experiences.md"],
    )
    return summary, broken


if __name__ == "__main__":
    docs = markdown(BASE)
    files = git("ls-tree", "-r", "--name-only", BASE).splitlines()
    summary, broken = inspect(docs, files)
    print(summary)
    for b in broken:
        print(*b)
