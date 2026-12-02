{
  lib,
  makeBinaryWrapper,
  versionCheckHook,
  mkGitHubBinary,
}:
# The release bundles the engine with its precompiled Metal kernels,
# which nixpkgs cannot build, and its own Python for the server.
mkGitHubBinary {
  owner = "incoai";
  repo = "splash";
  file = ./release.json;
  assets = version: { aarch64-darwin = "splash-${version}-arm64-macos26.tar.gz"; };

  nativeBuildInputs = [ makeBinaryWrapper ];

  # mirrors the launcher of the Homebrew formula
  installPhase = ''
    runHook preInstall

    mkdir -p $out/libexec
    cp -R . $out/libexec/splash
    makeWrapper $out/libexec/splash/python/bin/python3 $out/bin/splash \
      --add-flags "-u $out/libexec/splash/install/launcher.py" \
      --set PYTHONDONTWRITEBYTECODE 1
    installShellCompletion --cmd splash \
      --bash install/completions/splash.bash \
      --fish install/completions/splash.fish \
      --zsh install/completions/_splash

    runHook postInstall
  '';

  # keeps the bundled Python and the signature of the engine intact
  dontFixup = true;

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "Local LLM inference engine for Apple silicon with speculative decoding";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ mirkolenz ];
  };
}
