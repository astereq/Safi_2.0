# SAFI — Final Changelog (this round)

Baseline: the tree as delivered in the previous round. Changes made in this round:

1. `android/pubspec.yaml` — version `1.0.0+1` → `1.0.0+70`. Why: a locally built APK now has a versionCode above build 69, so it installs as an update. CI still overrides with the run number.
2. `README.md` — added a "Build, test, install" section (toolchain, exact commands, install-over-existing note) and a "Licensing status" section pointing at `SAFI_LICENSE_STATUS.md`. Documentation only.
3. `safi-changes-2026-12-28.patch` and `safi-final-changes.patch` — both patches copied into the project root so the ZIP carries the full history of changes.

No application behaviour changed in this round. The code fixes reported earlier (F1–F9 plus the FFmpeg marker fix) are all present and were re-verified by grepping the exact symbols; see `SAFI_FINAL_VERIFICATION.md`.

Not changed, awaiting approval: playback retry on a rejected signed URL; diagnostics URL redaction; the in-app licences screen.
