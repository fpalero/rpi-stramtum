
SR2527U7       Pin Raspberry Pi Physical Pin	       BCM / Function
VCC	           Pin 1 (or Pin 2)	                     3.3V (Recommended for safe 3.3V logic)
GND	           Pin 6	                               Ground
TX	           Pin 10	                               GPIO 15 (RXD) — Receives NMEA data
RX	           Pin 8	                               GPIO 14 (TXD) — Sends config to GPS
PPS	           Pin 12	                               GPIO 18 — High-precision 1Hz pulse

# Enable Serial and PPS via Command Line

sudo raspi-config nonint do_serial_hw 0
sudo raspi-config nonint do_serial_cons 1


# Enable the PPS GPIO overlay

sudo nano /boot/firmware/config.txt

Add at the end of the line:

```bash
dtoverlay=pps-gpio,gpiopin=18
```


* ***dtoverlay=:*** Stands for Device Tree Overlay. When the Raspberry Pi boots, it reads config.txt to learn what extra hardware is attached to its GPIO pins before Linux starts.
* ***pps-gpio:*** Loads the built-in Linux kernel driver specifically designed to capture ultra-precise Pulse-Per-Second timing signals on a standard GPIO pin.
* ***gpiopin=18:*** Passes a parameter telling that driver to watch BCM GPIO 18 (which is physical Pin 12 on the header) for the rising voltage edge of the pulse.


# Install gpsd and chrony

```bash
sudo apt update
sudo apt install -y gpsd gpsd-clients pps-tools chrony
````
```
```

# Test

Test PPS: Run sudo ppstest /dev/pps0. Once the green LED on your SR2527U7 starts blinking (indicating a GPS lock), you should see assert timestamps appearing once per second.

# Configure gpsd and chrony

* Configure gpsd: Edit /etc/default/gpsd so DEVICES="/dev/serial0 /dev/pps0" (use /dev/ttyAMA0 on Pi 5) and GPSD_OPTIONS="-n".

* Configure chrony: Add the PPS and SHM reference clocks to /etc/chrony/chrony.conf along with allow for your local subnet (e.g., allow 192.168.1.0/24) so other devices on your network can sync to it.

# Install Configure

All the previous steps are implemented in config.sh. Once config.sh is install test that all is working correctly:

Cuando el LED del SR2527U7 empiece a parpadear (indicando señal de satélites), comprueba que todo funciona:
* Ver pulso PPS: sudo ppstest /dev/pps0 (debe mostrar una línea assert cada segundo exacto).
* Ver datos GPS y hora: cgps -s (pulsa q para salir).
* Verificar estado Stratum 1: chronyc sources -v (cuando sincronice, aparecerá #* GPS con estrato 1).


# chrony

To verify that your Raspberry Pi is locked onto the GPS and acting as a Stratum 1 server, run chronyc sources -v and chronyc tracking in the terminal (give it about 2–5 minutes after boot once the GPS LED is blinking).

1. Check Time Sources (chronyc sources -v)

Run this command to see all configured clocks and which one chrony has selected:
bash
chronyc sources -v
Usa el código con precaución.
Look for these key indicators in the output:
• #* GPS: The # means it is a local hardware reference clock, and the * means chrony is actively synced to it as its primary time source.
• #? NMEA: The ? is normal because of the noselect flag—it shows NMEA is alive and feeding the second number to GPS, while GPS handles the precision.
• Reach (377): An octal number showing the last 8 polls succeeded. 377 means 100% reliable signal reception (0 means no data is arriving).
• Last sample offset: For GPS, the number on the far right (e.g., +120ns[-150ns]) should be in nanoseconds (ns) or single-digit microseconds (us).
(Note: If you see #x GPS instead of #* GPS, the NMEA offset of 0.5 is slightly too far off from the PPS pulse and needs tuning).

2. Check Stratum 1 Status (chronyc tracking)

Run this command to confirm your system's overall accuracy and Stratum level:
bash
chronyc tracking
Usa el código con precaución.
Look for these values to confirm Stratum 1 operation:
• Reference ID : 47505300 (GPS): Confirms your Pi is locked onto the GPS PPS source.
• Stratum : 1: Confirms your Raspberry Pi is officially operating as a Stratum 1 server (directly synced to a Stratum 0 atomic/satellite clock).
• System time : 0.000000124 seconds fast of NTP time: Shows how close your Pi's clock is to true UTC time (typically within a few hundred nanoseconds to a couple of microseconds).
• RMS offset: Your average long-term error, which should settle below 0.000002000 seconds (2 microseconds).


3. Comandos de verificación tras reiniciar

Cuando el LED del SR2527U7 empiece a parpadear (indicando señal de satélites), comprueba que todo funciona:
• Ver pulso PPS: sudo ppstest /dev/pps0 (debe mostrar una línea assert cada segundo exacto).
• Ver datos GPS y hora: cgps -s (pulsa q para salir).
• Verificar estado Stratum 1: chronyc sources -v (cuando sincronice, aparecerá #* GPS con estrato 1).

# Connect to the server

In command line:


## Option 1: Using nc (Netcat — built into Linux, macOS, and Git Bash)

Send the JSON watch command directly to port 2947 and filter for "PPS" lines:
```
```bash
echo '?WATCH={"enable":true,"json":true,"pps":true}' | nc 192.168.1.50 2947 | grep '"class":"PPS"'
```
```
```
```
```

Usa el código con precaución.
(Replace 192.168.1.50 with your Raspberry Pi's IP address, and press Ctrl+C to stop).

## Option 2: Using gpspipe (if gpsd-clients is installed on your PC)

gpspipe is the official command-line tool designed specifically to stream raw gpsd JSON data to your terminal:
```

```bash
gpspipe -w 192.168.1.50 | grep '"class":"PPS"'
```


```
```
