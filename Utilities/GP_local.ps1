# Script to export local group policy settings to CSV

# Check if running as administrator
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "This script requires administrator privileges. Please run PowerShell as Administrator."
    exit
}

# Create empty array to store policy data
$policyData = @()

# Get computer policy settings
Write-Host "Collecting Computer Policy settings..."
$computerPolicies = Get-ChildItem "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies" -Recurse -ErrorAction SilentlyContinue
foreach ($policy in $computerPolicies) {
    $policyProperties = Get-ItemProperty -Path $policy.PSPath -ErrorAction SilentlyContinue
    foreach ($property in $policyProperties.PSObject.Properties) {
        if ($property.Name -notin @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')) {
            $policyData += [PSCustomObject]@{
                Scope = "Computer"
                Category = $policy.PSChildName
                Setting = $property.Name
                Value = $property.Value
            }
        }
    }
}

# Get user policy settings
Write-Host "Collecting User Policy settings..."
$userPolicies = Get-ChildItem "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies" -Recurse -ErrorAction SilentlyContinue
foreach ($policy in $userPolicies) {
    $policyProperties = Get-ItemProperty -Path $policy.PSPath -ErrorAction SilentlyContinue
    foreach ($property in $policyProperties.PSObject.Properties) {
        if ($property.Name -notin @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')) {
            $policyData += [PSCustomObject]@{
                Scope = "User"
                Category = $policy.PSChildName
                Setting = $property.Name
                Value = $property.Value
            }
        }
    }
}

# Get additional Administrative Templates settings
Write-Host "Collecting Security Policy settings..."
$seceditOutput = [System.IO.Path]::GetTempFileName()
secedit /export /cfg $seceditOutput | Out-Null

if (Test-Path $seceditOutput) {
    $securityPolicies = Get-Content $seceditOutput
    foreach ($line in $securityPolicies) {
        if ($line -match "=") {
            $setting = $line.Split("=")[0].Trim()
            $value = $line.Split("=")[1].Trim()
            $policyData += [PSCustomObject]@{
                Scope = "SecuritySettings"
                Category = "SecurityPolicy"
                Setting = $setting
                Value = $value
            }
        }
    }
    Remove-Item $seceditOutput -Force
}

# Add Registry Policy Settings
Write-Host "Collecting additional Registry Policy settings..."
$additionalPolicyPaths = @(
    "HKLM:\SOFTWARE\Policies\Microsoft",
    "HKCU:\SOFTWARE\Policies\Microsoft"
)

foreach ($path in $additionalPolicyPaths) {
    if (Test-Path $path) {
        $regPolicies = Get-ChildItem $path -Recurse -ErrorAction SilentlyContinue
        foreach ($policy in $regPolicies) {
            $policyProperties = Get-ItemProperty -Path $policy.PSPath -ErrorAction SilentlyContinue
            foreach ($property in $policyProperties.PSObject.Properties) {
                if ($property.Name -notin @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')) {
                    $scope = if ($policy.PSPath -like "HKLM:*") { "Computer" } else { "User" }
                    $category = $policy.PSPath.Replace("HKEY_LOCAL_MACHINE\SOFTWARE\Policies\", "").Replace("HKEY_CURRENT_USER\SOFTWARE\Policies\", "")
                    $policyData += [PSCustomObject]@{
                        Scope = $scope
                        Category = $category
                        Setting = $property.Name
                        Value = $property.Value
                    }
                }
            }
        }
    }
}

# Set file path and save to CSV
$outputPath = "$env:USERPROFILE\Desktop\LocalGroupPolicyReport_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
$policyData | Export-Csv -Path $outputPath -NoTypeInformation

Write-Host "Group Policy settings exported to: $outputPath"
Write-Host "Total policies found: $($policyData.Count)"