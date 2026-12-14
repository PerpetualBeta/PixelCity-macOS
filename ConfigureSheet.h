/*-----------------------------------------------------------------------------

  ConfigureSheet.h

  2026 macOS port, Jorvik Software.

  The .saver build's options sheet. The Windows original had no settings
  UI at all - its release post says the settings button "will do nothing" -
  so this is an extension Jonathan asked for on 2026-12-14, not a missing
  piece of the port. ScreenSaverView presents the window through its
  configureSheet method; the harness can show it standalone to inspect the
  layout outside the engine.

 -----------------------------------------------------------------------------*/

#if SCREENSAVER

#import <Cocoa/Cocoa.h>

@interface PixelCityConfigureController : NSObject

// Builds once and returns the sheet window; the engine presents it.
- (NSWindow*)sheet;
// The Done action: write the INI, apply the settings to the running
// engine, close.
- (void)done:(id)sender;
// The Cancel action: close without writing.
- (void)cancel:(id)sender;
// Harness only: show the sheet as a standalone key window.
- (void)showStandalone;

@end

#endif  // SCREENSAVER