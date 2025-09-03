#!/bin/sh
# Bench Setup Module for ERPNext Installer
# Handles bench initialization, app installation, and site creation

# Function to initialize frappe bench
initialize_bench() {
    echo "=== Initializing Frappe Bench ==="
    
    echo "Bench directory: $BENCH_PATH"
    echo "Bench user: $ERPNEXT_USER"
    echo ""
    
    # Ensure PATH includes bench
    export PATH="/usr/local/bin:$PATH"
    
    # Initialize bench as the ERPNext user
    echo "Initializing bench (this may take several minutes)..."
    
    init_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_DIR\" || exit 1

# Initialize bench with specific options for better compatibility
if [ \"$IS_ARM\" = \"true\" ]; then
    # ARM systems may need longer timeouts
    bench init \"$BENCH_NAME\" --frappe-branch version-15 --python python3
else
    bench init \"$BENCH_NAME\" --frappe-branch version-15 --python python3
fi

# Check if initialization was successful
if [ ! -d \"$BENCH_PATH\" ]; then
    echo \"Error: Bench directory was not created\"
    exit 1
fi

cd \"$BENCH_PATH\" || exit 1
echo \"Bench initialized successfully at: $BENCH_PATH\"
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$init_cmd"; then
        echo "✓ Frappe bench initialized successfully"
    else
        echo "Error: Failed to initialize frappe bench"
        return 1
    fi
    
    return 0
}

# Function to configure Redis for bench
configure_bench_redis() {
    echo "=== Configuring Redis for Bench ==="
    
    redis_config_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_PATH\" || exit 1

# Configure Redis connections for bench
bench set-config -g redis_cache \"redis://localhost:6379\"
bench set-config -g redis_queue \"redis://localhost:6379\"
bench set-config -g redis_socketio \"redis://localhost:6379\"

echo \"Redis configuration completed\"
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$redis_config_cmd"; then
        echo "✓ Redis configuration completed"
    else
        echo "Error: Failed to configure Redis for bench"
        return 1
    fi
    
    return 0
}

# Function to get ERPNext apps
get_erpnext_apps() {
    echo "=== Getting ERPNext Applications ==="
    
    # List of apps to install
    apps_to_install="erpnext hrms"
    
    # Optional apps (user can choose)
    echo "Core ERPNext apps (erpnext, hrms) will be installed automatically."
    echo ""
    echo "Optional apps available:"
    echo "1. chat - Real-time chat functionality"
    echo "2. lms - Learning Management System"
    echo "3. wiki - Documentation and knowledge base"
    echo ""
    
    printf "Install optional apps? Enter app names separated by spaces (or press Enter to skip): "
    read optional_apps
    
    if [ -n "$optional_apps" ]; then
        apps_to_install="$apps_to_install $optional_apps"
    fi
    
    echo "Apps to install: $apps_to_install"
    echo ""
    
    # Get apps
    get_apps_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_PATH\" || exit 1

# Function to get app with retry
get_app_with_retry() {
    app_name=\$1
    max_attempts=3
    attempt=1
    
    while [ \$attempt -le \$max_attempts ]; do
        echo \"Getting \$app_name (attempt \$attempt of \$max_attempts)...\"
        
        if bench get-app \$app_name; then
            echo \"✓ \$app_name downloaded successfully\"
            return 0
        else
            echo \"Failed to get \$app_name (attempt \$attempt)\"
            if [ \$attempt -eq \$max_attempts ]; then
                echo \"Error: Failed to get \$app_name after \$max_attempts attempts\"
                return 1
            fi
            attempt=\$((attempt + 1))
            echo \"Waiting 10 seconds before retry...\"
            sleep 10
        fi
    done
}

# Get each app
failed_apps=\"\"
for app in $apps_to_install; do
    if ! get_app_with_retry \$app; then
        failed_apps=\"\$failed_apps \$app\"
    fi
done

if [ -n \"\$failed_apps\" ]; then
    echo \"Failed to get apps:\$failed_apps\"
    exit 1
else
    echo \"All apps downloaded successfully\"
fi
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$get_apps_cmd"; then
        echo "✓ ERPNext applications downloaded successfully"
        export INSTALLED_APPS="$apps_to_install"
    else
        echo "Error: Failed to download some ERPNext applications"
        return 1
    fi
    
    return 0
}

# Function to create ERPNext site
create_erpnext_site() {
    echo "=== Creating ERPNext Site ==="
    
    echo "Site name: $SITE_NAME"
    echo "Database: $ERPNEXT_DB_NAME"
    echo ""
    
    # Load database credentials
    if [ -f "$USER_HOME/.erpnext_db_credentials" ]; then
        . "$USER_HOME/.erpnext_db_credentials"
    else
        echo "Error: Database credentials file not found"
        echo "Cannot create site without database credentials"
        return 1
    fi
    
    # Create administrator password
    echo "Set administrator password for ERPNext:"
    printf "Enter admin password (or press Enter for random): "
    read -s admin_password
    echo ""
    
    if [ -z "$admin_password" ]; then
        # Generate random password
        if command -v openssl >/dev/null 2>&1; then
            admin_password=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-16)
        else
            admin_password=$(dd if=/dev/urandom bs=1 count=32 2>/dev/null | base64 | tr -d "=+/" | cut -c1-16)
        fi
        echo "Generated admin password: $admin_password"
        echo "Please save this password securely!"
        echo ""
    fi
    
    # Create site
    create_site_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_PATH\" || exit 1

# Create new site with database credentials
echo \"Creating site: $SITE_NAME\"

# Use existing database
bench new-site \"$SITE_NAME\" \\
    --db-name=\"$ERPNEXT_DB_NAME\" \\
    --db-user=\"$ERPNEXT_DB_USER\" \\
    --db-password=\"$ERPNEXT_DB_PASSWORD\" \\
    --admin-password=\"$admin_password\" \\
    --verbose

if [ \$? -eq 0 ]; then
    echo \"✓ Site created successfully\"
else
    echo \"Error: Failed to create site\"
    exit 1
fi
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$create_site_cmd"; then
        echo "✓ ERPNext site created successfully"
        
        # Save admin credentials
        admin_creds_file="$USER_HOME/.erpnext_admin_credentials"
        cat > "$admin_creds_file" << EOF
# ERPNext Admin Credentials
# Generated on $(date)
# Site: $SITE_NAME

SITE_NAME=$SITE_NAME
ADMIN_EMAIL=Administrator
ADMIN_PASSWORD=$admin_password
SITE_URL=http://$SITE_NAME:8000
EOF
        chmod 600 "$admin_creds_file"
        chown "$ERPNEXT_USER:$ERPNEXT_USER" "$admin_creds_file" 2>/dev/null
        echo "✓ Admin credentials saved to: $admin_creds_file"
        
        export ADMIN_PASSWORD="$admin_password"
    else
        echo "Error: Failed to create ERPNext site"
        return 1
    fi
    
    return 0
}

# Function to install apps on site
install_apps_on_site() {
    echo "=== Installing Apps on Site ==="
    
    if [ -z "$INSTALLED_APPS" ]; then
        echo "No apps to install"
        return 0
    fi
    
    install_apps_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_PATH\" || exit 1

# Install each app on the site
for app in $INSTALLED_APPS; do
    echo \"Installing \$app on site $SITE_NAME...\"
    
    if bench --site \"$SITE_NAME\" install-app \$app; then
        echo \"✓ \$app installed successfully\"
    else
        echo \"Error: Failed to install \$app\"
        # Continue with other apps
    fi
done

echo \"App installation completed\"
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$install_apps_cmd"; then
        echo "✓ Apps installed on site successfully"
    else
        echo "Warning: Some apps may not have installed correctly"
    fi
    
    return 0
}

# Function to configure site for development
configure_development_mode() {
    echo "=== Configuring Development Mode ==="
    
    dev_config_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_PATH\" || exit 1

# Enable developer mode
bench --site \"$SITE_NAME\" set-config developer_mode 1
bench --site \"$SITE_NAME\" clear-cache

# Set up host to allow access from other machines
bench set-config -g host_name \"http://$SITE_NAME:8000\"

echo \"Development mode configured\"
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$dev_config_cmd"; then
        echo "✓ Development mode configured"
    else
        echo "Warning: Development mode configuration may have failed"
    fi
    
    return 0
}

# Function to start bench services  
start_bench_services() {
    echo "=== Starting Bench Services ==="
    
    start_services_cmd="
export PATH=\"/usr/local/bin:\$PATH\"
cd \"$BENCH_PATH\" || exit 1

# Start bench in development mode
echo \"Starting bench services...\"
echo \"This will start the development server\"
echo \"You can access ERPNext at: http://localhost:8000\"
echo \"\"

# Note: We don't actually start the server here as it's a blocking operation
echo \"To start the bench server, run:\"
echo \"  sudo -u $ERPNEXT_USER bash -c 'cd $BENCH_PATH && bench start'\"
echo \"\"
echo \"For production setup, run:\"
echo \"  sudo -u $ERPNEXT_USER bash -c 'cd $BENCH_PATH && bench setup production $ERPNEXT_USER'\"
"
    
    if sudo -u "$ERPNEXT_USER" sh -c "$start_services_cmd"; then
        echo "✓ Bench service information provided"
    else
        echo "Warning: Failed to provide service information"
    fi
    
    return 0
}

# Function to create bench management scripts
create_bench_scripts() {
    echo "=== Creating Bench Management Scripts ==="
    
    # Start script
    start_script="$USER_HOME/start_erpnext.sh"
    cat > "$start_script" << EOF
#!/bin/sh
# ERPNext Start Script
# Generated on $(date)

export PATH="/usr/local/bin:\$PATH"
cd "$BENCH_PATH" || exit 1

echo "Starting ERPNext development server..."
echo "Access ERPNext at: http://localhost:8000"
echo "Press Ctrl+C to stop the server"
echo ""

bench start
EOF

    # Stop script  
    stop_script="$USER_HOME/stop_erpnext.sh"
    cat > "$stop_script" << EOF
#!/bin/sh
# ERPNext Stop Script
# Generated on $(date)

echo "Stopping ERPNext services..."

# Find and kill bench processes
pkill -f "bench start" 2>/dev/null
pkill -f "frappe" 2>/dev/null

echo "ERPNext services stopped"
EOF

    # Status script
    status_script="$USER_HOME/status_erpnext.sh"
    cat > "$status_script" << EOF
#!/bin/sh
# ERPNext Status Script
# Generated on $(date)

export PATH="/usr/local/bin:\$PATH"
cd "$BENCH_PATH" || exit 1

echo "=== ERPNext Status ==="
echo "Site: $SITE_NAME"
echo "Bench Path: $BENCH_PATH"
echo ""

echo "=== Bench Status ==="
bench version

echo ""
echo "=== Site Status ==="
bench --site "$SITE_NAME" migrate --dry-run 2>/dev/null

echo ""
echo "=== Service Status ==="
if pgrep -f "bench start" >/dev/null; then
    echo "✓ ERPNext development server is running"
    echo "  Access at: http://localhost:8000"
else
    echo "✗ ERPNext development server is not running"
    echo "  Start with: $USER_HOME/start_erpnext.sh"
fi

echo ""
echo "=== Database Status ==="
if [ -f "$USER_HOME/.erpnext_db_credentials" ]; then
    . "$USER_HOME/.erpnext_db_credentials"
    if echo "SELECT 1;" | mysql -u "\$DB_USER" -p"\$DB_PASSWORD" "\$DB_NAME" >/dev/null 2>&1; then
        echo "✓ Database connection successful"
    else
        echo "✗ Database connection failed"
    fi
else
    echo "✗ Database credentials file not found"
fi
EOF

    # Make scripts executable and set ownership
    for script in "$start_script" "$stop_script" "$status_script"; do
        chmod +x "$script"
        chown "$ERPNEXT_USER:$ERPNEXT_USER" "$script" 2>/dev/null
    done
    
    echo "✓ Bench management scripts created:"
    echo "  Start ERPNext: $start_script"
    echo "  Stop ERPNext: $stop_script" 
    echo "  Check Status: $status_script"
    
    return 0
}

# Function to display setup summary
display_setup_summary() {
    echo ""
    echo "=== ERPNext Setup Summary ==="
    echo "Site Name: $SITE_NAME"
    echo "Bench Path: $BENCH_PATH"
    echo "User: $ERPNEXT_USER"
    echo "Apps Installed: ${INSTALLED_APPS:-erpnext hrms}"
    echo ""
    echo "=== Access Information ==="
    echo "Development Server: http://localhost:8000"
    echo "Login Email: Administrator"
    echo "Admin Password: [saved in $USER_HOME/.erpnext_admin_credentials]"
    echo ""
    echo "=== Management Scripts ==="
    echo "Start: $USER_HOME/start_erpnext.sh"
    echo "Stop: $USER_HOME/stop_erpnext.sh"
    echo "Status: $USER_HOME/status_erpnext.sh"
    echo ""
    echo "=== Next Steps ==="
    echo "1. Start ERPNext: sudo -u $ERPNEXT_USER $USER_HOME/start_erpnext.sh"
    echo "2. Access ERPNext at http://localhost:8000"
    echo "3. Login with Administrator and your admin password"
    echo "4. For production setup: cd $BENCH_PATH && bench setup production $ERPNEXT_USER"
    echo ""
    echo "=== Important Files ==="
    echo "Database credentials: $USER_HOME/.erpnext_db_credentials" 
    echo "Admin credentials: $USER_HOME/.erpnext_admin_credentials"
    echo "Database backup script: $USER_HOME/backup_erpnext_db.sh"
    echo ""
}

# Main function to run bench setup
run_bench_setup() {
    echo "=== Starting Bench Setup ==="
    
    failed_steps=0
    
    # Initialize bench
    initialize_bench || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Configure Redis  
    configure_bench_redis || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Get ERPNext apps
    get_erpnext_apps || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Create site
    create_erpnext_site || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Install apps on site
    install_apps_on_site || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Configure development mode
    configure_development_mode || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Create management scripts
    create_bench_scripts || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Display summary
    if [ "$failed_steps" -eq 0 ]; then
        echo "✓ Bench setup completed successfully!"
        display_setup_summary
        return 0
    else
        echo "⚠ $failed_steps bench setup step(s) failed"
        echo "ERPNext may not be fully functional"
        display_setup_summary
        return 1
    fi
}

# Export variables for use by other modules
export INSTALLED_APPS ADMIN_PASSWORD