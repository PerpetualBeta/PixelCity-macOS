# Pixel City, macOS port

A faithful macOS port of **PixelCity**, the procedural nighttime city screensaver originally written by **Shamus Young** in 2009 for Windows.

## Provenance

- Original series: *Procedural City* on Twentysided Tale, [Part 1: Introduction](http://www.shamusyoung.com/twentysidedtale/?p=2940) (April 2009) through [Part 13, "Release" of Program and Source](http://www.shamusyoung.com/twentysidedtale/?p=3237) (May 2009).
- Original release: PixelCity v1.0, a Windows screensaver on Google Code. The project page declared GNU GPL v3.
- Upstream source: [skeeto/pixelcity](https://github.com/skeeto/pixelcity), Christopher Wellons' same-day GitHub mirror of Shamus's SVN repository. The full commit history is preserved in this repository.
- macOS port: Jonathan Hollin, Jorvik Software, December 2026.

## License

GNU GPL v3. See [LICENSE.txt](LICENSE.txt). This work is a derivative of PixelCity by Shamus Young and stays under the original license.

## Status

The port is complete through the screensaver. The Windows platform layer (windowing, OpenGL context creation, GDI fonts, timers) has been replaced with a macOS shim, and the simulation and rendering core stays as close to the original as possible. On top of the faithful core the port adds two macOS-native pieces:

- A `.saver` wrapper: `PixelCity.saver`, principal class `PixelCitySaverView`, signed with a Developer ID and the hardened runtime (ScreenSaverEngine kills ad-hoc signed modules).
- An options sheet (effect picker, fog, frame-rate toggle) reached from the saver's Options button. The Windows original never had a settings UI, so this is an extension, not a port of one.

## Building

- `make` builds the app (`build/pixelcity`).
- `make saver` builds the signed screensaver (`build/PixelCity.saver`); install it to `~/Library/Screen Savers`.
- `make harness` builds a local test harness that hosts the saver view in a plain window, since ScreenSaverEngine refuses to run from a terminal.

## Known gaps

- Multi-display: the port inherits the original's single-renderer limitation. Deferred until Jonathan is back at a multi-display desk (January 2027).
