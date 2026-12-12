# modules/darwin/chrome.nix -- Google Chrome policies as a configuration profile
#
# Chrome on macOS treats a policy as mandatory only when it comes from managed
# preferences. A value in the user's com.google.Chrome domain is only
# recommended, and most policies here cannot be recommended
# (policy_loader_mac.mm). So the home-manager route of home/apps/firefox.nix
# does not work for Chrome.
#
# nix-darwin cannot install a configuration profile, and macOS no longer
# installs one from the command line. This module builds the profile into
# /etc/dotfiles/chrome. The owner opens it and installs it in System
# Settings, docs/new-mac.md, Chrome. policies.json beside it holds the same
# policies for scripts/doctor, which compares it with
# /Library/Managed Preferences.
#
# The policies apply to every Chrome profile, the work profile included. A
# policy from this Mac outranks the organisation's cloud policy of the same
# name. So sign-in and Sync are left alone, and extensions go through
# ExtensionSettings, never ExtensionInstallForcelist.
#
# Chrome ignores the policies Chromium calls sensitive on a Mac without MDM,
# so none is set here. Kagi as the default engine is a manual step for that
# reason. Policy names were checked against Google's policy templates of
# 2026-12-11 for Chrome 158 on Mac. tests/chrome.nix holds the rules this file
# must keep.
{ lib, pkgs, ... }:
let
  # The Chrome Web Store. Any other update URL is blocked as sensitive.
  webStore = "https://clients2.google.com/service/update2/crx";
  forceInstalled = {
    installation_mode = "force_installed";
    update_url = webStore;
  };
  ublockLite = "ddkjiahejlhfcafbddmgiahcphecmpfh";

  policies = {
    # DNS and network. The system resolver is MagicDNS, which forwards through
    # the Mullvad exit node. Chrome must not bypass it.
    DnsOverHttpsMode = "off";
    NetworkPredictionOptions = 2;
    WebRtcIPHandling = "default_public_interface_only";
    HttpsOnlyMode = "force_enabled";
    HttpAllowlist = [ "rocinante" ];

    # Optional data sent to Google
    UrlKeyedAnonymizedDataCollectionEnabled = false;
    DomainReliabilityAllowed = false;
    FeedbackSurveysEnabled = false;
    SearchSuggestEnabled = false;
    AlternateErrorPagesEnabled = false;
    SpellCheckServiceEnabled = false;
    TranslateEnabled = false;
    ShoppingListEnabled = false;
    # Critical security and stability fixes still arrive.
    ChromeVariations = 1;
    PasswordLeakDetectionEnabled = false;

    # Standard Safe Browsing. Enhanced protection shares more with Google.
    SafeBrowsingProtectionLevel = 1;
    SafeBrowsingDeepScanningEnabled = false;
    SafeBrowsingSurveysEnabled = false;

    # Also in the work profile. Some single sign-on may need a
    # CookiesAllowedForUrls entry.
    BlockThirdPartyCookies = true;

    # Credentials belong to 1Password
    PasswordManagerEnabled = false;
    AutofillSettings = [
      {
        url_pattern = "*";
        blocked_types = [ "all" ];
      }
    ];
    PaymentMethodQueryEnabled = false;

    # Google AI features. GenAiDefaultSettings would cover several, but it is
    # cloud-only, so each feature is set on its own.
    GeminiSettings = 1;
    GeminiActOnWebSettings = 1;
    GeminiSparkSettings = 1;
    AIModeSettings = 1;
    SearchContentSharingSettings = 1;
    SmartTabSharingSettings = 1;
    ChromeSuggestionsSettings = 1;
    HelpMeWriteSettings = 2;
    TabCompareSettings = 2;
    CreateThemesSettings = 2;
    AutofillGenAiSettings = 2;
    TryOnYouSettings = 2;
    DevToolsGenAiSettings = 2;
    GenAILocalFoundationalModelSettings = 1;

    # Firefox is the default browser.
    DefaultBrowserSettingEnabled = false;

    # A machine ExtensionInstallForcelist would replace the organisation's
    # forcelist in the work profile. ExtensionSettings is a different policy.
    ExtensionSettings = {
      ${ublockLite} = forceInstalled; # uBlock Origin Lite
      aeblfdkhhhdcdjpifhhbdiojplfjncoa = forceInstalled; # 1Password
      mendokngpagmkejfpmeellpppjgbpdaj = forceInstalled; # Kagi Privacy Pass
    };
  };

  # uBlock Origin Lite's managed storage. Its default rulesets stay on. These
  # two match the Firefox lists.
  ublockLiteSettings = {
    rulesets = [
      "+adguard-spyware-url"
      "+block-lan"
    ];
    disableFirstRunPage = true;
  };

  domains = {
    "com.google.Chrome" = policies;
    "com.google.Chrome.extensions.${ublockLite}" = ublockLiteSettings;
  };
  policiesJson = builtins.toJSON domains;

  # The UUIDs come from a hash of the policies, so an unchanged config gives
  # the same file. The identifier never changes, so a new version replaces
  # the installed one.
  hash = builtins.hashString "sha256" policiesJson;
  uuid =
    s:
    lib.toUpper (
      lib.concatStringsSep "-" [
        (builtins.substring 0 8 s)
        (builtins.substring 8 4 s)
        (builtins.substring 12 4 s)
        (builtins.substring 16 4 s)
        (builtins.substring 20 12 s)
      ]
    );

  profile = {
    PayloadType = "Configuration";
    PayloadVersion = 1;
    PayloadScope = "System";
    PayloadIdentifier = "local.dotfiles.chrome";
    PayloadUUID = uuid hash;
    PayloadDisplayName = "Chrome policies (dotfiles)";
    PayloadDescription = "Google Chrome policies from the dotfiles repo, modules/darwin/chrome.nix.";
    PayloadContent = [
      {
        PayloadType = "com.apple.ManagedClient.preferences";
        PayloadVersion = 1;
        PayloadIdentifier = "local.dotfiles.chrome.preferences";
        PayloadUUID = uuid (builtins.substring 32 32 hash);
        PayloadEnabled = true;
        PayloadContent = lib.mapAttrs (_: settings: {
          Forced = [ { mcx_preference_settings = settings; } ];
        }) domains;
      }
    ];
  };

  # The build fails when the profile is not a well-formed plist or its
  # settings differ from policies.json.
  mobileconfig =
    pkgs.runCommand "chrome.mobileconfig"
      {
        nativeBuildInputs = [ pkgs.python3 ];
        profile = lib.generators.toPlist { escape = true; } profile;
        policies = policiesJson;
        passAsFile = [
          "profile"
          "policies"
        ];
      }
      ''
        python3 - "$profilePath" "$policiesPath" << 'EOF'
        import json, plistlib, sys
        with open(sys.argv[1], "rb") as f:
            profile = plistlib.load(f)
        with open(sys.argv[2]) as f:
            want = json.load(f)
        have = {
            domain: value["Forced"][0]["mcx_preference_settings"]
            for domain, value in profile["PayloadContent"][0]["PayloadContent"].items()
        }
        if have != want:
            sys.exit("the profile's settings differ from policies.json")
        EOF
        cp "$profilePath" "$out"
      '';
in
{
  environment.etc."dotfiles/chrome/chrome.mobileconfig".source = mobileconfig;
  environment.etc."dotfiles/chrome/policies.json".text = policiesJson;
}
