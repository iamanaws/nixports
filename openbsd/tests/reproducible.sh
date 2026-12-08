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

    for output in ${outputs:-out}; do
        path=${!output}
        if [[ $build == first ]]; then
            "$nixStore" --dump "$path" > "$work/$output.nar"
        else
            "$nixStore" --dump "$path" | "$cmp" "$work/$output.nar" -
        fi
        "$coreutils/bin/chmod" -R u+w "$path"
        "$coreutils/bin/rm" -rf "$path"
    done
done
for output in ${outputs:-out}; do
    "$coreutils/bin/touch" "${!output}"
done
