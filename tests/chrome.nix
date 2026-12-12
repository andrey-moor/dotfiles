# Fails when the Chrome policies of a workstation Mac (modules/darwin/chrome.nix)
# break one of their promises. `nix flake check` runs it as
# checks.<system>.chrome.
#
# It reads /etc/dotfiles/chrome/policies.json as the config declares it. The
# build of the profile itself fails when the profile is not a well-formed
# plist or differs from that file.
#
# For behemoth and the newmac fixture it fails when:
#   * either file under /etc/dotfiles/chrome is missing
#   * DnsOverHttpsMode is not "off"
#   * a policy that keeps data from Google is missing or has another value
#   * a policy Chrome ignores on a Mac without MDM (sensitive) is set
#   * ExtensionInstallForcelist is set. It would replace the organisation's
#     forcelist in the work profile
#   * BrowserSignin is 0 or 2. Either breaks the work profile
#   * an extension other than uBlock Origin Lite, 1Password and Kagi Privacy
#     Pass is force-installed, or one lacks the Chrome Web Store update URL
#   * the policies hold the account's user name
# It also fails when the server fixture has a file under /etc/dotfiles/chrome.
#
# No check here proves that Chrome applies the policies. Only chrome://policy
# on a real Mac does.
{
  lib,
  self,
  fixtures,
}:
let
  jsonPath = "dotfiles/chrome/policies.json";
  profilePath = "dotfiles/chrome/chrome.mobileconfig";
  chrome = "com.google.Chrome";

  # The extensions the owner chose, by Chrome Web Store id.
  allowedExtensions = [
    "ddkjiahejlhfcafbddmgiahcphecmpfh" # uBlock Origin Lite
    "aeblfdkhhhdcdjpifhhbdiojplfjncoa" # 1Password
    "mendokngpagmkejfpmeellpppjgbpdaj" # Kagi Privacy Pass
  ];
  webStore = "https://clients2.google.com/service/update2/crx";

  # Policies that stop optional data to Google, with the value they must keep.
  required = {
    DnsOverHttpsMode = "off";
    UrlKeyedAnonymizedDataCollectionEnabled = false;
    DomainReliabilityAllowed = false;
    FeedbackSurveysEnabled = false;
    SpellCheckServiceEnabled = false;
    PasswordLeakDetectionEnabled = false;
    SafeBrowsingProtectionLevel = 1;
    SafeBrowsingDeepScanningEnabled = false;
    SafeBrowsingSurveysEnabled = false;
    ChromeVariations = 1;
    BlockThirdPartyCookies = true;
    TranslateEnabled = false;
    GeminiSettings = 1;
    DevToolsGenAiSettings = 2;
    AutofillGenAiSettings = 2;
    GenAILocalFoundationalModelSettings = 1;
  };

  # The policies marked `sensitive: true` in Google's policy templates of
  # 2026-12-11 (chromeenterprise.google/static/json/policy_templates_en-US.json),
  # plus WebAuthenticationRemoteDesktopAllowedOrigins, which Chromium main
  # marks too. Chrome ignores them unless the Mac is in MDM or a directory
  # domain (policy_loader_common.cc).
  sensitive = [
    "AutoOpenFileTypes"
    "CommandLineFlagSecurityWarningsEnabled"
    "DefaultSearchProviderEnabled"
    "EnterpriseCustomLabelForBrowser"
    "EnterpriseLogoUrlForBrowser"
    "EnterpriseSearchAggregatorSettings"
    "FirstPartySetsOverrides"
    "HomepageIsNewTabPage"
    "HomepageLocation"
    "MetricsReportingEnabled"
    "NTPFooterManagementNoticeEnabled"
    "NewTabPageLocation"
    "PasswordProtectionChangePasswordURL"
    "PasswordProtectionLoginURLs"
    "RestoreOnStartup"
    "RestoreOnStartupURLs"
    "SafeBrowsingAllowlistDomains"
    "SafeBrowsingEnabled"
    "SafeBrowsingForTrustedSourcesEnabled"
    "SiteSearchSettings"
    "WebAuthenticationRemoteDesktopAllowedOrigins"
  ];

  etcOf = configuration: configuration.config.environment.etc;

  failuresFor =
    name: configuration:
    let
      etc = etcOf configuration;
      hasFiles = etc ? ${jsonPath} && etc ? ${profilePath};
      domains = if etc ? ${jsonPath} then builtins.fromJSON etc.${jsonPath}.text else { };
      policies = domains.${chrome} or { };
      wrong = lib.attrNames (lib.filterAttrs (key: value: (policies.${key} or null) != value) required);
      ignored = lib.filter (key: policies ? ${key}) sensitive;
      extensions = policies.ExtensionSettings or { };
      forced = lib.attrNames (
        lib.filterAttrs (_: e: (e.installation_mode or "") == "force_installed") extensions
      );
      offStore = lib.attrNames (
        lib.filterAttrs (
          _: e: (e.installation_mode or "") == "force_installed" && (e.update_url or "") != webStore
        ) extensions
      );
      signin = policies.BrowserSignin or null;
    in
    map (message: "${name}: ${message}") (
      lib.optional (!hasFiles) "/etc/${jsonPath} or /etc/${profilePath} is missing"
      ++ lib.optional (wrong != [ ]) "these policies are missing or changed: ${toString wrong}"
      ++ lib.optional (ignored != [ ]) "Chrome ignores these sensitive policies: ${toString ignored}"
      ++ lib.optional (policies ? ExtensionInstallForcelist) "ExtensionInstallForcelist is set"
      ++ lib.optional (signin == 0 || signin == 2) "BrowserSignin is ${toString signin}"
      ++
        lib.optional (lib.subtractLists allowedExtensions forced != [ ])
          "force-installed extensions outside the allowed list: ${toString (lib.subtractLists allowedExtensions forced)}"
      ++ lib.optional (
        offStore != [ ]
      ) "force-installed extensions without the Chrome Web Store update_url: ${toString offStore}"
      ++ lib.optional (lib.hasInfix configuration.config.system.primaryUser (
        etc.${jsonPath}.text or ""
      )) "policies.json holds the account's user name"
    );

  workstations = {
    behemoth = self.darwinConfigurations.behemoth;
    inherit (fixtures) newmac;
  };

  serverFiles = lib.filter (path: lib.hasPrefix "dotfiles/chrome/" path) (
    lib.attrNames (etcOf fixtures.server)
  );

  failures =
    lib.concatLists (lib.mapAttrsToList failuresFor workstations)
    ++ lib.optional (serverFiles != [ ]) "server: has ${toString serverFiles}";
in
if failures != [ ] then
  throw "FAIL ${lib.concatStringsSep "; " failures}"
else
  "ok the Chrome policies of ${lib.concatStringsSep " and " (lib.attrNames workstations)} keep their rules, the server has none"
