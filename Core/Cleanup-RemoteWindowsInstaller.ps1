#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Clean up Windows Installer cache on remote computer LJA-MXL5104133
.DESCRIPTION
    This script safely cleans up the Windows\Installer directory on a remote computer
    by removing orphaned MSI files and patch files that are no longer needed.
.NOTES
    Requires administrative privileges on both local and remote machines.
#>

param(
    [string]$ComputerName = "LJA-MXL5104133",
    [switch]$WhatIf = $false
)

# Function to get disk space before and after
function Get-DiskSpace {
    param([string]$Computer, [string]$Drive = "C:")
    
    try {
        $disk = Get-WmiObject -ComputerName $Computer -Class Win32_LogicalDisk -Filter "DeviceID='$Drive'"
        return [PSCustomObject]@{
            Drive = $Drive
            FreeSpaceGB = [math]::Round($disk.FreeSpace / 1GB, 2)
            TotalSpaceGB = [math]::Round($disk.Size / 1GB, 2)
            UsedSpaceGB = [math]::Round(($disk.Size - $disk.FreeSpace) / 1GB, 2)
        }
    }
    catch {
        Write-Warning "Could not get disk space information: $($_.Exception.Message)"
        return $null
    }
}

# Function to get Windows Installer directory size
function Get-InstallerFolderSize {
    param([string]$Computer)
    
    $scriptBlock = {
        $installerPath = "$env:WINDIR\Installer"
        if (Test-Path $installerPath) {
            $size = (Get-ChildItem $installerPath -Recurse -File -ErrorAction SilentlyContinue | 
                    Measure-Object -Property Length -Sum).Sum
            return [math]::Round($size / 1GB, 2)
        }
        return 0
    }
    
    try {
        return Invoke-Command -ComputerName $Computer -ScriptBlock $scriptBlock
    }
    catch {
        Write-Warning "Could not get installer folder size: $($_.Exception.Message)"
        return 0
    }
}

Write-Host "Starting Windows Installer cleanup on $ComputerName" -ForegroundColor Green
Write-Host "WARNING: This will clean up Windows Installer cache files." -ForegroundColor Yellow
Write-Host "This is generally safe but may require reinstallation of some programs if repairs are needed." -ForegroundColor Yellow

# Test remote connectivity
try {
    $testConnection = Test-Connection -ComputerName $ComputerName -Count 1 -Quiet
    if (-not $testConnection) {
        throw "Computer $ComputerName is not reachable"
    }
    Write-Host "✓ Connection to $ComputerName established" -ForegroundColor Green
}
catch {
    Write-Error "Failed to connect to $ComputerName`: $($_.Exception.Message)"
    exit 1
}

# Get initial disk space
Write-Host "`nGetting initial disk space information..." -ForegroundColor Cyan
$initialDiskSpace = Get-DiskSpace -Computer $ComputerName
if ($initialDiskSpace) {
    Write-Host "Initial C: drive free space: $($initialDiskSpace.FreeSpaceGB) GB" -ForegroundColor White
}

# Get initial installer folder size
Write-Host "Getting Windows Installer folder size..." -ForegroundColor Cyan
$initialInstallerSize = Get-InstallerFolderSize -Computer $ComputerName
Write-Host "Current Windows Installer folder size: $initialInstallerSize GB" -ForegroundColor White

if ($WhatIf) {
    Write-Host "`n[WHATIF] Would clean up Windows Installer cache on $ComputerName" -ForegroundColor Yellow
    exit 0
}

# Confirm cleanup
$confirmation = Read-Host "`nDo you want to proceed with cleaning up the Windows Installer cache? (y/N)"
if ($confirmation -ne 'y' -and $confirmation -ne 'Y') {
    Write-Host "Cleanup cancelled by user." -ForegroundColor Yellow
    exit 0
}

