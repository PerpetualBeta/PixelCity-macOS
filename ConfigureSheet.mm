/*-----------------------------------------------------------------------------

  ConfigureSheet.mm

  2026 macOS port, Jorvik Software.

  The options sheet for the .saver build: effect picker plus the two
  look toggles (fog, frame rate), written through the same INI the engine
  reads and applied to the running engine on Done. The original had no
  settings UI; this is an extension (see ConfigureSheet.h). Compiles to
  nothing in the app build.

 -----------------------------------------------------------------------------*/

#if SCREENSAVER

#import <Cocoa/Cocoa.h>

#include "ConfigureSheet.h"
#include "glTypes.h"
#include "Ini.h"

void RenderApplySettings (void);

// The five named effects, in the SCREENSAVER enum's order (Render.cpp).
// The two debug effects stay out of the sheet: Shamus warned they could
// crash older cards, and the app build reaches them with the E key.
static NSString* const kEffectTitles[] = {
  @"None",
  @"Bloom",
  @"Bloom (radial)",
  @"Color cycle",
  @"Glass city",
};
#define NAMED_EFFECT_COUNT \
  ((int)(sizeof (kEffectTitles) / sizeof (kEffectTitles[0])))

// Row margin, points. One named constant: the sheet's insets are a
// design choice, not a magic number scattered through the layout.
static const CGFloat kSheetMargin = 20.0;

static NSStackView* ConfigureRow (NSString* title, NSView* control)
{
  NSTextField* label = title ? [NSTextField labelWithString:title] : nil;
  // A low-hugging spacer pushes the control to the row's trailing edge.
  NSView* spacer = [NSView new];
  [spacer setContentHuggingPriority:200
                     forOrientation:NSLayoutConstraintOrientationHorizontal];
  [spacer setContentCompressionResistancePriority:200
                                    forOrientation:NSLayoutConstraintOrientationHorizontal];
  NSMutableArray* parts = [NSMutableArray array];
  if (label)
    [parts addObject:label];
  [parts addObject:spacer];
  [parts addObject:control];
  NSStackView* row = [NSStackView stackViewWithViews:parts];
  row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
  row.alignment = NSLayoutAttributeCenterY;
  row.translatesAutoresizingMaskIntoConstraints = NO;
  return row;
}

@interface PixelCityConfigureController ()
{
  NSWindow*      _sheet;
  NSPopUpButton* _effectPopup;
  NSButton*      _fogCheck;
  NSButton*      _fpsCheck;
}
@end

@implementation PixelCityConfigureController

- (NSWindow*)sheet
{
  if (!_sheet)
    _sheet = [self buildSheet];
  return _sheet;
}

