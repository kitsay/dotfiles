#!/usr/bin/env python3
import sys
from pathlib import Path

IGNORE_DIRS = {".git", "node_modules", "__pycache__", ".venv", "venv"}

def get_repo_relative_path(file_path: Path) -> str:
    resolved = file_path.resolve()
    for parent in [resolved.parent, *resolved.parents]:
        if (parent / ".git").exists():
            rel = resolved.relative_to(parent.parent)
            return f"/{rel.as_posix()}"
    return str(resolved)

def collect_files(args: list[str]) -> list[Path]:
    collected = []
    seen = set()

    for arg in args:
        path = Path(arg)
        if not path.exists():
            continue

        if path.is_file():
            candidates = [path]
        elif path.is_dir():
            candidates = sorted(p for p in path.rglob("*") if p.is_file())
        else:
            continue

        for file_path in candidates:
            # Skip files inside ignored directories
            if any(part in IGNORE_DIRS for part in file_path.parts):
                continue

            resolved = file_path.resolve()
            if resolved not in seen:
                seen.add(resolved)
                collected.append(file_path)

    return collected

def main():
    if len(sys.argv) < 2:
        print("No files or directories provided.", file=sys.stderr)
        sys.exit(1)

    out_dir = Path("~/tmp").expanduser()
    out_dir.mkdir(parents=True, exist_ok=True)

    output_file = out_dir / "copy.txt"
    path_list_file = out_dir / "file_list.txt"

    paths = collect_files(sys.argv[1:])

    with path_list_file.open("w", encoding="utf-8") as pf:
        for p in paths:
            pf.write(f"{p.resolve()}\n")

    blocks = []
    for p in paths:
        header_path = get_repo_relative_path(p)
        try:
            content = p.read_text(encoding="utf-8")
            blocks.append(f"# file: {header_path}\n\n{content.rstrip()}\n")
        except UnicodeDecodeError:
            blocks.append(f"# file: {header_path}\n\n[Skipped binary or non-UTF-8 file]\n")

    output_file.write_text("\n".join(blocks), encoding="utf-8")
    print(f"Saved paths to: {path_list_file}")
    print(f"Packed {len(paths)} files into: {output_file}")

if __name__ == "__main__":
    main()

