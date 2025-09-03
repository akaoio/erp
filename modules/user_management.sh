#!/bin/sh
# User Management Module for ERPNext Installer
# Handles user creation, validation, and configuration

# Global variables for user configuration
ERPNEXT_USER=""
CREATE_USER=""
USER_HOME=""
BENCH_PATH=""
BENCH_DIR=""
BENCH_NAME=""
SITE_NAME=""

# Function to read user input with default value
read_input() {
    prompt="$1"
    default="$2"
    var_name="$3"
    
    if [ -n "$default" ]; then
        printf "%s [%s]: " "$prompt" "$default"
    else
        printf "%s: " "$prompt"
    fi
    
    read input
    if [ -z "$input" ] && [ -n "$default" ]; then
        input="$default"
    fi
    
    eval "$var_name='$input'"
    
    # Clear function variables to avoid conflicts
    unset prompt default var_name input
}

# Function to validate username
validate_username() {
    username="$1"
    if [ -z "$username" ]; then
        echo "Username cannot be empty"
        unset username
        return 1
    fi
    
    if ! echo "$username" | grep -q '^[a-z_][a-z0-9_-]*$'; then
        echo "Invalid username. Use lowercase letters, numbers, underscore, and hyphen only."
        unset username
        return 1
    fi
    
    # Check if username is too long (Linux limit is typically 32 chars)
    if [ ${#username} -gt 32 ]; then
        echo "Username too long. Maximum 32 characters."
        unset username
        return 1
    fi
    
    # Check for reserved usernames
    case "$username" in
        root|daemon|bin|sys|sync|games|man|lp|mail|news|uucp|proxy|www-data|backup|list|irc|gnats|nobody|systemd*|_*|mysql|mariadb|redis|nginx)
            echo "Username '$username' is reserved. Please choose a different name."
            unset username
            return 1
            ;;
    esac
    
    unset username
    return 0
}

# Function to handle user configuration
configure_user() {
    echo "=== User Configuration ==="
    echo "Choose how to handle the ERPNext user:"
    echo "1. Create a new user"
    echo "2. Use an existing user" 
    echo "3. Use current user ($(logname 2>/dev/null || echo "${SUDO_USER:-$(whoami)}"))"
    echo ""

    while true; do
        read_input "Enter your choice (1/2/3)" "1" "user_choice"
        case "$user_choice" in
            1|2|3) break ;;
            *) echo "Please enter 1, 2, or 3" ;;
        esac
    done

    case "$user_choice" in
        1)
            while true; do
                read_input "Enter new username" "erpnext" "ERPNEXT_USER"
                if validate_username "$ERPNEXT_USER"; then
                    break
                fi
            done
            
            echo "Creating new user: $ERPNEXT_USER"
            CREATE_USER=true
            ;;
        2)
            while true; do
                read_input "Enter existing username" "" "ERPNEXT_USER"
                if [ -z "$ERPNEXT_USER" ]; then
                    echo "Username cannot be empty. Please try again."
                    continue
                fi
                if id "$ERPNEXT_USER" >/dev/null 2>&1; then
                    echo "Using existing user: $ERPNEXT_USER"
                    CREATE_USER=false
                    break
                else
                    echo "User '$ERPNEXT_USER' does not exist. Please try again."
                fi
            done
            ;;
        3)
            ERPNEXT_USER=$(logname 2>/dev/null || echo "${SUDO_USER:-$(whoami)}")
            if [ -z "$ERPNEXT_USER" ] || [ "$ERPNEXT_USER" = "root" ]; then
                echo "Cannot determine current user or root detected."
                echo "Please choose option 1 or 2."
                configure_user
                return $?
            fi
            echo "Using current user: $ERPNEXT_USER"
            CREATE_USER=false
            ;;
    esac
    
    # Set user home directory
    set_user_home
    return 0
}

# Function to set user home directory
set_user_home() {
    if [ "$ERPNEXT_USER" = "root" ]; then
        USER_HOME="/root"
    else
        # Try to get the actual home directory
        if command -v getent >/dev/null 2>&1; then
            USER_HOME=$(getent passwd "$ERPNEXT_USER" 2>/dev/null | cut -d: -f6)
        fi
        
        # Fallback to standard location
        if [ -z "$USER_HOME" ] || [ ! -d "$USER_HOME" ]; then
            USER_HOME="/home/$ERPNEXT_USER"
        fi
    fi
}

# Function to configure bench directory
configure_bench_directory() {
    echo ""
    echo "=== Bench Directory Configuration ==="
    
    # Suggest different default paths based on system type
    if [ "$IS_ARM" = "true" ]; then
        # For ARM systems, suggest a path that might be on faster storage
        default_bench_path="$USER_HOME/frappe-bench"
        
        # Check if there's an SSD or faster storage mounted
        if mount | grep -q "/mnt.*ext4\|/media.*ext4"; then
            echo "Detected additional storage. Consider using faster storage for better performance."
        fi
    else
        default_bench_path="$USER_HOME/frappe-bench"
    fi
    
    while true; do
        read_input "Enter full path for bench directory" "$default_bench_path" "BENCH_PATH"
        
        # Validate the path
        BENCH_DIR=$(dirname "$BENCH_PATH")
        BENCH_NAME=$(basename "$BENCH_PATH")
        
        # Check if parent directory is writable or can be created
        if [ ! -d "$BENCH_DIR" ]; then
            if mkdir -p "$BENCH_DIR" 2>/dev/null; then
                echo "Created directory: $BENCH_DIR"
                break
            else
                echo "Cannot create directory: $BENCH_DIR"
                echo "Please choose a different path or check permissions."
                continue
            fi
        else
            break
        fi
    done
    
    echo "Bench will be created at: $BENCH_PATH"
    echo "Directory: $BENCH_DIR" 
    echo "Bench name: $BENCH_NAME"
}

