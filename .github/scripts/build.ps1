param(
    [switch]$Deploy,
    [string]$DeployPrefix = "install-msvc"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

# All paths below are relative to the repository root, so make sure we are there
# no matter from where the script gets invoked.
$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location -LiteralPath $repoRoot

. "$PSScriptRoot\buildutils.ps1"

#region Initialize and prepare build/deploy env
. Initialize-BuildEnvironment
if ($IsWindows) {
    Initialize-VSDevShell -DevCmdArguments "-arch=x64 -host_arch=x64"
} else {
    Write-Error "Build is not yet supported on this platform"
    exit 1
}
#endregion

# Provided by the environment (the workflow downloads it on CI, env.local.ps1
# points to a local install): kf6redist ships ECM, KF6Archive and zlib, so only
# what it lacks gets built below. Must be on CMAKE_PREFIX_PATH (see env.ps1).
# https://github.com/BLumia/kf6redist
$kf6RedistDir = $env:KF6REDIST_DIR
if (-not $kf6RedistDir -or -not (Test-Path -LiteralPath $kf6RedistDir -PathType Container)) {
    throw "KF6REDIST_DIR is not set or does not exist: '$kf6RedistDir'. It must point to a kf6redist installation (provides ECM, KF6Archive and zlib)."
}
$kf6BinDir = Join-Path $kf6RedistDir "bin"

# Populated by env.ps1 / env.local.ps1: where the dependencies below are installed to.
$dependenciesBin = $env:DEPENDENCIES_BIN
if (-not $dependenciesBin) {
    throw "DEPENDENCIES_BIN is not set by the environment script (env.ps1 / env.local.ps1)"
}
$dependenciesBuildDir = "build-deps"      # build trees of the dependencies + downloaded archives
$dependenciesSourceDir = "build-deps/src" # git checkouts of the dependencies
$passocVersion = "1.1.0"                  # pineapple-assoc-manager release shipped by -Deploy

#region Deploy
if ($Deploy) {
    $binaryPath = Join-Path (Resolve-Path -LiteralPath $DeployPrefix).Path "bin\ppic.exe"
    if (-not (Test-Path -Path $binaryPath)) {
        throw "Binary not found: $binaryPath. Please build the project first."
    }
    $binDir = Split-Path -Path $binaryPath -Parent

    # KImageFormats plugins (kra/ora, avif, psd, xcf, ...) are shipped next to
    # the application instead of being installed into the Qt installation. They
    # are copied before Deploy-WindowsApp runs so their non-Qt dependencies
    # (KF6Archive, zlib, avif, ...) get resolved by its dependency scan.
    Write-Host "Copying image format plugins ..." -ForegroundColor Yellow
    $kimgPluginDir = Join-Path $dependenciesBin "plugins\imageformats"
    if (-not (Test-Path -Path $kimgPluginDir -PathType Container)) {
        throw "KImageFormats plugins not found: $kimgPluginDir. Please build the project first."
    }
    $imageFormatsDir = Join-Path $binDir "imageformats"
    $null = New-Item -ItemType Directory -Path $imageFormatsDir -Force
    # drop plugins of previous deployments (they may no longer exist upstream)
    Get-ChildItem -Path $imageFormatsDir -Filter "kimg_*.dll" -ErrorAction SilentlyContinue | Remove-Item -Force
    Copy-Item -Path "$kimgPluginDir\*.dll" -Destination $imageFormatsDir -Force
    Write-Host "  Copied: $((Get-ChildItem -Path $kimgPluginDir -Filter '*.dll').Count) plugins" -ForegroundColor Gray

    # passoc: helper executable of the "file association" settings page. Its
    # release assets are per Qt version; the archive is cached under
    # build-deps/downloads and only downloaded again when $passocVersion or the
    # Qt version changes.
    $qtVersion = Get-QtVersion
    if (-not $qtVersion) {
        throw "Unable to query the Qt version via qtpaths (is Qt's bin dir on PATH?)"
    }
    Install-PrebuiltArchive `
        -Url "https://github.com/BLumia/pineapple-assoc-manager/releases/download/$passocVersion/pineapple-assoc-manager-qt$qtVersion-standalone.zip" `
        -Name "pineapple-assoc-manager-$passocVersion-qt$qtVersion" `
        -Destination $binDir `
        -Include @("passoc.exe") `
        -DownloadDir (Join-Path $dependenciesBuildDir "downloads")

    Copy-Item -Path "LICENSE" -Destination $binDir -Force

    Deploy-WindowsApp -BinaryPath $binaryPath -BuildDir "build-msvc" `
        -AdditionalWinDeployQtArgs @("--no-network") `
        -AdditionalSearchDirectories @{
            "." = (Join-Path $dependenciesBin "bin")
            "^KF6" = $kf6BinDir
            "^(intl|z)\.dll$" = $kf6BinDir
        } `
        -CopyVCRuntime
    exit 0
}
#endregion

#region Third-party dependencies (installed into $dependenciesBin)
# ECM, KF6Archive and zlib are taken from kf6redist, see KF6REDIST_DIR above.

# expat: used by exiv2 for XMP metadata
# /utf-8: expat's sources contain UTF-8 characters in comments; MSVC reads
# sources in the system code page unless told otherwise, and e.g. on CP936 the
# comment in lib/random_rand_s.c swallows the newline before an #if (C1020).
Build-CMakeProject -RepoUrl "https://github.com/libexpat/libexpat.git" -Version "R_2_10_0" -RepoName "libexpat" `
    -SourceSubdir "expat" `
    -InstallPrefix $dependenciesBin -BuildBaseDir $dependenciesBuildDir -SourceBaseDir $dependenciesSourceDir `
    -CMakeArgs @("-DCMAKE_C_FLAGS=/utf-8")

# exiv2: image metadata (zlib comes from kf6redist). Brotli/inih have no
# conan-less Windows build path here and only matter for JPEG XL BMFF boxes /
# some INI-ish metadata, so they stay off.
Build-CMakeProject -RepoUrl "https://github.com/exiv2/exiv2.git" -Version "v0.28.9" -RepoName "exiv2" `
    -InstallPrefix $dependenciesBin -BuildBaseDir $dependenciesBuildDir -SourceBaseDir $dependenciesSourceDir `
    -CMakeArgs @(
        "-DEXIV2_ENABLE_BROTLI=OFF",
        "-DEXIV2_ENABLE_INIH=OFF",
        "-DEXIV2_ENABLE_NLS=OFF",
        "-DEXIV2_BUILD_EXIV2_COMMAND=OFF"
    )

# aom: AV1 codec used by libavif. AOM_TARGET_CPU=generic avoids the need for nasm.
# (aom generates its RTCD sources with perl, which needs to be on PATH.)
Check-ExecutableExists "perl"
Build-CMakeProject -RepoUrl "https://aomedia.googlesource.com/aom" -Version "v3.15.3" -RepoName "aom" `
    -InstallPrefix $dependenciesBin -BuildBaseDir $dependenciesBuildDir -SourceBaseDir $dependenciesSourceDir `
    -CMakeArgs @(
        "-DENABLE_DOCS=OFF",
        "-DBUILD_SHARED_LIBS=ON",
        "-DAOM_TARGET_CPU=generic",
        "-DENABLE_TESTS=OFF",
        "-DENABLE_TESTDATA=OFF",
        "-DENABLE_TOOLS=OFF",
        "-DENABLE_EXAMPLES=OFF"
    )

# libavif: AVIF support for KImageFormats (AVIF_LIBYUV=LOCAL builds a vendored libyuv for it)
Build-CMakeProject -RepoUrl "https://github.com/AOMediaCodec/libavif.git" -Version "v1.4.2" -RepoName "libavif" `
    -InstallPrefix $dependenciesBin -BuildBaseDir $dependenciesBuildDir -SourceBaseDir $dependenciesSourceDir `
    -CMakeArgs @(
        "-DAVIF_CODEC_AOM=SYSTEM",
        "-DAVIF_CODEC_AOM_DECODE=ON",
        "-DAVIF_CODEC_AOM_ENCODE=ON",
        "-DAVIF_LIBYUV=LOCAL"
    )

# KImageFormats: the image format plugins themselves. Needs the ECM and KF6Archive
# version shipped by the kf6redist in use (kra/ora readers are built against KF6Archive).
Build-CMakeProject -RepoUrl "https://invent.kde.org/frameworks/kimageformats.git" -Version "v6.33.0" -RepoName "kimageformats" `
    -InstallPrefix $dependenciesBin -BuildBaseDir $dependenciesBuildDir -SourceBaseDir $dependenciesSourceDir `
    -CMakeArgs @(
        "-DBUILD_TESTING=OFF",
        # stage the Qt plugins inside the dependency prefix (<prefix>/plugins/imageformats)
        # instead of the Qt installation; build.ps1 -Deploy copies them next to the app.
        "-DKDE_INSTALL_QTPLUGINDIR=plugins"
    )
#endregion

#region Application
Build-CMakeProject -SourcePath "." -RepoName "pineapple-pictures" -ForceRebuild `
    -BuildBaseDir "build-msvc" -InstallPrefix "install-msvc" -NoSourceIdentifierFolder -AvoidReconfig
#endregion
