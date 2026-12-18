{
  configurations.nixos.macbook-161.module = {
    custom.user.login = "mlenz";
    users.groups.mlenz.gid = 1000;
    users.users = {
      root.hashedPasswordFile = "/etc/nixos/secrets/root.passwd";
      mlenz = {
        uid = 1000;
        hashedPasswordFile = "/etc/nixos/secrets/mlenz.passwd";
      };
    };
  };
}
