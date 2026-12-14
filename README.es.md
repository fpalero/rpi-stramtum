# Raspberry Pi como Servidor NTP Stratum 1 (GPS + PPS)

[English](README.md) · [fpalero.cc](https://fpalero.cc) · [Trabajo SDR](https://github.com/fpalero/sdr)

Este proyecto convierte una Raspberry Pi 3/4 en un servidor NTP Stratum 1 disciplinado por GPS. El receptor entrega sentencias NMEA por UART, que identifican el segundo actual, y una señal PPS de 1 Hz en un pin GPIO, que marca el inicio de ese segundo con alta precisión. `gpsd` lee ambas señales y `chrony` las usa como relojes de referencia para servir la hora a la red local.

## Hardware

- Raspberry Pi 3/4
- Receptor GPS u-blox 7 (SR2527U7) con antena activa
- Cables de conexión para alimentación, UART y PPS

La antena necesita vista despejada del cielo para que el receptor obtenga posición GPS; sin fijación no hay hora NMEA ni pulso PPS válidos.

## Cableado

| Pin SR2527U7 | Pin físico Raspberry Pi | BCM / Función |
| --- | --- | --- |
| VCC | Pin 1 (o Pin 2) | 3.3V (recomendado para lógica segura de 3.3V) |
| GND | Pin 6 | Masa |
| TX | Pin 10 | GPIO 15 (RXD) – Recibe datos NMEA |
| RX | Pin 8 | GPIO 14 (TXD) – Envía configuración al GPS |
| PPS | Pin 12 | GPIO 18 – Pulso de 1Hz de alta precisión |

## Instalación rápida

El repositorio contiene `config.sh`, un script Bash idempotente que aplica la configuración descrita abajo. Usa el código con precaución: léelo antes de ejecutarlo como root.

```bash
git clone https://github.com/fpalero/rpi-stramtum.git
cd rpi-stramtum
chmod +x config.sh
sudo ./config.sh
```

Reinicia cuando el script lo pida, para que los cambios del puerto serie y del overlay PPS surtan efecto.

## Configuración manual

### 1. Activar el puerto serie y PPS

Activa el hardware UART y desactiva la consola serie, para que `/dev/serial0` quede libre para los datos NMEA:

```bash
sudo raspi-config nonint do_serial_hw 0
sudo raspi-config nonint do_serial_cons 1
```

Añade el overlay PPS a `/boot/firmware/config.txt`:

```ini
dtoverlay=pps-gpio,gpiopin=18
```

Reinicia y comprueba que los dispositivos existen:

```bash
ls -l /dev/serial0 /dev/pps0
```

### 2. Instalar el software

```bash
sudo apt update
sudo apt install -y gpsd gpsd-clients pps-tools chrony
```

### 3. Configurar gpsd

Define los dispositivos en `/etc/default/gpsd`. `gpsd` lee NMEA de `/dev/serial0` y PPS de `/dev/pps0`, y escucha en el puerto 2947:

```ini
START_DAEMON="true"
USBAUTO="false"
DEVICES="/dev/serial0 /dev/pps0"
GPSD_OPTIONS="-n -G"
OPTIONS="-n -G"
```

Para que `gpsd` escuche en red, el script escribe `/etc/systemd/system/gpsd.socket.d/listen.conf`:

```ini
[Socket]
ListenStream=
ListenStream=/run/gpsd.sock
ListenStream=[::]:2947
BindIPv6Only=both
```

Después recarga systemd y activa y reinicia los servicios:

```bash
sudo systemctl daemon-reload
sudo systemctl enable gpsd.socket chrony
sudo systemctl restart gpsd.socket gpsd chrony
```

### 4. Configurar chrony

Añade los relojes de referencia GPS a `/etc/chrony/chrony.conf`. El reloj SHM 0 lleva la hora NMEA de `gpsd` y está marcado `noselect`, así que solo etiqueta los pulsos PPS; el reloj PPS, bloqueado al NMEA, es la fuente precisa:

```ini
# Stratum 1 GPS + PPS
refclock SHM 0 offset 0.5 delay 0.2 refid NMEA noselect
refclock PPS /dev/pps0 lock NMEA refid GPS precision 1e-7
allow 192.168.0.0/16
```

La línea `allow 192.168.0.0/16` permite que las máquinas de la red local consulten este servidor NTP; ajusta la subred si tu red usa otro rango.

Reinicia chrony para aplicar el cambio:

```bash
sudo systemctl restart chrony
```

## Verificación

Comprueba que el receptor tiene fijación y que `gpsd` lo lee:

```bash
cgps
```

Comprueba que llegan pulsos PPS por GPIO 18:

```bash
sudo ppstest /dev/pps0
```

Comprueba que chrony usa los relojes GPS/PPS y los sigue:

```bash
chronyc sources -v
chronyc tracking
```

Si algo no funciona, sigue el registro de `gpsd`:

```bash
journalctl -u gpsd
```

## Autor

Fernando Palero Molina — [fpalero.cc](https://fpalero.cc)
