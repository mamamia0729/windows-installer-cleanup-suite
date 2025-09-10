# Requires -RunAsAdministrator
# Script to analyze Event Viewer for crash events in the last 24 hours, with analysis after message
# Date: March 07, 2025

# Set output file path
$OutputFile = "$env:USERPROFILE\Desktop\Crash_Event_Analysis.txt"
$Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

# Initialize report
"===== Crash Event Analysis Report =====" | Out-File -FilePath $OutputFile
"Generated: $Timestamp" | Out-File -FilePath $OutputFile -Append
"Time Frame: Last 24 Hours" | Out-File -FilePath $OutputFile -Append
"=======================================" | Out-File -FilePath $OutputFile -Append

# Function to analyze events
function Get-EventAnalysis {
    param (
        [string]$EventId,
        [string]$Message
    )
    switch ($EventId) {
        "41" { 
            if ($Message -match "BugcheckCode (\d+)") {
                $Code = if ($matches[1]) { $matches[1] } else { "unknown" }
                return "System rebooted unexpectedly with BugcheckCode $Code, likely due to a Blue Screen from drivers or hardware failure."
            } else {
                return "System rebooted without a clean shutdown, possibly due to power loss, overheating, or manual reset; no bugcheck specified."
            }
        }
        "6008" { 
            return "Unexpected shutdown occurred, likely following a crash or power failure; check earlier events for the trigger."
        }
        "1000" { 
            if ($Message -match "faulting module ([^\s]+)") {
                $Module = if ($matches[1]) { $matches[1] } else { "unknown" }
                return "Application crashed due to $Module, which may be outdated, corrupt, or incompatible."
            } else {
                return "Application crashed without specific module details, possibly due to software bugs or resource conflicts."
            }
        }
        "4101" { 
            if ($Message -match "nvlddmkm|amdkmdag|igdkmd") {
                return "Graphics driver (e.g., NVIDIA, AMD, Intel) timed out, likely due to heavy GPU load, outdated driver, or hardware stress."
            } else {
                return "Display driver timed out; GPU failed to respond, possibly due to driver issues or overclocking."
            }
        }
        "14" { 
            return "NVIDIA driver failure, possibly due to corruption, overheating, or incompatible settings."
        }
        "1001" { 
            if ($Message -match "0x[0-9A-Fa-f]+") {
                $Bugcheck = if ($matches[0]) { $matches[0] } else { "unknown" }
                return "Bugcheck $Bugcheck occurred; system saved a crash dump, likely due to driver or hardware issues (e.g., 0x113 = graphics kernel error)."
            } else {
                return "Bugcheck occurred without a code; indicates a critical failure with details in the dump file."
            }
        }
        "1076" { 
            if ($Message -match "application attempted to veto the shutdown: ([^\s]+)") {
                $App = if ($matches[1]) { $matches[1] } else { "unknown" }
                return "Shutdown blocked by $App, likely due to unsaved data, an open dialog, or a hung process; may have caused an abrupt shutdown."
            } else {
                return "Shutdown vetoed by an unspecified app/process, likely due to a hang or timeout."
            }
        }
        default { 
            return "Unrecognized critical event; likely software, driver, or hardware-related based on message content."
        }
    }
}

# 1. System Information
Write-Host "Collecting system information..." -ForegroundColor Cyan
"--- System Information ---" | Out-File -FilePath $OutputFile -Append
$OSInfo = Get-CimInstance -ClassName Win32_OperatingSystem
"OS Name: $($OSInfo.Caption)" | Out-File -FilePath $OutputFile -Append
"OS Version: $($OSInfo.Version)" | Out-File -FilePath $OutputFile -Append
"Last Boot Time: $($OSInfo.LastBootUpTime)" | Out-File -FilePath $OutputFile -Append

# 2. Event Log Analysis (Last 24 Hours)
Write-Host "Analyzing Event Viewer logs for crashes..." -ForegroundColor Cyan
"--- Crash Event Analysis (Last 24 Hours) ---" | Out-File -FilePath $OutputFile -Append
$TimeFrame = (Get-Date).AddHours(-24)
$CrashEvents = Get-WinEvent -LogName "System","Application" -ErrorAction SilentlyContinue | 
    Where-Object { 
        $_.TimeCreated -ge $TimeFrame -and 
        $_.LevelDisplayName -in "Error","Critical" -and 
        ($_.Id -in @(41, 6008, 1000, 4101, 14, 1001, 1076) -or 
        $_.Message -match "bugcheck|shutdown|timeout|failure|veto") 
    } | 
    Sort-Object TimeCreated -Descending | 
    Select-Object -First 10

if ($CrashEvents) {
    "Found $($CrashEvents.Count) crash-related events:" | Out-File -FilePath $OutputFile -Append
    "Note: Events are listed in reverse chronological order; the oldest event may indicate the starting point of the crash sequence." | Out-File -FilePath $OutputFile -Append
    foreach ($Event in $CrashEvents) {
        $Analysis = Get-EventAnalysis -EventId $Event.Id -Message $Event.Message
        "Time: $($Event.TimeCreated)" | Out-File -FilePath $OutputFile -Append
        "Log: $($Event.LogName)" | Out-File -FilePath $OutputFile -Append
        "Event ID: $($Event.Id)" | Out-File -FilePath $OutputFile -Append
        "Message: $($Event.Message)" | Out-File -FilePath $OutputFile -Append
        "Analysis: $Analysis" | Out-File -FilePath $OutputFile -Append
        "------------------------" | Out-File -FilePath $OutputFile -Append
    }
} else {
    "No crash-related events found in the last 24 hours." | Out-File -FilePath $OutputFile -Append
}

# 3. Finalize Report
Write-Host "Generating report..." -ForegroundColor Cyan
"=======================================" | Out-File -FilePath $OutputFile -Append
"Review this report to identify the starting point (oldest event) of the crash sequence." | Out-File -FilePath $OutputFile -Append

# Notify user
Write-Host "Analysis complete. Report saved to $OutputFile" -ForegroundColor Green
Invoke-Item $OutputFile  # Opens the report in default text editor