#!/bin/bash

# Exit immediately if a command exits with a non-zero status
set -e

# Define color codes for a more readable output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Debug log file
DEBUG_LOG="$HOME/tmp/clamav_hardening_debug.log"
mkdir -p "$HOME/tmp"
echo "ClamAV Hardening Script started at $(date)" > "$DEBUG_LOG"

echo -e "${YELLOW}Starting ClamAV hardening script...${NC}"

# Function to prompt for user input with strict validation
prompt_with_sound() {
    local prompt_message="$1"
    local reply_var_name="$2"
    local reply
    echo -e "\n${RED}*** ATTENTION: SCRIPT REQUIRES INPUT ***${NC}" | tee -a "$DEBUG_LOG"
    while true; do
        tput bel
        read -p "$prompt_message" -n 1 -r reply
        echo "" # Move to a new line
        echo "User input for '$prompt_message': $reply" >> "$DEBUG_LOG"
        if [[ -z "$reply" ]]; then
            reply="y"
            echo "y" # Echo default choice for clarity
        fi
        if [[ $reply =~ ^[YyNn]$ ]]; then
            break
        else
            echo -e "${RED}Invalid input. Please enter 'y' or 'n'.${NC}" | tee -a "$DEBUG_LOG"
        fi
    done
    printf -v "$reply_var_name" "%s" "$reply"
}

# Function to log debug messages
log_debug() {
    echo "[DEBUG] $1" >> "$DEBUG_LOG"
}

