# IT Maintenance Weekend Change Tracker
# This script tracks changes made during IT maintenance windows:
# 1. GPO changes
# 2. Services/agents added or modified
# 3. Software installations and updates
# Date: May 21, 2025

# ====================================================================
# Configuration
# ====================================================================

# Define output folders and files
$baseFolder = "C:\Script\MaintenanceChangeTracking"
$timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$resultsFolder = "$baseFolder\$timestamp"

# Create directories if they don't exist
if (-not (Test-Path -Path "C:\Script")) {
    try {
        New-Item -Path "C:\Script" -ItemType Directory -Force | Out-Null
        Write-Host "Created C:\Script folder" -ForegroundColor Green
    } catch {
        Write-Host "Failed to create C:\Script folder. Ensure you have administrative rights." -ForegroundColor Red
        exit
    }
}

if (-not (Test-Path -Path $baseFolder)) {
    New-Item -Path $baseFolder -ItemType Directory -Force | Out-Null
    Write-Host "Created base folder: $baseFolder" -ForegroundColor Green
}

if (-not (Test-Path -Path $resultsFolder)) {
    New-Item -Path $resultsFolder -ItemType Directory -Force | Out-Null
    Write-Host "Created results folder: $resultsFolder" -ForegroundColor Green
}

# Define output files for current state
$currentGPOFile = "$resultsFolder\current_gpo.xml"
$currentServicesFile = "$resultsFolder\current_services.xml"
$currentSoftwareFile = "$resultsFolder\current_software.xml"

# Define output files for previous state (most recent run)
$previousRunFolder = Get-ChildItem -Path $baseFolder -Directory | 
                    Where-Object { $_.Name -ne $timestamp } | 
                    Sort-Object LastWriteTime -Descending | 
                    Select-Object -First 1

$previousGPOFile = if ($previousRunFolder) { "$($previousRunFolder.FullName)\current_gpo.xml" } else { $null }
$previousServicesFile = if ($previousRunFolder) { "$($previousRunFolder.FullName)\current_services.xml" } else { $null }
$previousSoftwareFile = if ($previousRunFolder) { "$($previousRunFolder.FullName)\current_software.xml" } else { $null }

# Define output files for comparison results
$gpoChangesFile = "$resultsFolder\gpo_changes.xml"
$serviceChangesFile = "$resultsFolder\service_changes.xml"
$softwareChangesFile = "$resultsFolder\software_changes.xml"
$summaryReportFile = "$resultsFolder\summary_report.xml"

# ====================================================================
# Common Functions
# ====================================================================

function Write-SectionHeader {
    param (
        [string]$Title
    )
    
    $divider = "=" * 70
    Write-Host "`n$divider" -ForegroundColor Cyan
    Write-Host " $Title" -ForegroundColor Cyan
    Write-Host "$divider" -ForegroundColor Cyan
}

function Write-StatusMessage {
    param (
        [string]$Message,
        [string]$Type = "Info"
    )
    
    $color = switch ($Type) {
        "Success" { "Green" }
        "Warning" { "Yellow" }
        "Error" { "Red" }
        default { "White" }
    }
    
    Write-Host $Message -ForegroundColor $color
}

