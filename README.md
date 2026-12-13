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

Port in progress. The Windows platform layer (windowing, OpenGL context creation, GDI fonts, timers) is being replaced with macOS equivalents. The simulation and rendering core stays as close to the original as possible.
