# Build script for Bugtracker V2 Installer
# Builds both .NET projects, generates the WiX source from the template, then compiles the MSI.
#
# Usage:
#   .\build-installer.ps1                            # Release build, version 2.1.2
#   .\build-installer.ps1 -Version "2.2.0"           # Custom version
#   .\build-installer.ps1 -Configuration Debug       # Debug build

param(
    [string]$Configuration = "Release",
    [string]$Version       = "2.1.2"
)

$ErrorActionPreference = "Stop"

# ─── Configuration ────────────────────────────────────────────────────────────
# Paths to the sibling repositories. Adjust these if your local checkout uses
# different folder names or a different directory layout.

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir   = Split-Path -Parent $ScriptDir

$BugtrackerDir = Join-Path $RootDir "Bugtracker"
$UIDir         = Join-Path $RootDir "BugtrackerDiagnosticsUI"

# ─── Functions ────────────────────────────────────────────────────────────────

function Invoke-DotnetBuild {
    param(
        [string]$ProjectPath,
        [string]$Configuration
    )
    & dotnet build $ProjectPath -c $Configuration -p:Platform=x64
    if ($LASTEXITCODE -ne 0) {
        Write-Error "dotnet build failed for: $ProjectPath"
        exit 1
    }
}

function Invoke-GenerateWxs {
    param(
        [string]$SourceDir,
        [string]$TemplateFile,
        [string]$OutputFile,
        [string]$Version,
        [string]$SetupDir
    )

    # Collect all files in the build output except the core Bugtracker files,
    # which are defined as static named components in the template.
    $coreFiles = @(
        "BugtrackerSystem.exe",
        "BugtrackerSystem.dll",
        "BugtrackerSystem.dll.config",
        "BugTrackerUploader.dll"
    )
    $dependencyFiles = Get-ChildItem -Path $SourceDir -File |
        Where-Object { $_.Name -notin $coreFiles }

    # Generate a <Component> and a <ComponentRef> for each dependency file.
    # GUIDs are derived deterministically from the filename via MD5 so they
    # are stable across builds as long as the filename does not change.
    $componentId   = 1000
    $components    = [System.Collections.Generic.List[string]]::new()
    $componentRefs = [System.Collections.Generic.List[string]]::new()

    foreach ($file in $dependencyFiles) {
        $guidBytes = [System.Security.Cryptography.MD5]::Create().ComputeHash(
            [System.Text.Encoding]::UTF8.GetBytes("Bugtracker.Dep.$($file.Name)")
        )
        $guid = [System.Guid]::new($guidBytes).ToString().ToUpper()

        $components.Add(
            "      <Component Id=""Dep$componentId"" Guid=""$guid"">`n" +
            "        <File Id=""File$componentId"" Source=""`$(var.SourceDir)\$($file.Name)"" />`n" +
            "      </Component>"
        )
        $componentRefs.Add("      <ComponentRef Id=""Dep$componentId"" />")
        $componentId++
    }

    # Read the template and substitute all tokens.
    $content = [System.IO.File]::ReadAllText($TemplateFile, [System.Text.Encoding]::UTF8)
    $content = $content.Replace("{{VERSION}}",               $Version)
    $content = $content.Replace("{{SETUP_DIR}}",             $SetupDir)
    $content = $content.Replace("{{COMPONENT_REFS}}",        ($componentRefs -join "`n"))
    $content = $content.Replace("{{DEPENDENCY_COMPONENTS}}", ($components    -join "`n`n"))

    # Write UTF-8 without BOM to avoid encoding issues in the generated XML.
    [System.IO.File]::WriteAllText(
        $OutputFile,
        $content,
        (New-Object System.Text.UTF8Encoding $false)
    )

    Write-Host "Generated WiX source file: $OutputFile" -ForegroundColor Green
    Write-Host "Included $($dependencyFiles.Count) dependency DLLs" -ForegroundColor Cyan
}

# ─── Paths ────────────────────────────────────────────────────────────────────

$UIProject    = Join-Path $UIDir         "Bugtracker UI.csproj"
$MainProject  = Join-Path $BugtrackerDir "Bugtracker.csproj"
$SourceDir    = Join-Path $BugtrackerDir "bin\x64\$Configuration\net10.0-windows10.0.22621.0"
$OutputDir    = Join-Path $ScriptDir     "bin\$Configuration"
$TemplateFile = Join-Path $ScriptDir     "BugtrackerV2.wxs.template"
$GeneratedWxs = Join-Path $ScriptDir     "BugtrackerV2-Generated.wxs"

# ─── Build ────────────────────────────────────────────────────────────────────

Write-Host "=== Building Bugtracker V2 Installer ===" -ForegroundColor Cyan
Write-Host "Configuration: $Configuration" -ForegroundColor Yellow
Write-Host "Version: $Version" -ForegroundColor Yellow
Write-Host ""

# Step 1: Clean
Write-Host "Step 1: Cleaning previous builds..." -ForegroundColor Green
if (Test-Path $OutputDir) { Remove-Item -Path $OutputDir -Recurse -Force }
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

# Step 2: Build GUI plugin
Write-Host "Step 2: Building Bugtracker Diagnostics UI..." -ForegroundColor Green
Invoke-DotnetBuild -ProjectPath $UIProject -Configuration $Configuration

# Step 3: Build main application
Write-Host "Step 3: Building Bugtracker application..." -ForegroundColor Green
Invoke-DotnetBuild -ProjectPath $MainProject -Configuration $Configuration

# Step 4: Generate WiX source from template
Write-Host "Step 4: Generating WiX source file..." -ForegroundColor Green
Invoke-GenerateWxs `
    -SourceDir    $SourceDir `
    -TemplateFile $TemplateFile `
    -OutputFile   $GeneratedWxs `
    -Version      $Version `
    -SetupDir     "$ScriptDir\"

# Step 5: Compile MSI
Write-Host "Step 5: Building MSI installer..." -ForegroundColor Green
$WixArgs = @(
    "build",
    "-arch", "x64",
    "-ext",  "WixToolset.Util.wixext",
    "-ext",  "WixToolset.UI.wixext",
    "-d",    "SourceDir=$SourceDir",
    "-d",    "Version=$Version",
    "-o",    "$OutputDir\BugtrackerV2-$Version.msi",
    $GeneratedWxs
)
Write-Host "Running: wix $($WixArgs -join ' ')" -ForegroundColor Gray
& wix @WixArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error "WiX build failed"
    exit 1
}

Write-Host ""
Write-Host "=== Build Successful! ===" -ForegroundColor Green
Write-Host "Installer created at: $OutputDir\BugtrackerV2-$Version.msi" -ForegroundColor Cyan
Write-Host ""
Write-Host "To install, run: msiexec /i `"$OutputDir\BugtrackerV2-$Version.msi`"" -ForegroundColor Yellow
