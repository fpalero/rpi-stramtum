# Raspberry Pi as a Stratum 1 NTP Server (GPS + PPS)

> GNSS timing companion to my SDR receiver work: precise time is the other half of PNT.

[Español](README.es.md) · [fpalero.cc](https://fpalero.cc) · [SDR work](https://github.com/fpalero/sdr)

This project turns a Raspberry Pi 3/4 into a Stratum 1 NTP server disciplined by GPS. The receiver provides NMEA sentences over UART, which identify the current second, and a 1 PPS (pulse per second) signal on a GPIO pin, which marks the start of that second with high precision. `gpsd` reads both signals and `chrony` uses them as reference clocks, then serves time to the local network.

## Hardware

- Raspberry Pi 3/4
- u-blox 7 GPS receiver (SR2527U7) with an active antenna
- Jumper wires for power, UART and PPS

The antenna needs a clear view of the sky so the receiver can get a GPS fix; without a fix there is no valid NMEA time or PPS pulse to discipline the clock.

## Wiring

| SR2527U7 Pin | Raspberry Pi Physical Pin | BCM / Function |
| --- | --- | --- |
| VCC | Pin 1 (or Pin 2) | 3.3V (Recommended for safe 3.3V logic) |
| GND | Pin 6 | Ground |
| TX | Pin 10 | GPIO 15 (RXD) – Receives NMEA data |
| RX | Pin 8 | GPIO 14 (TXD) – Sends config to GPS |
| PPS | Pin 12 | GPIO 18 – High-precision 1Hz pulse |

## Quick install

The repository contains `config.sh`, an idempotent Bash script that applies the configuration described below. Use the code with caution: read it before running it as root.

```bash
git clone https://github.com/fpalero/rpi-stramtum.git
cd rpi-stramtum
chmod +x config.sh
sudo ./config.sh
```

Reboot when the script asks you to, so the serial and PPS overlay changes take effect.

## Manual configuration

### 1. Enable the serial port and PPS

Enable the UART hardware and disable the serial console, so `/dev/serial0` is free for NMEA data:

```bash
sudo raspi-config nonint do_serial_hw 0
sudo raspi-config nonint do_serial_cons 1
```

Add the PPS GPIO overlay to `/boot/firmware/config.txt`:

```ini
dtoverlay=pps-gpio,gpiopin=18
```

Reboot, then check that the devices exist:

```bash
ls -l /dev/serial0 /dev/pps0
```

### 2. Install the software

```bash
sudo apt update
sudo apt install -y gpsd gpsd-clients pps-tools chrony
```

### 3. Configure gpsd

Set the devices in `/etc/default/gpsd`. `gpsd` reads NMEA from `/dev/serial0` and PPS from `/dev/pps0`, and listens on port 2947:

```ini
START_DAEMON="true"
USBAUTO="false"
DEVICES="/dev/serial0 /dev/pps0"
GPSD_OPTIONS="-n -G"
OPTIONS="-n -G"
```

To make `gpsd` listen on the network, the script writes `/etc/systemd/system/gpsd.socket.d/listen.conf`:

```ini
[Socket]
ListenStream=
ListenStream=/run/gpsd.sock
ListenStream=[::]:2947
BindIPv6Only=both
```

Then reload systemd and enable and restart the services:

```bash
sudo systemctl daemon-reload
sudo systemctl enable gpsd.socket chrony
sudo systemctl restart gpsd.socket gpsd chrony
```

### 4. Configure chrony

Add the GPS reference clocks to `/etc/chrony/chrony.conf`. The SHM 0 clock carries the NMEA time from `gpsd` and is marked `noselect`, so it only labels the PPS pulses; the PPS clock, locked to NMEA, is the precise source:

```ini
# Stratum 1 GPS + PPS
refclock SHM 0 offset 0.5 delay 0.2 refid NMEA noselect
refclock PPS /dev/pps0 lock NMEA refid GPS precision 1e-7
allow 192.168.0.0/16
```

The `allow 192.168.0.0/16` line lets machines on the local network query this NTP server; adjust the subnet if your network uses a different range.

Restart chrony to apply the change:

```bash
sudo systemctl restart chrony
```

## Verification

Check that the receiver has a fix and `gpsd` is reading it:

```bash
cgps
```

Check that PPS pulses are arriving on GPIO 18:

```bash
sudo ppstest /dev/pps0
```

Check that chrony is using the GPS/PPS reference clocks and tracking them:

```bash
chronyc sources -v
chronyc tracking
```

If something does not work, follow the `gpsd` log:

```bash
journalctl -u gpsd
```

## Author

Fernando Palero Molina — [fpalero.cc](https://fpalero.cc)
