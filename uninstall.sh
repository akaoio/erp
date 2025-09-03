#!/bin/sh
# Frappe Framework Uninstaller
# Safely removes Frappe installation and related components
# 
# Author: Community Script
# Usage: sudo ./uninstall.sh

set -e

# Script directory
SCRIPT_DIR=$(dirname "$0")

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    echo "Please run this script as root (use sudo)"
    exit 1
fi

# Function to display header
display_header() {
    cat << 'EOF'
╔══════════════════════════════════════════════════════════════╗
║                   Frappe Uninstaller                        ║
║              Safe Removal of Frappe Installation            ║
╠══════════════════════════════════════════════════════════════╣
║  WARNING: This will remove all Frappe data and settings    ║
║  Make sure you have backups before proceeding!             ║
╚══════════════════════════════════════════════════════════════╝

EOF
}

# Function to get confirmation
get_confirmation() {
    echo "=== Uninstallation Confirmation ==="
    echo ""
    echo "This script will remove:"
    echo "• Frappe/ERPNext applications and sites"
    echo "• Database and database users" 
    echo "• System packages (Node.js, Python packages, etc.)"
    echo "• User accounts created for Frappe"
    echo "• All configuration files and data"
    echo ""
    echo "WARNING: This action is IRREVERSIBLE!"
    echo ""
    
    printf "Are you absolutely sure you want to uninstall Frappe? [y/N]: "
    read confirmation
    
    if [ "$confirmation" != "y" ] && [ "$confirmation" != "Y" ]; then
        echo "Uninstallation cancelled."
        exit 0
    fi
    
    printf "Type 'DELETE ALL DATA' to confirm: "
    read final_confirmation
    
    if [ "$final_confirmation" != "DELETE ALL DATA" ]; then
        echo "Confirmation failed. Uninstallation cancelled."
        exit 0
    fi
    
    echo ""
    echo "Proceeding with uninstallation..."
    echo ""
}

# Function to detect Frappe installation
detect_frappe_installation() {
    echo "=== Detecting Frappe Installation ==="
    
    # Look for common Frappe users
    FRAPPE_USERS=""
    for user in frappe erpnext $(awk -F: '$3 >= 1000 && $3 < 65534 {print $1}' /etc/passwd); do
        if id "$user" >/dev/null 2>&1; then
            user_home=$(getent passwd "$user" | cut -d: -f6)
            if [ -d "$user_home/frappe-bench" ] || [ -f "$user_home/.frappe_db_credentials" ] || [ -f "$user_home/.erpnext_db_credentials" ]; then
                FRAPPE_USERS="$FRAPPE_USERS $user"
                echo "Found Frappe user: $user (home: $user_home)"
            fi
        fi
    done
    
    if [ -z "$FRAPPE_USERS" ]; then
        echo "No Frappe installation detected."
        echo "Looking for system-wide installations..."
        
        # Check for system-wide bench installations
        if command -v bench >/dev/null 2>&1; then
            echo "Found bench command in system PATH"
            SYSTEM_BENCH=true
        fi
        
        # Check for Frappe-related databases
        if command -v mysql >/dev/null 2>&1; then
            frappe_dbs=$(mysql -u root -e "SHOW DATABASES;" 2>/dev/null | grep -E "(frappe|erpnext|_db$)" || true)
            if [ -n "$frappe_dbs" ]; then
                echo "Found potential Frappe databases:"
                echo "$frappe_dbs"
                DB_CLEANUP_NEEDED=true
            fi
        fi
        
        if [ -z "$SYSTEM_BENCH" ] && [ -z "$DB_CLEANUP_NEEDED" ]; then
            echo "No Frappe installation found. Nothing to uninstall."
            exit 0
        fi
    else
        echo "Detected Frappe users: $FRAPPE_USERS"
    fi
    
    export FRAPPE_USERS SYSTEM_BENCH DB_CLEANUP_NEEDED
}

