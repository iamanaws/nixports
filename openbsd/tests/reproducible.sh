set -euo pipefail

# Use the same install prefix for both builds. Store paths can also appear
# inside compressed manuals and affect the linker's string table layout.
work=$NIX_BUILD_TOP
for build in first second; do
    dir="$work/$build"
    "$coreutils/bin/mkdir" "$dir"
    (
        cd "$dir"
        export NIX_BUILD_TOP="$dir" TMPDIR="$dir" TMP="$dir" TEMP="$dir" TEMPDIR="$dir"
        "$@"
    )

    if [[ $build == first ]]; then
        "$nixStore" --dump "$out" > "$work/first.nar"
    else
        "$nixStore" --dump "$out" | "$cmp" "$work/first.nar" -
    fi
    "$coreutils/bin/chmod" -R u+w "$out"
    "$coreutils/bin/rm" -rf "$out"
done
"$coreutils/bin/touch" "$out"
