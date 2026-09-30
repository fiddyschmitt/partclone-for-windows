# ci/test-dist.ps1 - verify the packaged distribution folder is self-contained.
#
# Runs the staged dist binaries from plain PowerShell (outside Cygwin), which
# is exactly how end users run them: DLL resolution must work from the dist
# folder alone. A missing DLL makes the process die with no output, which
# every check below catches.
#
# NOTE: keep this file ASCII-only; Windows PowerShell 5.1 reads BOM-less
# files as ANSI and non-ASCII characters corrupt the parse.

# 'Continue', not 'Stop': some tools legitimately print to stderr (e.g.
# partclone.info rejects --version), and Windows PowerShell 5.1 turns native
# stderr into error records. Failures are tracked explicitly instead.
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path "$root\out")) { throw "out\ missing - run ci/build.sh first" }

# Pick the dist for the version in configure.ac (same detection as
# ci/build.sh), not whichever older build sorts first under out\.
$ver = [regex]::Match((Get-Content "$root\configure.ac" -Raw -ErrorAction Stop), '[0-9]+\.[0-9]+\.[0-9]+').Value
if (-not $ver) { throw "cannot determine partclone version from configure.ac" }
$dist = Get-Item -LiteralPath "$root\out\partclone-$ver-win-x64" -ErrorAction SilentlyContinue
if (-not $dist) { throw "no staged dist folder out\partclone-$ver-win-x64 - run ci/build.sh first" }
Write-Host "Testing dist: $($dist.FullName)"

$failures = @()
Push-Location $dist.FullName
try {
    foreach ($exe in Get-ChildItem *.exe) {
        # partclone tools answer --version; ntfsprogs tools print usage when
        # run bare. Either way we must get output mentioning the tool.
        if ($exe.Name -like 'partclone.*') {
            $out = & ".\$($exe.Name)" --version 2>&1 | Out-String
        } else {
            $out = & ".\$($exe.Name)" 2>&1 | Out-String
        }
        if ($out -notmatch 'artclone|[Uu]sage|NTFS|ntfs') {
            $failures += "$($exe.Name): no recognizable output (missing DLL?)`n$out"
        } else {
            Write-Host ("  ok  {0}" -f $exe.Name)
        }
    }

    # Functional check from outside Cygwin: clone the ext4 image created by
    # ci/test.sh, then verify the produced image.
    $src = "$root\out\test\ext4.fs"
    if (Test-Path $src) {
        & .\partclone.extfs.exe -c -s $src -O "$root\out\test\ext4.dist.img" -F -B -L "$root\out\test\dist_c.log" 2>&1 | Select-Object -Last 1
        if ($LASTEXITCODE -ne 0) { $failures += "dist partclone.extfs clone failed ($LASTEXITCODE)" }
        & .\partclone.chkimg.exe -s "$root\out\test\ext4.dist.img" -B -L "$root\out\test\dist_chk.log" 2>&1 | Select-Object -Last 1
        if ($LASTEXITCODE -ne 0) { $failures += "dist chkimg failed ($LASTEXITCODE)" }
        else { Write-Host "  ok  functional clone + chkimg from PowerShell" }
    } else {
        Write-Host "  (skipping functional test: out\test\ext4.fs not present - run ci/test.sh first)"
    }
}
finally { Pop-Location }

if ($failures) {
    $failures | ForEach-Object { Write-Host "FAIL: $_" -ForegroundColor Red }
    exit 1
}
Write-Host "DIST TESTS PASSED" -ForegroundColor Green
