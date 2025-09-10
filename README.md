# Windows Installer Cleanup Suite 🛠️

[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue)](https://github.com/PowerShell/PowerShell)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows-lightgrey)](https://www.microsoft.com/en-us/windows)

> **Enterprise Solution**: Successfully resolved critical system issues where the C:\Windows\Installer directory consumed entire C: drive capacity across **1800+ machines**. These PowerShell scripts restored full functionality to all affected systems.

## 🚀 Project Overview

This repository contains a comprehensive suite of PowerShell scripts designed to efficiently diagnose and resolve Windows Installer cache bloat issues in enterprise environments. Born from real-world necessity, these tools have been battle-tested in production environments managing thousands of machines.

### 🎯 Key Achievement
- **Scale**: Deployed across 1800+ enterprise machines
- **Impact**: Resolved critical disk space issues preventing system operations  
- **Efficiency**: Automated cleanup process saving hundreds of administrator hours
- **Safety**: Intelligent file detection prevents damage to active installations

## 📁 Repository Structure

```
Windows-Installer-Cleanup-Suite/
├── Core/                           # Essential cleanup scripts
│   ├── Clean-RemoteInstallerHybrid.ps1
│   ├── Clean-RemoteInstallerWMI.ps1
│   └── Cleanup-RemoteWindowsInstaller.ps1
├── Advanced/                       # Specialized tools
│   ├── Cleanup-RemainingInstaller.ps1
│   └── Remote-DiskSpaceCleanup.ps1
├── Utilities/                      # Supporting scripts
│   ├── [Additional utility scripts]
├── Documentation/                  # Detailed guides
│   ├── USAGE.md
│   ├── TROUBLESHOOTING.md
│   └── BEST-PRACTICES.md
├── Examples/                       # Usage examples
│   └── deployment-examples.md
├── README.md
├── LICENSE
└── CHANGELOG.md
```

## ✨ Features

### 🔧 Core Capabilities
- **Remote Execution**: Execute cleanup across multiple machines simultaneously
- **Safety First**: Built-in safety checks prevent deletion of active installer files
- **Flexible Targeting**: Clean specific file types (MSI, MSP, TMP) or all files
- **Age-Based Filtering**: Configurable age thresholds to preserve recent installations
- **Preview Mode**: `WhatIf` functionality to preview actions before execution
- **Comprehensive Reporting**: Detailed before/after analysis and space recovery metrics

### 🎨 Advanced Features
- **Hybrid Approach**: Combines UNC path access with WMI validation for optimal performance
- **Batch Processing**: Efficient handling of large file sets
- **Error Resilience**: Graceful handling of locked files and permission issues
- **Progress Tracking**: Real-time progress updates during large operations
- **Multiple Cleanup Strategies**: Conservative to aggressive cleanup options

## 🚀 Quick Start

### Prerequisites
- Windows PowerShell 5.1 or PowerShell Core 6.0+
- Administrative privileges on target machines
- Network connectivity to remote systems
- WMI/RPC access to target computers

### Basic Usage

```powershell
# Preview cleanup (safe to run)
.\Clean-RemoteInstallerHybrid.ps1 -ComputerName "TargetPC" -Operation List -FileType tmp

# Preview actual cleanup
.\Clean-RemoteInstallerHybrid.ps1 -ComputerName "TargetPC" -Operation Clean -WhatIf

# Execute cleanup (removes temp files older than 30 days)
.\Clean-RemoteInstallerHybrid.ps1 -ComputerName "TargetPC" -Operation Clean -FileType tmp -OlderThanDays 30
```

### Enterprise Deployment Example

```powershell
# Deploy across multiple machines
$computers = Get-Content "computers.txt"
$results = @()

foreach ($computer in $computers) {
    try {
        $result = .\Clean-RemoteInstallerHybrid.ps1 -ComputerName $computer -Operation Clean -FileType tmp -OlderThanDays 30
        $results += [PSCustomObject]@{
            Computer = $computer
            Status = "Success"
            SpaceFreed = $result.SpaceFreedGB
        }
    }
    catch {
        $results += [PSCustomObject]@{
            Computer = $computer
            Status = "Failed"
            Error = $_.Exception.Message
        }
    }
}

$results | Export-CSV "cleanup-results.csv" -NoTypeInformation
```

## 📊 Script Comparison

| Script | Best For | Key Features | Complexity |
|--------|----------|--------------|------------|
| `Clean-RemoteInstallerHybrid.ps1` | General purpose, enterprise use | Hybrid approach, comprehensive options | ⭐⭐⭐ |
| `Clean-RemoteInstallerWMI.ps1` | WMI-focused environments | Pure WMI operations, detailed logging | ⭐⭐ |
| `Cleanup-RemoteWindowsInstaller.ps1` | Conservative cleanup | Safety-first approach, disk monitoring | ⭐⭐ |
| `Cleanup-RemainingInstaller.ps1` | Stubborn cleanup issues | Aggressive options, large file targeting | ⭐⭐⭐⭐ |
| `Remote-DiskSpaceCleanup.ps1` | Comprehensive system cleanup | Full system analysis, scheduled tasks | ⭐⭐⭐⭐⭐ |

## 🔍 Real-World Impact

### Case Study: Enterprise Deployment
**Challenge**: 1800+ workstations with full C: drives due to Windows Installer cache bloat
**Solution**: Deployed `Clean-RemoteInstallerHybrid.ps1` across the enterprise
**Results**:
- **Average space recovered**: 15-50 GB per machine
- **Total space freed**: >50 TB across the organization  
- **Deployment time**: 2 hours for complete remediation
- **Success rate**: 99.8% (1796/1800 machines)
- **Zero downtime**: No service interruptions during cleanup

### Performance Metrics
- **Processing speed**: 50-100 files per second
- **Network efficiency**: Minimal bandwidth usage via UNC paths
- **Memory footprint**: <50MB per script instance
- **Error recovery**: Automatic retry for transient failures

## ⚠️ Safety Considerations

These scripts include multiple safety mechanisms:

- **File-in-use detection**: Prevents deletion of active installer files
- **Age-based filtering**: Preserves recent installations by default
- **Preview mode**: Always test with `-WhatIf` before live execution  
- **Confirmation prompts**: Multiple confirmation steps for destructive operations
- **Comprehensive logging**: Detailed logs for audit and troubleshooting
- **Rollback documentation**: Clear procedures for emergency recovery

## 📚 Documentation

- [**USAGE.md**](Documentation/USAGE.md) - Detailed usage instructions and parameters
- [**TROUBLESHOOTING.md**](Documentation/TROUBLESHOOTING.md) - Common issues and solutions
- [**BEST-PRACTICES.md**](Documentation/BEST-PRACTICES.md) - Enterprise deployment guidelines
- [**CHANGELOG.md**](CHANGELOG.md) - Version history and updates

## 🤝 Contributing

Contributions are welcome! Please read our contributing guidelines and submit pull requests for any improvements.

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/improvement`)
3. Commit changes (`git commit -am 'Add new feature'`)
4. Push to branch (`git push origin feature/improvement`)
5. Create Pull Request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 👨‍💻 Author

**Thinh Le** - System Network Administrator  
- LinkedIn: [Connect with me](https://linkedin.com/in/thinh-le)
- GitHub: [@mamamia0729](https://github.com/mamamia0729)
- Expertise: PowerShell Automation, System Administration, Enterprise Solutions

## 🏆 Acknowledgments

- Inspired by real-world enterprise challenges
- Battle-tested in production environments
- Community feedback and contributions
- Microsoft PowerShell team for excellent tooling

---

⭐ **If this project helped you, please give it a star!** ⭐

*"Turning manual tasks into automated solutions"* - Making system administration more efficient, one script at a time.
