{
  configurations.nixos.macpro.module = {
    # Logs corrected and uncorrected ECC memory errors.
    hardware.rasdaemon.enable = true;

    boot.initrd.availableKernelModules = [
      "uhci_hcd"
      "ehci_pci"
      "ahci"
      "usb_storage"
      "usbhid"
      "sd_mod"
      "sr_mod"
      # Shows the passphrase prompt on a connected display.
      "radeon"
    ];
  };
}
