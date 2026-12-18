# ModernFlyouts 0.10.0-beta.5 — P0 test rebuild

Upstream baseline: `f2551ec480a7ef19ab2e519fa529ad5cd75c54b0` (2024-11-12).
This is a local-testing build, not an official upstream release or a production distribution. It intentionally retains the original .NET 9 target and WPF flyout implementation to isolate the expired signing certificate from functional changes. .NET 9 is out of support; migrate only after validating P0.

## Build

Run **P0 - beta.5 x64 test package** on `dev/beta5-rebuild` in GitHub Actions. Windows Server 2022 runner and .NET 9 SDK are used. The workflow publishes the original C# project using the x64 self-contained single-file profile (no separate runtime installation required), then packages the result with the Windows SDK instead of the obsolete Azure pipeline or old precompiled host. The original beta.5 starts ModernFlyouts.exe directly.

Packaging-only differences:
- Distinct package name `GAGOIL.ModernFlyouts.Test`, publisher `CN=GAGOIL ModernFlyouts Test`, version 0.10.0.5. The official package and its data remain separate.
- Original manifest entry point, startup task and capabilities retained; display labels identify the test build; startup is disabled initially for manual testing. Package assets use the original 100% scale logos, while in-app localization is unchanged.
- Keep the newer of the duplicate CommunityToolkit.Mvvm references in Core during the build (8.3.2).
- A new nonexportable code-signing certificate is generated on the runner per build, valid for 365 days. Only its public CER is exported. No private key is uploaded or stored in the repo. This is suitable for testing only; each new build will have a different certificate.

## Verify and install (Windows 10 LTSC 2021 x64)

Download the artifact from the successful run, not a random binary. Extract it, check SHA256SUMS.txt and the certificate thumbprint against the run's logs. Exit any already running ModernFlyouts first; both builds still use the same process coordination names. Do not run two versions simultaneously.

From an elevated PowerShell in the extracted artifact directory, after confirming the provenance:
```powershell
Import-Certificate -FilePath .\ModernFlyouts-Test.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople
```
Then from PowerShell as your usual Windows user:
```powershell
Add-AppxPackage -Path .\ModernFlyouts-beta5-P0-x64.msix
```
Launch **ModernFlyouts (P0 Test)** from Start. No root certificate import, security policy change or disabling Defender is needed. Do not use this if company policy disallows self-signed apps.

## Acceptance checks

- Package installs and is registered for the intended user.
- App starts and remains running; tray icon, Settings window.
- Volume up/down/mute, media controls, lock keys (Caps/Num), settings persistence after restart.
- Optional startup behavior; native Windows flyout returns after exiting the application.
- Record any exception from the Application / .NET Runtime event log if the app exits.
- Build success itself does not establish runtime compatibility.

## Rollback

Exit the test app from the tray. Remove only the test package with:
```powershell
Get-AppxPackage -Name GAGOIL.ModernFlyouts.Test | Remove-AppxPackage
```
Remove the exact test certificate via the certificate manager (Local Computer > Trusted People), using the recorded thumbprint to identify it. Do not remove unrelated certificates.

Retain upstream LICENSE/NOTICE attribution.
