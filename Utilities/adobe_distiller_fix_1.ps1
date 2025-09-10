# Path to Adobe Distiller executable
$distillerPath = "C:\\Program Files (x86)\\Adobe\\Acrobat DC\\Acrobat\\distiller.exe"

# New name for the executable to disable it
$disabledDistillerPath = "C:\\Program Files (x86)\\Adobe\\Acrobat DC\\Acrobat\\distiller_disabled.exe"

# Check if the file exists
if (Test-Path $distillerPath) {
    # Rename the file
    Rename-Item -Path $distillerPath -NewName $disabledDistillerPath
    Write-Host "distiller.exe has been disabled."
} else {
    Write-Host "distiller.exe not found."
}