# PowerShell Script to find HEC-RAS and HEC-HMS software in Microsoft Intune
# This script requires the Microsoft.Graph.Intune module

# Define the software names to search for
$targetSoftware = @("HECRAS", "HEC-RAS", "HECHMS", "HEC-HMS", "HEC RAS", "HEC HMS")

# Check if Microsoft.Graph.Intune module is installed
if (!(Get-Module -ListAvailable -Name 'Microsoft.Graph.Intune')) {
    Write-Host "Microsoft Graph Intune module not found. Installing..." -ForegroundColor Yellow
    try {
        Install-Module -Name Microsoft.Graph.Intune -Scope CurrentUser -Force
        Write-Host "Microsoft Graph Intune module installed successfully" -ForegroundColor Green
    } catch {
        Write-Error "Failed to install Microsoft Graph Intune module: $_"
        Write-Host "You can try to install it manually with: Install-Module -Name Microsoft.Graph.Intune -Scope CurrentUser" -ForegroundColor Yellow
        exit 1
    }
}

# Import the module
Import-Module Microsoft.Graph.Intune

# Output file path
$csvPath = "$env:USERPROFILE\Desktop\HEC_Software_$(Get-Date -Format 'yyyyMMdd').csv"

# Connect to Microsoft Graph
try {
    Write-Host "Connecting to Microsoft Graph..." -ForegroundColor Cyan
    Connect-MSGraph
    Write-Host "Connected to Microsoft Graph successfully" -ForegroundColor Green
} catch {
    Write-Error "Failed to connect to Microsoft Graph: $_"
    Write-Host "Make sure you have the appropriate permissions and credentials to access Intune" -ForegroundColor Yellow
    exit 1
}

# Get all available applications from Intune
try {
    Write-Host "Retrieving applications from Intune..." -ForegroundColor Cyan
    $allApps = Get-IntuneMobileApp
    Write-Host "Retrieved $(($allApps | Measure-Object).Count) applications from Intune" -ForegroundColor Green
    
    # Filter for HEC-RAS and HEC-HMS software
    $hecApps = $allApps | Where-Object {
        foreach ($software in $targetSoftware) {
            if ($_.displayName -like "*$software*") { return $true }
        }
        return $false
    }
    
    # Check if any matching software was found
    if ($hecApps.Count -eq 0) {
        Write-Host "No HEC-RAS or HEC-HMS software found in the Intune portal" -ForegroundColor Yellow
    } else {
        Write-Host "Found $($hecApps.Count) matching HEC software applications!" -ForegroundColor Green
        
        # Format the results
        $results = $hecApps | Select-Object @{Name="Software Name"; Expression={$_.displayName}}, 
                                           @{Name="Description"; Expression={$_.description}}, 
                                           @{Name="Publisher"; Expression={$_.publisher}},
                                           @{Name="Version"; Expression={$_.version}},
                                           @{Name="App Type"; Expression={$_.'@odata.type'}},
                                           @{Name="Created Date"; Expression={$_.createdDateTime}}
        
        # Display results in console
        $results | Format-Table -AutoSize
        
        # Export to CSV
        $results | Export-Csv -Path $csvPath -NoTypeInformation
        Write-Host "Results exported to: $csvPath" -ForegroundColor Green
    }
} catch {
    Write-Error "Error retrieving or processing applications: $_"
}

# Alternative approach using Company Portal app directly (if available)
Write-Host "`nAlternative method:" -ForegroundColor Cyan
Write-Host "You can also check available software through the Company Portal app directly:" -ForegroundColor White
Write-Host "1. Open the Company Portal app on your computer" -ForegroundColor White
Write-Host "2. Go to the 'Apps' section" -ForegroundColor White
Write-Host "3. Use the search function to look for 'HEC-RAS' or 'HEC-HMS'" -ForegroundColor White