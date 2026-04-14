# Bugtracker V2 WiX Installer

This folder contains the WiX Toolset-based installer for [Bugtracker V2](https://github.com/Radiologie-IT/Bugtracker) and its [UI Plugin](https://github.com/Radiologie-IT/BugtrackerDiagnosticsUI).

## Why WiX?

This replaces the old Visual Studio Setup Project (`.vdproj`) with a modern, command-line friendly installer that:
- **Works from VS Code and the command line**
- Uses the **same UpgradeCode** (`E8FB2A21-ACEB-47E8-96A1-08F46A317628`) to maintain application identity
- Automatically removes previous versions when upgrading
- Can be integrated into CI/CD pipelines

## Repository Layout

The build script references the other two projects via path variables. By default it expects all three repositories to be cloned as siblings in the same parent directory, using these exact folder names:

```
parent-directory/
├── [Bugtracker/](https://github.com/Radiologie-IT/Bugtracker)                  
├── [BugtrackerDiagnosticsUI/](https://github.com/Radiologie-IT/BugtrackerDiagnosticsUI)
└── [BugtrackerSetup/](https://github.com/Radiologie-IT/BugtrackerSetup)
```

If your local checkout uses different folder names or a different layout, edit the two path variables near the top of `build-installer.ps1`:

```powershell
$BugtrackerDir = Join-Path $RootDir "Bugtracker"
$UIDir         = Join-Path $RootDir "BugtrackerDiagnosticsUI"
```

## Prerequisites

WiX Toolset v5 must be installed as a global dotnet tool:

```powershell
dotnet tool install --global wix --version 5.0.2
```

## Building the Installer

### Quick Build (Release)

```powershell
cd BugtrackerSetup
.\build-installer.ps1
```

This will:
1. Build the Bugtracker Diagnostics UI plugin
2. Build the main Bugtracker application
3. Harvest all DLL dependencies
4. Create the MSI installer at `bin\Release\BugtrackerV2-$version.msi`

### Custom Configuration

```powershell
# Build Debug installer
.\build-installer.ps1 -Configuration Debug

# Build with custom version
.\build-installer.ps1 -Version "2.1.1"

# Both options
.\build-installer.ps1 -Configuration Release -Version "2.2.0"
```

## Updating the Version

To release a new version, run the build script with the new version number:

```powershell
.\build-installer.ps1 -Version "2.2.0"
```

**IMPORTANT:** The `UpgradeCode` must **never change**. This GUID identifies the application across all versions and enables automatic upgrades.

## Installer Behavior

- **Upgrade Strategy:** `MajorUpgrade` with `AllowSameVersionUpgrades="yes"`
- **Install Location:** `C:\Program Files\Bugtracker V2\`
- **Start Menu Shortcut:** Created in "Bugtracker V2" folder
- **Previous Versions:** Automatically removed during upgrade
- **Platform:** x64 only

## File Structure

```
build-installer.ps1          - Build script (entry point)
BugtrackerV2.wxs.template    - WiX installer template (edit this)
BugtrackerV2-Generated.wxs   - Auto-generated from the template on each build (do not edit)
bugtracker.ico               - Application icon for Add/Remove Programs
bugtracker-banner.bmp        - Installer banner (493x58 px, 24-bit BMP)
bugtracker-dialog.bmp        - Installer dialog background (493x312 px, 24-bit BMP)
bin/                         - Output folder for MSI files
```

## Testing the Installer

Install:
```powershell
msiexec /i "bin\Release\BugtrackerV2-X.Y.Z.msi"
```

Install with logging:
```powershell
msiexec /i "bin\Release\BugtrackerV2-X.Y.Z.msi" /l*v install.log
```

Uninstall:
```powershell
msiexec /x "bin\Release\BugtrackerV2-X.Y.Z.msi"
```

## Troubleshooting

**Error: "wix: command not found"**
- Install WiX: `dotnet tool install --global wix --version 5.0.2`

**Build fails at harvest step**
- Ensure the application is built first
- Check that `Bugtracker\bin\x64\Release\net10.0-windows10.0.22621.0\` exists

**Installer won't upgrade previous version**
- Verify `UpgradeCode` matches in both installers
- Check version numbers (new version must be higher)

## Key Differences from Old Setup

| Old (vdproj) | New (WiX) |
|--------------|-----------|
| Visual Studio only | Command line + VS Code |
| Manual file selection | Automatic harvesting |
| Binary format | XML source |
| Manual GUID generation | Build script handles it |
| Hard to version control | Git-friendly XML |

## Application Identity

The application identity is preserved through the `UpgradeCode`:
- **UpgradeCode:** `E8FB2A21-ACEB-47E8-96A1-08F46A317628` (never changes)
- **ProductCode:** Generated per build (changes each version)
- **Version:** Passed via `-Version` parameter at build time (increment for each release)
