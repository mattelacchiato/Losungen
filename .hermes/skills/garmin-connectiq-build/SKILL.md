---
name: garmin-connectiq-build
description: Use when building/testing Garmin Connect IQ apps on Linux.
version: 2
author: hermes-agent
license: MIT
metadata:
  hermes:
    tags: [garmin, connectiq, build, simulator]
---

# Garmin Connect IQ bauen & im Simulator testen

> **Repo-Skill — Installation auf einem neuen Linux-Host:** diesen Ordner
> (`.hermes/skills/garmin-connectiq-build/`) in das Profil-Skills-Verzeichnis
> verlinken: `ln -s "$PWD/.hermes/skills/garmin-connectiq-build" ~/.hermes/skills/`.
> Der Simulator-Teil braucht Docker, Xvfb (`xvfb`), ImageMagick (`xwd`/`convert`),
> `xdotool`, `openbox` und einen laufenden Docker-Daemon.


## When to Use
- Ein Projekt enthält `manifest.xml` + `monkey.jungle` (z. B. `/home/mb/workspace/Losungen/garmin`).
- „Emulator-Tests“ bedeuten hier den **Connect IQ SDK-Simulator** — kein Android/emulator/adb. Das Projekt-Skript `run-sim.sh` ist macOS-only; unter Linux nur den Compile-Block daraus wiederverwenden.
- Nicht verwechseln mit `laufcoach-garmin-setup` (Garmin-Sync-Server, keine App-Entwicklung).

## Voraussetzungen prüfen (vor dem ersten Build)
1. SDK: `<projekt>/.ciq-sdk/bin/monkeyc`. Fehlt es, bootstrap nach `references/linux-simulator-setup.md` (SDK-Zip ~200 MB, Gerätedefinitionen, Fonts).
2. Developer-Key: `developer_key.der` im Projektroot (gitignored). Muss **4096 Bit RSA in PKCS#8-DER** sein:
   ```sh
   openssl genrsa -out /tmp/devkey.pem 4096 && openssl pkcs8 -topk8 -inform PEM -outform DER -in /tmp/devkey.pem -out developer_key.der -nocrypt
   ```
   - **Niemals** 2048 Bit oder rohes PKCS#1-DER (`openssl rsa -outform DER`) bauen — beides erzeugt die Simulator-Fehlermeldung „Signature check failed on file“, ohne dass der Build meckert.
   - Lokal generierte Keys sind Test-Keys: Simulator akzeptiert sie, Store/echte Uhr braucht den echten Key des Nutzers (Mac).
3. Fonts: `~/.Garmin/ConnectIQ/Fonts/` muss TTFs enthalten. Gerätedefinitionen ohne Fonts rendern die App beim ersten Text-Aufruf mit VM-Segfault — der Glance (liest nur Strings) kann trotzdem laufen und täuscht darüber hinweg.

## Bauen
1. `garmin/source/BuildVersion.mc` mit Build-Stempel überschreiben (Format siehe `run-sim.sh`; Datei ist gitignored).
2. Compile:
   ```sh
   .ciq-sdk/bin/monkeyc -o bin/<app>-<device>.prg -f garmin/monkey.jungle -y developer_key.der -d fr955 -w
   ```
   `BUILD SUCCESSFUL` + nur JSON-Größen-WARNINGS = ok. „Invalid device id“-Warnings bedeuten: Gerätedefinition fehlt in `~/.Garmin/ConnectIQ/Devices`.

### Minimal-Test-App (VM-Isolation)
Wenn unklar ist, ob ein Fehler an der App oder am Simulator-Setup liegt: Hallo-Welt-App mit gleichem Key/Device bauen und laden. Pitfalls der Jungle-Syntax:
- `project.manifest = /abs/path/manifest.xml` und `base.sourcePath = /abs/path/source` (absolut, ohne Anführungszeichen; `base.workspaceName = "x"` ist ein Syntaxfehler).
- Manifest braucht `launcherIcon="@Drawables.LauncherIcon"` + `resources/drawables/drawables.xml` mit `<bitmap id="LauncherIcon" .../>` und `name="@Strings.AppName"` + String-Ressource `AppName` — sonst lehnt monkeyc ab.

## Simulator (Linux: nur im Docker-Container)
- **Niemals** den Linux-Simulator nativ auf Debian 13 starten — der Simulator linkt FreeType statisch und kollidiert über Symbol-Interposition mit System-Freetype 2.13 → SIGSEGV in `TT_New_Context` beim Text-Rendering. Getestete Umgebung: **Ubuntu-22.04-Container** (Image `ciq-sim:9.3.0`, Dockerfile + Bootstrap in `references/linux-simulator-setup.md`).
- Reihenfolge: Container starten (X-Socket + Workspace mounten) → Simulator starten → `monkeydo <prg> <device>` (mit `timeout` aufrufen — es hängt gelegentlich nach erfolgreichem Push).
- Screenshot-Verifikation: `DISPLAY=:77 xwd -root | convert xwd:- out.png` + vision_analyze.

### Interaktion im headless Display
- Ohne Window-Manager funktionieren wx-Menüs und Fensterfokus nicht — `openbox` auf dem Xvfb-Display starten.
- Tasten an die App: `xdotool windowfocus <win>` setzen, dann `xdotool key Return|Down|Up` (Pointer über dem Fenster halten). Simulierte Uhr-Tasten: Klick auf die Skin-Buttons per Koordinate (aus vergrößertem Screenshot-Crop vermessen).
- **Vision-Fehlerrisiko:** Bildmodelle erfinden Details in kleinen Statusleisten-Texten (z. B. „x=… y=…“-Mauskoordinaten, die es im Simulator gar nicht gibt). Nur behaupten, was ein enger Crop tatsächlich zeigt; kritische Farbabfragen (gelb = Hauptansicht, weiß = Glance) über Crop belegen.

