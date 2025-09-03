# Frappe Cross-Platform Installer

A modular, cross-platform installation script for Frappe Framework that supports Ubuntu, Debian, Raspberry Pi OS, and Armbian systems. Optimized for ARM64 devices like the Orange Pi 5 Plus.

## Features

- **Cross-Platform Support**: Ubuntu/Debian, Raspberry Pi OS, Armbian
- **ARM64 Optimized**: Special optimizations for Orange Pi 5 Plus and similar devices  
- **Modular Design**: Separate modules for each installation component
- **Error Recovery**: Resume installation from any failed step
- **System Requirements Check**: Validates system compatibility before installation
- **Automatic Optimization**: Memory and CPU optimizations based on system specs
- **Complete Automation**: Handles all dependencies, database setup, and configuration

## Supported Systems

- **Ubuntu**: 20.04, 22.04, 24.04 (x64, ARM64)
- **Debian**: 11+, 12+ (x64, ARM64)
- **Armbian**: Bookworm, Jammy (ARM64)
- **Raspberry Pi OS**: Bullseye, Bookworm (ARM64)

### Tested Devices

- Orange Pi 5 Plus (ARM64, Armbian Bookworm)
- Raspberry Pi 4/5 (ARM64)
- Standard x86_64 systems

## System Requirements

### Minimum Requirements
- **RAM**: 2GB (4GB+ recommended)
- **Storage**: 10GB free space
- **CPU**: 2+ cores recommended
- **Network**: Internet connection required

### ARM-Specific Considerations
- Fast storage (SSD/eMMC) recommended for database performance
- Adequate cooling for sustained workloads
- Swap space recommended for systems with <4GB RAM

## Quick Start

1. **Download the installer:**
   ```bash
   git clone <repository-url>
   cd erpnext-installer
   ```

2. **Run the installer:**
   ```bash
   sudo ./install_frappe.sh
   ```

3. **Choose installation type:**
   - **Full installation** (recommended): Installs everything automatically
   - **Custom installation**: Choose specific components
   - **Resume installation**: Continue from a failed step
   - **Compatibility check**: Test system requirements only

## Installation Modules

The installer is divided into modular components:

### 1. OS Detection (`os_detection.sh`)
- Detects operating system and architecture
- Validates system compatibility
- Sets up OS-specific configurations

### 2. System Requirements (`system_requirements.sh`)
- Checks RAM, disk space, and CPU
- Validates network connectivity
- Creates swap if needed (especially for ARM systems)

### 3. User Management (`user_management.sh`)
- Creates or configures ERPNext user
- Sets up directory permissions
- Handles sudo access

### 4. Dependency Installation (`dependency_installation.sh`)
- Installs system packages (Python, Node.js, MariaDB, etc.)
- Configures services (Redis, Nginx, Supervisor)
- Handles ARM-specific package requirements

### 5. Database Configuration (`database_configuration.sh`)
- Secures MariaDB installation
- Creates ERPNext database and user
- Optimizes database for system specs
- Creates backup scripts

### 6. Bench Setup (`bench_setup.sh`)
- Initializes Frappe Bench
- Downloads ERPNext applications
- Creates ERPNext site
- Sets up management scripts

## Usage Examples

### Basic Installation
```bash
sudo ./install_frappe.sh
# Choose option 1 for full installation
```

### Custom Installation
```bash
sudo ./install_frappe.sh
# Choose option 2 and select specific components
```

### Resume Failed Installation
```bash
sudo ./install_frappe.sh
# Choose option 3 and select the step to resume from
```

### System Compatibility Check Only
```bash
sudo ./install_frappe.sh
# Choose option 4 to test system requirements
```

## Post-Installation

After successful installation, you'll have:

### Access Information
- **URL**: http://localhost:8000
- **Username**: Administrator  
- **Password**: Saved in `~/.erpnext_admin_credentials`

### Management Scripts
```bash
# Start ERPNext
~/start_erpnext.sh

# Stop ERPNext  
~/stop_erpnext.sh

# Check status
~/status_erpnext.sh

# Backup database
~/backup_erpnext_db.sh
```

### Important Files
- Database credentials: `~/.erpnext_db_credentials`
- Admin credentials: `~/.erpnext_admin_credentials`
- Bench location: `~/frappe-bench` (default)

## Production Setup

For production deployment:

```bash
# Switch to ERPNext user
sudo -u erpnext -i

# Navigate to bench directory
cd ~/frappe-bench

# Setup production
bench setup production erpnext

# Setup SSL (optional)
bench setup lets-encrypt [your-domain.com]
```

## Orange Pi 5 Plus Specific Notes

The installer includes special optimizations for Orange Pi 5 Plus:

- **Memory Management**: Conservative MySQL settings for ARM systems
- **Storage**: Recommendations for fast storage usage
- **Cooling**: Warnings about thermal management
- **Performance**: ARM-specific package selections
- **Swap**: Automatic swap creation for memory-constrained systems

## Troubleshooting

### Common Issues

1. **Installation fails on dependency installation:**
   ```bash
   sudo apt update && sudo apt upgrade
   sudo ./install_frappe.sh  # Resume from step 4
   ```

2. **Database connection issues:**
   ```bash
   sudo systemctl status mariadb
   sudo mysql_secure_installation  # Re-run if needed
   ```

3. **Bench command not found:**
   ```bash
   export PATH="/usr/local/bin:$PATH"
   # Or restart your shell session
   ```

4. **Permission issues:**
   ```bash
   # Fix ownership
   sudo chown -R erpnext:erpnext /home/erpnext/frappe-bench
   ```

### ARM-Specific Issues

1. **High memory usage:**
   - Add swap space: `sudo fallocate -l 2G /swapfile`
   - Monitor with: `htop` or `free -h`

2. **Slow performance:**
   - Use faster storage (SSD/eMMC)
   - Ensure adequate cooling
   - Consider lighter ERPNext configuration

### Log Files

- Installation log: `/var/log/erpnext_installation.log`
- ERPNext logs: `~/frappe-bench/logs/`
- System logs: `journalctl -u mariadb`, `journalctl -u redis`

## Advanced Configuration

### Custom Bench Location
Modify the user_management module or specify during installation.

### Different ERPNext Version
Edit the bench_setup module to change the Frappe branch.

### Additional Apps
The installer prompts for optional apps (chat, lms, wiki).

### Database Optimization
The installer automatically optimizes MariaDB based on system specs.

## Development

### Module Structure
Each module is self-contained and can be run independently:

```bash
# Source a module
. modules/os_detection.sh

# Run specific functions
run_os_detection
```

### Adding New Modules
1. Create module file in `modules/`
2. Add loading logic to main script
3. Update installation steps

### Contributing
1. Test on multiple platforms
2. Follow POSIX shell compatibility
3. Add error handling and logging
4. Update documentation

## License

This installer is provided as-is for community use. ERPNext itself is licensed under the GNU General Public License v3.0.

## Support

For issues with the installer:
1. Check the troubleshooting section
2. Review installation logs
3. Test individual modules
4. Report issues with system details

For ERPNext support:
- Documentation: https://frappeframework.com/docs
- Community: https://discuss.erpnext.com
- GitHub: https://github.com/frappe/erpnext