# RAFIQI

Android build repository for the RAFIQI Flutter MVP.

## Source archive required

Upload `RAFIQI_GitHub_Ready.zip` to the repository root. The GitHub Actions workflow extracts it, runs Flutter dependency installation, static analysis and tests, then builds a release APK.

## Build

Open **Actions → Build RAFIQI Android APK → Run workflow** after uploading the source archive.

The downloadable artifact is named `RAFIQI-Android-APK`.

Note: this repository currently contains the build workflow only. The source archive must be uploaded before the workflow can build the app.
