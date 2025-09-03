#!/bin/sh
# Dependency Installation Module for ERPNext Installer
# Handles installation of all required dependencies across different OS/architectures

# Function to update package repositories
update_system() {
    echo "=== Updating System Packages ==="
    echo "Updating package repositories..."
    
    case "$PACKAGE_MANAGER" in
        apt)
            if apt update; then
                echo "✓ Package repositories updated"
                
                # Upgrade system packages
                echo "Upgrading system packages..."
                if apt upgrade -y; then
                    echo "✓ System packages upgraded"
                else
                    echo "Warning: Some packages failed to upgrade"
                fi
            else
                echo "Error: Failed to update package repositories"
                return 1
            fi
            ;;
        *)
            echo "Error: Unsupported package manager: $PACKAGE_MANAGER"
            return 1
            ;;
    esac
    
    return 0
}

# Function to install system dependencies
install_system_dependencies() {
    echo "=== Installing System Dependencies ==="
    
    # Base packages required for all systems
    base_packages="curl wget git python3 python3-pip python3-dev python3-testresources libffi-dev libssl-dev gcc g++ make redis-server supervisor"
    
    # Get the correct Python venv package for the OS
    python_venv_pkg=$(get_python_version_cmd)
    
    # Additional packages for specific architectures
    arch_specific_packages=""
    if [ "$IS_ARM" = "true" ]; then
        # ARM systems may need additional build tools
        arch_specific_packages="build-essential libjpeg-dev libpng-dev"
    fi
    
    # PDF generation support
    pdf_packages="wkhtmltopdf"
    
    # Combine all packages
    all_packages="$base_packages $python_venv_pkg $arch_specific_packages $pdf_packages"
    
    echo "Installing packages: $all_packages"
    
    case "$PACKAGE_MANAGER" in
        apt)
            # Install packages with retry logic
            max_attempts=3
            attempt=1
            
            while [ $attempt -le $max_attempts ]; do
                echo "Installation attempt $attempt of $max_attempts..."
                
                if apt install -y $all_packages; then
                    echo "✓ System dependencies installed successfully"
                    break
                else
                    echo "Installation attempt $attempt failed"
                    if [ $attempt -eq $max_attempts ]; then
                        echo "Error: Failed to install system dependencies after $max_attempts attempts"
                        return 1
                    fi
                    attempt=$((attempt + 1))
                    echo "Retrying in 5 seconds..."
                    sleep 5
                fi
            done
            ;;
        *)
            echo "Error: Unsupported package manager: $PACKAGE_MANAGER"
            return 1
            ;;
    esac
    
    # Verify critical packages were installed
    verify_system_dependencies
    return $?
}

# Function to verify system dependencies
verify_system_dependencies() {
    echo "Verifying system dependencies..."
    
    critical_commands="python3 pip3 git curl wget gcc make redis-server"
    missing_commands=""
    
    for cmd in $critical_commands; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing_commands="$missing_commands $cmd"
        fi
    done
    
    if [ -n "$missing_commands" ]; then
        echo "Error: Missing critical commands:$missing_commands"
        return 1
    else
        echo "✓ All critical system dependencies verified"
        return 0
    fi
}

# Function to install Node.js
install_nodejs() {
    echo "=== Installing Node.js ==="
    
    # Get the appropriate setup URL for the OS/architecture
    nodejs_url=$(get_nodejs_setup_url)
    
    echo "Installing Node.js from: $nodejs_url"
    
    # Download and run NodeSource setup script
    if curl -fsSL "$nodejs_url" | bash -; then
        echo "✓ NodeSource repository added"
    else
        echo "Error: Failed to add NodeSource repository"
        
        # Fallback: try to install from distribution repos
        echo "Attempting fallback installation from distribution repositories..."
        case "$PACKAGE_MANAGER" in
            apt)
                if apt install -y nodejs npm; then
                    echo "✓ Node.js installed from distribution repositories"
                else
                    echo "Error: Failed to install Node.js"
                    return 1
                fi
                ;;
        esac
    fi
    
    # Install Node.js
    case "$PACKAGE_MANAGER" in
        apt)
            if apt install -y nodejs; then
                echo "✓ Node.js installed successfully"
            else
                echo "Error: Failed to install Node.js package"
                return 1
            fi
            ;;
    esac
    
    # Verify Node.js installation
    if command -v node >/dev/null 2>&1; then
        node_version=$(node --version 2>/dev/null)
        echo "Node.js version: $node_version"
        
        # Check if version is adequate (should be v16+ for ERPNext)
        major_version=$(echo "$node_version" | sed 's/v\([0-9]*\).*/\1/')
        if [ "$major_version" -ge 16 ]; then
            echo "✓ Node.js version is adequate"
        else
            echo "Warning: Node.js version may be too old (v16+ recommended)"
        fi
    else
        echo "Error: Node.js installation verification failed"
        return 1
    fi
    
    return 0
}