# Function to backup data before removal
backup_before_removal() {
    echo "=== Creating Final Backup ==="
    
    backup_dir="/tmp/frappe_final_backup_$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$backup_dir"
    
    echo "Backup directory: $backup_dir"
    
    # Backup databases
    if command -v mysqldump >/dev/null 2>&1 && mysql -u root -e "SELECT 1;" >/dev/null 2>&1; then
        echo "Backing up databases..."
        
        for user in $FRAPPE_USERS; do
            user_home=$(getent passwd "$user" | cut -d: -f6 2>/dev/null || echo "/home/$user")
            
            if [ -f "$user_home/.frappe_db_credentials" ]; then
                . "$user_home/.frappe_db_credentials" 2>/dev/null || true
                if [ -n "$DB_NAME" ] && [ -n "$DB_USER" ] && [ -n "$DB_PASSWORD" ]; then
                    echo "Backing up database: $DB_NAME"
                    mysqldump -u "$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" > "$backup_dir/${DB_NAME}_backup.sql" 2>/dev/null || true
                fi
            fi
            
            # Legacy ERPNext credentials
            if [ -f "$user_home/.erpnext_db_credentials" ]; then
                . "$user_home/.erpnext_db_credentials" 2>/dev/null || true
                if [ -n "$DB_NAME" ] && [ -n "$DB_USER" ] && [ -n "$DB_PASSWORD" ]; then
                    echo "Backing up database: $DB_NAME"
                    mysqldump -u "$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" > "$backup_dir/${DB_NAME}_backup.sql" 2>/dev/null || true
                fi
            fi
        done
    fi
    
    # Backup configuration files
    echo "Backing up configuration files..."
    for user in $FRAPPE_USERS; do
        user_home=$(getent passwd "$user" | cut -d: -f6 2>/dev/null || echo "/home/$user")
        if [ -d "$user_home" ]; then
            mkdir -p "$backup_dir/configs/$user"
            cp -r "$user_home/frappe-bench" "$backup_dir/configs/$user/" 2>/dev/null || true
            cp "$user_home/.frappe_"* "$backup_dir/configs/$user/" 2>/dev/null || true
            cp "$user_home/.erpnext_"* "$backup_dir/configs/$user/" 2>/dev/null || true
        fi
    done
    
    echo "✓ Backup completed: $backup_dir"
    echo "IMPORTANT: Save this backup location before proceeding!"
}

# Function to stop services
stop_frappe_services() {
    echo "=== Stopping Frappe Services ==="
    
    # Stop systemd services
    for service in nginx redis-server mariadb mysql; do
        if systemctl is-active --quiet "$service" 2>/dev/null; then
            echo "Stopping $service..."
            systemctl stop "$service" 2>/dev/null || true
        fi
    done
    
    # Stop bench processes
    for user in $FRAPPE_USERS; do
        echo "Stopping bench processes for user: $user"
        user_home=$(getent passwd "$user" | cut -d: -f6 2>/dev/null || echo "/home/$user")
        
        if [ -d "$user_home/frappe-bench" ]; then
            sudo -u "$user" sh -c "cd $user_home/frappe-bench && bench --site all stop" 2>/dev/null || true
        fi
        
        # Kill any remaining processes
        pkill -u "$user" -f "bench\|frappe\|gunicorn" 2>/dev/null || true
    done
    
    echo "✓ Services stopped"
}

