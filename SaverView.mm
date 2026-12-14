/*-----------------------------------------------------------------------------

  SaverView.mm

  2026 macOS port, Jorvik Software.

  The .saver build's entry point: a ScreenSaverView that drives the
  engine's AppUpdate on each animation frame. The Windows original was
  one .scr whose ScreenSaverProc served as both the preview and the
  full-screen saver; here ScreenSaverView plays the same role, and the
  engine's SCREENSAVER paths (time-driven camera behaviors, forced auto
  camera, RESET_INTERVAL rebuilds, fade transitions) do the rest.

  The options sheet lives in ConfigureSheet.mm; ScreenSaverView presents
  it through hasConfigureSheet/configureSheet. The engine reads the same
  INI the sheet writes, from the container's own home.

  The app build compiles this file to nothing; see Win.h's SCREENSAVER
  define and the Makefile's saver target (-DSCREENSAVER=1).

 -----------------------------------------------------------------------------*/

#if SCREENSAVER

#import <Cocoa/Cocoa.h>
#import <ScreenSaver/ScreenSaver.h>
#include <pthread/qos.h>

#include "Win.h"
#include "ConfigureSheet.h"

void AppInit (void);
void WinFrame (void);
void WinAttachView (void* view);

@interface PixelCitySaverView : ScreenSaverView
{
  PixelCityConfigureController* _configure;
}
@end

@implementation PixelCitySaverView

- (instancetype)initWithFrame:(NSRect)frameRect isPreview:(BOOL)isPreview
{
  self = [super initWithFrame:frameRect isPreview:isPreview];
  if (self) {
    // Attach before AppInit: RenderInit creates the GL context and the
    // font display lists, and both bind to the attached view. The
    // preview window runs the engine too, exactly as the original's
    // Windows preview ran the full saver.
    WinAttachView ((__bridge void*)self);
    WinSetSize ((int)frameRect.size.width, (int)frameRect.size.height);
    // Port decision, 2026-12-14: raise this thread's QoS to
    // user-interactive. Measured: the engine host is an XPC appex, and
    // frame logs from inside it show the steady cadence clean but
    // episodic one-beat slips (25-30 ms frames) that a scheduling-
    // sensitive thread would suffer first. The animation thread is the
    // thing on screen; it should never wait behind background work.
    pthread_set_qos_class_self_np (QOS_CLASS_USER_INTERACTIVE, 0);
    // Driver cadence, measured 2026-12-14: a 1/60 driver beat-frequency-
    // locks against the engine's own 60 Hz pacing in WinFrame - the next
    // callback lands right at the frame's end, and any processing overrun
    // makes it slip a whole beat, presenting as judder (measured: periods
    // mixing 16.7 ms with 33 ms across camera phases). The engine paces
    // itself to the grid inside WinFrame; the driver only has to keep up,
    // never match it, so run it 4x faster and let the deadline logic own
    // the cadence. ScreenSaverEngine honours animationTimeInterval too.
    self.animationTimeInterval = 1.0 / 240.0;
    AppInit ();
  }
  return self;
}

- (void)animateOneFrame
{
  WinFrame ();
}

- (void)stopAnimation
{
  [super stopAnimation];
}

// Extension, not faithfulness: the Windows original had no settings UI
// at all (its release post says the settings button "will do nothing").
// Jonathan asked for a sheet on 2026-12-14; it writes the container's
// INI through the same paths the engine reads.
- (BOOL)hasConfigureSheet
{
  return YES;
}

- (NSWindow*)configureSheet
{
  if (!_configure)
    _configure = [[PixelCityConfigureController alloc] init];
  return [_configure sheet];
}

@end

#endif  // SCREENSAVER