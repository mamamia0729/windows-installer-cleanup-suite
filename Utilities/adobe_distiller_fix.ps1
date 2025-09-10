# Script to disable Adobe Distiller by renaming the executable

# Common paths where Adobe Distiller might be installed
$possiblePaths = @(
    "C:\Program Files\Adobe\Acrobat DC\Acrobat\distiller.exe",
    "C:\Program Files (x86)\Adobe\Acrobat DC\Acrobat\distiller.exe",
    "C:\Program Files\Adobe\Acrobat\Acrobat\distiller.exe",
    "C:\Program Files (x86)\Adobe\Acrobat\Acrobat\distiller.exe"
)

$found = $false

foreach ($distillerPath in $possiblePaths) {
    if (Test-Path $distillerPath) {
        $found = $true
        $directory = Split-Path $distillerPath -Parent
        $disabledPath = Join-Path $directory "distiller_disabled.exe"
        
        try {
            Rename-Item -Path $distillerPath -NewName $disabledPath -Force
            Write-Host "SUCCESS: distiller.exe has been disabled at: $distillerPath"
            Write-Host "Renamed to: $disabledPath"
        }
        catch {
            Write-Host "ERROR: Failed to rename distiller.exe at $distillerPath"
            Write-Host "Error: $($_.Exception.Message)"
            Write-Host "Make sure you're running as Administrator."
        }
    }
}

if (-not $found) {
    Write-Host "distiller.exe not found in any of the common Adobe installation paths."
    Write-Host "Searched paths:"
    foreach ($path in $possiblePaths) {
        Write-Host "  - $path"
    }
}
