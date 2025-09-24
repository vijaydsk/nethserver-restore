#!/bin/bash

# ==========================================
# NethServer 7.9 Yum Fix + Backup Restore with Logging & Error Handling
# ==========================================

# Log file
LOG_FILE="/var/log/nethserver_restore_$(date +%F_%H%M%S).log"

# Function to log messages
log() {
    echo -e "$(date +'%F %T') : $1" | tee -a "$LOG_FILE"
}

# Function to URL encode passwords
urlencode() {
    local string="${1}"
    local strlen=${#string}
    local encoded=""
    local pos c o
    for (( pos=0 ; pos<strlen ; pos++ )); do
        c=${string:$pos:1}
        case "$c" in
            [a-zA-Z0-9.~_-]) o="$c" ;;
            *) printf -v o '%%%02X' "'$c"
        esac
        encoded+="$o"
    done
    echo "$encoded"
}

# Function to check last command status
check_error() {
    if [ $? -ne 0 ]; then
        log "ERROR: $1"
        exit 1
    fi
}

log "===== NethServer Yum Repo Fix & Restore Script Started ====="

# Prompt for subscription credentials
read -p "Enter repo username: " REPO_USER
read -s -p "Enter repo password: " REPO_PASS
echo

# URL encode password
ENC_PASS=$(urlencode "$REPO_PASS")

# Backup original repo files
log "Backing up existing repo files..."
sudo cp -a /etc/yum.repos.d /etc/yum.repos.d.bak_$(date +%F_%T) | tee -a "$LOG_FILE"
check_error "Failed to backup repo files."

# Replace repo URLs with credentials
log "Updating repo URLs with credentials..."
sudo sed -i "s|http://\(.*\)|http://$REPO_USER:$ENC_PASS@\1|" /etc/yum.repos.d/*.repo | tee -a "$LOG_FILE"
check_error "Failed to update repo URLs with credentials."

# Clean yum cache
log "Cleaning yum cache..."
sudo yum clean all | tee -a "$LOG_FILE"
check_error "Failed to clean yum cache."

# Make cache
log "Rebuilding yum cache..."
sudo yum makecache fast | tee -a "$LOG_FILE"
check_error "Failed to rebuild yum cache."

# Show repo list
log "Displaying yum repolist..."
sudo yum repolist | tee -a "$LOG_FILE"
check_error "Failed to list yum repositories."

# ==========================================
# Restore NethServer Configuration
# ==========================================
log "Starting NethServer restore process..."

# Prompt for backup location and network remap
read -p "Enter backup path (e.g., /mnt/backup/u01): " BACKUP_PATH
read -p "Enter network interface remap (e.g., enp0s31f6:enp0s3), leave empty if none: " NET_REMAP

RESTORE_CMD='{"action":"restore-backup-config","data":"'"$BACKUP_PATH"'","InstallPackages":"disabled","SkipNetwork":"disabled"'

if [ -n "$NET_REMAP" ]; then
    RESTORE_CMD+=',"remap":{"'"$NET_REMAP"'"}'
fi

RESTORE_CMD+='}'

# Execute restore
log "Executing restore command..."
RESTORE_OUTPUT=$(echo $RESTORE_CMD | sudo /usr/bin/setsid sudo /usr/libexec/nethserver/api/system-backup/execute | jq)
check_error "Restore command failed."

log "Restore output:"
echo "$RESTORE_OUTPUT" | tee -a "$LOG_FILE"

log "===== Script Completed Successfully ====="
log "Log saved at $LOG_FILE"