function Add-ToSummaryReport {
    param (
        [string]$Category,
        [string]$Message,
        [string]$ReportFile,
        [switch]$IsHeader
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    
    if ($IsHeader) {
        $divider = "=" * 70
        "$divider" | Out-File -FilePath $ReportFile -Append
        " $Message" | Out-File -FilePath $ReportFile -Append
        "$divider" | Out-File -FilePath $ReportFile -Append
    } else {
        "[$timestamp] [$Category] $Message" | Out-File -FilePath $ReportFile -Append
    }
}

# Initialize summary report
"IT MAINTENANCE WEEKEND CHANGE TRACKER SUMMARY REPORT" | Out-File -FilePath $summaryReportFile
"Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File -FilePath $summaryReportFile -Append
"Computer Name: $env:COMPUTERNAME" | Out-File -FilePath $summaryReportFile -Append
"User: $env:USERNAME" | Out-File -FilePath $summaryReportFile -Append
"" | Out-File -FilePath $summaryReportFile -Append

# ====================================================================
# 1. GPO Tracking Functions
# ====================================================================

function Get-CurrentGPOSettings {
    Write-StatusMessage "Retrieving current GPO settings..." "Info"
    
    # Get GPResult in XML format
    try {
        $result = gpresult /x $currentGPOFile
        if (Test-Path -Path $currentGPOFile) {
            Write-StatusMessage "GPO settings saved to: $currentGPOFile" "Success"
            return $true
        } else {
            Write-StatusMessage "Failed to generate GPO report. Please ensure you have appropriate permissions." "Error"
            return $false
        }
    }
    catch {
        Write-StatusMessage "Error retrieving GPO settings: $_" "Error"
        return $false
    }
}

function Compare-GPOSettings {
    param (
        [string]$CurrentFile,
        [string]$PreviousFile,
        [string]$OutputFile
    )
    
    Write-StatusMessage "Comparing GPO settings..." "Info"
    
    if (-not (Test-Path -Path $PreviousFile)) {
        Write-StatusMessage "No previous GPO snapshot found. This is your first run." "Warning"
        Add-ToSummaryReport "GPO" "No previous snapshot found. This is your first run." $summaryReportFile
        return $false
    }
    
    try {
        # Load XML files
        [xml]$currentGPO = Get-Content -Path $CurrentFile
        [xml]$previousGPO = Get-Content -Path $PreviousFile
        
        # Initialize arrays for changes
        $changes = @()
        
        # Compare Computer Configuration settings
        # Compare Applied GPOs
        $currentComputerGPOs = $currentGPO.Rsop.ComputerResults.GPO
        $previousComputerGPOs = $previousGPO.Rsop.ComputerResults.GPO
        
        # Check for new GPOs
        foreach ($gpo in $currentComputerGPOs) {
            $gpoName = $gpo.Name
            $matchingGPO = $previousComputerGPOs | Where-Object { $_.Name -eq $gpoName }
            
            if (-not $matchingGPO) {
                $changes += [PSCustomObject]@{
                    Type = "Computer Policy"
                    Change = "New GPO Applied"
                    Name = $gpoName
                    PreviousValue = "Not Present"
                    CurrentValue = "Applied"
                }
            }
        }
        
        # Check for removed GPOs
        foreach ($gpo in $previousComputerGPOs) {
            $gpoName = $gpo.Name
            $matchingGPO = $currentComputerGPOs | Where-Object { $_.Name -eq $gpoName }
            
            if (-not $matchingGPO) {
                $changes += [PSCustomObject]@{
                    Type = "Computer Policy"
                    Change = "GPO Removed"
                    Name = $gpoName
                    PreviousValue = "Applied"
                    CurrentValue = "Not Present"
                }
            }
        }
        
        # Compare User Configuration settings
        $currentUserGPOs = $currentGPO.Rsop.UserResults.GPO
        $previousUserGPOs = $previousGPO.Rsop.UserResults.GPO
        
        # Check for new User GPOs
        foreach ($gpo in $currentUserGPOs) {
            $gpoName = $gpo.Name
            $matchingGPO = $previousUserGPOs | Where-Object { $_.Name -eq $gpoName }
            
            if (-not $matchingGPO) {
                $changes += [PSCustomObject]@{
                    Type = "User Policy"
                    Change = "New GPO Applied"
                    Name = $gpoName
                    PreviousValue = "Not Present"
                    CurrentValue = "Applied"
                }
            }
        }
        
        # Check for removed User GPOs
        foreach ($gpo in $previousUserGPOs) {
            $gpoName = $gpo.Name
            $matchingGPO = $currentUserGPOs | Where-Object { $_.Name -eq $gpoName }
            
            if (-not $matchingGPO) {
                $changes += [PSCustomObject]@{
                    Type = "User Policy"
                    Change = "GPO Removed"
                    Name = $gpoName
                    PreviousValue = "Applied"
                    CurrentValue = "Not Present"
                }
            }
        }
        
        # Export changes to CSV
        if ($changes.Count -gt 0) {
            $changes | Export-Csv -Path $OutputFile -NoTypeInformation
            Write-StatusMessage "Found $($changes.Count) GPO changes. Report saved to: $OutputFile" "Success"
            Add-ToSummaryReport "GPO" "Found $($changes.Count) GPO changes" $summaryReportFile
            
            # Add details to summary report
            Add-ToSummaryReport "GPO" "Changes detected:" $summaryReportFile -IsHeader
            foreach ($change in $changes) {
                Add-ToSummaryReport "GPO" "- $($change.Change): $($change.Name)" $summaryReportFile
            }
            "" | Out-File -FilePath $summaryReportFile -Append
        } else {
            "# No GPO changes detected" | Out-File -FilePath $OutputFile
            Write-StatusMessage "No GPO changes detected" "Info"
            Add-ToSummaryReport "GPO" "No changes detected between current and previous snapshots" $summaryReportFile
        }
        
        return $true
    }
    catch {
        Write-StatusMessage "Error comparing GPO settings: $_" "Error"
        Add-ToSummaryReport "GPO" "Error comparing settings: $_" $summaryReportFile
        return $false
    }
}

# ====================================================================
# 2. Service/Agent Tracking Functions
# ====================================================================

function Get-CurrentServices {
    Write-StatusMessage "Retrieving current services and agents..." "Info"
    
    try {
        # Get all services with important details
        $services = Get-Service | Select-Object Name, DisplayName, Status, StartType, @{
            Name = "Path"; 
            Expression = {
                $serviceName = $_.Name
                try {
                    (Get-WmiObject -Class Win32_Service -Filter "Name='$serviceName'" -ErrorAction SilentlyContinue).PathName
                } catch {
                    "N/A"
                }
            }
        }, @{
            Name = "Account"; 
            Expression = {
                $serviceName = $_.Name
                try {
                    (Get-WmiObject -Class Win32_Service -Filter "Name='$serviceName'" -ErrorAction SilentlyContinue).StartName
                } catch {
                    "N/A"
                }
            }
        }, @{
            Name = "Description"; 
            Expression = {
                $serviceName = $_.Name
                try {
                    (Get-WmiObject -Class Win32_Service -Filter "Name='$serviceName'" -ErrorAction SilentlyContinue).Description
                } catch {
                    "N/A"
                }
            }
        }
        
        # Export to XML for better structure and to open in XML viewers
        $services | Export-Clixml -Path $currentServicesFile
        
        Write-StatusMessage "Current services saved to: $currentServicesFile" "Success"
        return $true
    }
    catch {
        Write-StatusMessage "Error retrieving services: $_" "Error"
        return $false
    }
}

function Compare-Services {
    param (
        [string]$CurrentFile,
        [string]$PreviousFile,
        [string]$OutputFile
    )
    
    Write-StatusMessage "Comparing services and agents..." "Info"
    
    if (-not (Test-Path -Path $PreviousFile)) {
        Write-StatusMessage "No previous services snapshot found. This is your first run." "Warning"
        Add-ToSummaryReport "Services" "No previous snapshot found. This is your first run." $summaryReportFile
        return $false
    }
    
    try {
        # Load XML files
        $currentServices = Import-Clixml -Path $CurrentFile
        $previousServices = Import-Clixml -Path $PreviousFile
        
        # Initialize changes array
        $changes = @()
        
        # Check for new services
        foreach ($service in $currentServices) {
            $serviceName = $service.Name
            $matchingService = $previousServices | Where-Object { $_.Name -eq $serviceName }
            
            if (-not $matchingService) {
                $changes += [PSCustomObject]@{
                    Type = "Service"
                    Change = "New Service Added"
                    Name = "$serviceName ($($service.DisplayName))"
                    PreviousValue = "Not Present"
                    CurrentValue = "Installed - Status: $($service.Status), StartType: $($service.StartType)"
                    Path = $service.Path
                    Account = $service.Account
                }
            } else {
                # Check for status changes
                if ($service.Status -ne $matchingService.Status) {
                    $changes += [PSCustomObject]@{
                        Type = "Service"
                        Change = "Status Changed"
                        Name = "$serviceName ($($service.DisplayName))"
                        PreviousValue = $matchingService.Status
                        CurrentValue = $service.Status
                        Path = $service.Path
                        Account = $service.Account
                    }
                }
                
                # Check for startup type changes
                if ($service.StartType -ne $matchingService.StartType) {
                    $changes += [PSCustomObject]@{
                        Type = "Service"
                        Change = "Start Type Changed"
                        Name = "$serviceName ($($service.DisplayName))"
                        PreviousValue = $matchingService.StartType
                        CurrentValue = $service.StartType
                        Path = $service.Path
                        Account = $service.Account
                    }
                }
                
                # Check for path changes (might indicate update)
                if ($service.Path -ne $matchingService.Path -and $service.Path -ne "N/A" -and $matchingService.Path -ne "N/A") {
                    $changes += [PSCustomObject]@{
                        Type = "Service"
                        Change = "Path Changed (Possible Update)"
                        Name = "$serviceName ($($service.DisplayName))"
                        PreviousValue = $matchingService.Path
                        CurrentValue = $service.Path
                        Path = $service.Path
                        Account = $service.Account
                    }
                }
                
                # Check for account changes
                if ($service.Account -ne $matchingService.Account -and $service.Account -ne "N/A" -and $matchingService.Account -ne "N/A") {
                    $changes += [PSCustomObject]@{
                        Type = "Service"
                        Change = "Service Account Changed"
                        Name = "$serviceName ($($service.DisplayName))"
                        PreviousValue = $matchingService.Account
                        CurrentValue = $service.Account
                        Path = $service.Path
                        Account = $service.Account
                    }
                }
            }
        }
        
        # Check for removed services
        foreach ($service in $previousServices) {
            $serviceName = $service.Name
            $matchingService = $currentServices | Where-Object { $_.Name -eq $serviceName }
            
            if (-not $matchingService) {
                $changes += [PSCustomObject]@{
                    Type = "Service"
                    Change = "Service Removed"
                    Name = "$serviceName ($($service.DisplayName))"
                    PreviousValue = "Installed - Status: $($service.Status), StartType: $($service.StartType)"
                    CurrentValue = "Not Present"
                    Path = $service.Path
                    Account = $service.Account
                }
            }
        }
        
        # Export changes to XML
        if ($changes.Count -gt 0) {
            $changes | Export-Clixml -Path $OutputFile
            Write-StatusMessage "Found $($changes.Count) service changes. Report saved to: $OutputFile" "Success"
            Add-ToSummaryReport "Services" "Found $($changes.Count) service changes" $summaryReportFile
            
            # Add details to summary report
            Add-ToSummaryReport "Services" "Changes detected:" $summaryReportFile -IsHeader
            foreach ($change in $changes) {
                Add-ToSummaryReport "Services" "- $($change.Change): $($change.Name)" $summaryReportFile
            }
            "" | Out-File -FilePath $summaryReportFile -Append
        } else {
            # Create empty XML file with info
            [PSCustomObject]@{
                Type = "Information"
                Message = "No service changes detected"
            } | Export-Clixml -Path $OutputFile
            
            Write-StatusMessage "No service changes detected" "Info"
            Add-ToSummaryReport "Services" "No changes detected between current and previous snapshots" $summaryReportFile
        }
        
        return $true
    }
    catch {
        Write-StatusMessage "Error comparing services: $_" "Error"
        Add-ToSummaryReport "Services" "Error comparing services: $_" $summaryReportFile
        return $false
    }
}

# ====================================================================
# 3. Software Tracking Functions
# ====================================================================

function Get-CurrentSoftware {
    Write-StatusMessage "Retrieving installed software information..." "Info"
    
    try {
        # Get software from registry (32-bit and 64-bit)
        $software = @()
        
        # 64-bit software
        $software += Get-ItemProperty HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* | 
                    Select-Object DisplayName, DisplayVersion, Publisher, InstallDate, InstallLocation, @{
                        Name = "Architecture"; 
                        Expression = { "64-bit" }
                    }
        
        # 32-bit software on 64-bit system
        if (Test-Path -Path "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*") {
            $software += Get-ItemProperty HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\* | 
                        Select-Object DisplayName, DisplayVersion, Publisher, InstallDate, InstallLocation, @{
                            Name = "Architecture"; 
                            Expression = { "32-bit" }
                        }
        }
        
        # Filter out entries without a display name and sort
        $software | Where-Object { $_.DisplayName -ne $null } | 
                   Sort-Object DisplayName | 
                   Export-Clixml -Path $currentSoftwareFile
        
        Write-StatusMessage "Current software inventory saved to: $currentSoftwareFile" "Success"
        return $true
    }
    catch {
        Write-StatusMessage "Error retrieving software inventory: $_" "Error"
        return $false
    }
}

function Compare-Software {
    param (
        [string]$CurrentFile,
        [string]$PreviousFile,
        [string]$OutputFile
    )
    
    Write-StatusMessage "Comparing software installations and updates..." "Info"
    
    if (-not (Test-Path -Path $PreviousFile)) {
        Write-StatusMessage "No previous software snapshot found. This is your first run." "Warning"
        Add-ToSummaryReport "Software" "No previous snapshot found. This is your first run." $summaryReportFile
        return $false
    }
    
    try {
        # Load XML files
        $currentSoftware = Import-Clixml -Path $CurrentFile
        $previousSoftware = Import-Clixml -Path $PreviousFile
        
        # Initialize changes array
        $changes = @()
        
        # Check for new software
        foreach ($app in $currentSoftware) {
            # Skip entries without DisplayName
            if (-not $app.DisplayName) { continue }
            
            $appName = $app.DisplayName
            $matchingApp = $previousSoftware | Where-Object { $_.DisplayName -eq $appName }
            
            if (-not $matchingApp) {
                $changes += [PSCustomObject]@{
                    Type = "Software"
                    Change = "New Installation"
                    Name = $appName
                    PreviousValue = "Not Installed"
                    CurrentValue = "Installed - Version: $($app.DisplayVersion)"
                    Publisher = $app.Publisher
                    InstallDate = $app.InstallDate
                    Architecture = $app.Architecture
                }
            } else {
                # Check for version updates
                if ($app.DisplayVersion -ne $matchingApp.DisplayVersion) {
                    $changes += [PSCustomObject]@{
                        Type = "Software"
                        Change = "Version Update"
                        Name = $appName
                        PreviousValue = $matchingApp.DisplayVersion
                        CurrentValue = $app.DisplayVersion
                        Publisher = $app.Publisher
                        InstallDate = $app.InstallDate
                        Architecture = $app.Architecture
                    }
                }
            }
        }
        
        # Check for removed software
        foreach ($app in $previousSoftware) {
            # Skip entries without DisplayName
            if (-not $app.DisplayName) { continue }
            
            $appName = $app.DisplayName
            $matchingApp = $currentSoftware | Where-Object { $_.DisplayName -eq $appName }
            
            if (-not $matchingApp) {
                $changes += [PSCustomObject]@{
                    Type = "Software"
                    Change = "Uninstalled"
                    Name = $appName
                    PreviousValue = "Installed - Version: $($app.DisplayVersion)"
                    CurrentValue = "Not Installed"
                    Publisher = $app.Publisher
                    InstallDate = $app.InstallDate
                    Architecture = $app.Architecture
                }
            }
        }
        
        # Export changes to XML
        if ($changes.Count -gt 0) {
            $changes | Export-Clixml -Path $OutputFile
            Write-StatusMessage "Found $($changes.Count) software changes. Report saved to: $OutputFile" "Success"
            Add-ToSummaryReport "Software" "Found $($changes.Count) software changes" $summaryReportFile
            
            # Add details to summary report
            Add-ToSummaryReport "Software" "Changes detected:" $summaryReportFile -IsHeader
            foreach ($change in $changes) {
                Add-ToSummaryReport "Software" "- $($change.Change): $($change.Name)" $summaryReportFile
            }
            "" | Out-File -FilePath $summaryReportFile -Append
        } else {
            # Create empty XML file with info
            [PSCustomObject]@{
                Type = "Information"
                Message = "No software changes detected"
            } | Export-Clixml -Path $OutputFile
            
            Write-StatusMessage "No software changes detected" "Info"
            Add-ToSummaryReport "Software" "No changes detected between current and previous snapshots" $summaryReportFile
        }
        
        return $true
    }
    catch {
        Write-StatusMessage "Error comparing software: $_" "Error"
        Add-ToSummaryReport "Software" "Error comparing software: $_" $summaryReportFile
        return $false
    }
} $OutputFile -NoTypeInformation
            Write-StatusMessage "Found $($changes.Count) software changes. Report saved to: $OutputFile" "Success"
            Add-ToSummaryReport "Software" "Found $($changes.Count) software changes" $summaryReportFile
            
            # Add details to summary report
            Add-ToSummaryReport "Software" "Changes detected:" $summaryReportFile -IsHeader
            foreach ($change in $changes) {
                Add-ToSummaryReport "Software" "- $($change.Change): $($change.Name)" $summaryReportFile
            }
            "" | Out-File -FilePath $summaryReportFile -Append
        } else {
            "# No software changes detected" | Out-File -FilePath $OutputFile
            Write-StatusMessage "No software changes detected" "Info"
            Add-ToSummaryReport "Software" "No changes detected between current and previous snapshots" $summaryReportFile
        }
        
        return $true
    }
    catch {
        Write-StatusMessage "Error comparing software: $_" "Error"
        Add-ToSummaryReport "Software" "Error comparing software: $_" $summaryReportFile
        return $false
    }
}

