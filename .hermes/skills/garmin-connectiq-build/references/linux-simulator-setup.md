# Bootstrap: Connect IQ SDK + Simulator unter Linux (yoga)

Gesamtreihenfolge für einen frischen Host: SDK laden → Gerätedefinitionen + Fonts laden → Key erzeugen → bauen → Simulator-Container starten → App laden.

## 1. SDK laden (kein Login nötig)

Versionen stehen in `https://developer.garmin.com/downloads/connect-iq/sdks/sdks.json` (letzter Eintrag = aktuell):

```sh
mkdir -p <projekt>/.ciq-sdk && cd <projekt>/.ciq-sdk
curl -s "https://developer.garmin.com/downloads/connect-iq/sdks/sdks.json"   # Dateinamen auslesen
curl -L -o sdk.zip "https://developer.garmin.com/downloads/connect-iq/sdks/<name aus json>" && unzip -q sdk.zip
```

## 2. Gerätedefinitionen + Fonts

Garmins Geräte-API (`api.gcs.garmin.com/ciq-product-onboarding/...`) verlangt Bearer-Auth. Zwei Wege:

**Weg A — ohne Login (Gerätedefinitionen, keine Fonts):** gebündeltes Archiv aus dem GitHub-Action-Projekt `DuckSoft/setup-connectiq-actions` (alle 166 Geräte, ~99 MB; Einträge haben `./`-Präfix beim tar-Entpacken):
```sh
curl -L -o /tmp/devices.tar.gz https://raw.githubusercontent.com/DuckSoft/setup-connectiq-actions/main/devices.tar.gz
mkdir -p ~/.Garmin/ConnectIQ/Devices && tar xzf /tmp/devices.tar.gz -C ~/.Garmin/ConnectIQ/Devices
```

**Weg B — mit Login (nötig für Fonts):** CLI `lindell/connect-iq-sdk-manager-cli` (Go-Binary von GitHub Releases, ins SDK-bin legen):
```sh
connect-iq-sdk-manager agreement accept
connect-iq-sdk-manager login          # startet lokalen Mini-Server auf localhost:<PORT>
connect-iq-sdk-manager device download -d fr955 --include-fonts
```
Login von einem anderen Rechner: der SSO-Redirect geht auf `localhost:<PORT>` zurück — SSH-Tunnel mit **demselben Port beide Richtungen** bauen (`ssh -L PORT:localhost:PORT mb@yoga`), dann `http://localhost:PORT/login` im Browser öffnen. Die „Connection refused“-Meldung im SSH-Client nach erfolgreichem Login ist harmlos (Browser-Nachanfrage nach Server-Shutdown).

Ergebnis: Definitionen in `~/.Garmin/ConnectIQ/Devices/<device>/` (compiler.json, simulator.json, Icons), Fonts in `~/.Garmin/ConnectIQ/Fonts/` (90+ TTFs). Beide Verzeichnisse brauchen der Simulator; der Compiler nur `Devices`.

## 3. Developer-Key

4096 Bit, PKCS#8-DER (siehe SKILL.md — falsches Format = „Signature check failed“ erst zur Laufzeit im Simulator).

## 4. Simulator im Docker-Container (Ubuntu 22.04)

`<projekt>/.ciq-sdk/Dockerfile`:
```dockerfile
FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        libgtk-3-0 libwebkit2gtk-4.0-37 libsecret-1-0 libusb-1.0-0 \
        libsm6 libice6 libxrender1 libxrandr2 libxcursor1 libxinerama1 libxi6 libxfixes3 \
        libgstreamer-plugins-bad1.0-0 libgstreamer-plugins-base1.0-0 \
        gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
        fonts-dejavu-core ca-certificates openjdk-17-jre-headless iproute2 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
```
```sh
docker build -t ciq-sim:<sdk-version> <projekt>/.ciq-sdk/
docker run -d --name ciq-sim -e DISPLAY=:77 \
  -v /tmp/.X11-unix:/tmp/.X11-unix:ro \
  -v <projekt>:/work ciq-sim:<sdk-version> sleep infinity
# Gerätedefinitionen + Fonts in den Container (HOME ist /root):
docker exec ciq-sim mkdir -p /root/.Garmin/ConnectIQ
docker cp ~/.Garmin/ConnectIQ/Devices ciq-sim:/root/.Garmin/ConnectIQ/
docker cp ~/.Garmin/ConnectIQ/Fonts  ciq-sim:/root/.Garmin/ConnectIQ/
docker exec -d ciq-sim apt-get install -y openbox   # WM für Menüs/Fokus
```

Starten und App laden:
```sh
DISPLAY=:77 Xvfb :77 -screen 0 1280x1024x24 -nolisten tcp &   # eigener Display, getrennt vom Hermes-Chrome-:99
docker exec -d -e DISPLAY=:77 ciq-sim bash -c "/work/.ciq-sdk/bin/simulator > /tmp/sim.log 2>&1"
sleep 8
docker exec -e DISPLAY=:77 ciq-sim bash -c "cd /work && timeout 60 .ciq-sdk/bin/monkeydo bin/<app>.prg fr955"
```

Diagnose: Simulator-Log im Container unter `/tmp/sim.log`; App-Fehler (Signature check u. ä.) in `/tmp/com.garmin.connectiq/GARMIN/APPS/LOGS/CIQ_LOG.YML` (im Container). Fensterbaum/Window-Id: `DISPLAY=:77 xwininfo -root -tree` (Fenstertitel enthält Gerät + Firmware-Version).
