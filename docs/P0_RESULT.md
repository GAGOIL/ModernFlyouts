# P0 build result (2026-12-18)

Status: Windows CI build, package signing and signature verification PASS. Windows 10 LTSC 2021 interactive acceptance test remains PENDING.

- Upstream baseline: `f2551ec480a7ef19ab2e519fa529ad5cd75c54b0`
- Build commit: `c0d9d61229a1150b25d4c5aeeca0d61658a2bb4c`
- [Actions run #50248629449](https://github.com/GAGOIL/ModernFlyouts/actions/runs/50248629449)
- [Artifact ZIP](https://github.com/GAGOIL/ModernFlyouts/actions/runs/50248629449/artifacts/17205054034) (expires 2027-01-01 07:33 UTC)
- ZIP SHA-256: `1f569c4e59274b3e719d0bd753789b45865ea511572bb614191f4eecc0b7bd2d`
- SDK: .NET 9.0.321; Windows SDK 10.0.26100.0.
- Test cert thumbprint: `8BECD0D5407FF0727125B0DB7B6DDF4324A9943B`
- Test cert expires 2027-12-18 07:33 UTC.
- SignTool reported successfully signed and verified.

## Known build warnings

- Multilingual App Toolkit missing; existing checked-in resources are built.
- CS0652, CS1998, CS0414 warnings in upstream Core.
- **IL3002** in BandWindow.cs: Marshal.GetHINSTANCE may return -1 for single-file embedded assemblies. This is especially relevant for a startup/visibility failure. If P0 cannot launch or display flyout, trial a multi-file self-contained MSIX with the same C# source and compare, before changing runtime or hook logic.
- .NET 9 is EOL; P0 is diagnostic only.

## Next step

Follow [P0_REBUILD.md](P0_REBUILD.md). Confirm install, launch, volume and lock-key flyouts, settings persistence, and exit restores the original Windows flyout on the user's actual Windows 10 LTSC 21H2 system. Do not mark P0 runtime PASS without this result.
