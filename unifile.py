#!/usr/bin/env python3
import os
import sys
from pathlib import Path

def get_repo_relative_path(file_path: Path) -> str:
    resolved = file_path.resolve()
    for parent in [resolved.parent, *resolved.parents]:
        if (parent / ".git").exists():
            rel = resolved.relative_to(parent.parent)
            return f"/{rel.as_posix()}"
    return str(resolved)

def main():
    if len(sys.argv) < 2:
        print("No files provided.", file=sys.stderr)
        sys.exit(1)

    # Expand ~ and ensure the output directory exists
    out_dir = Path("~/tmp").expanduser()
    out_dir.mkdir(parents=True, exist_ok=True)

    output_file = out_dir / "yazi_packed_context.txt"
    path_list_file = out_dir / "yazi_selected_paths.txt"

    paths = [Path(p) for p in sys.argv[1:] if os.path.isfile(p)]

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