# Function to remove databases
remove_databases() {
    echo "=== Removing Databases ==="
    
    if ! command -v mysql >/dev/null 2>&1; then
        echo "MySQL/MariaDB not found, skipping database cleanup"
        return 0
    fi
    
    if ! mysql -u root -e "SELECT 1;" >/dev/null 2>&1; then
        echo "Cannot connect to MySQL/MariaDB as root, skipping database cleanup"
        return 0
    fi
    
    # Remove user-specific databases
    for user in $FRAPPE_USERS; do
        user_home=$(getent passwd "$user" | cut -d: -f6 2>/dev/null || echo "/home/$user")
        
        # Remove databases from credentials files
        for creds_file in "$user_home/.frappe_db_credentials" "$user_home/.erpnext_db_credentials"; do
            if [ -f "$creds_file" ]; then
                . "$creds_file" 2>/dev/null || true
                if [ -n "$DB_NAME" ] && [ -n "$DB_USER" ]; then
                    echo "Removing database: $DB_NAME and user: $DB_USER"
                    mysql -u root -e "DROP DATABASE IF EXISTS \`$DB_NAME\`;" 2>/dev/null || true
                    mysql -u root -e "DROP USER IF EXISTS '$DB_USER'@'localhost';" 2>/dev/null || true
                fi
            fi
        done
    done
    
    # Remove any remaining Frappe-related databases
    frappe_dbs=$(mysql -u root -e "SHOW DATABASES;" 2>/dev/null | grep -E "(frappe|erpnext|_db$)" | grep -v -E "(information_schema|performance_schema|mysql|sys)" || true)
    for db in $frappe_dbs; do
        echo "Removing database: $db"
        mysql -u root -e "DROP DATABASE IF EXISTS \`$db\`;" 2>/dev/null || true
    done
    
    # Remove Frappe-related users
    frappe_users=$(mysql -u root -e "SELECT User FROM mysql.user WHERE User LIKE '%frappe%' OR User LIKE '%erpnext%' OR User LIKE '%_user';" 2>/dev/null | grep -v User || true)
    for db_user in $frappe_users; do
        echo "Removing database user: $db_user"
        mysql -u root -e "DROP USER IF EXISTS '$db_user'@'localhost';" 2>/dev/null || true
    done
    
    mysql -u root -e "FLUSH PRIVILEGES;" 2>/dev/null || true
    echo "✓ Databases removed"
}

# Function to remove system users
remove_system_users() {
    echo "=== Removing System Users ==="
    
    for user in $FRAPPE_USERS; do
        if id "$user" >/dev/null 2>&1; then
            echo "Removing user: $user"
            
            # Kill any remaining processes
            pkill -u "$user" 2>/dev/null || true
            sleep 2
            
            # Remove user and home directory
            userdel -r "$user" 2>/dev/null || userdel "$user" 2>/dev/null || true
            
            # Clean up any remaining home directory
            user_home=$(echo "/home/$user")
            if [ -d "$user_home" ]; then
                rm -rf "$user_home"
            fi
            
            echo "✓ User $user removed"
        fi
    done
}

# Function to remove packages
remove_packages() {
    echo "=== Removing Packages ==="
    
    # Remove Python packages
    echo "Removing Python packages..."
    pip3 uninstall -y frappe-bench erpnext hrms 2>/dev/null || true
    python3 -m pip uninstall -y frappe-bench erpnext hrms 2>/dev/null || true
    
    # Remove Node.js packages
    echo "Removing global Node.js packages..."
    if command -v npm >/dev/null 2>&1; then
        npm uninstall -g yarn 2>/dev/null || true
    fi
    
    # Remove system packages (optional - ask user)
    printf "Remove system packages (Node.js, Redis, MariaDB, etc.)? [y/N]: "
    read remove_system_packages
    
    if [ "$remove_system_packages" = "y" ] || [ "$remove_system_packages" = "Y" ]; then
        echo "Removing system packages..."
        
        # Stop services first
        for service in redis-server mariadb mysql nginx; do
            systemctl stop "$service" 2>/dev/null || true
            systemctl disable "$service" 2>/dev/null || true
        done
        
        # Remove packages
        DEBIAN_FRONTEND=noninteractive apt-get remove -y \
            mariadb-server mariadb-client \
            redis-server \
            nodejs npm \
            python3-pip \
            wkhtmltopdf \
            2>/dev/null || true
            
        apt-get autoremove -y 2>/dev/null || true
        
        # Remove NodeSource repository
        if [ -f "/etc/apt/sources.list.d/nodesource.list" ]; then
            rm -f /etc/apt/sources.list.d/nodesource.list
            apt-key del 9FD3B784BC1C6FC31A8A0A1C1655A0AB68576280 2>/dev/null || true
        fi
        
        echo "✓ System packages removed"
    else
        echo "System packages left installed"
    fi
}

