# A copy of bash signed with a local certificate, which runs the launchd jobs that need Full Disk Access.
# Unlike for the ad-hoc signed store paths, the access granted to it once survives rebuilds.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.fullDiskAccess;
  dir = "/private/var/lib/full-disk-access";
  cert = "${dir}/cert.pem";
  key = "${dir}/key.pem";
  openssl = lib.getExe pkgs.openssl;
  identifier = "${config.launchd.labelPrefix}.full-disk-access";
in
{
  options.custom.fullDiskAccess = {
    enable = lib.mkEnableOption "the signed shell for launchd jobs that need Full Disk Access";

    shell = lib.mkOption {
      type = lib.types.str;
      # named for the list of System Settings, which shows the file name
      default = "${dir}/nixos-bash";
      readOnly = true;
      description = "The shell that runs the scripts of the launchd jobs, Full Disk Access has to be granted to it once.";
    };
  };

  config.system.activationScripts.postActivation.text = lib.mkIf cfg.enable ''
    install -d -m 0755 ${dir}

    # only a missing or expired certificate is replaced, since a new one requires granting Full Disk Access again
    if ! ${openssl} x509 -in ${cert} -noout -checkend 0 > /dev/null 2>&1; then
      # RSA is the only key type that both rcodesign and the code signing of macOS support,
      # the end date is the X.509 value for no expiration.
      ${openssl} req -x509 -newkey rsa:4096 -noenc -keyout ${key} -out ${cert} -subj /CN=${identifier} \
        -addext basicConstraints=critical,CA:FALSE -addext keyUsage=critical,digitalSignature \
        -addext extendedKeyUsage=critical,codeSigning -not_after 99991231235959Z
      echo "full-disk-access: created a signing certificate, grant Full Disk Access to ${cfg.shell}" >&2
    fi

    # replaced atomically, so running jobs keep their copy,
    # readable to select it in System Settings, but only root may execute it and use its access
    ${lib.getExe pkgs.rcodesign} sign --pem-file ${key} --pem-file ${cert} --timestamp-url none \
      --binary-identifier ${identifier} ${lib.getExe pkgs.bash} ${cfg.shell}.new > /dev/null
    chmod 0744 ${cfg.shell}.new
    mv -f ${cfg.shell}.new ${cfg.shell}
  '';
}
