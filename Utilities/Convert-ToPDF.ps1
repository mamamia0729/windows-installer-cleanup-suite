#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Convert the Windows Installer Cleanup Guide to PDF
.DESCRIPTION
    Uses available methods to convert the markdown guide to a PDF document
#>

param(
    [string]$InputFile = "Cleanup-Guide.md",
    [string]$OutputFile = "Windows-Installer-Cleanup-Guide.pdf"
)

Write-Host "Converting $InputFile to PDF..." -ForegroundColor Green

$inputPath = Join-Path $PWD $InputFile
$outputPath = Join-Path $PWD $OutputFile

if (-not (Test-Path $inputPath)) {
    Write-Error "Input file not found: $inputPath"
    exit 1
}

# Method 1: Try using Microsoft Word via COM
try {
    Write-Host "Attempting conversion using Microsoft Word..." -ForegroundColor Cyan
    
    $word = New-Object -ComObject Word.Application
    $word.Visible = $false
    
    # Open the markdown file as text
    $doc = $word.Documents.Open($inputPath)
    
    # Save as PDF
    $pdfFormat = 17  # PDF format constant
    $doc.SaveAs2($outputPath, $pdfFormat)
    
    # Clean up
    $doc.Close()
    $word.Quit()
    
    Write-Host "✓ Successfully converted to PDF using Word" -ForegroundColor Green
    Write-Host "PDF saved as: $outputPath" -ForegroundColor White
    
    # Open the PDF
    $openChoice = Read-Host "Open the PDF now? (y/N)"
    if ($openChoice -eq 'y' -or $openChoice -eq 'Y') {
        Start-Process $outputPath
    }
    
    exit 0
}
catch {
    Write-Warning "Word conversion failed: $($_.Exception.Message)"
}

# Method 2: Try using HTML conversion and print to PDF
try {
    Write-Host "Attempting HTML-based conversion..." -ForegroundColor Cyan
    
    # Read markdown content
    $markdownContent = Get-Content $inputPath -Raw
    
    # Convert markdown to basic HTML
    $htmlContent = @"
<!DOCTYPE html>
<html>
<head>
    <title>Windows Installer Cleanup Guide</title>
    <style>
        body { font-family: 'Segoe UI', Arial, sans-serif; margin: 40px; line-height: 1.6; }
        h1 { color: #2c3e50; border-bottom: 2px solid #3498db; padding-bottom: 10px; }
        h2 { color: #34495e; margin-top: 30px; }
        h3 { color: #7f8c8d; }
        code { background-color: #f8f9fa; padding: 2px 5px; border-radius: 3px; font-family: 'Consolas', monospace; }
        pre { background-color: #f8f9fa; padding: 15px; border-radius: 5px; overflow-x: auto; border-left: 4px solid #3498db; }
        table { border-collapse: collapse; width: 100%; margin: 20px 0; }
        th, td { border: 1px solid #ddd; padding: 8px 12px; text-align: left; }
        th { background-color: #f2f2f2; font-weight: bold; }
        .warning { background-color: #fff3cd; border: 1px solid #ffeaa7; padding: 10px; border-radius: 5px; }
        .success { background-color: #d4edda; border: 1px solid #c3e6cb; padding: 10px; border-radius: 5px; }
        .error { background-color: #f8d7da; border: 1px solid #f5c6cb; padding: 10px; border-radius: 5px; }
    </style>
</head>
<body>
"@

    # Simple markdown to HTML conversion
    $htmlBody = $markdownContent `
        -replace '### (.*)', '<h3>$1</h3>' `
        -replace '## (.*)', '<h2>$1</h2>' `
        -replace '# (.*)', '<h1>$1</h1>' `
        -replace '```powershell\r?\n(.*?)\r?\n```', '<pre><code>$1</code></pre>' `
        -replace '```(.*?)\r?\n(.*?)\r?\n```', '<pre><code>$2</code></pre>' `
        -replace '\*\*(.*?)\*\*', '<strong>$1</strong>' `
        -replace '\*(.*?)\*', '<em>$1</em>' `
        -replace '`([^`]+)`', '<code>$1</code>' `
        -replace '\r?\n\r?\n', '</p><p>' `
        -replace '^', '<p>' `
        -replace '$', '</p>'
    
    $htmlContent += $htmlBody + "</body></html>"
    
    # Save HTML file
    $htmlPath = $outputPath -replace '\.pdf$', '.html'
    $htmlContent | Out-File -FilePath $htmlPath -Encoding UTF8
    
    Write-Host "✓ HTML file created: $htmlPath" -ForegroundColor Green
    Write-Host "You can now:" -ForegroundColor Cyan
    Write-Host "1. Open the HTML file in a browser" -ForegroundColor White
    Write-Host "2. Use Ctrl+P to print to PDF" -ForegroundColor White
    Write-Host "3. Choose 'Save as PDF' as the destination" -ForegroundColor White
    
    $openHtml = Read-Host "`nOpen HTML file now? (y/N)"
    if ($openHtml -eq 'y' -or $openHtml -eq 'Y') {
        Start-Process $htmlPath
    }
}
catch {
    Write-Warning "HTML conversion failed: $($_.Exception.Message)"
}

# Method 3: Manual instructions
Write-Host "`n=== Alternative PDF Creation Methods ===" -ForegroundColor Yellow
Write-Host "If automatic conversion doesn't work, you can:" -ForegroundColor White
Write-Host "`n1. **Using Browser (Easiest)**:" -ForegroundColor Cyan
Write-Host "   - Open the HTML file created above" -ForegroundColor White
Write-Host "   - Press Ctrl+P" -ForegroundColor White
Write-Host "   - Select 'Save as PDF'" -ForegroundColor White

Write-Host "`n2. **Using Word**:" -ForegroundColor Cyan
Write-Host "   - Open Word" -ForegroundColor White
Write-Host "   - File → Open → Select 'Cleanup-Guide.md'" -ForegroundColor White
Write-Host "   - File → Save As → Choose PDF format" -ForegroundColor White

Write-Host "`n3. **Using Online Converter**:" -ForegroundColor Cyan
Write-Host "   - Visit markdown-to-pdf online converter" -ForegroundColor White
Write-Host "   - Upload the Cleanup-Guide.md file" -ForegroundColor White
Write-Host "   - Download the resulting PDF" -ForegroundColor White

Write-Host "`n4. **Install Pandoc (Professional)**:" -ForegroundColor Cyan
Write-Host "   - Install: winget install pandoc" -ForegroundColor White
Write-Host "   - Convert: pandoc Cleanup-Guide.md -o guide.pdf" -ForegroundColor White
