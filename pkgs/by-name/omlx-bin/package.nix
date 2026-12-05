{
  lib,
  _7zz,
  coreutils,
  versionCheckHook,
  mkGitHubBinary,
}:
# The app bundles its own Python with MLX and the precompiled Metal kernels,
# which nixpkgs cannot build, and pins forks of several MLX libraries.
mkGitHubBinary {
  owner = "jundot";
  repo = "omlx";
  file = ./release.json;
  assets = version: { aarch64-darwin = "oMLX-${version}-macos26-27.dmg"; };
  versionPrefix = "v";

  # the setup hook of 7zz unpacks the APFS image
  nativeBuildInputs = [ _7zz ];
  sourceRoot = "oMLX.app";

  # Only the server is exposed, the menu bar app would start a server of its own.
  # The wrapper of the app resolves its bundle through the symlink.
  installPhase = ''
    runHook preInstall

    mkdir -p $out/libexec $out/bin
    cp -R . $out/libexec/oMLX.app
    ln -s $out/libexec/oMLX.app/Contents/MacOS/omlx-cli $out/bin/omlx

    runHook postInstall
  '';

  # keeps the bundled Python and the signatures of its libraries intact
  dontUpdateAutotoolsGnuConfigScripts = true;
  dontFixup = true;

  # the wrapper needs `realpath`, which macOS provides but the build sandbox lacks
  nativeInstallCheckInputs = [
    coreutils
    versionCheckHook
  ];
  versionCheckKeepEnvironment = [ "PATH" ];
  doInstallCheck = true;

  meta = {
    description = "LLM inference server for Apple silicon with continuous batching and SSD caching";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ mirkolenz ];
  };
}
