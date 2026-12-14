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
#include <cstring>

#include "ConfigureSheet.h"

@interface PixelCitySaverView : ScreenSaverView
@end

int main (int argc, const char* argv[])
{
  @autoreleasepool {
    NSApplication* app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];

    // --configure shows the options sheet as a standalone key window so
    // its layout can be inspected outside the engine (the engine only
    // presents it through the options button). --selftest-done fires the
    // Done action once, exercising the INI write path without a click.
    if (argc > 1 && strcmp (argv[1], "--configure") == 0) {
      // Minimal menu so Cmd+Q works in the standalone case too.
      NSMenu* mainMenu = [[NSMenu alloc] init];
      NSMenuItem* appItem = [[NSMenuItem alloc] init];
      [mainMenu addItem:appItem];
      NSMenu* appMenu = [[NSMenu alloc] init];
      [appItem setSubmenu:appMenu];
      [appMenu addItemWithTitle:@"Quit Harness"
                         action:@selector(terminate:) keyEquivalent:@"q"];
      app.mainMenu = mainMenu;
      PixelCityConfigureController* controller =
          [[PixelCityConfigureController alloc] init];
      if (argc > 2 && strcmp (argv[2], "--png") == 0) {
        // Offscreen render for layout inspection. Writes
        // build/sheet-preview.pdf (run from the repo root); the shell
        // rasterises it to PNG with sips. Headless render:
        // dataWithPDFInsideRect draws the view tree through the normal
        // pipeline with no window-server buffer (cacheDisplayInRect on
        // a never-shown window composites nothing - measured: black
        // PNG - and CGWindowListCreateImage is obsoleted in the macOS
        // 27 SDK).
        NSView* cv = [[controller sheet] contentView];
        NSSize size = [cv fittingSize];
        [cv setFrameSize:size];
        [cv layoutSubtreeIfNeeded];
        NSRect rect = NSMakeRect (0, 0, size.width, size.height);
        // The PNG keeps the transparent base; the shell flattens it
        // onto white (magick -background white -flatten).
        NSBitmapImageRep* rep = [cv bitmapImageRepForCachingDisplayInRect:rect];
        [cv cacheDisplayInRect:rect toBitmapImageRep:rep];
        [[rep representationUsingType:NSBitmapImageFileTypePNG
                           properties:@{}]
            writeToFile:[NSString stringWithUTF8String:"build/sheet-preview.png"]
                                 atomically:YES];
        [app terminate:nil];
        return 0;
      }
      [controller showStandalone];
      if (argc > 2 && strcmp (argv[2], "--selftest-done") == 0) {
        [controller done:nil];
        [app terminate:nil];
        return 0;
      }
      if (argc > 2 && strcmp (argv[2], "--selftest-sheet") == 0) {
        // Reproduce the engine's presentation (decoded from
        // legacyScreenSaver: [moduleView.window beginSheet:configureSheet
        // completionHandler:...]) and prove the Done button ends the
        // session: the completion handler must fire and the sheet must
        // hide. Headless: performClick sends the action directly, no
        // event queue needed.
        NSWindow* host = [[NSWindow alloc]
            initWithContentRect:NSMakeRect (100, 100, 400, 300)
                      styleMask:NSWindowStyleMaskTitled
                        backing:NSBackingStoreBuffered defer:NO];
        __block BOOL completed = NO;
        [host beginSheet:[controller sheet]
         completionHandler:^(NSModalResponse r) {
           completed = YES;
           NSLog (@"sheettest: completion fired, code=%ld", (long)r);
         }];
        NSDate* t1 = [NSDate dateWithTimeIntervalSinceNow:0.5];
        while ([t1 timeIntervalSinceNow] > 0) {
          NSEvent* e = [app nextEventMatchingMask:NSEventMaskAny
                                        untilDate:[NSDate distantPast]
                                           inMode:NSDefaultRunLoopMode
                                          dequeue:YES];
          if (e)
            [app sendEvent:e];
        }
        // find the Done button: iterative walk of the view tree
        NSButton* done = nil;
        NSMutableArray* queue =
            [NSMutableArray arrayWithObject:[[controller sheet] contentView]];
        while (queue.count) {
          NSView* v = queue.firstObject;
          [queue removeObjectAtIndex:0];
          if ([v isKindOfClass:[NSButton class]] &&
              [[(NSButton*)v title] isEqualToString:@"Done"])
            done = (NSButton*)v;
          [queue addObjectsFromArray:v.subviews];
        }
        if (!done) {
          NSLog (@"sheettest: FAIL - no Done button found");
          [app terminate:nil];
          return 1;
        }
        [done performClick:nil];
        NSDate* t2 = [NSDate dateWithTimeIntervalSinceNow:0.5];
        while ([t2 timeIntervalSinceNow] > 0) {
          NSEvent* e = [app nextEventMatchingMask:NSEventMaskAny
                                        untilDate:[NSDate distantPast]
                                           inMode:NSDefaultRunLoopMode
                                          dequeue:YES];
          if (e)
            [app sendEvent:e];
        }
        NSLog (@"sheettest: completed=%d sheetVisible=%d",
               completed, [[controller sheet] isVisible]);
        [app terminate:nil];
        return completed && ![[controller sheet] isVisible] ? 0 : 1;
      }
      [app activateIgnoringOtherApps:YES];
      [app run];
      return 0;
    }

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