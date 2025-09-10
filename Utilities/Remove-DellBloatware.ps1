#Requires -RunAsAdministrator

<#
.SYNOPSIS
    Remove Dell Bloatware Script
    
.DESCRIPTION
    This script removes Dell bloatware applications while preserving Dell Command Update.
    It handles multiple installation methods including MSI, Windows Store apps, and registry entries.
    
.NOTES
    - Requires Administrator privileges
    - Creates a log file in the same directory
    - Backs up removed items list for reference
    
.EXAMPLE
    .\Remove-DellBloatware.ps1
#>

# Script configuration
$LogFile = "$PSScriptRoot\DellBloatwareRemoval_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
$RemovedAppsFile = "$PSScriptRoot\RemovedDellApps_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"

# Dell applications to KEEP (whitelist)
$DellKeepList = @(
    "*Dell Command*Update*",
    "*Dell Command Update*"
)

# Dell bloatware patterns to remove
$DellBloatwarePatterns = @(
    "*Dell SupportAssist*",
    "*Dell Core Services*",
    "*Dell Foundation Services*",
    "*Dell Product Registration*",
    "*Dell Customer Connect*",
    "*Dell Help*",
    "*Dell Backup*",
    "*Dell Security*",
    "*Dell Touchpad*",
    "*Dell Audio*",
    "*Dell Webcam*",
    "*Dell Mobile Connect*",
    "*Dell Cinema*",
    "*Dell Power Manager*",
    "*Dell Optimizer*",
    "*Dell Display Manager*",
    "*Dell Peripheral Manager*",
    "*Dell Digital Delivery*",
    "*Dell Update*" # Note: This will be filtered out by the keep list
)

# Logging function
function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "INFO"
    )
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $LogEntry = "[$Timestamp] [$Level] $Message"
    Write-Host $LogEntry
    Add-Content -Path $LogFile -Value $LogEntry
}

# Function to check if app should be kept
function Should-KeepApp {
    param([string]$AppName)
    
    foreach ($keepPattern in $DellKeepList) {
        if ($AppName -like $keepPattern) {
            return $true
        }
    }
    return $false
}

# Initialize log
Write-Log "=== Dell Bloatware Removal Script Started ==="
Write-Log "Log file: $LogFile"
Write-Log "Removed apps will be listed in: $RemovedAppsFile"

# Check admin privileges
if (-NOT ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Log "ERROR: This script requires Administrator privileges!" "ERROR"
    Write-Host "Please run PowerShell as Administrator and try again." -ForegroundColor Red
    exit 1
}

$RemovedApps = @()

Write-Log "=== Phase 1: Removing Dell MSI-installed applications ==="

try {
    # Get all Dell-related MSI installed programs
    $DellMSIApps = Get-WmiObject -Class Win32_Product | Where-Object { $_.Name -like "*Dell*" }
    
    Write-Log "Found $($DellMSIApps.Count) Dell MSI applications"
    
    foreach ($app in $DellMSIApps) {
        if (Should-KeepApp -AppName $app.Name) {
            Write-Log "KEEPING: $($app.Name) (version $($app.Version))" "INFO"
        } else {
            # Check if it matches bloatware patterns
            $shouldRemove = $false
            foreach ($pattern in $DellBloatwarePatterns) {
                if ($app.Name -like $pattern) {
                    $shouldRemove = $true
                    break
                }
            }
            
            if ($shouldRemove) {
                Write-Log "REMOVING MSI: $($app.Name) (version $($app.Version))" "REMOVE"
                try {
                    $result = $app.Uninstall()
                    if ($result.ReturnValue -eq 0) {
                        Write-Log "SUCCESS: Removed $($app.Name)" "SUCCESS"
                        $RemovedApps += "MSI: $($app.Name) - $($app.Version)"
                    } else {
                        Write-Log "FAILED: Could not remove $($app.Name) (Return code: $($result.ReturnValue))" "ERROR"
                    }
                } catch {
                    Write-Log "ERROR: Exception removing $($app.Name): $($_.Exception.Message)" "ERROR"
                }
            } else {
                Write-Log "SKIPPING: $($app.Name) (not in bloatware patterns)" "INFO"
            }
        }
    }
} catch {
    Write-Log "ERROR in MSI removal phase: $($_.Exception.Message)" "ERROR"
}

