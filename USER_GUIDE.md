# Raspberry Pi Stratum 1 NTP Server Setup (SR2527U7 GPS + PPS)

This guide explains how to configure a **Raspberry Pi 3 or 4** with an **SR2527U7 GPS module** as a local **Stratum 1 NTP time server** using `gpsd` and `chrony`, and how to access both the NTP time service and live PPS stream remotely.

---

## 1. Hardware Wiring

Connect the 5 pins of the **SR2527U7** GPS module to the Raspberry Pi's 40-pin GPIO header:

| SR2527U7 Pin | Raspberry Pi Physical Pin | BCM / Function |
| :--- | :--- | :--- |
| **VCC** | Pin 1 | **3.3V** power |
| **GND** | Pin 6 | **Ground** |
| **TX** | Pin 10 | **GPIO 15 (RXD)** — Receives NMEA serial data |
| **RX** | Pin 8 | **GPIO 14 (TXD)** — Sends configuration to GPS |
| **PPS** | Pin 12 | **GPIO 18** — 1Hz hardware Pulse-Per-Second |

> **Tip:** Place the GPS ceramic antenna facing up with a clear view of the sky or near a window so it can lock onto satellites.

---

## 2. How the System Works

1. **UART Serial Interface (`/dev/serial0`):** Receives NMEA text sentences from the GPS module to determine the current UTC date and second. The Linux serial login console is disabled so it does not interfere with GPS data.
2. **PPS Kernel Overlay (`/dev/pps0`):** Uses `dtoverlay=pps-gpio,gpiopin=18` so the Linux kernel captures the 1Hz electrical pulse on GPIO 18 as a hardware interrupt, timestamping the exact start of every second to nanosecond accuracy.
3. **`gpsd` Daemon (TCP Port `2947`):** Reads `/dev/serial0` and `/dev/pps0`, feeds timing data to `chrony` via shared memory (`SHM 0`), and exposes a JSON stream to local and network clients.
4. **`chrony` NTP Server (UDP Port `123`):** Combines the coarse `NMEA` second label with the nanosecond-accurate `PPS` pulse (`lock NMEA`) to discipline the Raspberry Pi's clock to **Stratum 1** and serve time to the local network (`192.168.0.0/16`).

---

## 3. Complete Installation Script (Run on Raspberry Pi)

Run these commands on a fresh Raspberry Pi OS (Bookworm or newer) installation:

```bash
# 1. Enable UART hardware and disable serial login console
sudo raspi-config nonint do_serial_hw 0
sudo raspi-config nonint do_serial_cons 1

# 2. Enable PPS on GPIO 18 (Physical Pin 12)
echo "dtoverlay=pps-gpio,gpiopin=18" | sudo tee -a /boot/firmware/config.txt

# 3. Install gpsd, PPS tools, and chrony
sudo apt update && sudo apt install -y gpsd gpsd-clients pps-tools chrony

# 4. Configure /etc/default/gpsd
sudo tee /etc/default/gpsd >/dev/null <<'EOF'
START_DAEMON="true"
USBAUTO="false"
DEVICES="/dev/serial0 /dev/pps0"
GPSD_OPTIONS="-n -G"
OPTIONS="-n -G"
EOF

# 5. Configure gpsd.socket to listen locally and on all network interfaces (IPv4 & IPv6)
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

# 6. Configure /etc/chrony/chrony.conf as a Stratum 1 server
sudo tee -a /etc/chrony/chrony.conf >/dev/null <<'EOF'

# Stratum 1 GPS + PPS Configuration
refclock SHM 0 offset 0.5 delay 0.2 refid NMEA noselect
refclock PPS /dev/pps0 lock NMEA refid GPS precision 1e-7
allow 192.168.0.0/16
EOF

# 7. Reboot to apply kernel and hardware changes
sudo reboot
```

---

## 4. Verification on the Raspberry Pi

After rebooting, wait 2–3 minutes for the GPS LED to blink (satellite lock), then verify each component:

* **Test raw PPS hardware pulses:**
  ```bash
  sudo ppstest /dev/pps0
  ```
  *(Should output one `assert` timestamp line every second).*

* **Check GPS satellite fix and coordinates:**
  ```bash
  cgps -s
  ```
  *(Look for `3D FIX` and live UTC time; press `q` to exit).*

* **Verify `chrony` sources and Stratum 1 lock:**
  ```bash
  chronyc sources -v
  chronyc tracking
  ```
  * In `chronyc sources -v`, look for `#* GPS` with an offset in nanoseconds (`ns`) and `Reach` at `377`.
  * In `chronyc tracking`, confirm `Stratum : 1` and `Reference ID : 47505300 (GPS)`.

---

## 5. Remote Access from a Local Computer

> **Tip:** Assign a static IP or DHCP reservation for your Raspberry Pi (e.g., `192.168.68.111`) in your router so client devices never lose connection after a reboot.

### A. Stream Live PPS & GPS Data (`gpsd` on TCP Port `2947`)
From another Linux/macOS machine on the same network:

```bash
# Stream only PPS nanosecond pulse events
gpspipe -w 192.168.68.111 | grep '"class":"PPS"'

# Open the live remote GPS dashboard
cgps 192.168.68.111
```

### B. Synchronize a Client PC's Clock via NTP (`chrony` on UDP Port `123`)
On a Linux client running `chrony`, add your Raspberry Pi to `/etc/chrony/chrony.conf`:

```text
server 192.168.68.111 iburst prefer
```

Restart `chrony` on the client PC and verify it locks onto your Raspberry Pi (making the client **Stratum 2**):

```bash
sudo systemctl restart chrony
chronyc sources -v
```

