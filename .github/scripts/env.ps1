if ($IsMacOS) {
    Write-Host "Not supported yet..."
} elseif ($IsLinux) {
    Write-Host "Not supported yet..."
} elseif ($IsWindows) {
    Write-Host "env.ps1 for Windows"
    # If you are building it locally, you probably need something like (commented code):
    #
    # $env:QT_DIR = "D:\SDK\aqt\6.12.1\msvc2022_64"
    # $env:PATH = "$env:QT_DIR\bin;$env:PATH"
    # $env:KF6REDIST_DIR = "C:\path\to\kf6redist-install"
    # $env:DEPENDENCIES_BIN = Join-Path $PWD.Path "dependencies-bin"
    #
    # Save it to env.local.ps1 to override the default.
    #
    # Qt itself is located through qtpaths (Get-QtInstallDir), so only Qt's bin
    # dir needs to be on PATH (install-qt-action takes care of that on CI).
    # KF6REDIST_DIR is exported by the workflow on CI after downloading a
    # kf6redist release (ECM, KF6Archive, zlib).

    # Where the third-party dependencies built by build.ps1 get installed.
    # Must be on CMAKE_PREFIX_PATH so the application (and the dependencies
    # depending on each other) can find them.
    $env:DEPENDENCIES_BIN = Join-Path $PWD.Path "dependencies-bin"
    # kf6redist first, then what build.ps1 builds itself
    $env:CMAKE_PREFIX_PATH = "$env:KF6REDIST_DIR;$env:DEPENDENCIES_BIN"
    # Prefer Ninja over MSBuild for parallel builds
    $env:CMAKE_GENERATOR = "Ninja"
}