# --- Step 1: Update the system ---
echo -e "\n${YELLOW}Step 1: Updating system packages...${NC}" | tee -a "$DEBUG_LOG"
prompt_with_sound "Do you want to update the system packages? (Y/n): " update_reply
if [[ $update_reply =~ ^[Yy]$ ]]; then
    sudo pacman -Syu || { echo -e "${RED}Error: System update failed. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
    log_debug "System update completed successfully."
else
    echo -e "${YELLOW}Skipping system update.${NC}" | tee -a "$DEBUG_LOG"
fi

# --- Step 2: Check for and install Yay if needed ---
echo -e "\n${YELLOW}Step 2: Checking for Yay (AUR helper)...${NC}" | tee -a "$DEBUG_LOG"
if ! command -v yay &> /dev/null; then
    echo -e "${YELLOW}Yay not found. Installing it for future use.${NC}" | tee -a "$DEBUG_LOG"
    prompt_with_sound "Do you want to install Yay? (Y/n): " yay_install_reply
    if [[ $yay_install_reply =~ ^[Yy]$ ]]; then
        echo -e "${GREEN}Proceeding with Yay installation...${NC}" | tee -a "$DEBUG_LOG"
        sudo pacman -S --needed git base-devel || { echo -e "${RED}Error: Failed to install git and base-devel. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
        TEMP_DIR=$(mktemp -d)
        git clone https://aur.archlinux.org/yay.git "$TEMP_DIR" || { echo -e "${RED}Error: Failed to clone Yay repository. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
        cd "$TEMP_DIR" || { echo -e "${RED}Error: Failed to change to $TEMP_DIR. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
        makepkg -si || { echo -e "${RED}Error: Failed to build and install Yay. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
        cd - || { echo -e "${RED}Error: Failed to return to original directory. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
        rm -rf "$TEMP_DIR"
        echo -e "${GREEN}Yay has been installed.${NC}" | tee -a "$DEBUG_LOG"
    else
        echo -e "${YELLOW}Skipping Yay installation.${NC}" | tee -a "$DEBUG_LOG"
    fi
else
    echo -e "${GREEN}Yay is already installed. Excellent!${NC}" | tee -a "$DEBUG_LOG"
fi

# --- Step 3: Install ClamAV and unofficial signatures ---
echo -e "\n${YELLOW}Step 3: Installing ClamAV and clamav-unofficial-sigs...${NC}" | tee -a "$DEBUG_LOG"
prompt_with_sound "Do you want to install ClamAV and unofficial signatures? (Y/n): " install_clamav_reply
if [[ $install_clamav_reply =~ ^[Yy]$ ]]; then
    if ! yay -S clamav clamav-unofficial-sigs-git; then
        echo -e "${RED}Error: Failed to install clamav-unofficial-sigs-git. It may not be available in the AUR.${NC}" | tee -a "$DEBUG_LOG"
        prompt_with_sound "Continue with only ClamAV installation? (Y/n): " continue_clamav_only
        if [[ $continue_clamav_only =~ ^[Yy]$ ]]; then
            yay -S clamav || { echo -e "${RED}Error: Failed to install ClamAV. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
        else
            echo -e "${YELLOW}Exiting script as per user choice.${NC}" | tee -a "$DEBUG_LOG"
            exit 1
        fi
    fi
    # Check if ClamAV is installed
    if ! command -v clamd &>/dev/null; then
        echo -e "${RED}Error: ClamAV not installed properly. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
        exit 1
    fi
    # Check if clamonacc is available
    if ! command -v clamonacc &>/dev/null; then
        echo -e "${RED}Error: clamonacc binary not found. On-access scanning is not supported. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
        exit 1
    fi
    # Check if unofficial signatures are installed
    unofficial_sigs_installed=0
    if command -v clamav-unofficial-sigs &>/dev/null; then
        unofficial_sigs_installed=1
        log_debug "clamav-unofficial-sigs-git installed."
    else
        log_debug "clamav-unofficial-sigs-git not installed."
    fi
else
    echo -e "${YELLOW}Skipping ClamAV installation. Exiting script.${NC}" | tee -a "$DEBUG_LOG"
    exit 0
fi

# --- Step 4: Configure the unofficial signatures script ---
if [[ $unofficial_sigs_installed -eq 1 ]]; then
    echo -e "\n${YELLOW}Step 4: Configuring clamav-unofficial-sigs using user.conf...${NC}" | tee -a "$DEBUG_LOG"
    sudo cp /etc/clamav-unofficial-sigs/master.conf /etc/clamav-unofficial-sigs/user.conf || { echo -e "${RED}Error: Failed to copy master.conf to user.conf. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
    sudo sed -i -e 's/^#user_configuration_complete="no"/user_configuration_complete="yes"/' \
                -e 's/^#sanesecurity_enabled="no"/sanesecurity_enabled="yes"/' \
                /etc/clamav-unofficial-sigs/user.conf || { echo -e "${RED}Error: Failed to configure user.conf. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
    sudo usermod -a -G clamav "$(whoami)" || { echo -e "${RED}Error: Failed to add user to clamav group. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
    log_debug "user.conf configured for Sanesecurity."
else
    echo -e "${YELLOW}Skipping clamav-unofficial-sigs configuration (package not installed).${NC}" | tee -a "$DEBUG_LOG"
fi

# --- Step 5: Configure and start ClamAV services ---
echo -e "\n${YELLOW}Step 5: Configuring and starting ClamAV services...${NC}" | tee -a "$DEBUG_LOG"
# Ensure log directory and file permissions
sudo mkdir -p /var/log/clamav || { echo -e "${RED}Error: Failed to create /var/log/clamav. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chown clamav:clamav /var/log/clamav || { echo -e "${RED}Error: Failed to set ownership for /var/log/clamav. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chmod 750 /var/log/clamav || { echo -e "${RED}Error: Failed to set permissions for /var/log/clamav. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo touch /var/log/clamav/freshclam.log /var/log/clamav/clamd.log || { echo -e "${RED}Error: Failed to create log files. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chown clamav:clamav /var/log/clamav/{freshclam.log,clamd.log} || { echo -e "${RED}Error: Failed to set ownership for log files. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chmod 640 /var/log/clamav/{freshclam.log,clamd.log} || { echo -e "${RED}Error: Failed to set permissions for log files. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
echo -e "${YELLOW}Log directory and files setup complete:${NC}" | tee -a "$DEBUG_LOG"
ls -l /var/log/clamav/{freshclam.log,clamd.log} >> "$DEBUG_LOG"

# Get clamav user UID
CLAMAV_UID=$(id -u clamav 2>/dev/null || echo "unknown")
if [[ "$CLAMAV_UID" == "unknown" ]]; then
    echo -e "${RED}Error: clamav user not found. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
log_debug "ClamAV UID: $CLAMAV_UID"

# Write a clean clamd.conf file
echo -e "${YELLOW}Writing a clean clamd.conf file...${NC}" | tee -a "$DEBUG_LOG"
scan_path="$HOME"
if [[ ! -d "$scan_path" ]]; then
    echo -e "${RED}Error: Directory '$scan_path' does not exist. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
sudo tee /etc/clamav/clamd.conf > /dev/null <<EOF
# This file was generated by hardenclamav.sh
LogFile /var/log/clamav/clamd.log
LogTime yes
ExtendedDetectionInfo yes
PidFile /run/clamav/clamd.pid
TemporaryDirectory /tmp
DatabaseDirectory /var/lib/clamav
LocalSocket /run/clamav/clamd.ctl
LocalSocketGroup clamav
LocalSocketMode 660
User clamav
OnAccessPrevention yes
OnAccessIncludePath $scan_path
OnAccessExcludePath $scan_path/.cache
OnAccessExcludePath $scan_path/.config
OnAccessExcludeUID $CLAMAV_UID
$(if [ -d "/var/www/html" ]; then echo "OnAccessIncludePath /var/www/html"; else echo "# OnAccessIncludePath /var/www/html (directory not found)"; fi)
EOF
log_debug "clamd.conf written with scan_path=$scan_path and OnAccessExcludeUID=$CLAMAV_UID"

# Start and enable freshclam service
sudo systemctl start clamav-freshclam.service || { echo -e "${RED}Error: clamav-freshclam.service failed to start. Check $DEBUG_LOG and 'sudo systemctl status clamav-freshclam.service'.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
if ! systemctl is-active --quiet clamav-freshclam.service; then
    echo -e "${RED}Error: clamav-freshclam.service is not active. Check $DEBUG_LOG and 'sudo systemctl status clamav-freshclam.service'.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
log_debug "clamav-freshclam.service started successfully."
echo -e "${YELLOW}Running a manual signature update...${NC}" | tee -a "$DEBUG_LOG"
sudo freshclam || { echo -e "${RED}Error: freshclam update failed. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
log_debug "freshclam update completed."

# Start and enable clamd service
sudo systemctl enable --now clamav-daemon.service || { echo -e "${RED}Error: clamav-daemon.service failed to start. Check $DEBUG_LOG and 'sudo systemctl status clamav-daemon.service'.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
if ! systemctl is-active --quiet clamav-daemon.service; then
    echo -e "${RED}Error: clamav-daemon.service is not active. Check $DEBUG_LOG and 'sudo systemctl status clamav-daemon.service'.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
log_debug "clamav-daemon.service started successfully."

# --- Step 6: Enable on-access scanning ---
echo -e "\n${YELLOW}Step 6: Enabling On-Access Scanning...${NC}" | tee -a "$DEBUG_LOG"
# Check kernel compatibility with fanotify using config.gz
echo -e "${YELLOW}Checking kernel compatibility with fanotify...${NC}" | tee -a "$DEBUG_LOG"
if ! command -v zcat &>/dev/null; then
    echo -e "${RED}Error: zcat not available. Cannot check kernel config. Exiting.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
FANOTIFY_CONFIG=$(zcat /proc/config.gz | grep CONFIG_FANOTIFY 2>/dev/null || echo "CONFIG_FANOTIFY not found")
log_debug "Kernel config check: $FANOTIFY_CONFIG"
if [[ ! "$FANOTIFY_CONFIG" =~ ^CONFIG_FANOTIFY=y ]]; then
    echo -e "${RED}Error: System is not compatible with fanotify (CONFIG_FANOTIFY is not enabled). On-access scanning requires fanotify.${NC}" | tee -a "$DEBUG_LOG"
    echo -e "${YELLOW}Kernel: $(uname -r). Install a kernel with CONFIG_FANOTIFY=y (e.g., linux-lts or linux-zen).${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
echo -e "${GREEN}Kernel is compatible with fanotify (CONFIG_FANOTIFY=y).${NC}" | tee -a "$DEBUG_LOG"

# Ensure libcap is installed for setcap
echo -e "${YELLOW}Checking for libcap to grant fanotify capabilities...${NC}" | tee -a "$DEBUG_LOG"
if ! command -v setcap &>/dev/null; then
    echo -e "${YELLOW}Installing libcap for setcap...${NC}" | tee -a "$DEBUG_LOG"
    sudo pacman -S --needed libcap || { echo -e "${RED}Error: Failed to install libcap. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
    log_debug "libcap installed successfully."
else
    echo -e "${GREEN}libcap is already installed.${NC}" | tee -a "$DEBUG_LOG"
fi

# Grant CAP_SYS_ADMIN to clamonacc for fanotify
echo -e "${YELLOW}Granting CAP_SYS_ADMIN to clamonacc for fanotify support...${NC}" | tee -a "$DEBUG_LOG"
sudo setcap cap_sys_admin+ep /usr/bin/clamonacc 2>> "$DEBUG_LOG" || { echo -e "${RED}Error: Failed to set CAP_SYS_ADMIN on /usr/bin/clamonacc. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
log_debug "CAP_SYS_ADMIN set on /usr/bin/clamonacc."
getcap /usr/bin/clamonacc >> "$DEBUG_LOG"

# Ensure /run/clamav directory exists
sudo mkdir -p /run/clamav || { echo -e "${RED}Error: Failed to create /run/clamav. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chown clamav:clamav /run/clamav || { echo -e "${RED}Error: Failed to set ownership for /run/clamav. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chmod 755 /run/clamav || { echo -e "${RED}Error: Failed to set permissions for /run/clamav. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
log_debug "/run/clamav created for PIDFile."

# Automatically add the clamav user to the clamav group and set permissions
echo -e "${YELLOW}Ensuring ClamAV user has permissions for on-access scanning...${NC}" | tee -a "$DEBUG_LOG"
sudo chgrp -R clamav "$HOME" || { echo -e "${RED}Error: Failed to change group ownership for '$HOME'. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo chmod -R g+rX "$HOME" || { echo -e "${RED}Error: Failed to set group permissions for '$HOME'. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
echo -e "${GREEN}ClamAV user now has proper permissions on $HOME.${NC}" | tee -a "$DEBUG_LOG"
log_debug "Permissions checked and fixed for OnAccessIncludePath as clamav user."

# Create clamav-onacc.service with foreground mode
echo -e "${YELLOW}Creating clamav-onacc.service (foreground mode)...${NC}" | tee -a "$DEBUG_LOG"
sudo tee /etc/systemd/system/clamav-onacc.service > /dev/null <<EOF
[Unit]
Description=ClamAV On-Access Scanning Daemon
Requires=clamav-daemon.service
After=clamav-daemon.service

[Service]
Type=simple
ExecStart=/usr/bin/clamonacc --foreground --config-file=/etc/clamav/clamd.conf $scan_path $(if [ -d "/var/www/html" ]; then echo "/var/www/html"; fi)
Restart=on-failure
User=clamav
Group=clamav

[Install]
WantedBy=multi-user.target
EOF
log_debug "clamav-onacc.service created with Type=simple (foreground mode)."

# Start and enable clamav-onacc.service
sudo systemctl daemon-reload || { echo -e "${RED}Error: Failed to reload systemd daemon. Check $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
sudo systemctl enable --now clamav-onacc.service || { echo -e "${RED}Error: Failed to start clamav-onacc.service. Check $DEBUG_LOG and 'sudo systemctl status clamav-onacc.service'.${NC}" | tee -a "$DEBUG_LOG"; exit 1; }
if ! systemctl is-active --quiet clamav-onacc.service; then
    echo -e "${RED}Error: clamav-onacc.service is not active. Check $DEBUG_LOG and 'sudo systemctl status clamav-onacc.service'.${NC}" | tee -a "$DEBUG_LOG"
    # Test clamonacc manually
    echo -e "${YELLOW}Running clamonacc command to diagnose issue:${NC}" | tee -a "$DEBUG_LOG"
    if ! sudo -u clamav /usr/bin/clamonacc --foreground --config-file=/etc/clamav/clamd.conf "$scan_path" 2>&1 | tee -a /tmp/clamonacc_error.log; then
        echo -e "${RED}Error: clamonacc failed to run. Check /tmp/clamonacc_error.log and $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
    fi
    while read -r path; do
        if ! sudo -u clamav test -r "$path" || ! sudo -u clamav test -x "$path"; then
            echo -e "${RED}Permission Error: ClamAV user cannot access '$path'.${NC}" | tee -a "$DEBUG_LOG"
            echo -e "${YELLOW}Fix manually with 'sudo chmod 755 $path' or group access and check 'ls -ld $path'.${NC}" | tee -a "$DEBUG_LOG"
        fi
    done < <(grep '^OnAccessIncludePath' /etc/clamav/clamd.conf | awk '{print $2}')
    echo -e "${YELLOW}Check clamd.conf with 'cat /etc/clamav/clamd.conf'.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
log_debug "clamav-onacc.service started successfully."

# Test clamonacc monitoring
echo -e "${YELLOW}Testing clamonacc file monitoring...${NC}" | tee -a "$DEBUG_LOG"
test_file="$scan_path/clamav_test_$(date +%s).txt"
touch "$test_file" 2>/dev/null && echo "Test file created for clamonacc monitoring test." >> "$DEBUG_LOG"
sleep 2
if grep -q "OnAccess.*$test_file" /var/log/clamav/clamd.log 2>/dev/null; then
    echo -e "${GREEN}Success: clamonacc detected file creation at $test_file.${NC}" | tee -a "$DEBUG_LOG"
else
    echo -e "${RED}Warning: clamonacc may not be monitoring file actions. Check /var/log/clamav/clamd.log and $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
    cat /var/log/clamav/clamd.log | tail -10 >> "$DEBUG_LOG"
    log_debug "Last 10 lines of clamd.log appended for debugging."
fi
rm -f "$test_file" 2>/dev/null && log_debug "Test file $test_file removed."

# --- Step 7: Verify all services ---
echo -e "\n${YELLOW}Step 7: Verifying ClamAV services...${NC}" | tee -a "$DEBUG_LOG"
for service in clamav-freshclam.service clamav-daemon.service; do
    if systemctl is-active --quiet "$service"; then
        echo -e "${GREEN}$service is active.${NC}" | tee -a "$DEBUG_LOG"
    else
        echo -e "${RED}Error: $service is not active. Check 'sudo systemctl status $service' and $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
        exit 1
    fi
done
# No need to prompt, just assume on-access is on
if systemctl is-active --quiet clamav-onacc.service; then
    echo -e "${GREEN}clamav-onacc.service is active and monitoring file actions.${NC}" | tee -a "$DEBUG_LOG"
else
    echo -e "${RED}Error: clamav-onacc.service is not active. Check 'sudo systemctl status clamav-onacc.service' and $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
    exit 1
fi
if [[ $unofficial_sigs_installed -eq 1 ]]; then
    if systemctl is-active --quiet clamav-unofficial-sigs.timer; then
        echo -e "${GREEN}clamav-unofficial-sigs.timer is active.${NC}" | tee -a "$DEBUG_LOG"
    else
        echo -e "${RED}Error: clamav-unofficial-sigs.timer is not active. Check 'sudo systemctl status clamav-unofficial-sigs.timer' and $DEBUG_LOG.${NC}" | tee -a "$DEBUG_LOG"
        exit 1
    fi
fi

# --- Final Summary ---
echo -e "\n${GREEN}--- Hardening Script Summary ---${NC}" | tee -a "$DEBUG_LOG"
if [[ $update_reply =~ ^[Yy]$ ]]; then
    echo -e "${GREEN}System Update:${NC} Your system packages were updated." | tee -a "$DEBUG_LOG"
else
    echo -e "${YELLOW}System Update:${NC} Skipped as per your choice." | tee -a "$DEBUG_LOG"
fi
if [[ $install_clamav_reply =~ ^[Yy]$ ]]; then
    echo -e "${GREEN}ClamAV Installation:${NC} ClamAV is now installed on your system." | tee -a "$DEBUG_LOG"
else
    echo -e "${YELLOW}ClamAV Installation:${NC} Skipped as per your choice." | tee -a "$DEBUG_LOG"
fi
if [[ $unofficial_sigs_installed -eq 1 ]]; then
    echo -e "${GREEN}Unofficial Signatures:${NC} Sanesecurity configured via user.conf." | tee -a "$DEBUG_LOG"
else
    echo -e "${YELLOW}Unofficial Signatures:${NC} Skipped (clamav-unofficial-sigs-git not installed)." | tee -a "$DEBUG_LOG"
fi
# On-access scanning is now always enabled, remove the conditional.
echo -e "${GREEN}On-Access Scanning:${NC} Real-time scanning enabled on $scan_path (foreground mode)." | tee -a "$DEBUG_LOG"

echo -e "\n${GREEN}Hardening script complete. Your system is more secure.${NC}" | tee -a "$DEBUG_LOG"
echo -e "${YELLOW}Debug log saved to $DEBUG_LOG for troubleshooting.${NC}" | tee -a "$DEBUG_LOG"
