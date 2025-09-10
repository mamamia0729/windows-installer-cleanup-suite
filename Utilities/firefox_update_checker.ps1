# firefox_update_checker.ps1: Find Firefox version and update events
# Purpose: Check current Firefox version and past update/install events
# Uses: Arrays, conditions (beginner-friendly)

# Function to get Firefox version from file system
function Get-FirefoxVersion {
    $paths = @(
        "C:\Program Files\Mozilla Firefox\firefox.exe",
        "C:\Program Files (x86)\Mozilla Firefox\firefox.exe",
        "C:\Users\*\AppData\Local\Mozilla Firefox\firefox.exe"
    )
    $found = $false
    foreach ($path in $paths) {
        $files = Get-ChildItem -Path $path -ErrorAction SilentlyContinue
        foreach ($file in $files) {
            $version = $file.VersionInfo.ProductVersion
            if ($version) {
                Write-Host "Found Firefox at: $($file.FullName)"
                Write-Host "Current Version: $version"
                Write-Host "File Creation Date: $($file.CreationTime.ToString('MM/dd/yyyy'))"
                $found = $true
            }
        }
    }
    if (-not $found) {
        Write-Host "No Firefox executable found in common paths."
    }
}

# Function to check Event Logs for Firefox install/update events
function Get-FirefoxEventLogs {
    $events = Get-WinEvent -LogName "Application" -MaxEvents 5000 -ErrorAction SilentlyContinue |
        Where-Object { $_.ProviderName -eq "MsiInstaller" -and $_.Message -like "*Firefox*" } |
        Select-Object @{Name="Date";Expression={$_.TimeCreated.ToString("MM/dd/yyyy HH:mm")}}, Message
    if ($events) {
        Write-Host "`nFirefox Install/Update Events in Event Logs:"
        $events | Format-Table -AutoSize
    } else {
        Write-Host "`nNo Firefox install/update events found in Application log."
    }
}

# Function to check registry for Firefox version
function Get-FirefoxRegistry {
    $registryPaths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\Mozilla\Mozilla Firefox"
    )
    $found = $false
    foreach ($path in $registryPaths) {
        $items = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like "*Firefox*" -or $_.CurrentVersion }
        foreach ($item in $items) {
            $name = $item.DisplayName
            $version = if ($item.DisplayVersion) { $item.DisplayVersion } else { $item.CurrentVersion }
            if ($version) {
                Write-Host "Registry Entry: $name, Version: $version"
                if ($item.InstallDate) {
                    Write-Host "Install Date: $($item.InstallDate)"
                }
                $found = $true
            }
        }
    }
    if (-not $found) {
        Write-Host "No Firefox version found in registry."
    }
}

# Main script
Write-Host "Detective Report: Tracking Firefox Updates at LJA Engineering"
Write-Host "---------------------------------------------------------"
Write-Host "Checking file system for Firefox version..."
Get-FirefoxVersion
Write-Host "`nChecking registry for Firefox version..."
Get-FirefoxRegistry
Write-Host "`nChecking Event Logs for Firefox install/update events..."
Get-FirefoxEventLogs
Write-Host "---------------------------------------------------------"
Write-Host "Investigation complete! Check above for clues."