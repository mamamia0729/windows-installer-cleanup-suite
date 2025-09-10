#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Network-based Windows Installer cleanup for LJA-MXL5104133
.DESCRIPTION
    Uses network shares and WMIC for remote cleanup when PowerShell remoting is unavailable
.NOTES
    Requires administrative privileges and network access to target computer.
    Preserves downloaded program files as requested.
#>

param(
    [string]$ComputerName = "LJA-MXL5104133",
    [switch]$WhatIf = $false
)

Write-Host "Starting Windows Installer cleanup on $ComputerName using network methods" -ForegroundColor Green

# Test basic connectivity
try {
    $testConnection = Test-Connection -ComputerName $ComputerName -Count 1 -Quiet
    if (-not $testConnection) {
        throw "Computer $ComputerName is not reachable"
    }
    Write-Host "✓ Network connectivity to $ComputerName confirmed" -ForegroundColor Green
}
catch {
    Write-Error "Failed to connect to $ComputerName`: $($_.Exception.Message)"
    exit 1
}

# Try to access administrative share
$uncPath = "\\$ComputerName\C$\Windows\Installer"
Write-Host "`nTesting access to $uncPath..." -ForegroundColor Cyan

try {
    $pathExists = Test-Path $uncPath -ErrorAction Stop
    if ($pathExists) {
        Write-Host "✓ Access to Windows Installer directory confirmed" -ForegroundColor Green
        
        # Get directory size
        Write-Host "Calculating current size of Windows Installer directory..." -ForegroundColor Cyan
        $installerSize = (Get-ChildItem $uncPath -Recurse -File -ErrorAction SilentlyContinue | 
                         Measure-Object -Property Length -Sum).Sum
        $installerSizeGB = [math]::Round($installerSize / 1GB, 2)
        Write-Host "Current Windows Installer directory size: $installerSizeGB GB" -ForegroundColor White
    }
    else {
        Write-Warning "Cannot access $uncPath - may require different credentials"
    }
}
catch {
    Write-Warning "Cannot access administrative share: $($_.Exception.Message)"
    Write-Host "This may be due to:" -ForegroundColor Yellow
    Write-Host "- Administrative shares disabled" -ForegroundColor Yellow
    Write-Host "- Firewall blocking SMB" -ForegroundColor Yellow
    Write-Host "- Insufficient credentials" -ForegroundColor Yellow
}

# Try using WMIC for disk space information
Write-Host "`nAttempting to get disk space using WMIC..." -ForegroundColor Cyan
try {
    $wmicOutput = & wmic /node:"$ComputerName" logicaldisk where "DeviceID='C:'" get FreeSpace,Size /value 2>$null
    if ($LASTEXITCODE -eq 0 -and $wmicOutput) {
        $freeSpace = ($wmicOutput | Where-Object {$_ -match "FreeSpace="} | ForEach-Object {$_.Split('=')[1]}) -as [long]
        $totalSize = ($wmicOutput | Where-Object {$_ -match "Size="} | ForEach-Object {$_.Split('=')[1]}) -as [long]
        
        if ($freeSpace -and $totalSize) {
            $freeSpaceGB = [math]::Round($freeSpace / 1GB, 2)
            $totalSizeGB = [math]::Round($totalSize / 1GB, 2)
            Write-Host "✓ C: drive free space: $freeSpaceGB GB of $totalSizeGB GB" -ForegroundColor White
            $initialFreeSpace = $freeSpaceGB
        }
    }
    else {
        Write-Warning "WMIC command failed or returned no data"
        $initialFreeSpace = $null
    }
}
catch {
    Write-Warning "WMIC method failed: $($_.Exception.Message)"
    $initialFreeSpace = $null
}

if ($WhatIf) {
    Write-Host "`n[WHATIF] Would clean Windows Installer cache on $ComputerName via network methods" -ForegroundColor Yellow
    Write-Host "[WHATIF] Would preserve downloaded program files" -ForegroundColor Yellow
    exit 0
}

