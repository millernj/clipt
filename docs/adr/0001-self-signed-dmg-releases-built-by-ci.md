---
status: accepted
---

# Self-signed DMG releases, built by CI on tag push

Pushing a version tag (`v0.1.0`) runs a GitHub Actions workflow. The workflow calls `scripts/release.sh`, which builds clipt and signs it with a **long-lived self-signed code-signing certificate** kept in GitHub Actions secrets. It then packages the app as a **DMG** and attaches the DMG to a GitHub Release. We chose this over Developer ID signing and notarization, the target named in the spec (#1), so that we can ship now without the paid Apple Developer Program. We'll revisit that when there's enough interest in clipt.

## Why self-signed, and not ad-hoc or Apple Development

macOS ties the Accessibility permission to the app's designated requirement. Auto-paste depends on that permission.

- **Ad-hoc signing** puts the code hash in the designated requirement. Users would lose auto-paste on every update, while System Settings still showed it as on.
- **A self-signed certificate** puts that certificate in the designated requirement, so the permission survives updates as long as we keep signing with the same certificate.
- **Our Apple Development certificate** is licensed for testing on our own devices, not for distribution. Its common name also exposes a personal email address.

## Who can release

Only the repository owner can publish a release or use the certificate (#16). Two GitHub settings enforce this, not the workflow file, because anyone who can push a tag can also edit the workflow in the tagged commit:

- **A tag ruleset** lets only repository admins create, move or delete `v*` tags.
- **The `release` environment** holds the certificate secrets. It requires the owner's approval and only accepts `v*` tags. The secrets must not also exist as repository secrets, where any workflow run started by a writer could read them.

Both settings need a public repository on GitHub's free plan.

## Consequences

- **First launch:** Gatekeeper blocks the first launch, because the app isn't notarized. macOS 15 has no Control-click → Open bypass, so users approve the app once in System Settings → Privacy & Security → Open Anyway. The README has to walk users through this.
- **The certificate's private key is a long-term asset.** Back it up outside GitHub. If it's lost or replaced, every user has to grant Accessibility again.
- **Moving to Developer ID later** changes the designated requirement too, so every existing user re-grants Accessibility once at that release. Switch identities at most once.
- **The DMG** uses a drag-to-Applications layout, so the app is in `/Applications` before the user approves it. A zipped `.app` is deferred to a follow-up.
- **The release script runs locally too**, so the pipeline can be tested without pushing a tag.
- **Deferred:** a Homebrew cask in our own tap is a follow-up issue. The official cask repository would need notarization. Sparkle updates stay out of v1, as the spec says.