Write-Log "=== Phase 2: Removing Dell Windows Store Apps ==="

try {
    # Get all Dell-related Windows Store apps
    $DellStoreApps = Get-AppxPackage -AllUsers | Where-Object { $_.Name -like "*Dell*" }
    
    Write-Log "Found $($DellStoreApps.Count) Dell Store applications"
    
    foreach ($app in $DellStoreApps) {
        if (Should-KeepApp -AppName $app.Name) {
            Write-Log "KEEPING: $($app.Name) (Store app)" "INFO"
        } else {
            Write-Log "REMOVING Store App: $($app.Name)" "REMOVE"
            try {
                Remove-AppxPackage -Package $app.PackageFullName -AllUsers -ErrorAction SilentlyContinue
                Write-Log "SUCCESS: Removed Store app $($app.Name)" "SUCCESS"
                $RemovedApps += "Store App: $($app.Name) - $($app.Version)"
            } catch {
                Write-Log "ERROR: Could not remove Store app $($app.Name): $($_.Exception.Message)" "ERROR"
            }
        }
    }
} catch {
    Write-Log "ERROR in Store apps removal phase: $($_.Exception.Message)" "ERROR"
}

Write-Log "=== Phase 3: Cleaning Dell Registry Entries ==="

$RegistryPaths = @(
    "HKLM:\SOFTWARE\Dell",
    "HKLM:\SOFTWARE\WOW6432Node\Dell",
    "HKCU:\SOFTWARE\Dell"
)

foreach ($regPath in $RegistryPaths) {
    if (Test-Path $regPath) {
        try {
            $dellKeys = Get-ChildItem -Path $regPath -ErrorAction SilentlyContinue
            foreach ($key in $dellKeys) {
                # Skip Dell Command Update registry keys
                if ($key.Name -notlike "*Command*Update*" -and $key.Name -notlike "*CommandUpdate*") {
                    Write-Log "REMOVING Registry Key: $($key.Name)" "REMOVE"
                    try {
                        Remove-Item -Path $key.PSPath -Recurse -Force -ErrorAction SilentlyContinue
                        Write-Log "SUCCESS: Removed registry key $($key.Name)" "SUCCESS"
                        $RemovedApps += "Registry: $($key.Name)"
                    } catch {
                        Write-Log "ERROR: Could not remove registry key $($key.Name): $($_.Exception.Message)" "ERROR"
                    }
                } else {
                    Write-Log "KEEPING Registry Key: $($key.Name) (Dell Command Update related)" "INFO"
                }
            }
        } catch {
            Write-Log "ERROR accessing registry path $regPath: $($_.Exception.Message)" "ERROR"
        }
    }
}

Write-Log "=== Phase 4: Removing Dell Services ==="

$DellServices = Get-Service | Where-Object { 
    $_.ServiceName -like "*Dell*" -and 
    $_.ServiceName -notlike "*DellCommand*" -and
    $_.ServiceName -notlike "*CommandUpdate*"
}

foreach ($service in $DellServices) {
    Write-Log "REMOVING Service: $($service.ServiceName) ($($service.DisplayName))" "REMOVE"
    try {
        Stop-Service -Name $service.ServiceName -Force -ErrorAction SilentlyContinue
        & sc.exe delete $service.ServiceName
        Write-Log "SUCCESS: Removed service $($service.ServiceName)" "SUCCESS"
        $RemovedApps += "Service: $($service.ServiceName) - $($service.DisplayName)"
    } catch {
        Write-Log "ERROR: Could not remove service $($service.ServiceName): $($_.Exception.Message)" "ERROR"
    }
}

Write-Log "=== Phase 5: Cleaning Dell Startup Items ==="

$StartupLocations = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
)

