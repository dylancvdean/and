"""Verified, resumable acquisition of pinned model and llama.cpp files."""
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import tarfile
import tempfile
from urllib.parse import quote
from urllib.error import HTTPError
from urllib.request import Request, urlopen
import zipfile

if __package__:
    from .hardware import MODELS, RUNTIMES
else:
    from hardware import MODELS, RUNTIMES


def digest(path):
    sha = hashlib.sha256()
    with path.open("rb") as file:
        while chunk := file.read(1024 * 1024):
            sha.update(chunk)
    return sha.hexdigest()


def _stamp_path(path):
    return path.with_name(path.name + ".verified.json")


def _stamp_matches(path, size, sha):
    stamp = _stamp_path(path)
    if not stamp.is_file():
        return False
    try:
        data = json.loads(stamp.read_text(encoding="utf-8"))
        stat = path.stat()
        return (data.get("sha") == sha and data.get("size") == stat.st_size
                and data.get("mtime_ns") == stat.st_mtime_ns
                and (size is None or stat.st_size == size))
    except (OSError, ValueError, TypeError):
        return False


def _write_stamp(path, sha):
    try:
        stat = path.stat()
        _stamp_path(path).write_text(
            json.dumps({"sha": sha, "size": stat.st_size, "mtime_ns": stat.st_mtime_ns}),
            encoding="utf-8",
        )
    except OSError:
        pass


def verified(path, size, sha):
    if not path.is_file():
        return False
    if _stamp_matches(path, size, sha):
        return True
    stat = path.stat()
    ok = (size is None or stat.st_size == size) and digest(path) == sha
    if ok:
        _write_stamp(path, sha)
    return ok


def hf_cached_file(repo, revision, name):
    roots = []
    if os.environ.get("HF_HUB_CACHE"):
        roots.append(Path(os.environ["HF_HUB_CACHE"]))
    if os.environ.get("HF_HOME"):
        roots.append(Path(os.environ["HF_HOME"]) / "hub")
    roots.append(Path.home() / ".cache" / "huggingface" / "hub")
    slug = "models--" + repo.replace("/", "--")
    for base in roots:
        candidate = base / slug / "snapshots" / revision / name
        if candidate.is_file():
            return candidate
    return None


def is_model_cached(cache, key):
    asset = MODELS.get(key)
    if not asset:
        return False
    repo, revision, files = asset["repo"], asset["revision"], asset["files"]
    root = cache / "models" / key / revision
    weights = [(n, s) for n, (s, _) in files.items() if n.endswith((".safetensors", ".gguf"))]
    checked = weights or [(n, s) for n, (s, _) in files.items()]
    for name, size in checked:
        local = root / name
        if local.is_file() and (size is None or local.stat().st_size == size):
            continue
        hf = hf_cached_file(repo, revision, name)
        if hf and (size is None or hf.stat().st_size == size):
            continue
        return False
    return True


def fetch(url, destination, size, sha, progress=lambda received, total: None, hf_source=None):
    if verified(destination, size, sha):
        return destination
    destination.parent.mkdir(parents=True, exist_ok=True)
    if hf_source is not None and verified(hf_source, size, sha):
        try:
            destination.unlink(missing_ok=True)
            destination.symlink_to(hf_source.resolve())
            _write_stamp(destination, sha)
            return destination
        except OSError:
            pass
    part = destination.with_name(destination.name + ".partial")
    if not verified(part, size, sha):
        offset = part.stat().st_size if part.is_file() else 0
        if size is not None and offset >= size:
            part.unlink(missing_ok=True)
            offset = 0
        request = Request(url, headers={"Range": f"bytes={offset}-"} if offset else {})
        try:
            reply = urlopen(request, timeout=30)
        except HTTPError as exc:
            if exc.code != 416 or not offset:
                raise
            part.unlink(missing_ok=True)
            return fetch(url, destination, size, sha, progress)
        with reply:
            if reply.status == 206:
                range_header = re.fullmatch(r"bytes (\d+)-(\d+)/(\d+|\*)", reply.headers.get("Content-Range", ""))
                if not range_header or int(range_header[1]) != offset:
                    raise OSError("Server returned an invalid resume offset")
            elif reply.status == 200:
                offset = 0
            else:
                raise OSError(f"Unexpected download status {reply.status}")
            length = reply.headers.get("Content-Length")
            total = size if size is not None else offset + int(length) if length else None
            with part.open("ab" if offset else "wb") as file:
                progress(offset, total)
                while chunk := reply.read(1024 * 1024):
                    offset += len(chunk)
                    if total is not None and offset > total:
                        raise OSError("Server exceeded the expected download length")
                    file.write(chunk)
                    progress(offset, total)
        if total is not None and offset < total:
            raise OSError(f"Incomplete download: {destination.name}; run again to resume")
        if not verified(part, size, sha):
            part.unlink(missing_ok=True)
            raise OSError(f"Checksum mismatch: {destination.name}")
    part.replace(destination)
    progress(destination.stat().st_size, size)
    return destination


