# Highwater

A turn-based naval strategy game on a hex map, built in [Godot 4](https://godotengine.org/). You run a small harbor against two rival leaders who remember how you fight and trade.

Highwater was built with Grok Build and Grok Bot.

## Screenshots

![The map around Saltmere](docs/screenshots/01_map.png)

![A selected Levy with move and attack highlights](docs/screenshots/02_selected.png)

![Attack preview](docs/screenshots/03_attack_preview.png)

![City orders at Saltmere](docs/screenshots/04_city.png)

## Play from source

1. Install [Godot 4.3](https://godotengine.org/download). Use the Compatibility (OpenGL) renderer.
2. Open this folder in the Godot editor, or run:

```bash
godot --path .
```

Choose **New Short Match**. Click one of your units, then a lit hex to move or a red hex to attack. Click a city to set its order. An empty order grows the city. **Tech** picks the current study. **Rivals** shows trust, grudge, and what they remember. **End Turn** gives the round to the rivals. Press **H** or the **?** button for How to play.

## Export a build

Install the Godot 4.3 export templates first. Then:

```bash
mkdir -p exports/linux exports/win exports/web
godot --headless --path . --export-release "Linux" exports/linux/Highwater.x86_64
godot --headless --path . --export-release "Windows Desktop" exports/win/Highwater.exe
godot --headless --path . --export-release "Web" exports/web/index.html
```

Run the Linux binary from `exports/linux` (`chmod +x Highwater.x86_64`; the `.pck` is written next to it). The Windows pack is embedded in the `.exe`. Serve the `exports/web` folder over HTTP and open `index.html` (thread support is off, so the page does not need cross-origin isolation headers).

## Headless autoplay

```bash
godot --headless --path . --script res://scripts/tests/autoplay.gd
```

A passing run prints `AUTOPLAY OK`.

## Screenshot mode

```bash
godot --path . --rendering-driver opengl3 -- --shot=./shots
```

## License

Code is under the [MIT License](LICENSE), copyright Alan McKenzie 2026. Art in `assets/` is dedicated to the public domain under [CC0 1.0](CREDITS.md).
