#!/bin/sh
# Frappe Framework Modular Installer
# Cross-platform installer for Ubuntu/Debian, Raspberry Pi OS, and Armbian
# Optimized for Orange Pi 5 Plus and other ARM64 systems
# 
# Author: Community Script
# Usage: sudo ./install_frappe.sh

set -e

# Script directory for loading modules
SCRIPT_DIR=$(dirname "$0")
MODULES_DIR="$SCRIPT_DIR/modules"

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    echo "Please run this script as root (use sudo)"
    exit 1
fi

# Function to load a module
load_module() {
    module_name="$1"
    module_file="$MODULES_DIR/${module_name}.sh"
    
    if [ -f "$module_file" ]; then
        echo "Loading module: $module_name"
        . "$module_file"
        return 0
    else
        echo "Error: Module not found: $module_file"
        return 1
    fi
}

# Function to display header
display_header() {
    cat << 'EOF'
╔══════════════════════════════════════════════════════════════╗
║                   Frappe Installer                          ║
║          Cross-Platform Modular Installation Script         ║
╠══════════════════════════════════════════════════════════════╣
║  Supports: Ubuntu, Debian, Raspberry Pi OS, Armbian        ║
║  Optimized for: Orange Pi 5 Plus, ARM64 systems            ║
║  Features: Modular design, error recovery, full automation  ║
╚══════════════════════════════════════════════════════════════╝

EOF
}

# Function to show installation options
show_installation_options() {
    echo "=== Installation Options ==="
    echo "1. Full installation (recommended)"
    echo "2. Custom installation (choose components)"
    echo "3. Resume from specific step"
    echo "4. Check system compatibility only"
    echo ""
    
    while true; do
        printf "Select installation type [1-4]: "
        read install_choice
        case "$install_choice" in
            1|2|3|4) break ;;
            *) echo "Please enter a number between 1 and 4" ;;
        esac
    done
    
    export INSTALL_CHOICE="$install_choice"
}

# Function to run full installation
run_full_installation() {
    echo "Starting full Frappe installation..."
    
    installation_steps="
        os_detection
        system_requirements  
        user_management
        dependency_installation
        database_configuration
        bench_setup
    "
    
    failed_steps=""
    completed_steps=""
    
    for step in $installation_steps; do
        echo ""
        echo "=================================="
        echo "Step: $step"
        echo "=================================="
        
        if run_installation_step "$step"; then
            completed_steps="$completed_steps $step"
            echo "✓ Step completed: $step"
        else
            failed_steps="$failed_steps $step"
            echo "✗ Step failed: $step"
            
            # Ask if user wants to continue
            printf "Continue with remaining steps? [y/N]: "
            read continue_install
            if [ "$continue_install" != "y" ] && [ "$continue_install" != "Y" ]; then
                echo "Installation stopped by user"
                break
            fi
        fi
    done
    
    # Installation summary
    echo ""
    echo "=================================="
    echo "Installation Summary"
    echo "=================================="
    
    if [ -z "$failed_steps" ]; then
        echo "✓ All steps completed successfully!"
        echo "Frappe installation is ready"
        display_success_message
        return 0
    else
        echo "⚠ Some steps failed or had warnings:"
        for step in $failed_steps; do
            echo "  - $step"
        done
        echo ""
        echo "Completed steps:"
        for step in $completed_steps; do
            echo "  ✓ $step"
        done
        echo ""
        echo "You may need to resolve the failed steps manually"
        return 1
    fi
}

