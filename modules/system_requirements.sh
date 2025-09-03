#!/bin/sh
# System Requirements Module for ERPNext Installer
# Checks and validates system requirements for ERPNext installation

# Minimum requirements
MIN_RAM_MB=1536  # 1.5GB minimum (2GB recommended)
MIN_DISK_GB=10   # 10GB minimum for installation
MIN_SWAP_MB=512  # 512MB minimum swap for ARM systems

# Function to convert size units to MB
to_mb() {
    size="$1"
    unit="$2"
    case "$unit" in
        KB|kB) echo $((size / 1024)) ;;
        MB|mB) echo "$size" ;;
        GB|gB) echo $((size * 1024)) ;;
        TB|tB) echo $((size * 1024 * 1024)) ;;
        *) echo "$size" ;;
    esac
}

# Function to check available RAM
check_memory() {
    echo "Checking system memory..."
    
    # Get memory info from /proc/meminfo
    if [ -f /proc/meminfo ]; then
        total_ram_kb=$(grep MemTotal /proc/meminfo | awk '{print $2}')
        total_ram_mb=$((total_ram_kb / 1024))
        available_ram_kb=$(grep MemAvailable /proc/meminfo | awk '{print $2}')
        available_ram_mb=$((available_ram_kb / 1024))
        
        echo "Total RAM: ${total_ram_mb}MB"
        echo "Available RAM: ${available_ram_mb}MB"
        echo "Required RAM: ${MIN_RAM_MB}MB"
        
        if [ "$total_ram_mb" -lt "$MIN_RAM_MB" ]; then
            echo "WARNING: Insufficient RAM detected!"
            echo "ERPNext requires at least ${MIN_RAM_MB}MB of RAM"
            echo "Your system has ${total_ram_mb}MB"
            
            # Check swap for low memory systems
            check_swap
            return 1
        else
            echo "✓ RAM requirement satisfied"
            return 0
        fi
    else
        echo "Warning: Cannot read memory information"
        return 1
    fi
}

# Function to check swap space
check_swap() {
    echo "Checking swap space..."
    
    if [ -f /proc/swaps ]; then
        total_swap_kb=$(awk 'NR>1{sum+=$3} END{print sum+0}' /proc/swaps)
        total_swap_mb=$((total_swap_kb / 1024))
        
        echo "Total Swap: ${total_swap_mb}MB"
        
        if [ "$total_swap_mb" -lt "$MIN_SWAP_MB" ]; then
            echo "WARNING: Insufficient swap space!"
            echo "Recommended to add swap space, especially on ARM systems"
            
            # Offer to create swap file
            echo "Would you like to create a 2GB swap file? [y/N]:"
            read create_swap
            if [ "$create_swap" = "y" ] || [ "$create_swap" = "Y" ]; then
                create_swap_file
                return $?
            fi
            return 1
        else
            echo "✓ Swap requirement satisfied"
            return 0
        fi
    else
        echo "Warning: Cannot read swap information"
        return 1
    fi
}

# Function to create swap file
create_swap_file() {
    echo "Creating 2GB swap file..."
    swap_file="/swapfile"
    
    if [ -f "$swap_file" ]; then
        echo "Swap file already exists at $swap_file"
        return 0
    fi
    
    # Create swap file
    echo "Creating swap file (this may take a few minutes)..."
    if dd if=/dev/zero of="$swap_file" bs=1M count=2048 2>/dev/null; then
        chmod 600 "$swap_file"
        
        if mkswap "$swap_file" >/dev/null 2>&1; then
            if swapon "$swap_file" 2>/dev/null; then
                # Add to /etc/fstab for persistence
                if ! grep -q "$swap_file" /etc/fstab 2>/dev/null; then
                    echo "$swap_file none swap sw 0 0" >> /etc/fstab
                fi
                echo "✓ Swap file created and activated"
                return 0
            else
                echo "Error: Failed to activate swap file"
                rm -f "$swap_file"
                return 1
            fi
        else
            echo "Error: Failed to format swap file"
            rm -f "$swap_file"
            return 1
        fi
    else
        echo "Error: Failed to create swap file"
        return 1
    fi
}

# Function to check available disk space
check_disk_space() {
    echo "Checking disk space..."
    
    # Get disk space for root partition
    root_space=$(df / | awk 'NR==2 {print $4}')
    root_space_gb=$((root_space / 1024 / 1024))
    
    echo "Available disk space: ${root_space_gb}GB"
    echo "Required disk space: ${MIN_DISK_GB}GB"
    
    if [ "$root_space_gb" -lt "$MIN_DISK_GB" ]; then
        echo "WARNING: Insufficient disk space!"
        echo "ERPNext requires at least ${MIN_DISK_GB}GB of free space"
        echo "Your system has ${root_space_gb}GB available"
        return 1
    else
        echo "✓ Disk space requirement satisfied"
        return 0
    fi
}

