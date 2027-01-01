# Little Snitch seed

`seed.lsbackup` gives a new Mac the owner's Little Snitch list subscriptions.
It is a Little Snitch 7 backup file in JSON, the vendor's documented way to
pre-seed a machine. It holds:

- `globalDefaults.allowCommandLineAccess`, so the CLI keeps working after the
  restore
- the rule groups: the two built-in groups, "Apple Apps" from a vendor
  featured list, and three blocklists loaded from public `https://` URLs, with
  their vendor names and descriptions
- `rules: []` and `users: []`

It holds no rules, host names, user names or licence keys. This repo is
public, so it must stay that way.

## How it was made

From a full export of behemoth's model on 2026-12-08 (Little Snitch 7.0),
keeping only the groups and dropping the keys that record their last update.
Restoring it on behemoth left the 20 factory rules, the 4 rules of the Apple
Apps group and all five lists of that day subscribed, each with a successful update.

## The lists

Chosen on 2026-12-09, all from HaGeZi's main repository in the `wildcard`
"only domains" format. Little Snitch's help says a domain list blocks the
domain and every host name in it. The addresses use the jsDelivr form that
HaGeZi's README and Little Snitch's own list picker use.

| List | What it blocks |
|---|---|
| Pro++ | Ads, trackers, telemetry and crash reporters, analytics vendors included |
| Threat Intelligence Feeds, medium | Malware, phishing and scam hosts |
| NSFW | Adult content |

The earlier Pro++ address used the `hosts` format, which HaGeZi moved to a
legacy repository on 2026-08-01, so the list stopped updating. The Fake list
went because Pro++ contains all of it. The ph00lt0 rule file went because it
blocks whole hosting and tooling domains. `scripts/check-list-urls` fails when
an address in the seed stops answering, and CI runs it every week.

## Own rules: block-sift.lsrules

`block-sift.lsrules` is a rule group this repo publishes itself. It denies
the Sift fraud tracker that Claude Desktop and claude.ai load through
`s-cdn.anthropic.com`, a host name that is an alias for Sift's
`hexagon-cdn.com`. Sift's page-view beacon carries the page title, the
account and a device fingerprint
([evidence](https://github.com/DavidBellamy/claude-sift-beacon-evidence)).
On 2026-12-31 behemoth's Claude Desktop cache held five such beacons, with
page names only.

Little Snitch subscribes to it by its GitHub address, like the lists, so the
seed carries it:
`https://raw.githubusercontent.com/andrey-moor/dotfiles/main/config/little-snitch/block-sift.lsrules`.
It holds deny rules only. If Claude Desktop stops working, turn the group off
in the Rules window first.

## Using it

`docs/new-mac.md`, section Little Snitch lists, has the steps. In short:
`just ls-seed` restores it and `just ls-status` shows the result. Both use
`scripts/little-snitch`, which runs the CLI with sudo.

## Adding or removing a list

1. Subscribe to the list, or remove it, in the Little Snitch app.
2. Run `scripts/little-snitch export-seed`. It exports the live model and
   writes this file again with the same filter: groups of type
   `loadedFromURL`, `loadedFromFile` and `builtin*`, no key that starts with
   `last`, no rules, no users.
3. Review `git diff`, then commit.

`export-seed` refuses to write when a URL is not `https://`, or when the
result has a key this file does not have. It prints the unexpected keys. Add a
key by hand first only when it is safe to publish.
