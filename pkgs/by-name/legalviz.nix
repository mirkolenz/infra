{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  nix-update-script,
}:
# the cli of legalviz.eu, which is the only command line client for EUR-Lex that
# exists: it resolves references to CELEX, downloads the Formex source and hands back
# structured json in any of the 24 official languages.
# Upstream publishes it to npm as a subset of the backend, but without a lockfile,
# so it is built from the backend here, which ships `eurlex` as an alias as well.
buildNpmPackage (finalAttrs: {
  pname = "legalviz";
  version = "fulltext-2026-12-05.01-unstable-2026-12-22";

  src = fetchFromGitHub {
    owner = "maastrichtlawtech";
    repo = "legalviz.eu";
    rev = "3b3c6a592bd06fcfc47a0c56ba6038d7520caa5d";
    hash = "sha256-XG3KD3tVaJPIls4817WSlOfzF3ys4JEWdrURvIuMpyY=";
  };

  sourceRoot = "${finalAttrs.src.name}/backend";

  npmDepsHash = "sha256-KEmjvMd7IyQxQB7u8yANwpuIDrcibS0wFCZyn+zjSGo=";

  # the package is the api server as well as the cli, so it pulls a browser driver in
  # that neither half needs at install time
  env.PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";

  dontNpmBuild = true;

  # node-gyp leaves its intermediates next to the addon, and the Makefile and
  # config.gypi in there spell out the python and npm-deps store paths, which pins a
  # full build toolchain into the runtime closure. Only the compiled addon is loaded.
  postInstall = ''
    build=$out/lib/node_modules/legalviz-backend/node_modules/better-sqlite3/build
    addon=$(mktemp -d)/better_sqlite3.node
    mv "$build/Release/better_sqlite3.node" "$addon"
    rm -rf "$build"
    mkdir -p "$build/Release"
    mv "$addon" "$build/Release/better_sqlite3.node"
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--version=branch" ];
  };

  # the cli reports the npm version, which differs from the release tags
  # the package version is derived from, so check that it runs at all instead
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    $out/bin/legalviz --help > /dev/null

    runHook postInstallCheck
  '';

  __structuredAttrs = true;

  meta = {
    description = "Command line client for EU legislation, resolving references to CELEX and returning structured JSON";
    homepage = "https://legalviz.eu";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ mirkolenz ];
    mainProgram = "legalviz";
  };
})