- (NSWindow*)buildSheet
{
  int effect = IniInt ("Effect");
  if (effect < 0 || effect >= NAMED_EFFECT_COUNT)
    effect = 0;    // a hand-edited debug value has no sheet slot

  _effectPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
  for (int i = 0; i < NAMED_EFFECT_COUNT; i++)
    [_effectPopup addItemWithTitle:kEffectTitles[i]];
  [_effectPopup selectItemAtIndex:effect];

  _fogCheck = [NSButton checkboxWithTitle:@"Fog" target:nil action:nil];
  _fogCheck.state =
      IniInt ("ShowFog") ? NSControlStateValueOn : NSControlStateValueOff;
  _fpsCheck = [NSButton checkboxWithTitle:@"Show frame rate"
                                   target:nil action:nil];
  _fpsCheck.state =
      IniInt ("ShowFPS") ? NSControlStateValueOn : NSControlStateValueOff;

  NSButton* cancel = [NSButton buttonWithTitle:@"Cancel"
                                        target:self action:@selector(cancel:)];
  [cancel setKeyEquivalent:@"\033"];
  NSButton* done = [NSButton buttonWithTitle:@"Done"
                                      target:self action:@selector(done:)];
  [done setKeyEquivalent:@"\r"];

  NSView* leadSpacer = [NSView new];
  [leadSpacer setContentHuggingPriority:200
                          forOrientation:NSLayoutConstraintOrientationHorizontal];
  [leadSpacer setContentCompressionResistancePriority:200
                                     forOrientation:NSLayoutConstraintOrientationHorizontal];
  NSStackView* buttons = [NSStackView stackViewWithViews:
                              @[leadSpacer, cancel, done]];
  buttons.orientation = NSUserInterfaceLayoutOrientationHorizontal;
  buttons.alignment = NSLayoutAttributeCenterY;
  buttons.translatesAutoresizingMaskIntoConstraints = NO;

  // The checkboxes carry their own titles, so those rows are the
  // right-aligned control alone; only the popup row needs a separate
  // label (a checkbox would otherwise read "Fog ... Fog").
  NSStackView* outer = [NSStackView stackViewWithViews:@[
      ConfigureRow (@"Effect", _effectPopup),
      ConfigureRow (nil, _fogCheck),
      ConfigureRow (nil, _fpsCheck),
      buttons ]];
  outer.orientation = NSUserInterfaceLayoutOrientationVertical;
  outer.spacing = 14.0;
  outer.alignment = NSLayoutAttributeLeading;
  outer.translatesAutoresizingMaskIntoConstraints = NO;
  // Every row spans the sheet's width so the controls right-align to it.
  for (NSView* row in outer.arrangedSubviews)
    [[row.widthAnchor constraintEqualToAnchor:outer.widthAnchor] setActive:YES];

  NSView* content = [[NSView alloc] initWithFrame:NSZeroRect];
  [content addSubview:outer];
  // Pin the stack to the content view's edges with one named margin.
  [content addConstraints:@[
      [outer.leadingAnchor constraintEqualToAnchor:content.leadingAnchor
                                          constant:kSheetMargin],
      [outer.trailingAnchor constraintEqualToAnchor:content.trailingAnchor
                                          constant:-kSheetMargin],
      [outer.topAnchor constraintEqualToAnchor:content.topAnchor
                                      constant:kSheetMargin],
      [outer.bottomAnchor constraintEqualToAnchor:content.bottomAnchor
                                          constant:-kSheetMargin] ]];

  NSWindow* win = [[NSWindow alloc] initWithContentRect:NSZeroRect
                                              styleMask:(NSWindowStyleMaskTitled |
                                                         NSWindowStyleMaskClosable)
                                                backing:NSBackingStoreBuffered
                                                  defer:YES];
  [win setContentView:content];
  [win setContentSize:[content fittingSize]];
  [win setTitle:@"PixelCity Options"];
  win.releasedWhenClosed = NO;
  return win;
}

// The ScreenSaverView header's contract, verbatim: "When the user
// dismisses the sheet, the controller in charge of the sheet must end
// the document modal session by calling endSheet: with the sheet's
// window as the argument." The legacy engine presents our window with
// beginSheet:completionHandler: and completes its XPC request in that
// handler; a bare close left the session (and the settings pane) hung
// - measured 2026-12-14: Done wrote the INI but the modal never ended.
- (void)dismissSheet
{
  NSWindow* parent = _sheet.sheetParent;
  if (parent)
    [parent endSheet:_sheet];
  else
    [_sheet close];    // standalone harness case: no session to end
}

- (void)done:(id)sender
{
  // Guard the writes so a failure can never strand the modal session.
  @try {
    IniIntSet ("Effect", (int)_effectPopup.indexOfSelectedItem);
    IniIntSet ("ShowFog",
               _fogCheck.state == NSControlStateValueOn ? 1 : 0);
    IniIntSet ("ShowFPS",
               _fpsCheck.state == NSControlStateValueOn ? 1 : 0);
    RenderApplySettings ();
  } @catch (NSException* e) {
    NSLog (@"PixelCity configure: %@", e);
  }
  [self dismissSheet];
}

- (void)cancel:(id)sender
{
  [self dismissSheet];
}

- (void)showStandalone
{
  NSWindow* win = [self sheet];
  [win center];
  [win makeKeyAndOrderFront:nil];
}

@end

#endif  // SCREENSAVER