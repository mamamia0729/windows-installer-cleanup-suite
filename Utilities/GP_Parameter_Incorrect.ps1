# PowerShell script to create a registry key string
$registryPath = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft EdgeWebView"
$keyName = "InstallLocation"
$keyValue = "C:\Program Files (x86)\Microsoft\EdgeWebView\Application"

# Check if the registry path exists, create if it doesn't
if (-not (Test-Path $registryPath)) {
    New-Item -Path $registryPath -Force
}

# Set the registry key string
New-ItemProperty -Path $registryPath -Name $keyName -Value $keyValue -PropertyType String -Force

Write-Host "Registry key created successfully."