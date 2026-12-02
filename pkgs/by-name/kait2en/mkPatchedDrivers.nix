# In-tree drivers upstream rebuilds with one of its patch series under
# `patches/runtime`. Only these are rebuilt, the kernel stays the cached one,
# and `updates` shadows the in-tree ones. The drivers come out of the kernel's
# own source.
{
  lib,
  kait2en,
}:
lib.extendMkDerivation {
  constructDrv = kait2en.mkKbuild;
  excludeDrvArgNames = [
    "fuzzedPatches"
    "skippedPatches"
    "sources"
  ];
  extendDrvArgs =
    finalAttrs:
    {
      # Its `root` is the patch series.
      src,
      # Patches of the series mapped to whether to skip them, such as those the
      # pinned kernel or userspace makes unnecessary. Each must stay in the series.
      skippedPatches ? { },
      # Patches mapped to the fuzz their hunks were reviewed to land correctly
      # with on the pinned kernel. Every other patch applies without fuzz.
      fuzzedPatches ? { },
      # The Kbuild directories to build.
      drivers,
      # Further parts of the kernel source the drivers include.
      sources ? [ ],
      postPatch ? "",
      passthru ? { },
      ...
    }:
    let
      inherit (finalAttrs.passthru) kernel;
      patches = "${src}/${src.root}";
      members = map (dir: "linux-${kernel.version}/${dir}") (drivers ++ sources);
    in
    {
      unpackPhase = ''
        runHook preUnpack

        tar -xf ${kernel.src} ${lib.escapeShellArgs members}
        cd linux-${kernel.version}
        # Trace headers name their directory relative to this one of the kernel tree.
        mkdir -p include/trace
        appendToVar makeFlags "KCFLAGS=-I$PWD/include/trace"

        runHook postUnpack
      '';

      # Like upstream, a patch already in the kernel is skipped. The forward check
      # comes first, since `--batch` flips a reverse run of an unapplied patch.
      # Without fuzz, a patch the kernel drifted under fails rather than landing
      # in the wrong place, and a reviewed fuzz that became unnecessary fails too.
      postPatch = ''
        ${lib.toShellVar "skipped" skippedPatches}
        ${lib.toShellVar "fuzz" fuzzedPatches}

        applies() {
          patch -p1 --dry-run --batch "$@" < "$file" > /dev/null
        }

        while IFS= read -r entry || [ -n "$entry" ]; do
          case "$entry" in "" | "#"*) continue ;; esac

          file="${patches}/$entry"
          reviewed=''${fuzz[$entry]:-}

          if [ -n "''${skipped[$entry]:-}" ]; then
            echo "skipping $entry"
          elif applies --forward --fuzz=0; then
            if [ -n "$reviewed" ]; then
              echo "$entry no longer needs its fuzzedPatches entry" >&2
              exit 1
            fi

            patch -p1 --batch --forward --fuzz=0 --no-backup-if-mismatch < "$file"
          elif [ -n "$reviewed" ] && applies --forward --fuzz="$reviewed"; then
            patch -p1 --batch --forward --fuzz="$reviewed" --no-backup-if-mismatch < "$file"
          elif applies --reverse --fuzz=0; then
            echo "$entry is already present in ${kernel.version}"
          else
            echo "$entry does not apply to ${kernel.version}" >&2
            exit 1
          fi

          unset "skipped[$entry]" "fuzz[$entry]"
        done < "${patches}/series"

        for left in "''${!skipped[@]}" "''${!fuzz[@]}"; do
          echo "$left left the upstream series, see .agents/skills/kait2en/SKILL.md" >&2
          exit 1
        done
      ''
      + postPatch;

      # Read by `kait2en.upstream-check`.
      passthru = passthru // {
        inherit skippedPatches;
      };
    };
}