# Function to install Yarn
install_yarn() {
    echo "=== Installing Yarn ==="
    
    if command -v npm >/dev/null 2>&1; then
        if npm install -g yarn; then
            echo "✓ Yarn installed successfully"
            
            # Verify Yarn installation
            if command -v yarn >/dev/null 2>&1; then
                yarn_version=$(yarn --version 2>/dev/null)
                echo "Yarn version: $yarn_version"
            else
                echo "Warning: Yarn command not found after installation"
                # Try to add npm global bin to PATH
                npm_prefix=$(npm prefix -g 2>/dev/null)
                if [ -n "$npm_prefix" ]; then
                    export PATH="$npm_prefix/bin:$PATH"
                    if command -v yarn >/dev/null 2>&1; then
                        echo "✓ Yarn found after PATH update"
                    fi
                fi
            fi
        else
            echo "Error: Failed to install Yarn"
            return 1
        fi
    else
        echo "Error: npm not found, cannot install Yarn"
        return 1
    fi
    
    return 0
}

# Function to install and configure MariaDB
install_mariadb() {
    echo "=== Installing MariaDB ==="
    
    case "$PACKAGE_MANAGER" in
        apt)
            if apt install -y mariadb-server mariadb-client; then
                echo "✓ MariaDB installed successfully"
            else
                echo "Error: Failed to install MariaDB"
                return 1
            fi
            ;;
        *)
            echo "Error: Unsupported package manager for MariaDB installation"
            return 1
            ;;
    esac
    
    # Start MariaDB service
    echo "Starting MariaDB service..."
    if systemctl start mariadb; then
        echo "✓ MariaDB service started"
    else
        echo "Warning: Failed to start MariaDB service"
    fi
    
    # Enable MariaDB service
    if systemctl enable mariadb; then
        echo "✓ MariaDB service enabled for startup"
    else
        echo "Warning: Failed to enable MariaDB service"
    fi
    
    # Verify MariaDB installation
    if command -v mysql >/dev/null 2>&1; then
        mysql_version=$(mysql --version 2>/dev/null)
        echo "MariaDB version: $mysql_version"
        echo "✓ MariaDB installation verified"
    else
        echo "Error: MariaDB installation verification failed"
        return 1
    fi
    
    return 0
}

