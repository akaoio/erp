#!/bin/sh
# OS Detection Module for ERPNext Installer
# Detects OS type, version, and architecture for cross-platform compatibility

# Initialize OS variables
OS_TYPE=""
OS_VERSION=""
OS_CODENAME=""
OS_ARCH=""
PACKAGE_MANAGER=""
IS_ARM=""

# Function to detect operating system
detect_os() {
    # Get architecture
    OS_ARCH=$(uname -m)
    case "$OS_ARCH" in
        aarch64|arm64) IS_ARM="true" ;;
        armv7l|armhf) IS_ARM="true" ;;
        x86_64|amd64) IS_ARM="false" ;;
        *) IS_ARM="unknown" ;;
    esac
    
    # Check if /etc/os-release exists (most modern systems)
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS_TYPE="$ID"
        OS_VERSION="$VERSION_ID"
        OS_CODENAME="$VERSION_CODENAME"
    elif [ -f /etc/debian_version ]; then
        # Fallback for older Debian-based systems
        OS_TYPE="debian"
        OS_VERSION=$(cat /etc/debian_version)
    else
        echo "Error: Unable to detect operating system"
        return 1
    fi
    
    # Normalize OS type
    case "$OS_TYPE" in
        ubuntu) 
            PACKAGE_MANAGER="apt"
            ;;
        debian)
            PACKAGE_MANAGER="apt"
            ;;
        raspbian)
            OS_TYPE="debian"
            PACKAGE_MANAGER="apt"
            ;;
        *) 
            echo "Warning: Unsupported OS type: $OS_TYPE"
            echo "Attempting to proceed with apt package manager..."
            PACKAGE_MANAGER="apt"
            ;;
    esac
}

# Function to validate system compatibility
validate_compatibility() {
    # Check for required package manager
    if ! command -v "$PACKAGE_MANAGER" >/dev/null 2>&1; then
        echo "Error: Package manager '$PACKAGE_MANAGER' not found"
        return 1
    fi
    
    # Check for systemd (required for services)
    if ! command -v systemctl >/dev/null 2>&1; then
        echo "Warning: systemctl not found. Service management may not work properly."
    fi
    
    # Check minimum OS versions
    case "$OS_TYPE" in
        ubuntu)
            major_version=$(echo "$OS_VERSION" | cut -d. -f1)
            if [ "$major_version" -lt 20 ]; then
                echo "Warning: Ubuntu version $OS_VERSION may not be fully supported. Recommended: 20.04+"
            fi
            ;;
        debian)
            major_version=$(echo "$OS_VERSION" | cut -d. -f1)
            if [ "$major_version" -lt 11 ]; then
                echo "Warning: Debian version $OS_VERSION may not be fully supported. Recommended: 11+"
            fi
            ;;
    esac
}

# Function to get Node.js setup script URL based on OS and architecture
get_nodejs_setup_url() {
    # NodeSource supports ARM64 for modern versions
    case "$OS_TYPE" in
        ubuntu|debian)
            if [ "$IS_ARM" = "true" ]; then
                # Use Node 18 for ARM compatibility
                echo "https://deb.nodesource.com/setup_18.x"
            else
                echo "https://deb.nodesource.com/setup_18.x"
            fi
            ;;
        *)
            echo "https://deb.nodesource.com/setup_18.x"
            ;;
    esac
}

# Function to get Python version command
get_python_version_cmd() {
    case "$OS_TYPE" in
        ubuntu)
            if [ "$OS_VERSION" = "22.04" ] || [ "$OS_VERSION" = "24.04" ]; then
                echo "python3.10-venv"
            else
                echo "python3-venv"
            fi
            ;;
        debian)
            major_version=$(echo "$OS_VERSION" | cut -d. -f1)
            if [ "$major_version" -ge 12 ]; then
                echo "python3.11-venv"
            else
                echo "python3-venv"
            fi
            ;;
        *)
            echo "python3-venv"
            ;;
    esac
}

# Function to display detected system information
display_system_info() {
    echo "=== System Information ==="
    echo "OS Type: $OS_TYPE"
    echo "OS Version: $OS_VERSION"
    echo "OS Codename: $OS_CODENAME"
    echo "Architecture: $OS_ARCH"
    echo "ARM System: $IS_ARM"
    echo "Package Manager: $PACKAGE_MANAGER"
    echo ""
}

# Function to check if running on supported ARM board
check_arm_board() {
    if [ "$IS_ARM" = "true" ]; then
        # Try to detect specific ARM boards
        board_info=""
        if [ -f /proc/device-tree/model ]; then
            board_info=$(cat /proc/device-tree/model 2>/dev/null | tr -d '\0')
        fi
        
        # Check for Orange Pi
        if echo "$board_info" | grep -qi "orange pi"; then
            echo "Detected Orange Pi board: $board_info"
            return 0
        fi
        
        # Check for Raspberry Pi
        if echo "$board_info" | grep -qi "raspberry pi"; then
            echo "Detected Raspberry Pi board: $board_info"
            return 0
        fi
        
        # Generic ARM detection
        echo "Detected ARM system: $board_info"
        echo "Note: ERPNext requires significant resources. Ensure you have:"
        echo "- At least 2GB RAM (4GB+ recommended)"
        echo "- Fast storage (SSD/eMMC preferred)"
        echo "- Adequate cooling for sustained workloads"
    fi
    return 0
}

# Main function to run all detection
run_os_detection() {
    echo "Detecting operating system and hardware..."
    
    if ! detect_os; then
        return 1
    fi
    
    display_system_info
    check_arm_board
    
    if ! validate_compatibility; then
        echo "System compatibility check failed."
        echo "Do you want to continue anyway? [y/N]:"
        read continue_anyway
        if [ "$continue_anyway" != "y" ] && [ "$continue_anyway" != "Y" ]; then
            return 1
        fi
    fi
    
    echo "System detection completed successfully."
    return 0
}

# Export variables for use by other modules
export OS_TYPE OS_VERSION OS_CODENAME OS_ARCH PACKAGE_MANAGER IS_ARM