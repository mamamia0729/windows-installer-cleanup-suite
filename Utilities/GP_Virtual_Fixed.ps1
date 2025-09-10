# PowerShell equivalent of the batch script

Write-Host "Stopping GlobalProtect service..."
Stop-Service -Name "pangps" -Force -ErrorAction SilentlyContinue

Write-Host "Resetting WMI repository..."
Start-Process "winmgmt" -ArgumentList "/resetrepository" -Wait

# Set WMI service to disabled
Set-Service -Name "winmgmt" -StartupType Disabled

Write-Host "Stopping WMI service..."
Stop-Service -Name "winmgmt" -Force -ErrorAction SilentlyContinue

Write-Host "Renaming WMI repository folder..."
$repoPath = "C:\Windows\System32\wbem\repository"
$newRepoPath = "C:\Windows\System32\wbem\repository.gp"

# Check if repository.gp already exists and remove it if it does
if (Test-Path $newRepoPath) {
    Remove-Item -Path $newRepoPath -Recurse -Force -ErrorAction SilentlyContinue
}

# Rename repository folder
if (Test-Path $repoPath) {
    Rename-Item -Path $repoPath -NewName "repository.gp" -Force -ErrorAction SilentlyContinue
}

Write-Host "Re-enabling and restarting WMI service..."
Set-Service -Name "winmgmt" -StartupType Automatic
Start-Service -Name "winmgmt"

Write-Host "Recompiling MOF files..."
$wbemPath = "C:\Windows\System32\wbem\"
Get-ChildItem -Path $wbemPath -Filter "*.mof" | ForEach-Object {
    Write-Host "Compiling $($_.Name)..."
    Start-Process -FilePath "mofcomp" -ArgumentList "$($_.FullName)" -Wait -NoNewWindow
}

Write-Host "Recompiling MFL files..."
$mflPath = Join-Path -Path $wbemPath -ChildPath "en-us"
Get-ChildItem -Path $mflPath -Filter "*.mfl" | ForEach-Object {
    Write-Host "Compiling $($_.Name)..."
    Start-Process -FilePath "mofcomp" -ArgumentList "$($_.FullName)" -Wait -NoNewWindow
}

Write-Host "Restarting GlobalProtect service..."
Start-Service -Name "pangps" -ErrorAction SilentlyContinue

Write-Host "`nFix applied successfully. Please restart your computer."
Read-Host "Press Enter to continue..."