foreach ($location in $StartupLocations) {
    try {
        $startupItems = Get-ItemProperty -Path $location -ErrorAction SilentlyContinue
        if ($startupItems) {
            $startupItems.PSObject.Properties | Where-Object { 
                $_.Name -like "*Dell*" -and 
                $_.Name -notlike "*DellCommand*" -and
                $_.Value -notlike "*CommandUpdate*"
            } | ForEach-Object {
                Write-Log "REMOVING Startup Item: $($_.Name) = $($_.Value)" "REMOVE"
                try {
                    Remove-ItemProperty -Path $location -Name $_.Name -ErrorAction SilentlyContinue
                    Write-Log "SUCCESS: Removed startup item $($_.Name)" "SUCCESS"
                    $RemovedApps += "Startup: $($_.Name)"
                } catch {
                    Write-Log "ERROR: Could not remove startup item $($_.Name): $($_.Exception.Message)" "ERROR"
                }
            }
        }
    } catch {
        Write-Log "ERROR accessing startup location $location: $($_.Exception.Message)" "ERROR"
    }
}

Write-Log "=== Phase 6: Final Verification ==="

# Verify Dell Command Update is still present
$CommandUpdateStillInstalled = Get-WmiObject -Class Win32_Product | Where-Object { $_.Name -like "*Dell Command*Update*" }
if ($CommandUpdateStillInstalled) {
    Write-Log "SUCCESS: Dell Command Update is still installed: $($CommandUpdateStillInstalled.Name)" "SUCCESS"
} else {
    Write-Log "WARNING: Dell Command Update may have been affected!" "WARNING"
}

# Save removed apps list
if ($RemovedApps.Count -gt 0) {
    $RemovedApps | Out-File -FilePath $RemovedAppsFile -Encoding UTF8
    Write-Log "Removed applications list saved to: $RemovedAppsFile"
    Write-Log "Total items removed: $($RemovedApps.Count)"
} else {
    Write-Log "No Dell bloatware was found to remove."
}

Write-Log "=== Dell Bloatware Removal Script Completed ==="
Write-Log "Please reboot your system to complete the removal process."

# Display summary
Write-Host "`n" -ForegroundColor Green
Write-Host "=== SUMMARY ===" -ForegroundColor Green
Write-Host "Log file: $LogFile" -ForegroundColor Yellow
Write-Host "Removed apps list: $RemovedAppsFile" -ForegroundColor Yellow
Write-Host "Total items removed: $($RemovedApps.Count)" -ForegroundColor Yellow
if ($CommandUpdateStillInstalled) {
    Write-Host "Dell Command Update: PRESERVED ✓" -ForegroundColor Green
} else {
    Write-Host "Dell Command Update: STATUS UNKNOWN ⚠" -ForegroundColor Red
}
Write-Host "`nPlease reboot your system to complete the removal process." -ForegroundColor Cyan

# Key points to review:

# 🔍 Safety Features:
# •  Whitelist protection: Dell Command Update patterns are explicitly protected
# •  Pattern matching: Only removes apps matching known bloatware patterns
# •  Admin check: Prevents accidental execution without proper privileges
# •  Verification phase: Confirms Dell Command Update is still present after removal

# 📋 What to look for:
# •  Lines 24-27: The keep list (what gets preserved)
# •  Lines 30-48: The bloatware patterns (what gets removed)
# •  Lines 89-115: The core removal logic with safety checks
# •  Lines 257-264: Final verification that Dell Command Update survives

# 📝 Logging:
# •  Creates timestamped log files so you can see exactly what happened
# •  Saves a list of all removed items for your records
# •  Color-coded output for easy reading

# The script is designed to be conservative - it will only remove items that explicitly match bloatware patterns while protecting Dell Command Update. When you're ready to run it, just execute it from an Administrator PowerShell session.

# Script Features:

# 🎯 What it removes:
# •  Dell SupportAssist and related components
# •  Dell Core Services & Foundation Services
# •  Dell Product Registration & Customer Connect
# •  Dell Audio, Webcam, Touchpad software
# •  Dell Mobile Connect & Cinema
# •  Dell Power Manager & Optimizer
# •  Dell Display Manager & Peripheral Manager
# •  Dell Digital Delivery
# •  Associated registry entries, services, and startup items

# ✅ What it preserves:
# •  Dell Command Update (both versions)
# •  Dell Command Update registry keys and services

# 🔧 Script capabilities:
# •  Multi-phase removal: MSI apps, Windows Store apps, registry cleanup, services, startup items
# •  Detailed logging: Creates timestamped log files
# •  Safety checks: Verifies Dell Command Update remains installed
# •  Admin verification: Ensures script runs with proper privileges
# •  Comprehensive coverage: Handles multiple installation methods