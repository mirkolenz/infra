{ lib, runCommandCC }:
runCommandCC "unmetered-network"
  {
    meta = {
      description = "Check that the network is usable, not metered and not in Low Data Mode";
      mainProgram = "unmetered-network";
      platforms = lib.platforms.darwin;
    };
  }
  ''
    mkdir -p $out/bin
    $CC -std=c17 -O2 -Wall -Wextra -framework Network -o $out/bin/unmetered-network ${./unmetered-network.c}
  ''
