param(
    [switch]$UpdateTranslations
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

. "$PSScriptRoot\buildutils.ps1"

#region Initialize build Env and VSDev Shell
. Initialize-BuildEnvironment -EnvironmentName "env-msys2"
#endregion

$cmakeArgs = @("-DCMAKE_EXPORT_COMPILE_COMMANDS=ON")

if ($UpdateTranslations) {
    cmake --build "build" --target "update_translations"
} else {
    Build-CMakeProject `
        -SourcePath "." -RepoName "pineapple-pictures" `
        -ForceRebuild -BuildBaseDir "build" `
        -CMakeArgs $cmakeArgs `
        -SkipInstall -NoSourceIdentifierFolder
}