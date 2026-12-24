{
  lib,
  makeWrapper,
  runCommand,
}:
# Reuse the cached Python entry points with a different runtime environment.
{
  package,
  upstreamOverrides ? { },
  runtimeOverrides ? { },
  extraPackages ? [ ],
}:
lib.makeOverridable (
  args:
  let
    # Forward package overrides such as nixpkgs-reviewFull's feature flags to both variants.
    sharedOverrides = lib.removeAttrs args (lib.attrNames runtimeOverrides);
    cached = package.override (sharedOverrides // upstreamOverrides);
    configured = package.override args;
  in
  runCommand cached.name
    {
      inherit (configured)
        meta
        passthru
        pname
        version
        propagatedBuildInputs
        ;
      nativeBuildInputs = [ makeWrapper ];
      runtimePath = lib.makeBinPath (extraPackages ++ configured.propagatedBuildInputs);
    }
    ''
      for program in ${cached}/bin/*; do
        name=''${program##*/}
        makeWrapper "${cached}/bin/.$name-wrapped" "$out/bin/$name" \
          --prefix PATH : "$out/bin:$runtimePath" \
          --set PYTHONNOUSERSITE true \
          ${lib.escapeShellArgs (configured.makeWrapperArgs or [ ])}
      done

      if [ -d ${cached}/share ]; then
        ln -s ${cached}/share "$out/share"
      fi
    ''
) runtimeOverrides
