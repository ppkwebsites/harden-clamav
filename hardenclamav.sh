#!/bin/bash

# Define color codes for a more readable output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${YELLOW}Starting ClamAV hardening script...${NC}"

# --- Step 1: Update the system ---
echo -e "\n${YELLOW}Step 1: Updating system packages...${NC}"
sudo pacman -Syu --noconfirm

# --- Step 2: Check for and install Yay if needed ---
echo -e "\n${YELLOW}Step 2: Checking for Yay (AUR helper)...${NC}"
if ! command -v yay &> /dev/null; then
    echo -e "${YELLOW}Yay not found. Installing it for future use.${NC}"
    read -p "Do you want to install Yay? (y/n): " -n 1 -r
    echo "" # Move to a new line
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo -e "${GREEN}Proceeding with Yay installation...${NC}"
        sudo pacman -S --noconfirm git base-devel
        git clone https://aur.archlinux.org/yay.git
        cd yay
        makepkg -si --noconfirm
        cd ..
        rm -rf yay
        echo -e "${GREEN}Yay has been installed.${NC}"
    else
        echo -e "${YELLOW}Skipping Yay installation.${NC}"
    fi
else
    echo -e "${GREEN}Yay is already installed. Excellent!${NC}"
fi

# --- Step 3: Install ClamAV and unofficial signatures ---
echo -e "\n${YELLOW}Step 3: Installing ClamAV and clamav-unofficial-sigs...${NC}"
yay -S --noconfirm clamav clamav-unofficial-sigs-git

# --- Step 4: Configure the unofficial signatures script ---
echo -e "\n${YELLOW}Step 4: Configuring clamav-unofficial-sigs...${NC}"
# Use sed to set user_configuration_complete="yes" in master.conf
sudo sed -i 's/^#user_configuration_complete="no"/user_configuration_complete="yes"/' /etc/clamav-unofficial-sigs/master.conf
sudo sed -i 's/^user_configuration_complete="no"/user_configuration_complete="yes"/' /etc/clamav-unofficial-sigs/master.conf

# Add the local user to the clamav group to allow for manual scans if needed
sudo usermod -a -G clamav $(whoami)

# --- Step 5: Configure and start ClamAV services ---
echo -e "\n${YELLOW}Step 5: Configuring and starting ClamAV services...${NC}"
# Un-comment the OnAccessMountPath line in clamd.conf for on-access scanning
sudo sed -i 's/^#OnAccessMountPath \/$/OnAccessMountPath \//' /etc/clamav/clamd.conf

# Un-comment the LocalSocket line
sudo sed -i 's/^#LocalSocket/LocalSocket/' /etc/clamav/clamd.conf

# Start the freshclam service and perform a manual update
sudo systemctl start clamav-freshclam.service
echo -e "${YELLOW}Running a manual signature update now to ensure everything is current...${NC}"
sudo freshclam

# Ensure the main daemon starts successfully before starting the on-access scanner
sudo systemctl enable --now clamav-daemon.service

# --- Step 6: Enable on-access scanning ---
echo -e "\n${YELLOW}Step 6: Enabling On-Access Scanning...${NC}"
read -p "Do you want to enable real-time On-Access scanning? (y/n): " -n 1 -r
echo "" # Move to a new line
if [[ $REPLY =~ ^[Yy]$ ]]; then
    # Un-comment the OnAccessPrevention line
    sudo sed -i 's/^#OnAccessPrevention/OnAccessPrevention/' /etc/clamav/clamd.conf

    # Now start the on-access scanner
    sudo systemctl enable --now clamav-clamonacc.service

    echo -e "${GREEN}ClamAV On-Access scanning has been enabled. Your system is now more secure in real-time.${NC}"
else
    echo -e "${YELLOW}Skipping On-Access scanning. You will need to manually run scans with 'clamscan' to check for threats.${NC}"
fi

# --- Final Summary ---
echo -e "\n${GREEN}--- Hardening Script Summary ---${NC}"
echo -e "${GREEN}System Update:${NC} Your system packages were updated."
echo -e "${GREEN}ClamAV Installation:${NC} ClamAV is now installed on your system."
echo -e "${GREEN}Unofficial Signatures:${NC} Sanesecurity and others are installed and configured via user.conf."
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${GREEN}On-Access Scanning:${NC} Real-time scanning is enabled."
else
    echo -e "${YELLOW}On-Access Scanning:${NC} This was skipped. Remember to run manual scans."
fi

echo -e "\n${GREEN}Here is a quick check to verify the unofficial signature timer is active.${NC}"
sudo systemctl status clamav-unofficial-sigs.timer

echo -e "\n${GREEN}Hardening script complete. Your system is more secure.${NC}"