def model(cache, key, publish):
    asset = MODELS[key]
    repo, revision, files = asset["repo"], asset["revision"], asset["files"]
    root = cache / "models" / key / revision
    done = 0
    total = sum(size for size, _ in files.values())
    for name, (size, sha) in files.items():
        publish(f"Checking {repo}: {name}", done, total)
        hf = hf_cached_file(repo, revision, name)
        fetch(f"https://huggingface.co/{repo}/resolve/{revision}/{quote(name)}", root / name,
              size, sha, lambda n, _: publish(f"Downloading {repo}: {name}", done + n, total),
              hf_source=hf)
        done += size
        publish(f"Verified {repo}: {name}", done, total)
    weights = sorted(root / name for name in files if name.endswith(".gguf"))
    return weights[0] if weights else root


def unpack(archive, directory):
    if archive.suffix == ".zip":
        with zipfile.ZipFile(archive) as package:
            for member in package.infolist():
                parts = PurePosixPath(member.filename.replace("\\", "/")).parts
                if not parts or not (directory.joinpath(*parts)).resolve().is_relative_to(directory.resolve()):
                    raise OSError("Invalid runtime archive path")
                if any(p in ("..", "/") or ":" in p for p in parts):
                    raise OSError("Invalid runtime archive path")
                package.extract(member, directory)
    else:
        with tarfile.open(archive) as package:
            package.extractall(directory, filter="data")


def runtime(cache, host, backend, override, publish):
    executable = "llama-server.exe" if host.os == "windows" else "llama-server"
    if override:
        path = shutil.which(override)
        if not path:
            raise OSError(f"Cannot find llama-server override: {override}")
        return Path(path).resolve(), ()
    key = f"{host.os}/{host.arch}/{backend}"
    if key not in RUNTIMES["assets"]:
        raise OSError(f"No pinned llama.cpp build for {key}; use --llama-server PATH")
    release = RUNTIMES["release"]
    root = cache / "runtimes" / release / key
    if not (root / ".installed").is_file():
        root.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=root.parent) as staging:
            target = Path(staging) / "runtime"
            target.mkdir()
            for name, sha in RUNTIMES["assets"][key].items():
                archive = fetch(f"https://github.com/ggml-org/llama.cpp/releases/download/{release}/{name}",
                                cache / "archives" / release / name, None, sha,
                                lambda n, total: publish(f"Downloading runtime: {name}", n, total))
                publish(f"Unpacking runtime: {name}", 0, None)
                unpack(archive, target)
            if not list(target.rglob(executable)):
                raise OSError("Runtime archive did not contain llama-server")
            (target / ".installed").touch()
            if not root.exists():
                target.rename(root)
    binary = next(root.rglob(executable))
    libraries = tuple(sorted({binary.parent, *(p.parent for p in root.rglob("*")
                             if ".so" in p.name or p.suffix.lower() == ".dll")}))
    return binary, libraries
