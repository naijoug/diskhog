# Release Distribution Pipeline — Plan

- **Date**: 2026-04-29
- **Author**: Claude (with @naijoug)
- **Status**: partially verified (reviewed 2026-09-22); a signed local candidate is recorded in the [September 20 validation](./2026-09-20-functional-release-validation.md), but notarization and clean-account FDA acceptance remain incomplete. The [September 22 source fixes](../validation/2026-09-22-review-fixes.md) are newer than that candidate.

> Scope: this plan tracks the distribution work only. Its original milestone examples are retained below; use [Build Configuration](../BUILD_CONFIGURATION.md#release-process) for current commands from the repository root and [Distribution Checklist](../DISTRIBUTION_CHECKLIST.md) for observed release results.

## Goal

Bring DiskHog 1.0 from "builds locally" to "ship-able outside the developer's machine" by signing the app with a Developer ID, notarizing and stapling the DMG, and verifying Full Disk Access works on a clean macOS user account.

## Non-Goals

- Mac App Store submission (the app intentionally ships outside the sandbox).
- Sparkle / built-in auto-update (out of scope for 1.0).
- Crash reporting integration.
- Localization beyond the current Chinese UI strings.
- Building a CI pipeline; this round documents and scripts a reproducible local release flow only.

## Success Criteria

- `./scripts/build-release.sh` produces `DiskHog.app` signed with a real Developer ID Application certificate (verified with `codesign --verify --deep --strict --verbose=2`).
- `./scripts/notarize-and-staple.sh` (new) submits the DMG to Apple notary, polls until accepted, and staples the ticket to the DMG.
- `spctl -a -vv -t open --context context:primary-signature DiskHog-1.0.dmg` reports `accepted` and `source=Notarized Developer ID`.
- A clean macOS user account (or fresh test user) can open the DMG, drag DiskHog to `/Applications`, launch it without "unidentified developer" warnings, and grant Full Disk Access through the in-app onboarding flow.
- Once FDA is granted, the disk usage screen scans the home directory successfully and the daily snapshot is created.
- `DISTRIBUTION_CHECKLIST.md` is updated to reflect the actual signing/notarization commands and the clean-account verification step.

## Current State

- `DiskHog/scripts/build-release.sh`: supports local ad-hoc signing by default and Developer ID signing through `DEVELOPER_ID_APPLICATION`.
- `DiskHog/scripts/create-dmg.sh`: builds a UDZO DMG and signs it when `DEVELOPER_ID_APPLICATION` is set.
- `DiskHog/scripts/notarize-and-staple.sh`: submits a signed DMG to Apple notary service, verifies `Accepted`, prints the notary log on failure, staples the ticket, validates stapling, and runs Gatekeeper validation.
- `DiskHog/scripts/build-and-package.sh`: orchestrates verification, release build, DMG packaging, and optional notarization behind `--notarize`; the notarized path fails before building when the Developer ID identity or notary profile is unavailable.
- `DiskHog/DiskHog/DiskHog.entitlements`: Hardened Runtime keys all `false` (good — no entitlements widening). No `com.apple.security.app-sandbox` — correct for direct distribution.
- `DiskHog/docs/DISTRIBUTION_CHECKLIST.md`: now names the signing, notarization, stapling, Gatekeeper, and clean-account verification commands.
- `DiskHog/docs/BUILD_CONFIGURATION.md`: documents Developer ID env vars, the `DiskHogNotary` profile, and the release command sequence.
- Remaining release work: rebuild the candidate after the latest source fixes, run notarization with Apple credentials, and complete real Full Disk Access and clean-account verification. Developer ID signing was exercised for the September 20 candidate.

Reusable: `build-release.sh`, `create-dmg.sh`, `build-and-package.sh`, entitlements file.

Implemented script/doc work:
- A new `notarize-and-staple.sh` script.
- Modifications to `build-release.sh` to accept a Developer ID identity via env var instead of hard-coded `"-"`.
- Modifications to `create-dmg.sh` to sign the DMG after creation.
- A signing/notarization section in `BUILD_CONFIGURATION.md` and a refreshed `DISTRIBUTION_CHECKLIST.md`.

## Milestones

### M1 — Developer ID signing of the .app

**Outcome**: Running the release script on the maintainer's machine produces a Developer-ID-signed `DiskHog.app` whose signature passes strict verification.

| #   | Task | Files / Symbols | Depends on | Verification |
|-----|------|-----------------|------------|--------------|
| 1.1 | Confirm a Developer ID Application certificate is installed in the login keychain (one-time, manual). | — | — | `security find-identity -v -p codesigning` lists exactly one `Developer ID Application` identity. |
| 1.2 | Parameterize signing in `build-release.sh`: read `DEVELOPER_ID_APPLICATION` env var, fall back to `"-"` if absent and warn. | `DiskHog/scripts/build-release.sh` | 1.1 | Running with the env var set produces a `.app` whose `codesign -dv` shows `Authority=Developer ID Application: ...`. |
| 1.3 | Ensure `OTHER_CODE_SIGN_FLAGS="--timestamp --options=runtime"` are passed at build time. | `DiskHog/scripts/build-release.sh` | 1.2 | `codesign -dvv --verbose=4 DiskHog.app` shows `flags=0x10000(runtime)` and a Timestamp. |
| 1.4 | Strict verification step at the end of `build-release.sh`. | `DiskHog/scripts/build-release.sh` | 1.3 | Script exits non-zero on any `codesign --verify --deep --strict --verbose=2` failure. |

### M2 — DMG packaging signing

**Outcome**: The produced DMG is signed with the same Developer ID Application identity so the disk image itself can be notarized as a single artifact.

| #   | Task | Files / Symbols | Depends on | Verification |
|-----|------|-----------------|------------|--------------|
| 2.1 | After `hdiutil convert` in `create-dmg.sh`, sign the DMG with `codesign --sign "$DEVELOPER_ID_APPLICATION" --timestamp`. | `DiskHog/scripts/create-dmg.sh` | M1 | `codesign -dv DiskHog-1.0.dmg` reports the same Developer ID authority. |
| 2.2 | Fail fast in `create-dmg.sh` if `DEVELOPER_ID_APPLICATION` is unset and the script was invoked via the orchestrator (allow opt-out with explicit `SKIP_DMG_SIGN=1` for local debug). | `DiskHog/scripts/create-dmg.sh` | 2.1 | Manual run without the env var exits non-zero with a clear message; `SKIP_DMG_SIGN=1` lets it proceed. |

### M3 — Notarization and stapling

**Outcome**: The signed DMG round-trips through Apple notary and ends up with a stapled ticket; Gatekeeper accepts it offline.

| #   | Task | Files / Symbols | Depends on | Verification |
|-----|------|-----------------|------------|--------------|
| 3.1 | One-time create a notarytool keychain profile: `xcrun notarytool store-credentials "DiskHogNotary" --apple-id ... --team-id ... --password <app-specific>`. Document the exact command in `BUILD_CONFIGURATION.md`. | `DiskHog/docs/BUILD_CONFIGURATION.md` | — | `xcrun notarytool history --keychain-profile DiskHogNotary` succeeds without prompting. |
| 3.2 | Add `DiskHog/scripts/notarize-and-staple.sh`: takes the DMG path, runs `xcrun notarytool submit ... --wait`, fails if the result is not `Accepted`, prints the notary log on failure, then `xcrun stapler staple` and `xcrun stapler validate`. | `DiskHog/scripts/notarize-and-staple.sh` (new) | 3.1, M2 | Running the script on the signed DMG returns 0 and `stapler validate` reports `worked!`; a rejected submission prints the notary log before exiting. |
| 3.3 | Wire `notarize-and-staple.sh` into `build-and-package.sh` behind an `--notarize` flag (default off so local builds stay fast). | `DiskHog/scripts/build-and-package.sh` | 3.2 | `./scripts/build-and-package.sh --notarize` produces a stapled DMG; without the flag the existing path is unchanged; missing notary credentials fail before building. |
| 3.4 | Run `spctl -a -vv -t open --context context:primary-signature` on the final DMG. | — | 3.3 | Output contains `source=Notarized Developer ID` and `accepted`. |

### M4 — Clean-account FDA verification

**Outcome**: We have empirical evidence that a fresh user can install and grant Full Disk Access without surprises, and the result is documented.

| #   | Task | Files / Symbols | Depends on | Verification |
|-----|------|-----------------|------------|--------------|
| 4.1 | Create (or reuse) a clean macOS user account with no prior DiskHog state, no FDA grant for DiskHog, and no leftover Application Support data. | — | M3 | `ls ~/Library/Application\ Support/DiskHog` returns "No such file or directory" before launch. |
| 4.2 | Open the stapled DMG offline (Wi-Fi off, to confirm stapling actually worked). | — | 4.1 | Launch shows no "Apple could not verify..." or "Unidentified developer" prompts. |
| 4.3 | Walk through the onboarding flow, granting Full Disk Access in System Settings, and confirm the app picks up the change without restart. | `WelcomeView`, `PermissionManager`, `ContentViewModel.refreshPermissionStatus` | 4.2 | Welcome view replaces itself with the disk usage tab once FDA is granted. |
| 4.4 | Trigger a manual scan and let the scheduler create at least one snapshot. | `DiskScanService`, `SnapshotScheduler` | 4.3 | Disk usage list populates with real top-level files and directories; `~/Library/Application Support/DiskHog/` contains a snapshot JSON file. |
| 4.5 | Record findings (date tested, macOS version, machine, any rough edges) in `DISTRIBUTION_CHECKLIST.md` under a new "Clean-Account Verification" section. | `DiskHog/docs/DISTRIBUTION_CHECKLIST.md` | 4.4 | The doc shows the verification entry with a real date and macOS version. |

### M5 — Documentation refresh

**Outcome**: Anyone (including future me) can rerun the release without having to reverse-engineer the scripts.

| #   | Task | Files / Symbols | Depends on | Verification |
|-----|------|-----------------|------------|--------------|
| 5.1 | Add a "Release Process" subsection to `BUILD_CONFIGURATION.md` describing env vars (`DEVELOPER_ID_APPLICATION`), keychain profile name, and the full command sequence. | `DiskHog/docs/BUILD_CONFIGURATION.md` | M1–M3 | A reader can follow the doc top-to-bottom and reach a stapled DMG. |
| 5.2 | Convert the abstract bullet list in `DISTRIBUTION_CHECKLIST.md` into an actionable checklist that names the scripts and commands. | `DiskHog/docs/DISTRIBUTION_CHECKLIST.md` | M1–M4 | Each checkbox maps to either a command or a verifiable artifact. |
| 5.3 | Cross-link the new plan and process docs from `README.md` and `DiskHog/docs/QUICK_REFERENCE.md`. | `README.md`, `DiskHog/docs/QUICK_REFERENCE.md` | 5.1, 5.2 | Both files contain a working anchor link to the release process section. |

## Risks

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| Developer ID Application certificate expires or is missing during release. | M | H | M1 includes an explicit identity-presence check; document renewal in `BUILD_CONFIGURATION.md`. |
| Notarization rejects the bundle for an entitlement or runtime issue not seen locally. | M | H | Sign with `--options=runtime` (Hardened Runtime) from M1 onward; surface the full notary log on rejection in `notarize-and-staple.sh`. |
| `app-specific password` for notarytool leaks into shell history or logs. | L | H | Always use `--keychain-profile`; never accept the password as an env var or argument inside scripts. |
| Stapling appears to succeed but Gatekeeper still warns offline. | L | M | M4 explicitly tests offline launch; treat any prompt as a release blocker. |
| FDA UX regressions on the clean account (e.g., refresh polling fails). | L | M | M4 walks the onboarding path end-to-end before declaring 1.0 ready. |
| Apple notary changes API or response shape. | L | L | `notarize-and-staple.sh` should fail loudly on unrecognized status strings rather than silently treat them as success. |

## Open Questions

- [ ] Is the existing Apple Developer account active and the Developer ID Application identity already provisioned, or do we need an enrollment step?
- [ ] Do we want to ship 1.0 as `DiskHog-1.0.dmg` (current) or move to a CI-friendly `DiskHog-<version>-<build>.dmg` naming scheme?
- [ ] Should the daily snapshot scheduler be temporarily disabled during the clean-account verification, or do we want to verify it as part of the same pass? (Plan currently assumes the latter — see 4.4.)
- [ ] Do we want a SHA-256 checksum / minisign signature published alongside the DMG for users who want extra verification, or is notarization sufficient for 1.0?

## Verification Strategy

- **Per-milestone**: each task's "Verification" column is the gate for that task. M1 / M2 verifications are command-based (`codesign`, `spctl`); M3 is `notarytool` + `stapler`; M4 is observed behavior on a clean account; M5 is doc walkthrough.
- **End-to-end**: a single dry run of `./scripts/build-and-package.sh --notarize` on a clean checkout, followed by the M4 walkthrough on a fresh user account, equals "1.0 release-ready".
- **Rollback**: each milestone leaves the prior artifacts intact. If notarization fails (M3), the unsigned/locally-signed flow from `build-and-package.sh` still works for development. If clean-account verification (M4) reveals an FDA regression, hold the 1.0 release; do not publish the DMG. The plan does not introduce code changes to the runtime app, so rollback is purely about not shipping the artifact.