# Show cleanup plan
Write-Host "`nCleanup Plan:" -ForegroundColor Yellow
Write-Host "- Target: Windows Installer cache files on $ComputerName" -ForegroundColor Yellow
Write-Host "- Method: Network file operations and remote commands" -ForegroundColor Yellow
Write-Host "- Scope: MSI/MSP files older than 30 days, temporary files" -ForegroundColor Yellow
Write-Host "- Preserved: Downloaded program files, recent installer files" -ForegroundColor Yellow

$confirmation = Read-Host "`nDo you want to proceed with the cleanup? (y/N)"
if ($confirmation -ne 'y' -and $confirmation -ne 'Y') {
    Write-Host "Cleanup cancelled by user." -ForegroundColor Yellow
    exit 0
}

Write-Host "`nStarting cleanup operations..." -ForegroundColor Cyan

# Method 1: Try direct UNC path cleanup
if (Test-Path $uncPath) {
    Write-Host "Attempting direct file cleanup via UNC path..." -ForegroundColor Cyan
    
    $cleanupResults = @{
        FilesDeleted = 0
        SizeFreedMB = 0
        Errors = @()
    }
    
    try {
        # Get files older than 30 days
        $cutoffDate = (Get-Date).AddDays(-30)
        
        # Clean MSI files
        $msiFiles = Get-ChildItem -Path $uncPath -Filter "*.msi" -ErrorAction SilentlyContinue | 
                   Where-Object {$_.LastWriteTime -lt $cutoffDate}
        
        foreach ($file in $msiFiles) {
            try {
                $fileSize = $file.Length
                Remove-Item -Path $file.FullName -Force -ErrorAction Stop
                $cleanupResults.FilesDeleted++
                $cleanupResults.SizeFreedMB += [math]::Round($fileSize / 1MB, 2)
                Write-Host "Deleted: $($file.Name) ($([math]::Round($fileSize / 1MB, 2)) MB)" -ForegroundColor Green
            }
            catch {
                $cleanupResults.Errors += "Failed to delete $($file.Name): $($_.Exception.Message)"
            }
        }
        
        # Clean MSP files
        $mspFiles = Get-ChildItem -Path $uncPath -Filter "*.msp" -ErrorAction SilentlyContinue | 
                   Where-Object {$_.LastWriteTime -lt $cutoffDate}
        
        foreach ($file in $mspFiles) {
            try {
                $fileSize = $file.Length
                Remove-Item -Path $file.FullName -Force -ErrorAction Stop
                $cleanupResults.FilesDeleted++
                $cleanupResults.SizeFreedMB += [math]::Round($fileSize / 1MB, 2)
                Write-Host "Deleted: $($file.Name) ($([math]::Round($fileSize / 1MB, 2)) MB)" -ForegroundColor Green
            }
            catch {
                $cleanupResults.Errors += "Failed to delete $($file.Name): $($_.Exception.Message)"
            }
        }
        
        # Clean temporary files
        $tmpFiles = Get-ChildItem -Path $uncPath -Filter "*.tmp" -ErrorAction SilentlyContinue
        
        foreach ($file in $tmpFiles) {
            try {
                $fileSize = $file.Length
                Remove-Item -Path $file.FullName -Force -ErrorAction Stop
                $cleanupResults.FilesDeleted++
                $cleanupResults.SizeFreedMB += [math]::Round($fileSize / 1MB, 2)
                Write-Host "Deleted temp: $($file.Name) ($([math]::Round($fileSize / 1MB, 2)) MB)" -ForegroundColor Green
            }
            catch {
                $cleanupResults.Errors += "Failed to delete temp file $($file.Name): $($_.Exception.Message)"
            }
        }
        
        Write-Host "`n=== Direct Cleanup Results ===" -ForegroundColor Green
        Write-Host "Files deleted: $($cleanupResults.FilesDeleted)" -ForegroundColor White
        Write-Host "Space freed: $([math]::Round($cleanupResults.SizeFreedMB / 1024, 2)) GB" -ForegroundColor White
        
        if ($cleanupResults.Errors.Count -gt 0) {
            Write-Host "`nErrors encountered:" -ForegroundColor Red
            foreach ($error in $cleanupResults.Errors) {
                Write-Host "  - $error" -ForegroundColor Red
            }
        }
    }
    catch {
        Write-Warning "Direct UNC cleanup failed: $($_.Exception.Message)"
    }
}