# ====================================================================
# Main Script Execution
# ====================================================================

Write-SectionHeader "IT Maintenance Weekend Change Tracker"
Write-StatusMessage "Starting change tracking process..." "Info"

# Record system information
$computerInfo = Get-ComputerInfo | Select-Object CsName, CsDomain, OsName, OsVersion, OsBuildNumber
"Computer Information:" | Out-File -FilePath "$resultsFolder\system_info.txt"
$computerInfo | Format-List | Out-File -FilePath "$resultsFolder\system_info.txt" -Append

# 1. Collect and compare GPO settings
Write-SectionHeader "1. GPO Settings"
$gpoCollected = Get-CurrentGPOSettings
if ($gpoCollected -and $previousGPOFile) {
    Compare-GPOSettings -CurrentFile $currentGPOFile -PreviousFile $previousGPOFile -OutputFile $gpoChangesFile
}

# 2. Collect and compare services and agents
Write-SectionHeader "2. Services and Agents"
$servicesCollected = Get-CurrentServices
if ($servicesCollected -and $previousServicesFile) {
    Compare-Services -CurrentFile $currentServicesFile -PreviousFile $previousServicesFile -OutputFile $serviceChangesFile
}

# 3. Collect and compare software
Write-SectionHeader "3. Software Installations and Updates"
$softwareCollected = Get-CurrentSoftware
if ($softwareCollected -and $previousSoftwareFile) {
    Compare-Software -CurrentFile $currentSoftwareFile -PreviousFile $previousSoftwareFile -OutputFile $softwareChangesFile
}

