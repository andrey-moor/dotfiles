# modules/nixos/base.nix -- baseline every NixOS host in this flake gets
#
# Users, SSH, tailnet, firewall, nix settings, refresh-on-start. The desktop
# lives in the sibling modules, the hardware and the disk in the host.

{
  config,
  pkgs,
  user,
  ...
}:

{
  # The one local account. home-manager's NixOS module reads and writes
  # `users.users.<name>`, so this entry is mandatory.
  # sudo asks for this user's password, the NixOS default. The host sets the
  # password (hashedPasswordFile). The password is not a boundary between
  # this user and root. Any process running as this user can become root
  # without it: through the docker group (rootful Docker,
  # ./containers.nix), and as a trusted Nix user (nix.settings below). The
  # sudo password only stops a person who does not know it at the keyboard
  # or the lock screen. system.autoUpgrade below also runs as root whatever
  # the GitHub main branch says.
  users.users.${user} = {
    isNormalUser = true;
    uid = 1000;
    description = "Andrey Moor";
    extraGroups = [
      "wheel"
      "video"
      "input"
    ];
    # Same public half the fleet already uses; the private key lives in
    # 1Password (see home/shell/onepassword.nix, ~/.ssh/1p_personal.pub).
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICdtwwW6A7j8vesJzYxp06VugC0Go+q1rBCbTXbCzSfs"
    ];
  };

  services.openssh = {
    enable = true;
    # Keys only, and that has to be said twice. PasswordAuthentication = false
    # alone leaves keyboard-interactive on, which hands the login to PAM and
    # its password prompt. With this off, sshd never consults PAM for
    # authentication.
    settings.KbdInteractiveAuthentication = false;
    # The module opens port 22 on every interface by default, which would make
    # the firewall below decoration. Who can reach sshd is decided there, not
    # here.
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # Reliable DNS. The DHCP-provided LAN resolvers intermittently fail to answer
  # (cold lookups measured up to 5 s while systemd-resolved waits to fail over,
  # 2026-09-02). Public resolvers answer in ~65 ms; resolved caches; Tailscale keeps MagicDNS via split DNS.
  networking.nameservers = [
    "1.1.1.1"
    "8.8.8.8"
  ];
  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNSSEC = "false";
      # DNS-over-TLS: one TCP session per resolver instead of parallel UDP
      # queries. With plain UDP, resolved's A+AAAA pair stalled ~5 s about once
      # in 30 lookups (second reply lost/mishandled). Direct UDP bursts to the resolver
      # never stalled, so it is resolved-side, and TLS sidesteps it.
      DNSOverTLS = "opportunistic"; # TLS preferred; plain fallback so a TLS hiccup is never a full outage
      LLMNR = "false";
      FallbackDNS = [
        "9.9.9.9"
        "1.0.0.1"
      ];
    };
  };

  services.tailscale.enable = true;

  # Default deny at the edge. sshd is reachable over the tailnet. wayvnc
  # listens on loopback only and is reached through an ssh tunnel.
  # A host opens port 22 on another interface only by declaring that itself.
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    # Required for Tailscale's exit-node/subnet routing to survive rp_filter.
    checkReversePath = "loose";
  };

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      user
    ];
  };

  # Refresh-on-start instead of a scheduled keep-alive: `persistent` makes the
  # timer fire at boot when a run was missed, so a machine that was off at
  # the scheduled time still upgrades.
  system.autoUpgrade = {
    enable = true;
    # Follows the hostname so every host upgrades to its own configuration.
    flake = "github:andrey-moor/dotfiles#${config.networking.hostName}";
    flags = [ ];
    allowReboot = false;
    persistent = true;
    dates = "daily";
  };

  time.timeZone = "America/Los_Angeles";
  i18n.defaultLocale = "en_US.UTF-8";

  # git ships as a plain package on purpose: `programs.git.enable` would make
  # /etc/gitconfig a read-only store symlink.
  environment.systemPackages = with pkgs; [
    git
    vim
    curl
  ];
}