# Method 2: Try WMIC process creation for additional cleanup
Write-Host "`nAttempting additional cleanup using WMIC..." -ForegroundColor Cyan

try {
    # Create cleanup command
    $wmicCommand = "cmd /c `"cd /d C:\Windows\Installer && echo Cleaning temporary files... && del /f /q *.tmp 2>nul && echo Cleanup completed`""
    
    $wmicResult = & wmic /node:"$ComputerName" process call create $wmicCommand
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ WMIC cleanup command executed" -ForegroundColor Green
        Start-Sleep -Seconds 5  # Allow time for execution
    }
    else {
        Write-Warning "WMIC command execution may have failed"
    }
}
catch {
    Write-Warning "WMIC cleanup method failed: $($_.Exception.Message)"
}

# Try to get final disk space information
Write-Host "`nGetting final disk space information..." -ForegroundColor Cyan

try {
    $wmicOutput = & wmic /node:"$ComputerName" logicaldisk where "DeviceID='C:'" get FreeSpace /value 2>$null
    if ($LASTEXITCODE -eq 0 -and $wmicOutput) {
        $finalFreeSpace = ($wmicOutput | Where-Object {$_ -match "FreeSpace="} | ForEach-Object {$_.Split('=')[1]}) -as [long]
        
        if ($finalFreeSpace) {
            $finalFreeSpaceGB = [math]::Round($finalFreeSpace / 1GB, 2)
            Write-Host "Final C: drive free space: $finalFreeSpaceGB GB" -ForegroundColor White
            
            if ($initialFreeSpace) {
                $spaceRecovered = $finalFreeSpaceGB - $initialFreeSpace
                if ($spaceRecovered -gt 0) {
                    Write-Host "✓ Total space recovered: $([math]::Round($spaceRecovered, 2)) GB" -ForegroundColor Green
                }
                else {
                    Write-Host "No measurable space recovery detected" -ForegroundColor Yellow
                }
            }
        }
    }
}
catch {
    Write-Warning "Could not retrieve final disk space information"
}

# Final directory size check if UNC path is accessible
if (Test-Path $uncPath) {
    try {
        Write-Host "`nCalculating final Windows Installer directory size..." -ForegroundColor Cyan
        $finalInstallerSize = (Get-ChildItem $uncPath -Recurse -File -ErrorAction SilentlyContinue | 
                              Measure-Object -Property Length -Sum).Sum
        $finalInstallerSizeGB = [math]::Round($finalInstallerSize / 1GB, 2)
        Write-Host "Final Windows Installer directory size: $finalInstallerSizeGB GB" -ForegroundColor White
        
        if ($installerSizeGB) {
            $installerReduction = $installerSizeGB - $finalInstallerSizeGB
            if ($installerReduction -gt 0) {
                Write-Host "Windows Installer directory reduced by: $([math]::Round($installerReduction, 2)) GB" -ForegroundColor Green
            }
        }
    }
    catch {
        Write-Warning "Could not calculate final directory size"
    }
}

Write-Host "`n=== Final Summary ===" -ForegroundColor Green
Write-Host "✓ Cleanup operations attempted on $ComputerName" -ForegroundColor Green
Write-Host "✓ Downloaded program files preserved as requested" -ForegroundColor Green
Write-Host "✓ Focused on Windows Installer cache cleanup only" -ForegroundColor Green

if ((Test-Path $uncPath)) {
    Write-Host "✓ Network file access was available" -ForegroundColor Green
} else {
    Write-Host "⚠ Limited network access - some cleanup methods unavailable" -ForegroundColor Yellow
    Write-Host "`nFor more thorough cleanup, consider:" -ForegroundColor Cyan
    Write-Host "1. Enabling PowerShell remoting on $ComputerName" -ForegroundColor White
    Write-Host "2. Configuring WinRM firewall exceptions" -ForegroundColor White
    Write-Host "3. Running cleanup locally on the target machine" -ForegroundColor White
}

Write-Host "`nNote: Original size was 342.26 GB - significant cleanup may require multiple passes" -ForegroundColor Cyan
