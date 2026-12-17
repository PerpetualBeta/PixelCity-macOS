# Pixel City

A faithful macOS port of **PixelCity**, the procedural night-city screensaver the late Shamus Young wrote for Windows in 2009. A city builds itself tower by tower, with lit windows, rooftop company signs, searchlights and traffic, and a camera flies it through one of eight behaviours, from a slow drift over the skyline to a glide down the streets. Every two minutes the city fades out and a new one builds itself. There are no asset files anywhere: the textures are generated at runtime, exactly as in the original.

<img src="assets/screenshot.png" width="2584" alt="A street canyon in the ported city: rows of traffic lights run between towers of lit windows, company signs on the rooftops, the distant skyline beyond." />

## Requirements

- macOS 14 (Sonoma) or later
- Universal binary (Apple Silicon and Intel)

## Installation

Download `PixelCity.pkg` from the [latest release](https://github.com/PerpetualBeta/PixelCity-macOS/releases/latest) and double-click it. The installer drops `PixelCity.saver` into `/Library/Screen Savers/` (system-wide).

Or install it with [Homebrew](https://brew.sh). Note that the cask places `PixelCity.saver` in your own `~/Library/Screen Savers` rather than system-wide:

```sh
brew install --cask perpetualbeta/jorvik/pixelcity
```

Every release also carries `PixelCity.zip`, holding the same signed and notarised `PixelCity.saver`. That is what the cask fetches. You can take it directly and drop the saver into `~/Library/Screen Savers` yourself, but the `.pkg` is the better route for a browser download: the installer is a trusted system process, so its output arrives without the quarantine flag a downloaded archive carries with it.

Then: **System Settings → Screen Saver → PixelCity**.

To uninstall: System Settings → Screen Saver → pick anything else, then `sudo rm -rf "/Library/Screen Savers/PixelCity.saver"`.

## What You'll See

Each run begins with the city building: a progress ring over the dark, the engine's version line in the corner, then the fade-in over a finished skyline. The camera then flies. Eight behaviours cycle through the run, from the wide skyline drift to street level; `B` steps them in the app build. The streets carry rows of traffic lights, the rooftops carry company names in the original's seven font families, and the bloom effect halos every light the way the 2009 original did.

Keys, in the dev harness:

In the engine host, a keypress ends the saver as usual and the module never sees it. The legacy host implements no event delivery, and the ScreenSaverView header documents no event methods, so the map runs only where the app's own window is key: the dev harness and the app build.

| Key | Does |
|---|---|
| `F1` | The help overlay, as in the original |
| Arrows, Page Up/Down | Fly the camera |
| Mouse drag | Look and fly |
| `F5` | Reset the camera |
| `R` | A fresh city, now |
| `E` | Cycle the render effects |
| `G` | Fog on/off |
| `F` | The frame-rate counter |
| `W`, `L`, `T` | Wireframe, letterbox, flat shading |

## The options sheet

The Windows original never had a settings UI (its Options button did nothing, and `F1` was the whole interface), so the options sheet is an extension, not a port of one. Reach it from the saver's preview: an Effect popup over the five named effects (None, Bloom, Bloom radial, Color cycle, Glass city), a Fog checkbox and a Show frame rate checkbox.

The engine host is sandboxed, so the saver's own store is seeded once on first run with the shipped look (bloom on, fog off, as Shamus shipped it), and after that your choices drive the render verbatim.

## Provenance

- Original series: *Procedural City* on Twentysided Tale, [Part 1: Introduction](http://www.shamusyoung.com/twentysidedtale/?p=2940) (April 2009) through [Part 13, "Release" of Program and Source](http://www.shamusyoung.com/twentysidedtale/?p=3237) (May 2009).
- Original release: PixelCity v1.0, a Windows screensaver on Google Code. The project page declared GNU GPL v3.
- Upstream source: [skeeto/pixelcity](https://github.com/skeeto/pixelcity), Christopher Wellons' same-day GitHub mirror of Shamus's SVN repository. The full commit history is preserved in this repository.
- Oracle: the original v1.0 Windows binary, recovered from the Wayback Machine, compared against the port at source, binary and visual level during the port's build.
- The engine still prints the original's version line, `v1.0.010`, while the city builds; that string describes the engine, which is upstream's. The macOS port's own numbering starts at `1.0.0` with this release.

## License

GNU GPL v3. See [LICENSE.txt](LICENSE.txt). This work is a derivative of PixelCity by Shamus Young and stays under the original license; the repository is the corresponding source. It is a one-app departure from the estate's license-free convention: the original's license follows the code.

## Updates

There is no in-app updater. macOS screensavers don't have the right lifecycle for Sparkle (no persistent process, no menu to host a "Check for Updates" command).

Watch the [Releases page](https://github.com/PerpetualBeta/PixelCity-macOS/releases) or the [Jorvik Software](https://jorviksoftware.cc/) blog for new versions. Installed from the tap, `brew upgrade --cask pixelcity` does update it.

## Building from Source

The `Makefile` does double duty: dev-iteration targets for fast local work, plus the shared Jorvik `release.mk` (in the [`jorvik-release`](https://github.com/PerpetualBeta/jorvik-release) sibling repo) for full sign/notarise/package release builds. GNU Make 4+ is required (`brew install make` installs it as `gmake`; macOS bundles 3.81 which lacks the `.ONESHELL` and `.SHELLFLAGS` directives `release.mk` uses).

```bash
brew install make
git clone https://github.com/PerpetualBeta/jorvik-release.git
git clone https://github.com/PerpetualBeta/PixelCity-macOS.git
cd PixelCity-macOS
make              # the dev harness: build/pixelcity, auto camera flying
make saver        # the signed dev saver: build/PixelCity.saver
make harness      # hosts the saver view in a plain NSWindow (the engine won't run from a terminal)
gmake release     # signed, notarised, stapled: .build/PixelCity.pkg and .build/PixelCity.zip
```

The icon is generated, not drawn by hand: `uv run --with pillow --with numpy python tools/gen_icon.py` writes the iconset behind `AppIcon.icns` and `assets/icon.png`.

## Known gaps

- Multi-display: the port inherits the original's single-renderer limitation, one GL context bound to the last view. Deferred until a multi-display desk again (January 2027).

---

Pixel City is provided by [Jorvik Software](https://jorviksoftware.cc/). If you find it useful, consider [buying me a coffee](https://jorviksoftware.cc/donate).
