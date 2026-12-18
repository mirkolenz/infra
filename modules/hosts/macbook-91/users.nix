{
  configurations.nixos.macbook-91.module = {
    custom.user.login = "mirko";
    custom.children.users = {
      mila = {
        description = "Mila Lenz";
        uid = 1001;
      };
      levi = {
        description = "Levi Lenz";
        uid = 1002;
      };
    };

    users.groups.mirko.gid = 1000;
    users.users = {
      root.hashedPasswordFile = "/etc/nixos/secrets/root.passwd";
      mirko = {
        uid = 1000;
        hashedPasswordFile = "/etc/nixos/secrets/mirko.passwd";
      };
      mila.hashedPasswordFile = "/etc/nixos/secrets/mila.passwd";
      levi.hashedPasswordFile = "/etc/nixos/secrets/levi.passwd";
    };
  };
}
