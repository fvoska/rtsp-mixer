# Roomtone for Linux

1. Install mpv (Roomtone uses the system libmpv):

       sudo pacman -S mpv          # Arch / Omarchy
       sudo apt install libmpv2    # Debian / Ubuntu

2. From this folder, run:

       ./install.sh

   Roomtone installs for your user to ~/.local/share/roomtone and appears in
   the app launcher. To update, run the install.sh of a newer release; your
   login and settings are kept.

On Omarchy it also puts a Roomtone widget on the bar: click it for each
camera's status, volume and level meter.

Your API key and camera secrets go to the desktop keyring; everything else is
in ~/.config/roomtone/. While monitoring, the machine won't sleep.

Uninstall, troubleshooting and building from source:
https://github.com/fvoska/rtsp-mixer#install-on-linux
