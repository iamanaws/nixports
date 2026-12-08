"""Install the files from port-make print-plist into their Nix outputs."""

import os
import shutil
import sys
from pathlib import Path


def install(stage, outputs):
    claimed = {}
    for name in outputs:
        destination = Path(os.environ[name])
        in_prefix = False
        for line in (stage / f"{name}.plist").read_text().splitlines():
            directive, _, value = line.partition(" ")
            if directive == "@cwd":
                if value != "/usr/local":
                    raise ValueError(f"unsupported packing-list prefix: {value}")
                in_prefix = True
                continue
            if directive in {"@name", "@version", "@comment", "@arch", "@conflict", "@pkgpath", "+DESC"}:
                continue
            if directive in {"@bin", "@lib", "@static-lib", "@man", "@info", "@file"}:
                path = value
            elif not line.startswith(("@", "+")):
                path = line
            else:
                raise ValueError(f"unsupported packing-list directive: {line}")
            if not in_prefix or not path or path.startswith("/") or ".." in Path(path).parts:
                raise ValueError(f"invalid packing-list path: {path!r}")
            target = destination / path
            if path.endswith("/"):
                target.mkdir(parents=True, exist_ok=True)
                continue
            if path in claimed:
                raise ValueError(f"{path} belongs to both {claimed[path]} and {name}")
            claimed[path] = name
            sources = [stage / output / path for output in outputs]
            matches = [src for src in sources if src.is_file() or src.is_symlink()]
            if len(matches) != 1:
                raise ValueError(f"expected one installed {path} for {name}, found {matches}")
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(matches[0], target)


if __name__ == "__main__":
    install(Path(sys.argv[1]), sys.argv[2:])