# Function to remove configuration files
remove_configuration_files() {
    echo "=== Removing Configuration Files ==="
    
    # Remove nginx configurations
    rm -f /etc/nginx/sites-available/frappe* 2>/dev/null || true
    rm -f /etc/nginx/sites-enabled/frappe* 2>/dev/null || true
    rm -f /etc/nginx/sites-available/erpnext* 2>/dev/null || true
    rm -f /etc/nginx/sites-enabled/erpnext* 2>/dev/null || true
    
    # Remove systemd services
    rm -f /etc/systemd/system/frappe* 2>/dev/null || true
    rm -f /etc/systemd/system/erpnext* 2>/dev/null || true
    systemctl daemon-reload
    
    # Remove cron jobs
    for user in $FRAPPE_USERS; do
        crontab -r -u "$user" 2>/dev/null || true
    done
    
    # Remove log files
    rm -rf /var/log/frappe* 2>/dev/null || true
    rm -rf /var/log/erpnext* 2>/dev/null || true
    
    # Remove temp files
    rm -rf /tmp/frappe* 2>/dev/null || true
    rm -rf /tmp/erpnext* 2>/dev/null || true
    
    echo "✓ Configuration files removed"
}

# Function to clean up remaining files
cleanup_remaining_files() {
    echo "=== Final Cleanup ==="
    
    # Remove any bench installations in other locations
    find /usr/local/bin -name "*bench*" -delete 2>/dev/null || true
    find /usr/local/lib -name "*frappe*" -type d -exec rm -rf {} + 2>/dev/null || true
    find /usr/local/lib -name "*erpnext*" -type d -exec rm -rf {} + 2>/dev/null || true
    
    # Clean pip cache
    rm -rf /root/.cache/pip 2>/dev/null || true
    
    # Clean npm cache
    npm cache clean --force 2>/dev/null || true
    
    echo "✓ Final cleanup completed"
}

# Function to display summary
display_summary() {
    echo ""
    echo "=================================="
    echo "Uninstallation Summary"
    echo "=================================="
    echo ""
    echo "✓ Frappe Framework has been completely removed"
    echo ""
    echo "What was removed:"
    echo "• All Frappe/ERPNext applications and sites"
    echo "• Database and database users"
    echo "• System users: $FRAPPE_USERS"
    echo "• Configuration files and services"
    echo "• Python packages and dependencies"
    echo ""
    
    if [ -n "$backup_dir" ] && [ -d "$backup_dir" ]; then
        echo "📁 Final backup location: $backup_dir"
        echo "Keep this backup safe if you need to recover any data."
    fi
    echo ""
    echo "System is now clean of Frappe installation."
}

# Function to handle errors
handle_error() {
    exit_code="$?"
    echo ""
    echo "Error occurred during uninstallation (exit code: $exit_code)"
    echo "Some components may not have been removed completely."
    echo "You may need to manually remove remaining files."
    
    if [ -n "$backup_dir" ] && [ -d "$backup_dir" ]; then
        echo ""
        echo "Your backup is still available at: $backup_dir"
    fi
    
    exit "$exit_code"
}

# Main uninstallation function
main() {
    # Set up error handling
    trap handle_error EXIT
    
    # Display header
    display_header
    
    # Detect installation
    detect_frappe_installation
    
    # Get confirmation
    get_confirmation
    
    # Create backup
    backup_before_removal
    
    # Stop services
    stop_frappe_services
    
    # Remove databases
    remove_databases
    
    # Remove system users
    remove_system_users
    
    # Remove packages
    remove_packages
    
    # Remove configuration files
    remove_configuration_files
    
    # Final cleanup
    cleanup_remaining_files
    
    # Display summary
    display_summary
    
    # Clear error trap on successful completion
    trap - EXIT
}

# Run main function
main "$@"