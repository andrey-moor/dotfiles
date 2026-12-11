# Fails when the Firefox policies of a workstation Mac (home/apps/firefox.nix)
# break one of their promises. `nix flake check` runs it as
# checks.<system>.firefox.
#
# For behemoth and the newmac fixture it fails when:
#   * the org.mozilla.firefox domain lacks EnterprisePoliciesEnabled
#   * home-manager would install a Firefox package, declare a profile, or
#     write a file under ~/Library/Application Support/Firefox or Mozilla.
#     The existing profile must stay untouched
#   * DNS over HTTPS is not off and locked
#   * telemetry or studies are not disabled
#   * an add-on other than uBlock Origin, 1Password and Kagi Privacy Pass is
#     force-installed, or one of them lacks private_browsing or an addons.mozilla.org install_url
#   * a Preferences key has none of the prefixes Firefox accepts
# It also fails when the server fixture has the Firefox domain.
#
# No check here proves that Firefox applies the policies. Only about:policies
# on a real Mac does.
{
  lib,
  self,
  fixtures,
}:
let
  domain = "org.mozilla.firefox.plist";

  # The add-ons the owner chose, by id.
  allowedAddons = [
    "uBlock0@raymondhill.net"
    "{d634138d-c276-4fc8-924b-40a0ea21d284}"
    "privacypass@kagi.com"
  ];

  # The Preferences policy's allowedPrefixes, copied from
  # browser/components/enterprisepolicies/Policies.sys.mjs of Firefox 162.0.1
  # (github.com/mozilla-firefox/firefox, release branch). A pref outside them
  # is refused and shows on the Errors tab of about:policies.
  allowedPrefixes = [
    "accessibility."
    "alerts."
    "app.update."
    "browser."
    "datareporting.policy."
    "devtools."
    "dom."
    "extensions."
    "general.autoScroll"
    "general.smoothScroll"
    "geo."
    "gfx."
    "identity.fxaccounts.toolbar."
    "intl."
    "keyword.enabled"
    "layers."
    "layout."
    "mathml.disabled"
    "media."
    "network."
    "pdfjs."
    "places."
    "pref."
    "print."
    "privacy.baselineFingerprintingProtection"
    "privacy.fingerprintingProtection"
    "privacy.globalprivacycontrol.enabled"
    "privacy.userContext.enabled"
    "privacy.userContext.ui.enabled"
    "sidebar."
    "signon."
    "spellchecker."
    "svg.context-properties.content.enabled"
    "svg.disabled"
    "toolkit.legacyUserProfileCustomizations.stylesheets"
    "ui."
    "webgl.disabled"
    "webgl.force-enabled"
    "widget."
    "xpinstall.enabled"
    "xpinstall.whitelist.required"
  ];

  # Folders home-manager must not write into. Firefox's profiles live in the
  # first, 1Password's native messaging manifest in the second.
  guardedFolders = [
    "Library/Application Support/Firefox"
    "Library/Application Support/Mozilla"
  ];

  homeOf =
    configuration: configuration.config.home-manager.users.${configuration.config.system.primaryUser};

  failuresFor =
    name: configuration:
    let
      hm = homeOf configuration;
      policies = hm.targets.darwin.defaults.${domain} or { };
      addons = policies.ExtensionSettings or { };
      forced = lib.attrNames (
        lib.filterAttrs (_: a: (a.installation_mode or "") == "force_installed") addons
      );
      halfDeclared = lib.attrNames (
        lib.filterAttrs (
          _: a:
          (a.installation_mode or "") == "force_installed"
          && (
            (a.private_browsing or false) != true
            || !lib.hasPrefix "https://addons.mozilla.org/" (a.install_url or "")
          )
        ) addons
      );
      doh = policies.DNSOverHTTPS or { };
      prefs = lib.attrNames (policies.Preferences or { });
      refused = lib.filter (pref: !lib.any (prefix: lib.hasPrefix prefix pref) allowedPrefixes) prefs;
      firefoxPackages = lib.filter (n: lib.hasInfix "firefox" (lib.toLower n)) (
        map lib.getName hm.home.packages
      );
      guardedFiles = lib.filter (target: lib.any (folder: lib.hasPrefix folder target) guardedFolders) (
        map (file: file.target) (lib.filter (file: file.enable) (lib.attrValues hm.home.file))
      );
    in
    map (message: "${name}: ${message}") (
      lib.optional (
        (policies.EnterprisePoliciesEnabled or false) != true
      ) "${domain} lacks EnterprisePoliciesEnabled = true"
      ++ lib.optional (firefoxPackages != [ ]) "home.packages has ${toString firefoxPackages}"
      ++ lib.optional (hm.programs.firefox.profiles != { }) "programs.firefox.profiles is not empty"
      ++ lib.optional (guardedFiles != [ ]) "home.file writes ${lib.concatStringsSep ", " guardedFiles}"
      ++ lib.optional (
        (doh.Enabled or true) != false || (doh.Locked or false) != true
      ) "DNSOverHTTPS is not Enabled = false with Locked = true"
      ++ lib.optional ((policies.DisableTelemetry or false) != true) "DisableTelemetry is not true"
      ++ lib.optional (
        (policies.DisableFirefoxStudies or false) != true
      ) "DisableFirefoxStudies is not true"
      ++
        lib.optional (lib.subtractLists allowedAddons forced != [ ])
          "force-installed add-ons outside the allowed list: ${toString (lib.subtractLists allowedAddons forced)}"
      ++ lib.optional (
        halfDeclared != [ ]
      ) "add-ons without private_browsing or an addons.mozilla.org install_url: ${toString halfDeclared}"
      ++ lib.optional (refused != [ ]) "Firefox refuses these Preferences: ${toString refused}"
    );

  workstations = {
    behemoth = self.darwinConfigurations.behemoth;
    inherit (fixtures) newmac;
  };

  failures =
    lib.concatLists (lib.mapAttrsToList failuresFor workstations)
    ++ lib.optional (
      (homeOf fixtures.server).targets.darwin.defaults ? ${domain}
    ) "server: has the ${domain} domain";
in
if failures != [ ] then
  throw "FAIL ${lib.concatStringsSep "; " failures}"
else
  "ok the Firefox policies of ${lib.concatStringsSep " and " (lib.attrNames workstations)} keep their rules, the server has none"