# Function to run custom installation
run_custom_installation() {
    echo "Custom installation - choose components to install:"
    echo ""
    
    components="os_detection system_requirements user_management dependency_installation database_configuration bench_setup"
    selected_components=""
    
    for component in $components; do
        printf "Install $component? [y/N]: "
        read install_component
        if [ "$install_component" = "y" ] || [ "$install_component" = "Y" ]; then
            selected_components="$selected_components $component"
        fi
    done
    
    if [ -z "$selected_components" ]; then
        echo "No components selected. Exiting."
        return 1
    fi
    
    echo ""
    echo "Selected components: $selected_components"
    echo ""
    
    # Run selected components
    for component in $selected_components; do
        echo "Running: $component"
        if ! run_installation_step "$component"; then
            echo "Component failed: $component"
            printf "Continue with remaining components? [y/N]: "
            read continue_custom
            if [ "$continue_custom" != "y" ] && [ "$continue_custom" != "Y" ]; then
                return 1
            fi
        fi
        echo ""
    done
    
    echo "Custom installation completed"
    return 0
}

# Function to resume from specific step
run_resume_installation() {
    echo "Resume installation from specific step:"
    echo ""
    
    steps="os_detection system_requirements user_management dependency_installation database_configuration bench_setup"
    step_num=1
    
    for step in $steps; do
        echo "$step_num. $step"
        step_num=$((step_num + 1))
    done
    echo ""
    
    printf "Enter step number to resume from: "
    read resume_step_num
    
    # Convert step number to step name
    current_num=1
    resume_step=""
    for step in $steps; do
        if [ "$current_num" -eq "$resume_step_num" ]; then
            resume_step="$step"
            break
        fi
        current_num=$((current_num + 1))
    done
    
    if [ -z "$resume_step" ]; then
        echo "Invalid step number"
        return 1
    fi
    
    echo "Resuming from: $resume_step"
    echo ""
    
    # Run from selected step onwards
    found_step=false
    for step in $steps; do
        if [ "$step" = "$resume_step" ]; then
            found_step=true
        fi
        
        if [ "$found_step" = true ]; then
            echo "Running: $step"
            if ! run_installation_step "$step"; then
                echo "Step failed: $step"
                return 1
            fi
            echo ""
        fi
    done
    
    echo "Resume installation completed"
    return 0
}

# Function to run system compatibility check only
run_compatibility_check() {
    echo "Running system compatibility check..."
    echo ""
    
    if run_installation_step "os_detection" && run_installation_step "system_requirements"; then
        echo ""
        echo "✓ System compatibility check passed!"
        echo "Your system is ready for ERPNext installation"
        return 0
    else
        echo ""
        echo "✗ System compatibility issues detected"
        echo "Please resolve the issues before installing ERPNext"
        return 1
    fi
}

# Function to run a single installation step
run_installation_step() {
    step_name="$1"
    
    case "$step_name" in
        os_detection)
            load_module "os_detection" && run_os_detection
            ;;
        system_requirements)
            load_module "system_requirements" && run_system_requirements_check
            ;;
        user_management)
            load_module "user_management" && run_user_management
            ;;
        dependency_installation)
            load_module "dependency_installation" && run_dependency_installation
            ;;
        database_configuration)
            load_module "database_configuration" && run_database_configuration
            ;;
        bench_setup)
            load_module "bench_setup" && run_bench_setup
            ;;
        *)
            echo "Unknown installation step: $step_name"
            return 1
            ;;
    esac
}

# Function to display success message
display_success_message() {
    cat << 'EOF'

╔══════════════════════════════════════════════════════════════╗
║                 Installation Completed!                     ║
╚══════════════════════════════════════════════════════════════╝

Frappe Framework has been successfully installed on your system!

🎉 What's Next:

1. Start Frappe Development Server:
   sudo -u $ERPNEXT_USER $USER_HOME/start_frappe.sh

2. Access Frappe:
   Open your web browser and go to: http://localhost:8000
   Login: Administrator
   Password: [check $USER_HOME/.frappe_admin_credentials]

3. For Production Setup:
   cd $BENCH_PATH && bench setup production $ERPNEXT_USER

📁 Important Files:
   • Database credentials: $USER_HOME/.frappe_db_credentials
   • Admin credentials: $USER_HOME/.frappe_admin_credentials
   • Backup script: $USER_HOME/backup_frappe_db.sh
   • Management scripts: $USER_HOME/{start,stop,status}_frappe.sh

🔧 Useful Commands:
   • Check status: sudo -u $ERPNEXT_USER $USER_HOME/status_frappe.sh
   • Backup database: sudo -u $ERPNEXT_USER $USER_HOME/backup_frappe_db.sh
   • Access bench: sudo -u $ERPNEXT_USER -i

For support and documentation, visit: https://frappeframework.com/docs

EOF
}