# Function to configure MariaDB for ERPNext
configure_mariadb() {
    echo "=== Configuring MariaDB for ERPNext ==="
    
    config_file="/etc/mysql/mariadb.conf.d/50-server.cnf"
    
    # Backup original config
    if [ -f "$config_file" ]; then
        cp "$config_file" "${config_file}.backup"
        echo "✓ MariaDB config backed up"
    else
        echo "Warning: MariaDB config file not found at expected location"
        # Try alternative locations
        for alt_config in "/etc/mysql/my.cnf.d/50-server.cnf" "/etc/mysql/mysql.conf.d/mysqld.cnf" "/etc/mysql/my.cnf"; do
            if [ -f "$alt_config" ]; then
                config_file="$alt_config"
                cp "$config_file" "${config_file}.backup"
                echo "✓ Found and backed up config at: $config_file"
                break
            fi
        done
        
        if [ ! -f "$config_file" ]; then
            echo "Error: Cannot find MariaDB configuration file"
            return 1
        fi
    fi
    
    # Update MariaDB configuration
    echo "Updating MariaDB configuration..."
    
    # Fix collation setting
    if grep -q "collation-server = utf8mb4_general_ci" "$config_file" 2>/dev/null; then
        sed -i 's/collation-server = utf8mb4_general_ci/collation-server = utf8mb4_unicode_ci/' "$config_file"
        echo "✓ Updated collation server setting"
    else
        # Add collation setting if not present
        if grep -q "^\[mysqld\]" "$config_file"; then
            sed -i '/^\[mysqld\]/a collation-server = utf8mb4_unicode_ci' "$config_file"
        else
            echo -e "\n[mysqld]\ncollation-server = utf8mb4_unicode_ci" >> "$config_file"
        fi
        echo "✓ Added collation server setting"
    fi
    
    # Add ERPNext specific settings
    if ! grep -q "ERPNext specific settings" "$config_file"; then
        cat >> "$config_file" << 'EOF'

# ERPNext specific settings
innodb-file-format=barracuda
innodb-file-per-table=1
innodb-large-prefix=1
character-set-client-handshake = FALSE
character-set-server = utf8mb4
collation-server = utf8mb4_unicode_ci
EOF
        echo "✓ Added ERPNext specific settings"
    else
        echo "✓ ERPNext settings already present"
    fi
    
    # Restart MariaDB to apply changes
    echo "Restarting MariaDB service..."
    if systemctl restart mariadb; then
        echo "✓ MariaDB restarted successfully"
    else
        echo "Error: Failed to restart MariaDB service"
        return 1
    fi
    
    return 0
}

# Function to install certbot (SSL certificates)
install_certbot() {
    echo "=== Installing Certbot for SSL certificates ==="
    
    # Install snapd first (required for Ubuntu 22.04+ certbot installation)
    case "$PACKAGE_MANAGER" in
        apt)
            if apt install -y snapd; then
                echo "✓ snapd installed"
                
                # Install certbot via snap
                if snap install certbot --classic; then
                    echo "✓ Certbot installed via snap"
                    
                    # Create symlink if needed
                    if [ ! -f "/usr/bin/certbot" ] && [ -f "/snap/bin/certbot" ]; then
                        ln -sf /snap/bin/certbot /usr/bin/certbot 2>/dev/null
                        echo "✓ Certbot symlink created"
                    fi
                else
                    echo "Warning: Failed to install certbot via snap, trying apt..."
                    if apt install -y certbot; then
                        echo "✓ Certbot installed via apt"
                    else
                        echo "Warning: Failed to install certbot"
                        return 1
                    fi
                fi
            else
                echo "Warning: Failed to install snapd, trying direct certbot installation..."
                if apt install -y certbot; then
                    echo "✓ Certbot installed via apt"
                else
                    echo "Warning: Failed to install certbot"
                    return 1
                fi
            fi
            ;;
    esac
    
    # Verify certbot installation
    if command -v certbot >/dev/null 2>&1; then
        certbot_version=$(certbot --version 2>/dev/null)
        echo "Certbot version: $certbot_version"
        echo "✓ Certbot installation verified"
    else
        echo "Warning: Certbot installation could not be verified"
    fi
    
    return 0
}

# Function to install nginx
install_nginx() {
    echo "=== Installing Nginx ==="
    
    case "$PACKAGE_MANAGER" in
        apt)
            if apt install -y nginx; then
                echo "✓ Nginx installed successfully"
            else
                echo "Error: Failed to install Nginx"
                return 1
            fi
            ;;
        *)
            echo "Error: Unsupported package manager for Nginx installation"
            return 1
            ;;
    esac
    
    # Start nginx service
    if systemctl start nginx; then
        echo "✓ Nginx service started"
    else
        echo "Warning: Failed to start Nginx service"
    fi
    
    # Enable nginx service
    if systemctl enable nginx; then
        echo "✓ Nginx service enabled for startup"
    else
        echo "Warning: Failed to enable Nginx service"
    fi
    
    # Verify nginx installation
    if command -v nginx >/dev/null 2>&1; then
        nginx_version=$(nginx -v 2>&1)
        echo "Nginx version: $nginx_version"
        echo "✓ Nginx installation verified"
    else
        echo "Error: Nginx installation verification failed"
        return 1
    fi
    
    return 0
}

