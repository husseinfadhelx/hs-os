# Kiosk screen (postmarketOS attempt)

Static page for the phone's screen, served by the web server on the device.

- `index.html`, `style.css`, `script.js`: the page. It reads `data.json` every 3 s.
- `backend.sh`: loop that writes RAM, storage, uptime and IP to `/var/www/localhost/htdocs/data.json`.

Run it on the device: copy the four files to `/var/www/localhost/htdocs/`, start the web server, then run `backend.sh` in the background.

Try it on a PC: put a sample `data.json` next to `index.html` and run `python3 -m http.server`.

![Settings tab](../docs/screenshots/kiosk-settings.webp)
