# Creates the SVG icons of the Touch Bar's personal keys from images, text and
# glyphs, see `touchbar.nix`.
# https://github.com/kaiT2en/KaiT2en-Fedora/tree/main/apps/t2-dfr-creator
{
  lib,
  kait2en,
  python3Packages,
  fontconfig,
  gobject-introspection,
  gtk4,
  libadwaita,
  librsvg,
  potrace,
  systemd,
  wrapGAppsHook4,
}:
python3Packages.buildPythonApplication (finalAttrs: {
  pname = "kait2en-dfr-creator";
  version = "0.1.16";
  pyproject = false;

  src = kait2en.fetchSource {
    rev = "1a4aa1c14ac179f43d55f5c8bbe926db051066f5";
    hash = "sha256-SeuRnN0FPD1deabhA+6DQczxh74J1CSuhri0tLweBY8=";
    root = "apps/t2-dfr-creator";
  };

  sourceRoot = "${finalAttrs.src.name}/${finalAttrs.src.root}";

  nativeBuildInputs = [
    gobject-introspection
    wrapGAppsHook4
  ];
  buildInputs = [
    gtk4
    libadwaita
  ];
  dependencies = with python3Packages; [
    pillow
    pygobject3
  ];

  # The package lives in site-packages. The daemon runs as a system unit here,
  # which the user restarts through the panel unit and its polkit rule.
  postPatch = ''
    substituteInPlace t2-dfr-creator \
      --replace-fail 'sys.path.insert(0, "/usr/local/share/t2-dfr-creator")' ""
    substituteInPlace org.t2dfrcreator.gtk.desktop \
      --replace-fail /usr/local/bin/ ""
    substituteInPlace dfr_studio/creator.py \
      --replace-fail '"--user", "restart", "kait2en-touchbar"' '"--user", "restart", "kait2en-touchbar-panel"'
  '';

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm444 -t $out/${python3Packages.python.sitePackages}/dfr_studio dfr_studio/*.py
    install -Dm555 -t $out/bin t2-dfr-creator
    install -Dm444 -t $out/share/applications org.t2dfrcreator.gtk.desktop
    install -Dm444 -t $out/share/icons/hicolor/scalable/apps org.t2dfrcreator.gtk.svg
    ${kait2en.installLicenses finalAttrs}

    runHook postInstall
  '';

  # It vectorizes with potrace, previews with rsvg-convert, finds and installs
  # fonts with fontconfig, and restarts the Touch Bar with systemctl.
  dontWrapGApps = true;
  preFixup = ''
    makeWrapperArgs+=(
      "''${gappsWrapperArgs[@]}"
      --prefix PATH : ${
        lib.makeBinPath [
          fontconfig
          librsvg
          potrace
          systemd
        ]
      }
    )
  '';

  pythonImportsCheck = [ "dfr_studio.vectorize" ];

  meta = kait2en.commonMeta // {
    description = "Icon creator for the personal keys of the Apple T2 Touch Bar";
    mainProgram = "t2-dfr-creator";
  };
})
