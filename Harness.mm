/*-----------------------------------------------------------------------------

  Harness.mm

  2026 macOS port, Jorvik Software.

  Local test harness for the .saver build (make harness). ScreenSaverEngine
  refuses to run from a terminal - measured on this stack, macOS 27: it
  SIGKILLs with "Launch Constraint Violation" even with no module at all -
  so the saver view is instantiated in a plain NSWindow instead, the same
  way Reverie's test app drives its engine. The engine sees exactly what
  ScreenSaverEngine would see: the SCREENSAVER build of every source file,
  PixelCitySaverView's init and animateOneFrame.

  This file compiles only with -DHARNESS=1; the .saver and app builds
  never see it.

 -----------------------------------------------------------------------------*/

#if HARNESS

#import <Cocoa/Cocoa.h>
#import <ScreenSaver/ScreenSaver.h>

@interface PixelCitySaverView : ScreenSaverView
@end

int main (int argc, const char* argv[])
{
  @autoreleasepool {
    NSApplication* app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];

    // Minimal menu so Cmd+Q works.
    NSMenu* mainMenu = [[NSMenu alloc] init];
    NSMenuItem* appItem = [[NSMenuItem alloc] init];
    [mainMenu addItem:appItem];
    NSMenu* appMenu = [[NSMenu alloc] init];
    [appItem setSubmenu:appMenu];
    [appMenu addItemWithTitle:@"Quit PixelCity Harness" action:@selector(terminate:) keyEquivalent:@"q"];
    app.mainMenu = mainMenu;

    // Frame size mirrors what ScreenSaverEngine hands the view: the full
    // screen (2560x1440 points here). The 1024x768 dev frame made the
    // bloom stretch look nothing like the engine's fullscreen case.
    // Placed at the menu bar edge, NOT centered: [win center] cascaded
    // the window to 795,184, and macOS clamped it to 1765x1256 against
    // the screen edge - every "fullscreen" probe run was quietly a
    // 3530x2512-pixel window, not the engine's 5120x2880.
    NSRect frame = NSMakeRect (0, 25, 2560, 1415);
    NSWindow* win = [[NSWindow alloc] initWithContentRect:frame
                                               styleMask:(NSWindowStyleMaskTitled |
                                                          NSWindowStyleMaskClosable)
                                                 backing:NSBackingStoreBuffered
                                                   defer:NO];
    [win setTitle:@"PixelCity saver harness"];

    // The saver view runs AppInit itself (GL context, fonts, world),
    // exactly as ScreenSaverEngine would trigger it.
    PixelCitySaverView* view = [[PixelCitySaverView alloc] initWithFrame:frame isPreview:NO];
    [view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [win setContentView:view];
    [win makeKeyAndOrderFront:nil];
    [win makeFirstResponder:view];

    [view startAnimation];
    [app activateIgnoringOtherApps:YES];
    [app run];
  }
  return 0;
}

#endif  // HARNESS