# Function to configure site
configure_site() {
    echo ""
    echo "=== Site Configuration ==="
    
    # Generate a default site name based on hostname or system
    default_site="erpnext.local"
    if command -v hostname >/dev/null 2>&1; then
        hostname_fqdn=$(hostname -f 2>/dev/null || hostname 2>/dev/null)
        if [ -n "$hostname_fqdn" ] && [ "$hostname_fqdn" != "localhost" ]; then
            default_site="erpnext.$hostname_fqdn"
        fi
    fi
    
    while true; do
        read_input "Enter site name" "$default_site" "SITE_NAME"
        
        # Basic validation for site name
        if echo "$SITE_NAME" | grep -q "^[a-zA-Z0-9][a-zA-Z0-9.-]*[a-zA-Z0-9]$"; then
            break
        else
            echo "Invalid site name. Use only letters, numbers, dots, and hyphens."
            echo "Must start and end with alphanumeric characters."
        fi
    done
}

# Function to display configuration summary
display_configuration_summary() {
    echo ""
    echo "=== Configuration Summary ==="
    echo "User: $ERPNEXT_USER"
    echo "Create new user: $CREATE_USER"
    echo "User home: $USER_HOME"
    echo "Bench path: $BENCH_PATH"
    echo "Site name: $SITE_NAME"
    echo ""
}

# Function to confirm configuration
confirm_configuration() {
    display_configuration_summary
    
    printf "Proceed with this configuration? [y/N]: "
    read confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        echo "Configuration cancelled."
        return 1
    fi
    return 0
}

# Function to create user if needed
create_user_if_needed() {
    if [ "$CREATE_USER" = "true" ]; then
        echo "Creating new user: $ERPNEXT_USER"
        
        if id "$ERPNEXT_USER" >/dev/null 2>&1; then
            echo "User $ERPNEXT_USER already exists, skipping creation"
        else
            # Create user with home directory
            if adduser --disabled-password --gecos "" "$ERPNEXT_USER" 2>/dev/null; then
                echo "User $ERPNEXT_USER created successfully"
            else
                # Try with different adduser syntax (some systems)
                if useradd -m -s /bin/bash "$ERPNEXT_USER" 2>/dev/null; then
                    echo "User $ERPNEXT_USER created successfully"
                else
                    echo "Failed to create user $ERPNEXT_USER"
                    return 1
                fi
            fi
        fi
        
        # Add user to sudo group if not already
        if ! groups "$ERPNEXT_USER" | grep -q sudo; then
            if adduser "$ERPNEXT_USER" sudo 2>/dev/null; then
                echo "Added $ERPNEXT_USER to sudo group"
            elif usermod -aG sudo "$ERPNEXT_USER" 2>/dev/null; then
                echo "Added $ERPNEXT_USER to sudo group"
            else
                echo "Warning: Failed to add $ERPNEXT_USER to sudo group"
            fi
        fi
        
        # Update user home directory path
        set_user_home
    else
        echo "Using existing user: $ERPNEXT_USER"
        
        # Ensure user has sudo privileges if needed
        if ! groups "$ERPNEXT_USER" | grep -q sudo; then
            echo "Adding $ERPNEXT_USER to sudo group..."
            if adduser "$ERPNEXT_USER" sudo 2>/dev/null || usermod -aG sudo "$ERPNEXT_USER" 2>/dev/null; then
                echo "Added $ERPNEXT_USER to sudo group"
            else
                echo "Warning: Failed to add $ERPNEXT_USER to sudo group"
                echo "You may need to run ERPNext commands as root"
            fi
        fi
    fi
    
    # Ensure user home directory exists
    if [ ! -d "$USER_HOME" ]; then
        echo "Creating user home directory: $USER_HOME"
        mkdir -p "$USER_HOME"
        chown "$ERPNEXT_USER:$ERPNEXT_USER" "$USER_HOME" 2>/dev/null
    fi
    
    return 0
}

# Function to setup directory permissions
setup_directory_permissions() {
    echo "Setting up directory permissions..."
    
    # Ensure parent directory exists and has correct permissions
    mkdir -p "$BENCH_DIR"
    
    # Set ownership for the bench directory structure
    if [ "$CREATE_USER" = "true" ] && [ -d "$USER_HOME" ]; then
        chown -R "$ERPNEXT_USER:$ERPNEXT_USER" "$USER_HOME" 2>/dev/null
    fi
    
    # Set ownership for bench directory
    chown -R "$ERPNEXT_USER:$ERPNEXT_USER" "$BENCH_DIR" 2>/dev/null
    
    echo "Directory permissions configured"
    return 0
}

# Main function to run user management configuration
run_user_management() {
    echo "=== User Management Configuration ==="
    
    # Configure user
    if ! configure_user; then
        return 1
    fi
    
    # Configure bench directory
    configure_bench_directory
    
    # Configure site
    configure_site
    
    # Confirm configuration
    if ! confirm_configuration; then
        return 1
    fi
    
    # Create user if needed
    if ! create_user_if_needed; then
        return 1
    fi
    
    # Setup directory permissions
    setup_directory_permissions
    
    echo "User management configuration completed successfully"
    return 0
}

# Export variables for use by other modules
export ERPNEXT_USER CREATE_USER USER_HOME BENCH_PATH BENCH_DIR BENCH_NAME SITE_NAME