Script Breakdown 🛠️
Step 1: System Update: The script starts by updating the system's package list and upgrading all installed packages using sudo pacman -Syu --noconfirm.

Step 2: AUR Helper Check: It checks for the presence of the AUR helper yay. If yay isn't found, it prompts the user to install it. If the user agrees, it installs git and base-devel, clones the yay repository from the AUR, builds the package, and installs it.

Step 3: Installation: Using yay, the script installs two crucial packages:

clamav: The main antivirus engine.

clamav-unofficial-sigs-git: A tool that automatically downloads and manages unofficial signature databases from sources like Sanesecurity.

Step 4: Unofficial Signatures Configuration: The script finds the configuration directory for clamav-unofficial-sigs and creates a user.conf file within it. This file explicitly enables the Sanesecurity signatures by setting sanesecurity_enabled="yes". It then sets the correct permissions on the directory to ensure the clamav user can access the new configuration.

Step 5: ClamAV Service Configuration: It modifies the clamd.conf file to configure the LocalSocket and LocalSocketGroup, which are necessary for the clamonacc service to work correctly. It then starts the clamav-freshclam.service to update the official signatures and then runs clamav-unofficial-sigs.sh to fetch the new unofficial signatures. Finally, it enables and starts the main clamav-daemon.service.

Step 6: On-Access Scanning: The script prompts the user to enable real-time on-access scanning. If the user agrees, it uncomments the OnAccessPrevention line in the clamd.conf file and enables and starts the clamav-clamonacc.service, which provides real-time protection. If the user declines, it skips this step and reminds them to perform manual scans.

Final Summary: The script concludes with a summary of the actions taken, including the system update, ClamAV installation, unofficial signature setup, and the status of on-access scanning. It reassures the user that their system is now better protected.
