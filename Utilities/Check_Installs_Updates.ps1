# Requires -RunAsAdministrator
# Script to check for installations or updates in the last 24 hours
# Date: March 07, 2025

# Set output file path
$OutputFile = "$env:USERPROFILE\Desktop\Install_Update_Check.txt"
$Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$TimeFrame = (Get-Date).AddHours(-24)

# Initialize report
"===== Installation and Update Check Report =====" | Out-File -FilePath $OutputFile
"Generated: $Timestamp" | Out-File -FilePath $OutputFile -Append
"Time Frame: Last 24 Hours (Since $TimeFrame)" | Out-File -FilePath $OutputFile -Append
"=======================================" | Out-File -FilePath $OutputFile -Append

# 1. Check Windows Update History
Write-Host "Checking Windows Update history..." -ForegroundColor Cyan
"--- Windows Update History (Last 24 Hours) ---" | Out-File -FilePath $OutputFile -Append
try {
    $UpdateSession = New-Object -ComObject "Microsoft.Update.Session"
    $UpdateSearcher = $UpdateSession.CreateUpdateSearcher()
    $HistoryCount = $UpdateSearcher.GetTotalHistoryCount()
    $UpdateHistory = $UpdateSearcher.QueryHistory(0, $HistoryCount) | 
        Where-Object { $_.Date -ge $TimeFrame } | 
        Select-Object Date, Title, Description

    if ($UpdateHistory) {
        "Found $($UpdateHistory.Count) Windows Updates installed in the last 24 hours:" | Out-File -FilePath $OutputFile -Append
        foreach ($Update in $UpdateHistory) {
            "Time: $($Update.Date)" | Out-File -FilePath $OutputFile -Append
            "Title: $($Update.Title)" | Out-File -FilePath $OutputFile -Append
            "Description: $($Update.Description)" | Out-File -FilePath $OutputFile -Append
            "------------------------" | Out-File -FilePath $OutputFile -Append
        }
    } else {
        "No Windows Updates installed in the last 24 hours." | Out-File -FilePath $OutputFile -Append
    }
} catch {
    "Error checking Windows Update history: $_" | Out-File -FilePath $OutputFile -Append
}

# 2. Check Installed Software via Registry
Write-Host "Checking installed software via registry..." -ForegroundColor Cyan
"--- Installed Software (Last 24 Hours) ---" | Out-File -FilePath $OutputFile -Append
$SoftwarePaths = @(
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
)
$RecentSoftware = @()
foreach ($Path in $SoftwarePaths) {
    if (Test-Path $Path) {
        $RecentSoftware += Get-ItemProperty -Path $Path -ErrorAction SilentlyContinue | 
            Where-Object { 
                $_.InstallDate -and 
                [datetime]::ParseExact($_.InstallDate, "yyyyMMdd", $null) -ge $TimeFrame 
            } | 
            Select-Object DisplayName, InstallDate, Publisher
    }
}

if ($RecentSoftware) {
    "Found $($RecentSoftware.Count) software installations in the last 24 hours:" | Out-File -FilePath $OutputFile -Append
    foreach ($Software in $RecentSoftware) {
        $InstallDate = [datetime]::ParseExact($Software.InstallDate, "yyyyMMdd", $null)
        "Time: $InstallDate" | Out-File -FilePath $OutputFile -Append
        "Name: $($Software.DisplayName)" | Out-File -FilePath $OutputFile -Append
        "Publisher: $($Software.Publisher)" | Out-File -FilePath $OutputFile -Append
        "------------------------" | Out-File -FilePath $OutputFile -Append
    }
} else {
    "No software installations detected in the last 24 hours via registry." | Out-File -FilePath $OutputFile -Append
}

# 3. Check Event Logs for Installation Events
Write-Host "Checking Event Viewer for installation events..." -ForegroundColor Cyan
"--- Event Log Installation Events (Last 24 Hours) ---" | Out-File -FilePath $OutputFile -Append
$InstallEvents = Get-WinEvent -LogName "System","Application" -ErrorAction SilentlyContinue | 
    Where-Object { 
        $_.TimeCreated -ge $TimeFrame -and 
        ($_.Id -in @(19, 20, 11707, 11724) -or  # Windows Update (19, 20), MSI Installer (11707, 11724)
        $_.Message -match "install|update|patch|software") 
    } | 
    Sort-Object TimeCreated -Descending | 
    Select-Object -First 10

if ($InstallEvents) {
    "Found $($InstallEvents.Count) installation-related events in the last 24 hours:" | Out-File -FilePath $OutputFile -Append
    foreach ($Event in $InstallEvents) {
        "Time: $($Event.TimeCreated)" | Out-File -FilePath $OutputFile -Append
        "Log: $($Event.LogName)" | Out-File -FilePath $OutputFile -Append
        "Event ID: $($Event.Id)" | Out-File -FilePath $OutputFile -Append
        "Message: $($Event.Message)" | Out-File -FilePath $OutputFile -Append
        "------------------------" | Out-File -FilePath $OutputFile -Append
    }
} else {
    "No installation-related events found in the last 24 hours." | Out-File -FilePath $OutputFile -Append
}

# 4. Summary
Write-Host "Generating summary..." -ForegroundColor Cyan
"--- Summary ---" | Out-File -FilePath $OutputFile -Append
$TotalUpdates = ($UpdateHistory ? $UpdateHistory.Count : 0) + 
                ($RecentSoftware ? $RecentSoftware.Count : 0) + 
                ($InstallEvents ? $InstallEvents.Count : 0)
if ($TotalUpdates -gt 0) {
    "Total installations/updates detected in the last 24 hours: $TotalUpdates" | Out-File -FilePath $OutputFile -Append
} else {
    "No installations or updates detected in the last 24 hours." | Out-File -FilePath $OutputFile -Append
}

# Finalize Report
"=======================================" | Out-File -FilePath $OutputFile -Append
"Review this report for details on recent installations or updates." | Out-File -FilePath $OutputFile -Append

# Notify user
Write-Host "Check complete. Report saved to $OutputFile" -ForegroundColor Green
Invoke-Item $OutputFile  # Opens the report in default text editor