# Function to handle installation errors
handle_installation_error() {
    error_code="$1"
    error_step="$2"
    
    echo ""
    echo "Installation Error Details:"
    echo "Step: $error_step"
    echo "Exit code: $error_code"
    echo ""
    echo "Troubleshooting suggestions:"
    
    case "$error_step" in
        os_detection)
            echo "- Ensure you're running on a supported OS (Ubuntu/Debian/Armbian)"
            echo "- Check if /etc/os-release file exists"
            ;;
        system_requirements)
            echo "- Free up disk space if needed"
            echo "- Add more RAM or swap space"
            echo "- Check internet connectivity"
            ;;
        user_management)
            echo "- Check user permissions"
            echo "- Verify username doesn't already exist"
            ;;
        dependency_installation)
            echo "- Run: apt update && apt upgrade"
            echo "- Check internet connectivity"
            echo "- Verify package manager is working"
            ;;
        database_configuration)
            echo "- Check if MariaDB is running: systemctl status mariadb"
            echo "- Verify root password is correct"
            echo "- Check database permissions"
            ;;
        bench_setup)
            echo "- Verify all dependencies are installed"
            echo "- Check if bench command is available"
            echo "- Ensure sufficient disk space"
            ;;
    esac
    
    echo ""
    echo "For more help, check the logs above or visit our documentation."
}

# Function to create installation log
create_installation_log() {
    log_file="/var/log/erpnext_installation.log"
    
    cat > "$log_file" << EOF
ERPNext Installation Log
Generated on: $(date)
System: $(uname -a)
User: $(whoami)
Installation Type: ${INSTALL_CHOICE:-unknown}

System Information:
$(cat /etc/os-release 2>/dev/null || echo "OS release info not available")

Installation completed with exit code: $1
EOF
    
    echo "Installation log saved to: $log_file"
}

# Function to cleanup on exit
cleanup_on_exit() {
    exit_code="$?"
    
    if [ "$exit_code" -ne 0 ]; then
        echo ""
        echo "Installation interrupted or failed"
        handle_installation_error "$exit_code" "${CURRENT_STEP:-unknown}"
    fi
    
    create_installation_log "$exit_code"
    
    # Clean up any temporary files if needed
    # (Add cleanup code here if temporary files are created)
    
    exit "$exit_code"
}

# Main installation function
main() {
    # Set up error handling
    trap cleanup_on_exit EXIT
    
    # Display header
    display_header
    
    # Check for required modules
    echo "Checking installation modules..."
    required_modules="os_detection system_requirements user_management dependency_installation database_configuration bench_setup"
    
    for module in $required_modules; do
        if [ ! -f "$MODULES_DIR/${module}.sh" ]; then
            echo "Error: Required module missing: ${module}.sh"
            echo "Please ensure all modules are present in: $MODULES_DIR"
            exit 1
        fi
    done
    echo "✓ All required modules found"
    echo ""
    
    # Show installation options
    show_installation_options
    
    # Run selected installation type
    case "$INSTALL_CHOICE" in
        1)
            export CURRENT_STEP="full_installation"
            run_full_installation
            ;;
        2)
            export CURRENT_STEP="custom_installation"
            run_custom_installation
            ;;
        3)
            export CURRENT_STEP="resume_installation"
            run_resume_installation
            ;;
        4)
            export CURRENT_STEP="compatibility_check"
            run_compatibility_check
            ;;
        *)
            echo "Invalid installation choice"
            exit 1
            ;;
    esac
}

# Run main function
main "$@"