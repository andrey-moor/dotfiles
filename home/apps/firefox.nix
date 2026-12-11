# home/apps/firefox.nix -- Firefox enterprise policies
#
# On a Mac the browser is the Homebrew cask, so package is null. home-manager
# then installs nothing, declares no profile and writes no file under
# ~/Library/Application Support/Firefox. It only imports the policies into the
# org.mozilla.firefox preferences domain at activation. Firefox reads that
# domain for every profile, so the existing profile keeps its data.
#
# `defaults import` merges top-level keys. A policy removed here stays in the
# domain until someone deletes it. scripts/doctor reports such leftovers.
#
# Policy names were checked against policies-schema.json of Firefox 161.0.1
# and 162.0.1. tests/firefox.nix holds the rules this file must keep.
{ lib, pkgs, ... }:
let
  amo = slug: "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
  addon = slug: {
    installation_mode = "force_installed";
    install_url = amo slug;
    private_browsing = true;
  };
  locked = value: {
    Value = value;
    Status = "locked";
  };
in
{
  programs.firefox = {
    enable = true;
    package = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin null;

    policies = {
      # Nothing sent to Mozilla
      DisableTelemetry = true;
      DisableFirefoxStudies = true;
      DisableRemoteImprovements = true;
      DisableFeedbackCommands = true;
      DisablePocket = true;
      # No Mozilla account and no Sync. 1Password holds the passwords.
      DisableAccounts = true;
      IPProtectionAvailable = false;
      VisualSearchEnabled = false;
      CaptivePortal = false;
      NetworkPrediction = false;
      SearchSuggestEnabled = false;
      DontCheckDefaultBrowser = true;
      NoDefaultBookmarks = true;
      OverrideFirstRunPage = "";
      OverridePostUpdatePage = "";
      AIControls = {
        Default = {
          Value = "blocked";
          Locked = true;
        };
        # Translation runs on the device.
        Translations = {
          Value = "available";
          Locked = true;
        };
      };
      FirefoxHome = {
        Search = true;
        TopSites = false;
        SponsoredTopSites = false;
        Highlights = false;
        Stories = false;
        SponsoredStories = false;
        Weather = false;
        Widgets.Enabled = false;
        Locked = true;
      };
      FirefoxSuggest = {
        WebSuggestions = false;
        SponsoredSuggestions = false;
        OnlineEnabled = false;
        Locked = true;
      };
      UserMessaging = {
        ExtensionRecommendations = false;
        FeatureRecommendations = false;
        UrlbarInterventions = false;
        SkipOnboarding = true;
        MoreFromMozilla = false;
        FirefoxLabs = false;
        Locked = true;
      };

      # Tracking and network
      EnableTrackingProtection = {
        Category = "strict";
        Locked = true;
      };
      HttpsOnlyMode = "force_enabled";
      # localhost and loopback addresses are exempt without a list. A host
      # name is not. An entry covers one origin, so one port. Add an entry
      # per port that serves plain HTTP. No tailnet addresses here.
      HttpAllowlist = [ "http://rocinante" ];
      # The system resolver is Tailscale's MagicDNS, which forwards through
      # the Mullvad exit node. Firefox must not bypass it.
      DNSOverHTTPS = {
        Enabled = false;
        Locked = true;
      };
      LocalNetworkAccess = {
        Enabled = true;
        BlockTrackers = true;
        EnablePrompting = true;
        Locked = true;
      };

      # Credentials belong to 1Password
      PasswordManagerEnabled = false;
      OfferToSaveLogins = false;
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
      DisableFormHistory = true;

      # Normal windows. Cookies and site data go at quit, except for the
      # listed sites. History is kept.
      ClearOnShutdown = {
        CookiesAndStorage = true;
        Cache = true;
        FormData = true;
        BrowsingHistoryAndDownloads = false;
        SiteSettings = false;
        Exceptions = [ "https://kagi.com" ];
      };

      SearchEngines = {
        Add = [
          {
            Name = "Kagi";
            URLTemplate = "https://kagi.com/search?q={searchTerms}";
            Method = "GET";
            IconURL = "https://kagi.com/favicon.ico";
            Alias = "@k";
          }
        ];
        Default = "Kagi";
      };

      ExtensionSettings = {
        "uBlock0@raymondhill.net" = addon "ublock-origin";
        "{d634138d-c276-4fc8-924b-40a0ea21d284}" = addon "1password-x-password-manager";
        # Kagi Privacy Pass: searches carry anonymous tokens, not the account.
        # Needs a Professional, Ultimate, Family or Team plan.
        "privacypass@kagi.com" = addon "kagi-privacy-pass";
      };
      # uBlock's default lists, plus URL parameter stripping and LAN blocking.
      # This list replaces the selection at every launch.
      "3rdparty".Extensions."uBlock0@raymondhill.net".toOverwrite.filterLists = [
        "user-filters"
        "ublock-filters"
        "ublock-badware"
        "ublock-privacy"
        "ublock-unbreak"
        "ublock-quick-fixes"
        "easylist"
        "easyprivacy"
        "urlhaus-1"
        "plowe-0"
        "adguard-spyware-url"
        "block-lan"
      ];

      # Only prefixes the Preferences policy accepts (Policies.sys.mjs).
      # The macOS reader turns booleans into 0 and 1, so an integer pref
      # with the value 0 or 1 needs Type = "number".
      Preferences = {
        "browser.privatebrowsing.autostart" = locked false;
        "media.peerconnection.ice.default_address_only" = locked true;
        "media.peerconnection.ice.proxy_only_if_behind_proxy" = locked true;
        "network.prefetch-next" = locked false;
        "network.http.speculative-parallel-limit" = locked 0 // {
          Type = "number";
        };
        "browser.urlbar.speculativeConnect.enabled" = locked false;
        "browser.places.speculativeConnect.enabled" = locked false;
        "network.connectivity-service.enabled" = locked false;
        "network.http.referer.XOriginTrimmingPolicy" = locked 2;
        "dom.security.https_only_mode_send_http_background_request" = locked false;
        "browser.safebrowsing.downloads.remote.enabled" = locked false;
        "browser.tabs.crashReporting.sendReport" = locked false;
        "browser.crashReports.unsubmittedCheck.autoSubmit2" = locked false;
        "browser.search.serpEventTelemetryCategorization.enabled" = locked false;
        "browser.newtabpage.activity-stream.telemetry" = locked false;
        "browser.newtabpage.activity-stream.feeds.telemetry" = locked false;
        "browser.urlbar.trending.featureGate" = locked false;
        "browser.discovery.enabled" = locked false;
        "extensions.getAddons.showPane" = locked false;
        "extensions.htmlaboutaddons.recommendations.enabled" = locked false;
        "extensions.ml.enabled" = locked false;
        "privacy.globalprivacycontrol.enabled" = locked true;
        "privacy.userContext.enabled" = locked true;
        "privacy.userContext.ui.enabled" = locked true;
        "signon.firefoxRelay.feature" = locked "disabled";
      };
    };
  };
}
