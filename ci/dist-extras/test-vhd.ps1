# partclone for Windows - real-device smoke test (run from an ELEVATED PowerShell)
# Creates a small VHDX, formats it NTFS, writes a test file, takes the disk
# offline, then clones the partition via partclone.ntfs.exe using the same
# /dev/sdXN raw-device path used for physical disks. Read-only on the device;
# everything is cleaned up at the end. No physical disk is touched.

$ErrorActionPreference = 'Stop'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "ERROR: run this script from an elevated (Administrator) PowerShell." -ForegroundColor Red
    exit 1
}

$dist = $PSScriptRoot
$vhd  = Join-Path $env:TEMP 'partclone-vhd-test.vhdx'
$img  = Join-Path $env:TEMP 'partclone-vhd-test.img'
$log  = Join-Path $env:TEMP 'partclone-vhd-test.log'
Remove-Item $vhd, $img, $log -ErrorAction SilentlyContinue

function Invoke-DiskPart([string]$script) {
    $f = Join-Path $env:TEMP 'partclone-dp.txt'
    Set-Content -Path $f -Value $script -Encoding ascii
    $out = diskpart /s $f
    Remove-Item $f
    return $out
}

Write-Host '[1/6] Creating and attaching 256 MB VHDX...'
Invoke-DiskPart @"
create vdisk file="$vhd" maximum=256 type=expandable
select vdisk file="$vhd"
attach vdisk
create partition primary
format fs=ntfs quick label=PCLTEST
assign letter=X
"@ | Out-Null

try {
    Write-Host '[2/6] Writing test payload to X:\ ...'
    $payload = New-Object byte[] (3MB)
    (New-Object Random).NextBytes($payload)
    [IO.File]::WriteAllBytes('X:\payload.bin', $payload)
    $srcHash = (Get-FileHash 'X:\payload.bin' -Algorithm SHA256).Hash

    $diskNo = (Get-DiskImage -ImagePath $vhd | Get-Disk).Number
    $sd = [char](97 + $diskNo)      # disk 0 -> sda, 1 -> sdb, ...
    $dev = "/dev/sd${sd}1"
    Write-Host "    VHD is Windows disk $diskNo -> partclone device $dev"

    Write-Host '[3/6] Taking disk offline (unmounts volume, allows raw access)...'
    Invoke-DiskPart @"
select vdisk file="$vhd"
select partition 1
remove
select disk $diskNo
offline disk
"@ | Out-Null

    Write-Host "[4/6] Cloning $dev with partclone.ntfs.exe ..."
    & "$dist\partclone.ntfs.exe" -c -s $dev -O $img -F -B -L $log
    if ($LASTEXITCODE -ne 0) { throw "partclone.ntfs clone failed (exit $LASTEXITCODE), see $log" }

    Write-Host '[5/6] Verifying image with partclone.chkimg.exe ...'
    & "$dist\partclone.chkimg.exe" -s $img -B -L $log
    if ($LASTEXITCODE -ne 0) { throw "chkimg failed (exit $LASTEXITCODE)" }

    Write-Host '[6/6] Restoring image back to the partition and re-checking payload...'
    & "$dist\partclone.ntfs.exe" -r -s $img -O $dev -F -B -L $log
    if ($LASTEXITCODE -ne 0) { throw "restore failed (exit $LASTEXITCODE)" }

    Invoke-DiskPart @"
select disk $diskNo
online disk
select vdisk file="$vhd"
select partition 1
assign letter=X
"@ | Out-Null
    Start-Sleep 2
    $dstHash = (Get-FileHash 'X:\payload.bin' -Algorithm SHA256).Hash
    if ($srcHash -ne $dstHash) { throw 'payload hash mismatch after restore!' }

    Write-Host ''
    Write-Host 'PASS: clone from raw device, image check, restore to raw device, payload intact.' -ForegroundColor Green
}
finally {
    Write-Host 'Cleaning up (detach + delete VHDX)...'
    Invoke-DiskPart @"
select vdisk file="$vhd"
detach vdisk
"@ | Out-Null
    Remove-Item $vhd, $img, $log -ErrorAction SilentlyContinue
}
