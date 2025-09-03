#!/bin/sh
# Database Configuration Module for ERPNext Installer
# Handles MariaDB security setup and database configuration

# Function to run mysql_secure_installation interactively
run_mysql_secure_installation() {
    echo "=== MariaDB Security Setup ==="
    echo ""
    echo "Running mysql_secure_installation to secure your MariaDB installation..."
    echo ""
    echo "During this process:"
    echo "- Set a strong root password (write it down!)"
    echo "- Answer 'Y' (yes) to all other questions"
    echo "- Remove anonymous users"
    echo "- Disallow root login remotely"
    echo "- Remove test database"
    echo "- Reload privilege tables"
    echo ""
    echo "Press Enter to continue..."
    read dummy
    
    if mysql_secure_installation; then
        echo ""
        echo "✓ MariaDB security setup completed"
        return 0
    else
        echo ""
        echo "Error: MariaDB security setup failed"
        echo "You may need to run this manually later: mysql_secure_installation"
        return 1
    fi
}

# Function to test MariaDB connection
test_mariadb_connection() {
    echo "=== Testing MariaDB Connection ==="
    
    echo "Please enter the MariaDB root password you just set:"
    read -s mysql_root_password
    echo ""
    
    # Test connection
    if echo "SELECT 1;" | mysql -u root -p"$mysql_root_password" >/dev/null 2>&1; then
        echo "✓ MariaDB connection test successful"
        # Export for use in other functions
        export MYSQL_ROOT_PASSWORD="$mysql_root_password"
        return 0
    else
        echo "Error: Cannot connect to MariaDB with provided password"
        echo "Please verify your root password is correct"
        return 1
    fi
}

# Function to create ERPNext database and user
create_erpnext_database() {
    echo "=== Creating ERPNext Database and User ==="
    
    # Generate database credentials with cleaner names
    # Extract main name from site (remove domain extension)
    site_clean=$(echo "$SITE_NAME" | sed 's/\.[a-z]*\.[a-z]*$//' | sed 's/\..*$//')
    
    # Create clean database name
    db_name="${site_clean}_db"
    db_name=$(echo "$db_name" | sed 's/[^a-zA-Z0-9_]/_/g' | sed 's/__*/_/g' | cut -c1-64)
    
    # Create clean user name  
    db_user="${site_clean}_user"
    db_user=$(echo "$db_user" | sed 's/[^a-zA-Z0-9_]/_/g' | sed 's/__*/_/g' | cut -c1-32)
    
    # Generate random password for database user
    if command -v openssl >/dev/null 2>&1; then
        db_password=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)
    else
        # Fallback password generation
        db_password=$(dd if=/dev/urandom bs=1 count=32 2>/dev/null | base64 | tr -d "=+/" | cut -c1-25)
    fi
    
    echo "Database name: $db_name"
    echo "Database user: $db_user"
    echo "Database password: [generated]"
    echo ""
    
    # Create database and user
    mysql_commands="
