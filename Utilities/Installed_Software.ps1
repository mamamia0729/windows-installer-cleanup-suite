# Get installed software from both 32-bit and 64-bit registry locations
$software = @()
$software += Get-ItemProperty HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* | 
    Select-Object DisplayName, DisplayVersion, Publisher, InstallDate
$software += Get-ItemProperty HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\* | 
    Select-Object DisplayName, DisplayVersion, Publisher, InstallDate

# Filter out nulls and sort by DisplayName
$software = $software | 
    Where-Object DisplayName -ne $null | 
    Sort-Object DisplayName

# Export to CSV on desktop
$csvPath = "$env:USERPROFILE\Desktop\InstalledSoftware_$(Get-Date -Format 'yyyyMMdd').csv"
$software | Export-Csv -Path $csvPath -NoTypeInformation

Write-Host "Installed software list exported to: $csvPath"