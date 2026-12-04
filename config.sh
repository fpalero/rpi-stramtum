#!/usr/bin/env bash
# Raspberry Pi 3/4 + SR2527U7: Stratum 1 NTP server (gpsd + chrony + PPS).
# Safe to run more than once: appended lines are only added when missing.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Run as a normal user with sudo access, not as root." >&2
  exit 1
fi

# 1. Activar hardware UART y desactivar consola serie
sudo raspi-config nonint do_serial_hw 0
sudo raspi-config nonint do_serial_cons 1

# 2. Activar PPS en GPIO 18 (Pin físico 12)
grep -qxF "dtoverlay=pps-gpio,gpiopin=18" /boot/firmware/config.txt \
  || echo "dtoverlay=pps-gpio,gpiopin=18" | sudo tee -a /boot/firmware/config.txt

# 3. Instalar paquetes necesarios
sudo apt update && sudo apt install -y gpsd gpsd-clients pps-tools chrony

# 4. Configurar /etc/default/gpsd para Pi 3 / 4
sudo tee /etc/default/gpsd >/dev/null <<'EOF'
START_DAEMON="true"
USBAUTO="false"
DEVICES="/dev/serial0 /dev/pps0"
GPSD_OPTIONS="-n -G"
OPTIONS="-n -G"
EOF

# 5. Limpiar overrides anteriores y configurar gpsd.socket para aceptar conexiones remotas (IPv4 e IPv6)
sudo rm -rf /etc/systemd/system/gpsd.socket.d /etc/systemd/system/gpsd.service.d
sudo mkdir -p /etc/systemd/system/gpsd.socket.d

sudo tee /etc/systemd/system/gpsd.socket.d/listen.conf >/dev/null <<'EOF'
[Socket]
ListenStream=
ListenStream=/run/gpsd.sock
ListenStream=[::]:2947
BindIPv6Only=both
EOF

sudo systemctl daemon-reload
sudo systemctl enable gpsd.socket gpsd.service
sudo systemctl reset-failed gpsd.socket gpsd.service
sudo systemctl restart gpsd.socket gpsd.service

# 6. Configurar /etc/chrony/chrony.conf como Stratum 1
if ! grep -qxF "# Stratum 1 GPS + PPS" /etc/chrony/chrony.conf; then
sudo tee -a /etc/chrony/chrony.conf >/dev/null <<'EOF'

# Stratum 1 GPS + PPS
refclock SHM 0 offset 0.5 delay 0.2 refid NMEA noselect
refclock PPS /dev/pps0 lock NMEA refid GPS precision 1e-7
allow 192.168.0.0/16
EOF
fi

# 7. Reiniciar para aplicar cambios
sudo reboot