# Finalize summary report
Write-SectionHeader "Summary"
$noChanges = $true

if ((Test-Path -Path $gpoChangesFile) -and (Get-Content -Path $gpoChangesFile | Where-Object { -not $_.StartsWith('#') }).Count -gt 0) {
    Write-StatusMessage "GPO changes detected. See report for details." "Success"
    $noChanges = $false
}

if ((Test-Path -Path $serviceChangesFile) -and (Get-Content -Path $serviceChangesFile | Where-Object { -not $_.StartsWith('#') }).Count -gt 0) {
    Write-StatusMessage "Service/agent changes detected. See report for details." "Success"
    $noChanges = $false
}

if ((Test-Path -Path $softwareChangesFile) -and (Get-Content -Path $softwareChangesFile | Where-Object { -not $_.StartsWith('#') }).Count -gt 0) {
    Write-StatusMessage "Software installation/update changes detected. See report for details." "Success"
    $noChanges = $false
}

if ($noChanges -and $previousRunFolder) {
    Write-StatusMessage "No changes detected since previous maintenance window." "Info"
    "NO CHANGES DETECTED SINCE PREVIOUS MAINTENANCE WINDOW" | Out-File -FilePath "$summaryReportFile" -Append
} elseif (-not $previousRunFolder) {
    Write-StatusMessage "Initial baseline created. Run the script again after maintenance to detect changes." "Warning"
    "INITIAL BASELINE CREATED - RUN AGAIN AFTER MAINTENANCE" | Out-File -FilePath "$summaryReportFile" -Append
}

# Generate report path file for easy access
"$resultsFolder" | Out-File -FilePath "$baseFolder\latest_report_path.txt" -Force

# Open results folder
Write-StatusMessage "Script completed. Opening results folder..." "Success"
Start-Process $resultsFolder