# Function to install frappe-bench
install_frappe_bench() {
    echo "=== Installing Frappe Bench ==="
    
    # Check if system has externally-managed Python environment (PEP 668)
    if [ -f "/usr/lib/python3.11/EXTERNALLY-MANAGED" ] || [ -f "/usr/lib/python*/EXTERNALLY-MANAGED" ]; then
        echo "Detected externally-managed Python environment (PEP 668)"
        echo "Using alternative installation method..."
        
        # Try installing with --break-system-packages flag
        echo "Installing frappe-bench with --break-system-packages..."
        if python3 -m pip install --break-system-packages frappe-bench; then
            echo "✓ frappe-bench installed successfully"
        else
            echo "Error: Failed to install frappe-bench with --break-system-packages"
            return 1
        fi
    else
        # Standard installation for older systems
        # Upgrade pip first
        echo "Upgrading pip..."
        if python3 -m pip install --upgrade pip; then
            echo "✓ pip upgraded"
        else
            echo "Warning: Failed to upgrade pip"
        fi
        
        # Install frappe-bench
        echo "Installing frappe-bench..."
        if python3 -m pip install frappe-bench; then
            echo "✓ frappe-bench installed successfully"
        else
            echo "Error: Failed to install frappe-bench"
            return 1
        fi
    fi
    
    # Verify bench installation
    if command -v bench >/dev/null 2>&1; then
        bench_version=$(bench --version 2>/dev/null)
        echo "Bench version: $bench_version"
        echo "✓ Bench installation verified"
    else
        echo "Warning: bench command not found after installation"
        echo "Adding /usr/local/bin to PATH..."
        export PATH="/usr/local/bin:$PATH"
        
        if command -v bench >/dev/null 2>&1; then
            echo "✓ Bench found after PATH update"
        else
            echo "Error: Bench installation verification failed"
            return 1
        fi
    fi
    
    return 0
}

# Function to configure services
configure_services() {
    echo "=== Configuring System Services ==="
    
    # Start and enable Redis
    echo "Configuring Redis service..."
    if systemctl start redis-server; then
        echo "✓ Redis service started"
    else
        # Try alternative service names
        if systemctl start redis; then
            echo "✓ Redis service started"
        else
            echo "Warning: Failed to start Redis service"
        fi
    fi
    
    if systemctl enable redis-server 2>/dev/null || systemctl enable redis 2>/dev/null; then
        echo "✓ Redis service enabled"
    else
        echo "Warning: Failed to enable Redis service"
    fi
    
    # Configure Supervisor
    echo "Configuring Supervisor service..."
    if systemctl start supervisor; then
        echo "✓ Supervisor service started"
    else
        echo "Warning: Failed to start Supervisor service"
    fi
    
    if systemctl enable supervisor; then
        echo "✓ Supervisor service enabled"
    else
        echo "Warning: Failed to enable Supervisor service"
    fi
    
    return 0
}

# Main function to run all dependency installations
run_dependency_installation() {
    echo "=== Starting Dependency Installation ==="
    
    failed_steps=0
    
    # Update system
    update_system || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install system dependencies
    install_system_dependencies || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install Node.js
    install_nodejs || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install Yarn
    install_yarn || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install MariaDB
    install_mariadb || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Configure MariaDB
    configure_mariadb || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install Certbot
    install_certbot || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install Nginx
    install_nginx || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install frappe-bench
    install_frappe_bench || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Configure services
    configure_services || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Summary
    if [ "$failed_steps" -eq 0 ]; then
        echo "✓ All dependencies installed successfully!"
        echo ""
        echo "Next steps:"
        echo "1. Run 'mysql_secure_installation' to secure MariaDB"
        echo "2. Configure ERPNext bench and sites"
        return 0
    else
        echo "⚠ $failed_steps installation step(s) failed or had warnings"
        echo "You may continue with ERPNext setup, but some features may not work properly."
        return 1
    fi
}