CREATE DATABASE IF NOT EXISTS \`$db_name\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
DROP USER IF EXISTS '$db_user'@'localhost';
CREATE USER '$db_user'@'localhost' IDENTIFIED BY '$db_password';
GRANT ALL PRIVILEGES ON \`$db_name\`.* TO '$db_user'@'localhost';
FLUSH PRIVILEGES;
SELECT 'Database and user created successfully' as Result;
"
    
    if echo "$mysql_commands" | mysql -u root -p"$MYSQL_ROOT_PASSWORD" 2>/dev/null; then
        echo "✓ ERPNext database and user created successfully"
        
        # Save credentials for later use
        export ERPNEXT_DB_NAME="$db_name"
        export ERPNEXT_DB_USER="$db_user" 
        export ERPNEXT_DB_PASSWORD="$db_password"
        
        # Save credentials to file for reference
        credentials_file="$USER_HOME/.erpnext_db_credentials"
        cat > "$credentials_file" << EOF
# ERPNext Database Credentials
# Generated on $(date)
# Site: $SITE_NAME

DB_NAME=$db_name
DB_USER=$db_user
DB_PASSWORD=$db_password
MYSQL_ROOT_PASSWORD=$MYSQL_ROOT_PASSWORD
EOF
        chmod 600 "$credentials_file"
        chown "$ERPNEXT_USER:$ERPNEXT_USER" "$credentials_file" 2>/dev/null
        echo "✓ Database credentials saved to: $credentials_file"
        
        return 0
    else
        echo "Error: Failed to create ERPNext database and user"
        return 1
    fi
}

# Function to ensure MySQL log directory exists
ensure_mysql_log_directory() {
    echo "=== Ensuring MySQL Log Directory Exists ==="
    
    # Create log directory if it doesn't exist
    if [ ! -d "/var/log/mysql" ]; then
        echo "Creating MySQL log directory..."
        mkdir -p /var/log/mysql
        chown mysql:mysql /var/log/mysql
        chmod 750 /var/log/mysql
        echo "✓ MySQL log directory created"
    else
        echo "✓ MySQL log directory already exists"
    fi
    
    # Ensure proper ownership and permissions
    chown mysql:mysql /var/log/mysql 2>/dev/null || true
    chmod 750 /var/log/mysql 2>/dev/null || true
    
    return 0
}

# Function to optimize MariaDB for ERPNext
optimize_mariadb_for_erpnext() {
    echo "=== Optimizing MariaDB for ERPNext ==="
    
    # Ensure log directory exists before configuring logging
    ensure_mysql_log_directory
    
    config_file="/etc/mysql/mariadb.conf.d/50-server.cnf"
    
    # Find the correct config file
    for alt_config in "/etc/mysql/mariadb.conf.d/50-server.cnf" "/etc/mysql/my.cnf.d/50-server.cnf" "/etc/mysql/mysql.conf.d/mysqld.cnf" "/etc/mysql/my.cnf"; do
        if [ -f "$alt_config" ]; then
            config_file="$alt_config"
            break
        fi
    done
    
    if [ ! -f "$config_file" ]; then
        echo "Warning: Cannot find MariaDB configuration file for optimization"
        return 1
    fi
    
    # Calculate memory-based settings
    total_ram_mb=$(grep MemTotal /proc/meminfo | awk '{print int($2/1024)}')
    
    # Conservative settings for ARM systems
    if [ "$IS_ARM" = "true" ] || [ "$total_ram_mb" -lt 2048 ]; then
        innodb_buffer_pool_size=$((total_ram_mb / 4))  # 25% of RAM
        max_connections="50"
    else
        innodb_buffer_pool_size=$((total_ram_mb / 2))  # 50% of RAM
        max_connections="100"
    fi
    
    # Ensure minimum values
    if [ "$innodb_buffer_pool_size" -lt 128 ]; then
        innodb_buffer_pool_size="128"
    fi
    
    echo "Optimizing MariaDB configuration..."
    echo "Total RAM: ${total_ram_mb}MB"
    echo "InnoDB Buffer Pool Size: ${innodb_buffer_pool_size}M"
    echo "Max Connections: $max_connections"
    
    # Add optimization settings
    optimization_config="
# ERPNext Performance Optimizations
# Added on $(date)

# Memory settings
innodb_buffer_pool_size = ${innodb_buffer_pool_size}M
innodb_log_file_size = 64M
innodb_log_buffer_size = 8M

# Connection settings
max_connections = $max_connections
thread_cache_size = 16

# Query cache (if supported)
query_cache_type = 1
query_cache_size = 32M
query_cache_limit = 2M

# Timeout settings
wait_timeout = 28800
interactive_timeout = 28800

# Binary logging
log_bin = /var/log/mysql/mysql-bin.log
expire_logs_days = 7
max_binlog_size = 100M

# Slow query log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/slow.log
long_query_time = 2

# Error log
log_error = /var/log/mysql/error.log
"
    
    # Check if optimizations already exist
    if ! grep -q "ERPNext Performance Optimizations" "$config_file"; then
        echo "$optimization_config" >> "$config_file"
        echo "✓ MariaDB optimization settings added"
        
        # Restart MariaDB to apply changes
        echo "Restarting MariaDB to apply optimization settings..."
        if systemctl restart mariadb; then
            echo "✓ MariaDB restarted successfully"
        else
            echo "Error: Failed to restart MariaDB after optimization"
            return 1
        fi
    else
        echo "✓ MariaDB optimization settings already present"
    fi
    
    return 0
}

# Function to create database backup script
create_backup_script() {
    echo "=== Creating Database Backup Script ==="
    
    backup_script="$USER_HOME/backup_erpnext_db.sh"
    
    cat > "$backup_script" << EOF
#!/bin/sh
# ERPNext Database Backup Script
# Generated on $(date)

# Load database credentials
if [ -f "$USER_HOME/.erpnext_db_credentials" ]; then
    . "$USER_HOME/.erpnext_db_credentials"
else
    echo "Error: Database credentials file not found"
    exit 1
fi

# Create backup directory
BACKUP_DIR="$USER_HOME/erpnext_backups"
mkdir -p "\$BACKUP_DIR"

# Generate backup filename with timestamp
TIMESTAMP=\$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="\$BACKUP_DIR/erpnext_backup_\$TIMESTAMP.sql"

echo "Creating database backup..."
echo "Database: \$DB_NAME"
echo "Backup file: \$BACKUP_FILE"

# Create backup
if mysqldump -u "\$DB_USER" -p"\$DB_PASSWORD" "\$DB_NAME" > "\$BACKUP_FILE"; then
    echo "✓ Database backup created successfully"
    
    # Compress backup
    if command -v gzip >/dev/null 2>&1; then
        gzip "\$BACKUP_FILE"
        echo "✓ Backup compressed: \${BACKUP_FILE}.gz"
    fi
    
    # Clean old backups (keep last 7 days)
    find "\$BACKUP_DIR" -name "erpnext_backup_*.sql.gz" -mtime +7 -delete 2>/dev/null
    
    echo "Backup completed successfully"
else
    echo "Error: Database backup failed"
    exit 1
fi
EOF

    chmod +x "$backup_script"
    chown "$ERPNEXT_USER:$ERPNEXT_USER" "$backup_script" 2>/dev/null
    
    echo "✓ Database backup script created: $backup_script"
    
    # Create initial backup
    echo "Creating initial database backup..."
    if sudo -u "$ERPNEXT_USER" "$backup_script"; then
        echo "✓ Initial database backup completed"
    else
        echo "Warning: Initial database backup failed"
    fi
    
    return 0
}

# Function to verify database setup
verify_database_setup() {
    echo "=== Verifying Database Setup ==="
    
    # Test connection with ERPNext user
    if [ -n "$ERPNEXT_DB_USER" ] && [ -n "$ERPNEXT_DB_PASSWORD" ] && [ -n "$ERPNEXT_DB_NAME" ]; then
        if echo "SELECT 1;" | mysql -u "$ERPNEXT_DB_USER" -p"$ERPNEXT_DB_PASSWORD" "$ERPNEXT_DB_NAME" >/dev/null 2>&1; then
            echo "✓ ERPNext database user connection successful"
        else
            echo "Error: ERPNext database user connection failed"
            return 1
        fi
        
        # Test database permissions
        test_queries="
USE \`$ERPNEXT_DB_NAME\`;
CREATE TABLE test_table (id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(50));
INSERT INTO test_table (name) VALUES ('test');
SELECT * FROM test_table;
DROP TABLE test_table;
"
        
        if echo "$test_queries" | mysql -u "$ERPNEXT_DB_USER" -p"$ERPNEXT_DB_PASSWORD" >/dev/null 2>&1; then
            echo "✓ Database permissions verified (CREATE, INSERT, SELECT, DROP)"
        else
            echo "Error: Database permission test failed"
            return 1
        fi
    else
        echo "Error: Database credentials not available for testing"
        return 1
    fi
    
    # Check MariaDB status
    if systemctl is-active --quiet mariadb; then
        echo "✓ MariaDB service is running"
    else
        echo "Error: MariaDB service is not running"
        return 1
    fi
    
    echo "✓ Database setup verification completed successfully"
    return 0
}

# Function to display database information
display_database_info() {
    echo ""
    echo "=== Database Configuration Summary ==="
    echo "Database Name: $ERPNEXT_DB_NAME"
    echo "Database User: $ERPNEXT_DB_USER"
    echo "Site Name: $SITE_NAME"
    echo "Credentials saved to: $USER_HOME/.erpnext_db_credentials"
    echo "Backup script: $USER_HOME/backup_erpnext_db.sh"
    echo ""
    echo "IMPORTANT: Save your database credentials securely!"
    echo "You will need them for ERPNext site creation."
    echo ""
}

# Function to ensure MariaDB service is running
ensure_mariadb_running() {
    echo "=== Ensuring MariaDB Service is Running ==="
    
    # Check if MariaDB is installed
    if ! command -v mysql >/dev/null 2>&1; then
        echo "Error: MariaDB/MySQL is not installed"
        return 1
    fi
    
    # Create log directory first
    ensure_mysql_log_directory
    
    # Start MariaDB if not running
    if ! systemctl is-active --quiet mariadb; then
        echo "Starting MariaDB service..."
        if systemctl start mariadb; then
            echo "✓ MariaDB service started"
        else
            echo "Error: Failed to start MariaDB service"
            echo "Checking service status..."
            systemctl status mariadb --no-pager -l
            return 1
        fi
    else
        echo "✓ MariaDB service is already running"
    fi
    
    # Wait for MariaDB to be ready
    echo "Waiting for MariaDB to be ready..."
    max_wait=30
    wait_time=0
    while [ $wait_time -lt $max_wait ]; do
        if mysqladmin ping --silent 2>/dev/null; then
            echo "✓ MariaDB is ready"
            return 0
        fi
        sleep 1
        wait_time=$((wait_time + 1))
    done
    
    echo "Error: MariaDB did not become ready within ${max_wait} seconds"
    return 1
}

# Main function to run database configuration
run_database_configuration() {
    echo "=== Starting Database Configuration ==="
    
    failed_steps=0
    
    # Ensure MariaDB is running first
    if ! ensure_mariadb_running; then
        echo "Error: MariaDB service setup failed"
        return 1
    fi
    echo ""
    
    # Run mysql_secure_installation
    if ! run_mysql_secure_installation; then
        echo "Warning: MariaDB security setup had issues"
        echo "You should run 'mysql_secure_installation' manually later"
        failed_steps=$((failed_steps + 1))
    fi
    echo ""
    
    # Test MariaDB connection
    max_attempts=3
    attempt=1
    while [ $attempt -le $max_attempts ]; do
        if test_mariadb_connection; then
            break
        else
            if [ $attempt -eq $max_attempts ]; then
                echo "Error: Failed to connect to MariaDB after $max_attempts attempts"
                echo "Database configuration cannot continue without MariaDB access"
                return 1
            fi
            echo "Attempt $attempt failed. Trying again..."
            attempt=$((attempt + 1))
        fi
    done
    echo ""
    
    # Create ERPNext database and user
    create_erpnext_database || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Optimize MariaDB
    optimize_mariadb_for_erpnext || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Create backup script
    create_backup_script || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Verify database setup
    verify_database_setup || failed_steps=$((failed_steps + 1))
    echo ""
    
    # Display summary
    if [ "$failed_steps" -eq 0 ]; then
        echo "✓ Database configuration completed successfully!"
        display_database_info
        return 0
    else
        echo "⚠ $failed_steps database configuration step(s) failed"
        echo "You may need to configure the database manually"
        
        if [ -n "$ERPNEXT_DB_NAME" ]; then
            display_database_info
        fi
        return 1
    fi
}

# Export database variables for use by other modules  
export ERPNEXT_DB_NAME ERPNEXT_DB_USER ERPNEXT_DB_PASSWORD