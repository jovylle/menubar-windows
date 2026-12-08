# 0008. Local builds sign with a local identity by default

Date: 2026-12-02. Status: accepted.

## Context
Ad-hoc signatures (`codesign -s -`) change with every build, so macOS asked for the Accessibility
approval again after each local rebuild. The approval is tied to the code's designated requirement.

## Decision
- `scripts/build-app.sh` picks the signer in this order: `MW_SIGN_IDENTITY` (with optional
  `MW_SIGN_KEYCHAIN`, the CI path, unchanged), then the keychain identity `MenubarWindows Local Signing`
  if present, then ad hoc with a message.
- The local identity is a self-signed certificate created once per Mac in the login keychain. The repo
  does not create it and never holds its key. Self-signed identities report `CSSMERR_TP_NOT_TRUSTED`
  and still sign, so the lookup does not use `find-identity -v`.
- The designated requirement becomes `identifier "com.jovylle.menubarwindows" and certificate leaf = H"<hash>"`
  and is identical across rebuilds.

## Consequences
- Beta and live share the bundle id (`com.jovylle.menubarwindows`) and the same bytes (ADR 0007 promotes,
  never rebuilds), so they are one app to macOS.
- CI signs with another certificate (`MenubarWindows Self-Signed`, from `MW_SIGN_P12`). A local build and
  the downloaded app therefore have different leaf hashes and need one approval each. Sharing a single
  approval needs the CI secret to hold the local certificate. That is an owner decision; the key must be
  exported by the owner, never by an agent or the repo.
- Changing or recreating the local certificate asks for the approval once more.
