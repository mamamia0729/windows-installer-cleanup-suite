# Load Windows Forms assembly
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Application]::EnableVisualStyles()

# Create form
$form = New-Object System.Windows.Forms.Form
$form.Text = "Select an Action"
$form.Size = New-Object System.Drawing.Size(300,200)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false

# Create Action 1 button with crash analysis
$button1 = New-Object System.Windows.Forms.Button
$button1.Location = New-Object System.Drawing.Point(50,30)
$button1.Size = New-Object System.Drawing.Size(200,40)
$button1.Text = "Analyze System Crashes"
$button1.Add_Click({
    # Set the time range to the last 24 hours
    $startTime = (Get-Date).AddHours(-24)
    $endTime = Get-Date

    # Output file for results
    $outputFile = "$env:USERPROFILE\Desktop\CrashAnalysis_$((Get-Date).ToString('yyyyMMdd_HHmmss')).txt"

    # Initialize an array to store results
    $results = @()

    # Function to determine if an event is kernel-mode or user-mode related
    function Analyze-CrashMode {
        param (
            [string]$logName,
            [string]$eventId,
            [string]$source,
            [string]$message
        )
        
        $mode = "Undetermined"
        
        if ($logName -eq "System") {
            if ($eventId -eq "41" -or $eventId -eq "1001" -or $source -eq "BugCheck") {
                $mode = "Kernel-Mode"
                if ($message -match "nvlddmkm.sys|atikmdag.sys|dxgkrnl.sys|storahci.sys") {
                    $mode += " (Likely Driver-Related)"
                }
            }
        }
        elseif ($logName -eq "Application") {
            if ($eventId -eq "1000" -or $eventId -eq "1002") {
                $mode = "User-Mode"
                if ($message -match "acad.exe|Civil3D.exe") {
                    $mode += " (AutoCAD/Civil 3D Related)"
                }
            }
        }
        
        return $mode
    }

    # Analyze System Log
    $systemEvents = Get-WinEvent -LogName "System" -ErrorAction SilentlyContinue |
        Where-Object {
            $_.TimeCreated -ge $startTime -and $_.TimeCreated -le $endTime -and
            ($_.LevelDisplayName -eq "Critical" -or $_.LevelDisplayName -eq "Error") -and
            ($_.Id -eq 41 -or $_.Id -eq 1001 -or $_.ProviderName -eq "BugCheck")
        }

    foreach ($event in $systemEvents) {
        $mode = Analyze-CrashMode -logName "System" -eventId $event.Id -source $event.ProviderName -message $event.Message
        $results += [PSCustomObject]@{
            TimeCreated  = $event.TimeCreated
            LogName      = "System"
            EventID      = $event.Id
            Source       = $event.ProviderName
            Message      = $event.Message
            CrashMode    = $mode
        }
    }

    # Analyze Application Log
    $applicationEvents = Get-WinEvent -LogName "Application" -ErrorAction SilentlyContinue |
        Where-Object {
            $_.TimeCreated -ge $startTime -and $_.TimeCreated -le $endTime -and
            ($_.LevelDisplayName -eq "Error") -and
            ($_.Id -eq 1000 -or $_.Id -eq 1002)
        }

    foreach ($event in $applicationEvents) {
        $mode = Analyze-CrashMode -logName "Application" -eventId $event.Id -source $event.ProviderName -message $event.Message
        $results += [PSCustomObject]@{
            TimeCreated  = $event.TimeCreated
            LogName      = "Application"
            EventID      = $event.Id
            Source       = $event.ProviderName
            Message      = $event.Message
            CrashMode    = $mode
        }
    }

    # Output results
    if ($results.Count -eq 0) {
        $summary = "No crash-related events found in the last 24 hours."
        Write-Host $summary
        $summary | Out-File -FilePath $outputFile
    } else {
        Write-Host "Crash-related events found in the last 24 hours:"
        $results | Format-Table -AutoSize -Property TimeCreated, LogName, EventID, Source, CrashMode, Message -Wrap
        
        "Crash Analysis Report - Generated on $(Get-Date)" | Out-File -FilePath $outputFile
        "Time Range: $startTime to $endTime" | Out-File -FilePath $outputFile -Append
        "Total Events Found: $($results.Count)" | Out-File -FilePath $outputFile -Append
        $results | Format-Table -AutoSize -Property TimeCreated, LogName, EventID, Source, CrashMode, Message -Wrap | Out-File -FilePath $outputFile -Append
        Write-Host "Detailed report saved to: $outputFile"
    }

    $form.Close()
})
$form.Controls.Add($button1)

# Create Action 2 button with installation/update checker
$button2 = New-Object System.Windows.Forms.Button
$button2.Location = New-Object System.Drawing.Point(50,90)
$button2.Size = New-Object System.Drawing.Size(200,40)
$button2.Text = "Check Installs/Updates"
$button2.Add_Click({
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
            ($_.Id -in @(19, 20, 11707, 11724) -or 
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

    # Notify user and open report
    Write-Host "Check complete. Report saved to $OutputFile" -ForegroundColor Green
    Invoke-Item $OutputFile
    
    $form.Close()
})
$form.Controls.Add($button2)

# Show the form
$form.ShowDialog()