# Function to check CPU capabilities
check_cpu() {
    echo "Checking CPU information..."
    
    if [ -f /proc/cpuinfo ]; then
        cpu_cores=$(grep -c ^processor /proc/cpuinfo)
        cpu_model=$(grep "model name" /proc/cpuinfo | head -1 | cut -d: -f2 | xargs)
        
        if [ -z "$cpu_model" ]; then
            # ARM systems might not have "model name"
            cpu_model=$(grep "Hardware" /proc/cpuinfo | cut -d: -f2 | xargs)
            if [ -z "$cpu_model" ]; then
                cpu_model="Unknown"
            fi
        fi
        
        echo "CPU: $cpu_model"
        echo "CPU Cores: $cpu_cores"
        
        if [ "$cpu_cores" -lt 2 ]; then
            echo "WARNING: Single core system detected"
            echo "ERPNext may run slowly on single-core systems"
        else
            echo "✓ CPU requirement satisfied"
        fi
        
        # Check for ARM-specific optimizations
        if [ "$IS_ARM" = "true" ]; then
            echo "ARM system detected - performance may vary"
            echo "Ensure adequate cooling for sustained workloads"
        fi
    else
        echo "Warning: Cannot read CPU information"
    fi
}

# Function to check network connectivity
check_network() {
    echo "Checking network connectivity..."
    
    # Test DNS resolution and internet connectivity
    if command -v wget >/dev/null 2>&1; then
        if wget -q --spider --timeout=10 https://github.com >/dev/null 2>&1; then
            echo "✓ Internet connectivity confirmed"
            return 0
        fi
    elif command -v curl >/dev/null 2>&1; then
        if curl -s --connect-timeout 10 https://github.com >/dev/null 2>&1; then
            echo "✓ Internet connectivity confirmed"
            return 0
        fi
    fi
    
    # Fallback to ping
    if ping -c 1 8.8.8.8 >/dev/null 2>&1; then
        echo "✓ Basic network connectivity confirmed"
        return 0
    fi
    
    echo "WARNING: Network connectivity check failed"
    echo "Internet connection is required for installation"
    return 1
}

# Function to check for required system commands
check_system_commands() {
    echo "Checking for required system commands..."
    
    required_commands="curl wget git python3 systemctl"
    missing_commands=""
    
    for cmd in $required_commands; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing_commands="$missing_commands $cmd"
        fi
    done
    
    if [ -n "$missing_commands" ]; then
        echo "WARNING: Missing required commands:$missing_commands"
        echo "These will be installed during the dependency installation phase"
        return 1
    else
        echo "✓ All required commands are available"
        return 0
    fi
}

# Function to check system load
check_system_load() {
    echo "Checking current system load..."
    
    if [ -f /proc/loadavg ]; then
        load_1min=$(cut -d' ' -f1 /proc/loadavg)
        cpu_cores=$(grep -c ^processor /proc/cpuinfo)
        
        # Convert load to percentage (rough estimate)
        load_percent=$(echo "$load_1min * 100 / $cpu_cores" | bc -l 2>/dev/null | cut -d. -f1)
        
        if [ -n "$load_percent" ] && [ "$load_percent" -gt 80 ]; then
            echo "WARNING: High system load detected (${load_percent}%)"
            echo "Consider running installation during low usage periods"
        else
            echo "✓ System load is acceptable"
        fi
    fi
}

# Main function to run all system checks
run_system_requirements_check() {
    echo "=== System Requirements Check ==="
    
    failed_checks=0
    
    # Run all checks
    check_memory || failed_checks=$((failed_checks + 1))
    echo ""
    
    check_disk_space || failed_checks=$((failed_checks + 1))
    echo ""
    
    check_cpu
    echo ""
    
    check_network || failed_checks=$((failed_checks + 1))
    echo ""
    
    check_system_commands || failed_checks=$((failed_checks + 1))
    echo ""
    
    check_system_load
    echo ""
    
    # Summary
    if [ "$failed_checks" -eq 0 ]; then
        echo "✓ All system requirements checks passed!"
        return 0
    else
        echo "⚠ $failed_checks requirement check(s) failed or showed warnings"
        echo ""
        echo "You can continue with installation, but performance may be affected."
        echo "Do you want to continue? [y/N]:"
        read continue_install
        if [ "$continue_install" = "y" ] || [ "$continue_install" = "Y" ]; then
            return 0
        else
            return 1
        fi
    fi
}