# Define the registry path and value
$regPath = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown"
$name = "bIsSCReducedModeEnforcedEx"
$value = 1
$type = "DWORD"

# Check if the key exists and create it if it doesn't
if (-not (Test-Path $regPath)) {
    New-Item -Path $regPath -Force | Out-Null
}

# Set the registry value
Set-ItemProperty -Path $regPath -Name $name -Value $value -Type $type

Write-Host "Registry value set successfully."