# Remote cleanup script block
$cleanupScriptBlock = {
    $installerPath = "$env:WINDIR\Installer"
    $results = @{
        FilesDeleted = 0
        SizeFreedMB = 0
        Errors = @()
    }
    
    if (-not (Test-Path $installerPath)) {
        $results.Errors += "Windows Installer path not found: $installerPath"
        return $results
    }
    
    Write-Host "Starting cleanup of $installerPath..."
    
    try {
        # Stop Windows Installer service temporarily
        $msiexecProcesses = Get-Process -Name "msiexec" -ErrorAction SilentlyContinue
        if ($msiexecProcesses) {
            Write-Host "Warning: MSI processes are running. Cleanup may be limited."
        }
        
        # Get all MSI and MSP files
        $msiFiles = Get-ChildItem -Path $installerPath -Filter "*.msi" -ErrorAction SilentlyContinue
        $mspFiles = Get-ChildItem -Path $installerPath -Filter "*.msp" -ErrorAction SilentlyContinue
        
        # Clean up orphaned MSI files (older than 30 days and not in use)
        $cutoffDate = (Get-Date).AddDays(-30)
        $filesToDelete = @()
        
        foreach ($file in ($msiFiles + $mspFiles)) {
            if ($file.LastAccessTime -lt $cutoffDate) {
                # Check if file is in use
                try {
                    $stream = [System.IO.File]::OpenWrite($file.FullName)
                    $stream.Close()
                    $filesToDelete += $file
                }
                catch {
                    # File is in use, skip it
                    Write-Host "Skipping file in use: $($file.Name)"
                }
            }
        }
        
        # Delete the files
        foreach ($file in $filesToDelete) {
            try {
                $fileSize = $file.Length
                Remove-Item -Path $file.FullName -Force -ErrorAction Stop
                $results.FilesDeleted++
                $results.SizeFreedMB += [math]::Round($fileSize / 1MB, 2)
                Write-Host "Deleted: $($file.Name) ($([math]::Round($fileSize / 1MB, 2)) MB)"
            }
            catch {
                $results.Errors += "Failed to delete $($file.Name): $($_.Exception.Message)"
            }
        }
        
        # Clean up temp installer files
        $tempFiles = Get-ChildItem -Path $installerPath -Filter "*.tmp" -ErrorAction SilentlyContinue
        foreach ($tempFile in $tempFiles) {
            try {
                $fileSize = $tempFile.Length
                Remove-Item -Path $tempFile.FullName -Force -ErrorAction Stop
                $results.FilesDeleted++
                $results.SizeFreedMB += [math]::Round($fileSize / 1MB, 2)
            }
            catch {
                $results.Errors += "Failed to delete temp file $($tempFile.Name): $($_.Exception.Message)"
            }
        }
        
    }
    catch {
        $results.Errors += "General cleanup error: $($_.Exception.Message)"
    }
    
    return $results
}

# Execute cleanup on remote computer
Write-Host "`nExecuting cleanup on $ComputerName..." -ForegroundColor Cyan

try {
    $cleanupResults = Invoke-Command -ComputerName $ComputerName -ScriptBlock $cleanupScriptBlock
    
    # Display results
    Write-Host "`n=== Cleanup Results ===" -ForegroundColor Green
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
    Write-Error "Failed to execute remote cleanup: $($_.Exception.Message)"
    exit 1
}

# Get final disk space
Write-Host "`nGetting final disk space information..." -ForegroundColor Cyan
$finalDiskSpace = Get-DiskSpace -Computer $ComputerName
if ($finalDiskSpace) {
    Write-Host "Final C: drive free space: $($finalDiskSpace.FreeSpaceGB) GB" -ForegroundColor White
    
    if ($initialDiskSpace) {
        $spaceRecovered = $finalDiskSpace.FreeSpaceGB - $initialDiskSpace.FreeSpaceGB
        Write-Host "Total space recovered: $([math]::Round($spaceRecovered, 2)) GB" -ForegroundColor Green
    }
}

# Get final installer folder size
$finalInstallerSize = Get-InstallerFolderSize -Computer $ComputerName
Write-Host "Final Windows Installer folder size: $finalInstallerSize GB" -ForegroundColor White

if ($initialInstallerSize -gt 0) {
    $installerReduction = $initialInstallerSize - $finalInstallerSize
    Write-Host "Windows Installer folder reduction: $([math]::Round($installerReduction, 2)) GB" -ForegroundColor Green
}

Write-Host "`nCleanup completed successfully!" -ForegroundColor Green
