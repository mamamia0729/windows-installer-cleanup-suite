#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Clean up Windows Installer cache on remote computer using Disk Cleanup utility
.DESCRIPTION
    This script uses the built-in Windows Disk Cleanup utility to safely clean up
    the Windows Installer cache on a remote computer. This is the Microsoft-recommended approach.
.NOTES
    Requires administrative privileges on both local and remote machines.
#>

param(
    [string]$ComputerName = "LJA-MXL5104133",
    [switch]$WhatIf = $false
)

# Function to get disk space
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

Write-Host "Starting Windows Installer cleanup on $ComputerName using Disk Cleanup utility" -ForegroundColor Green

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

if ($WhatIf) {
    Write-Host "`n[WHATIF] Would run Disk Cleanup on $ComputerName to clean Windows Installer cache" -ForegroundColor Yellow
    exit 0
}

# Confirm cleanup
Write-Host "`nThis will use Windows Disk Cleanup utility to clean up:" -ForegroundColor Yellow
Write-Host "- Windows Installer cache files" -ForegroundColor Yellow
Write-Host "- Temporary files" -ForegroundColor Yellow
Write-Host "- Windows Update cleanup files" -ForegroundColor Yellow
Write-Host "- System error memory dump files" -ForegroundColor Yellow
Write-Host "`nNOTE: Downloaded program files will be preserved" -ForegroundColor Cyan

$confirmation = Read-Host "`nDo you want to proceed with the cleanup? (y/N)"
if ($confirmation -ne 'y' -and $confirmation -ne 'Y') {
    Write-Host "Cleanup cancelled by user." -ForegroundColor Yellow
    exit 0
}

# Remote cleanup using Disk Cleanup utility
$diskCleanupScriptBlock = {
    $results = @{
        Success = $false
        Output = ""
        Errors = @()
    }
    
    try {
        # Configure Disk Cleanup to clean specific items
        $sageset = 100  # Use sageset 100 for our custom cleanup
        
        # Set registry keys for what to clean (Windows Installer Cache and related items)
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches"
        
        # Windows Installer cache
        Set-ItemProperty -Path "$regPath\Windows Installer Cleanup" -Name "StateFlags0100" -Value 2 -ErrorAction SilentlyContinue
        
        # Downloaded Program Files - SKIP (preserve these files)
        # Set-ItemProperty -Path "$regPath\Downloaded Program Files" -Name "StateFlags0100" -Value 2 -ErrorAction SilentlyContinue
        
        # Temporary Files
        Set-ItemProperty -Path "$regPath\Temporary Files" -Name "StateFlags0100" -Value 2 -ErrorAction SilentlyContinue
        
        # Windows Update Cleanup
        Set-ItemProperty -Path "$regPath\Windows Update Cleanup" -Name "StateFlags0100" -Value 2 -ErrorAction SilentlyContinue
        
        # System error memory dump files
        Set-ItemProperty -Path "$regPath\System error memory dump files" -Name "StateFlags0100" -Value 2 -ErrorAction SilentlyContinue
        
        Write-Host "Registry configured for cleanup..."
        
        # Run cleanmgr with the configured settings
        $cleanmgrPath = "$env:WINDIR\System32\cleanmgr.exe"
        if (Test-Path $cleanmgrPath) {
            Write-Host "Running Disk Cleanup utility..."
            $process = Start-Process -FilePath $cleanmgrPath -ArgumentList "/sagerun:100" -Wait -PassThru -NoNewWindow
            
            if ($process.ExitCode -eq 0) {
                $results.Success = $true
                $results.Output = "Disk Cleanup completed successfully"
            }
            else {
                $results.Errors += "Disk Cleanup exited with code: $($process.ExitCode)"
            }
        }
        else {
            $results.Errors += "Disk Cleanup utility not found at $cleanmgrPath"
        }
        
        # Clean up registry keys
        Remove-ItemProperty -Path "$regPath\Windows Installer Cleanup" -Name "StateFlags0100" -ErrorAction SilentlyContinue
        # Downloaded Program Files registry key not set, so no cleanup needed
        Remove-ItemProperty -Path "$regPath\Temporary Files" -Name "StateFlags0100" -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path "$regPath\Windows Update Cleanup" -Name "StateFlags0100" -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path "$regPath\System error memory dump files" -Name "StateFlags0100" -ErrorAction SilentlyContinue
    }
    catch {
        $results.Errors += "Error during cleanup: $($_.Exception.Message)"
    }
    
    return $results
}

# Execute cleanup
Write-Host "`nExecuting Disk Cleanup on $ComputerName..." -ForegroundColor Cyan

try {
    $cleanupResults = Invoke-Command -ComputerName $ComputerName -ScriptBlock $diskCleanupScriptBlock
    
    # Display results
    Write-Host "`n=== Cleanup Results ===" -ForegroundColor Green
    
    if ($cleanupResults.Success) {
        Write-Host "✓ $($cleanupResults.Output)" -ForegroundColor Green
    }
    else {
        Write-Host "✗ Cleanup encountered issues" -ForegroundColor Red
    }
    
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
Start-Sleep -Seconds 5  # Wait for cleanup to complete
$finalDiskSpace = Get-DiskSpace -Computer $ComputerName

if ($finalDiskSpace) {
    Write-Host "Final C: drive free space: $($finalDiskSpace.FreeSpaceGB) GB" -ForegroundColor White
    
    if ($initialDiskSpace) {
        $spaceRecovered = $finalDiskSpace.FreeSpaceGB - $initialDiskSpace.FreeSpaceGB
        if ($spaceRecovered -gt 0) {
            Write-Host "Total space recovered: $([math]::Round($spaceRecovered, 2)) GB" -ForegroundColor Green
        }
        else {
            Write-Host "No significant space recovery detected. This may be normal if files were in use." -ForegroundColor Yellow
        }
    }
}

Write-Host "`nCleanup process completed!" -ForegroundColor Green
Write-Host "`nNote: Some installer files may not be deleted if they are still referenced by installed programs." -ForegroundColor Cyan
Write-Host "For more aggressive cleanup, you may need to use third-party tools or manual deletion." -ForegroundColor Cyan