## Jahresdaten aktualisieren (Losungen)
- `tools/update-losungen.sh [jahr]` (ohne Argument = kommendes Jahr): lädt die XML-Zip von losungen.de, behält das Vorjahres-Archiv (Damit der Rest des laufenden Jahres gebündelt bleibt), löscht ältere Archive und regeneriert `garmin/resources/jsondata/` + `LosungIndex.mc` mit `--filter-past` — die committeten Daten decken immer „heute bis Ende des neuesten Jahres" ab. convert.py verarbeitet mehrere Jahre (ein XML pro Jahr, Dubletten werden abgelehnt).
- SSL-Falle (yoga, Debian 13): www.losungen.de sendet nur das Leaf-Zertifikat; Kette läuft über Intermediate `YR1` → Root `ISRG Root YR`, und Root YR fehlt im lokalen ca-certificates-Bundle. Fix ohne System-Änderung: Intermediate (`http://yr1.i.lencr.org/`) und Root (`http://yr.i.lencr.org/`, beide DER) laden, mit `/usr/share/ca-certificates/mozilla/ISRG_Root_X1.crt` (cross-signiert Root YR) zu einem Bundle zusammenlegen und das Skript mit `SSL_CERT_FILE=<bundle>` starten (curl zusätzlich mit `--cacert <bundle>`).

## Touch-/Drag-API-Fallen
- `WatchUi` kennt nur `DRAG_TYPE_START/CONTINUE/STOP` — ein `DRAG_TYPE_CANCEL` existiert nicht (monkeyc: „Undefined symbol“).
- **Halbe-Bildschirm-Sprung beim Abheben eines Drag ist i. d. R. die Wisch-Klassifizierung, kein Sensor-Jitter:** `BehaviorDelegate` mappt Wische-Gesten auf `onNextPage`/`onPreviousPage` (Wisch auf = `onNextPage`, Wisch ab = `onPreviousPage`, fr955/fenix) — das feuert beim Abheben des Drag, und `onSwipe: return true` unterdrückt es NICHT (Garmin-Forum: „page behaviors also fire for swipes — and they fire first“). Fix: Delegate auf `InputDelegate` umstellen (kein Verhaltens-Mapping), Tasten selbst in `onKey` behandeln (KEY_UP/DOWN/ENTER), Tap in `onTap` (nur `CLICK_TYPE_TAP`), Wische konsumieren in `onSwipe`. Super-Konstruktor dann `InputDelegate.initialize()`.
- Sekundär: das letzte 1–3 `DRAG_TYPE_CONTINUE` vor dem Abheben können ungenaue Koordinaten tragen (Kontaktfläche kollabiert). Dagegen genügt es, das allerletzte Delta zurückzuhalten und beim STOP zu verwerfen (ein Event Verzögerung, unsichtbar). Mehrere Deltas rückzurollen (letzte 3–4) erzeugt beim Loslassen eine sichtbare Ruckbewegung entgegen der Ziehrichtung — nicht tun. Siehe `LosungDelegate.mc` dieses Repos.

## Bekannte Grenze: Glance-Apps
- Apps mit `getGlanceView()` bleiben im Simulator im Glance stehen; der START-Druck startet die App-Hauptansicht unter Xvfb nicht zuverlässig (Environment-Quirk der Input-Injektion, **kein App-Bug** — der Glance selbst läuft und die Datenpipeline funktioniert).
- Zum Testen der Hauptansicht eine temporäre Variante ohne `getGlanceView()` bauen (`source/LosungApp.mc` um die Methode kürzen, nach `/tmp/` kopieren, eigenes prg). Original-Source im Repo nie antasten.
- **App-Zukunftstest ohne Systemzeit-Änderung:** `faketime` (LD_PRELOAD) lässt den Simulator sofort mit exit 255 sterben — nicht verwendbar. Stattdessen Debug-Variante in `bin/debug/` (gitignored): kompletten `garmin/source/*.mc` kopieren, in `LosungData.mc` das Datum fixieren (`var now = {:year => 2027, :month => 1, :day => 15};` + Zugriff per `now[:year]` — **Symbol-Keys, keine String-Keys, kein Punkt-Zugriff auf Dictionaries**; String-Keys liefern null → Unhandled Exception), `monkey.jungle` mit absoluten Host-Pfaden (`project.manifest`/`base.resourcePath`/`base.sourcePath`) anlegen.
- **Simulator startet nicht (exit 255, leeres Log):** der `sleep infinity`-PID-1-Container reaped keine Zombies; nach längerer Laufzeit startet der Simulator nicht mehr. Fix: `docker restart ciq-sim` (Container-Filesystem mit Devices/Fonts bleibt erhalten), dann Simulator neu starten.

## Aufräumen
```sh
docker rm -f ciq-sim          # Simulator-Container
pkill -x openbox; pkill Xvfb  # nur die fürs Test-Display gestarteten Prozesse (:77)
```
Core-Dumps alter Simulator-Crashes liegen als `core.NNNN` im Projektroot — löschen, nicht committen.