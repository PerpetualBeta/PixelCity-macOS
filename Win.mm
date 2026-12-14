/*-----------------------------------------------------------------------------

  Win.mm

  2006 Shamus Young (original Win.cpp)
  2026 macOS port, Jorvik Software.

  Create the main window and make it go.

  This is the macOS replacement for the original Win32 platform layer.
  The portable App* functions are kept verbatim. The Win32/WGL/GDI/INI
  surface that Render.cpp, Ini.cpp and the rest of the code calls is
  re-implemented here on top of Cocoa, NSOpenGLContext and Core Text,
  so those files compile and run unmodified.

-----------------------------------------------------------------------------*/

#import <Cocoa/Cocoa.h>
#import <CoreText/CoreText.h>

#include <math.h>
#include <stdarg.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <ctype.h>
#include <time.h>
#include <vector>

#include "platform.h"
#include <OpenGL/gl.h>

#include "Camera.h"
#include "Car.h"
#include "Entity.h"
#include "glTypes.h"
#include "Ini.h"
#include "Macro.h"
#include "Random.h"
#include "Render.h"
#include "Texture.h"
#include "Win.h"
#include "World.h"
#include "Visible.h"

#define MOUSE_MOVEMENT          0.5f
#define TICK_INTERVAL           0.007   // The original ran AppUpdate on a 7 ms WM_TIMER.

void AppInit (void);
void AppUpdate (void);
void AppTerm (void);
void AppQuit (void);

static NSWindow*         g_window;
static NSView*          g_view;
static NSOpenGLContext*  g_gl;
static NSTimer*          g_tick;
static int               width;        // Window size in points.
static int               height;
static bool              lmb;
static bool              rmb;
static NSPoint           last_mouse;
static bool              quit;

/*-----------------------------------------------------------------------------

  App* : kept verbatim from the original Win.cpp.

 -----------------------------------------------------------------------------*/

void AppQuit ()
{
  quit = true;
  if (g_window)
    [g_window performClose:nil];
}

void AppUpdate ()
{
  CameraUpdate ();
  EntityUpdate ();
  WorldUpdate ();
  TextureUpdate ();
  VisibleUpdate ();
  CarUpdate ();
  RenderUpdate ();
}

void AppInit (void)
{
  RandomInit (time (NULL));
  CameraInit ();
  RenderInit ();
  TextureInit ();
  WorldInit ();
}

void AppTerm (void)
{
  TextureTerm ();
  WorldTerm ();
  RenderTerm ();
  CameraTerm ();
  WinTerm ();
}

/*-----------------------------------------------------------------------------

  WGL shim: Render.cpp keeps calling GetDC/wglCreateContext/SwapBuffers
  and friends; here they drive one NSOpenGLContext bound to the view.

 -----------------------------------------------------------------------------*/

HDC GetDC (HWND hWnd)
{
  return hWnd ? (HDC)1 : NULL;
}

UINT ChoosePixelFormat (HDC hDC, const PIXELFORMATDESCRIPTOR* pfd)
{
  return 1;
}

BOOL SetPixelFormat (HDC hDC, int format, const PIXELFORMATDESCRIPTOR* pfd)
{
  return TRUE;
}

HGLRC wglCreateContext (HDC hDC)
{
  if (!g_view)
    return NULL;
  NSOpenGLPixelFormatAttribute attrs[] = {
    NSOpenGLPFADoubleBuffer,
    NSOpenGLPFAColorSize, 32,
    NSOpenGLPFADepthSize, 16,
    (NSOpenGLPixelFormatAttribute)0
  };
  NSOpenGLPixelFormat* fmt = [[NSOpenGLPixelFormat alloc] initWithAttributes:attrs];
  if (!fmt)
    return NULL;
  g_gl = [[NSOpenGLContext alloc] initWithFormat:fmt shareContext:nil];
  if (g_gl)
    [g_gl setView:g_view];
  return g_gl ? (HGLRC)1 : NULL;
}

BOOL wglMakeCurrent (HDC hDC, HGLRC hRC)
{
  if (!g_gl)
    return FALSE;
  [g_gl makeCurrentContext];
  return TRUE;
}

BOOL wglDeleteContext (HGLRC hRC)
{
  if (g_gl)
    g_gl = nil;
  return TRUE;
}

BOOL SwapBuffers (HDC hDC)
{
  if (g_gl)
    [g_gl flushBuffer];
  return TRUE;
}

/*-----------------------------------------------------------------------------

  GDI font shim: CreateFont/SelectObject/wglUseFontBitmaps build real
  OpenGL display lists from Core Text glyphs, so RenderPrint's
  glListBase/glCallLists path works exactly as on Windows.

 -----------------------------------------------------------------------------*/

struct PixelFontRec
{
  int   size;
  char  name[64];
};

static HFONT g_selectedFont;

HFONT CreateFont (int height, int fontWidth, int escapement, int orientation,
                  int weight, int italic, int underline, int strikeout,
                  int charset, int outputPrecision, int clipPrecision,
                  int quality, int pitchAndFamily, const char* faceName)
{
  PixelFontRec* f = new PixelFontRec ();
  f->size = height;
  strncpy (f->name, faceName, sizeof (f->name) - 1);
  f->name[sizeof (f->name) - 1] = 0;
  return (HFONT)f;
}

HFONT SelectObject (HDC hDC, HFONT font)
{
  HFONT old = g_selectedFont;
  g_selectedFont = font;
  return old;
}

BOOL DeleteObject (HFONT font)
{
  if (font && font == g_selectedFont)
    g_selectedFont = NULL;
  if (font)
    delete (FontRec*)font;
  return TRUE;
}

static CTFontRef FontForName (const char* name, CGFloat cellHeight)
{
  NSString* face = [NSString stringWithUTF8String:name];
  // Two of Shamus's font picks are Windows-only; map to close macOS cousins.
  static NSDictionary* map = nil;
  if (!map)
    map = @{ @"Agency FB" : @"Futura", @"Book Antiqua" : @"Palatino" };
  if (map[face])
    face = map[face];
  // CreateFont's height is the whole cell; a Core Text point size is the
  // em, so at the same number the glyphs run 13-41% tall (measured
  // 2026-12-14: Courier 31.7, Arial Black 39.5 against a 28 cell).
  // Scale the point size until asc+desc+lead matches the cell.
  CGFloat size = cellHeight;
  for (int attempt = 0; attempt < 2; attempt++) {
    CTFontRef font = CTFontCreateWithName ((__bridge CFStringRef)face, size, NULL);
    if (!font) {
      font = CTFontCreateWithName (CFSTR("Helvetica"), size, NULL);
      if (!font)
        return NULL;
    }
    CGFloat total = CTFontGetAscent (font) + CTFontGetDescent (font) + CTFontGetLeading (font);
    if (total > 0.0f && fabs (total - cellHeight) > 0.25f) {
      CFRelease (font);
      size *= cellHeight / total;
      continue;
    }
    return font;
  }
  return CTFontCreateWithName ((__bridge CFStringRef)face, size, NULL);
}

BOOL wglUseFontBitmaps (HDC hDC, DWORD first, DWORD count, DWORD listBase)
{
  PixelFontRec* rec = (PixelFontRec*)g_selectedFont;
  if (!rec)
    return FALSE;
  CTFontRef font = FontForName (rec->name, (CGFloat)rec->size);
  if (!font)
    return FALSE;
  CGFloat ascent = CTFontGetAscent (font);
  // Cell layout, measured 2026-12-14: the sign code places each name's
  // raster point 24px above the bottom of a 32px texture band and the
  // building UVs sample exactly that band, so ink anchored to the raster
  // point's top edge spilled past the band and the signs cropped. The
  // cell is ascent+descent plus 4px of margin, the baseline sits 2px
  // above the cell bottom, and glBitmap's yskip (below) drops the
  // baseline under the raster point so the ink lands inside the band.
  int ascI = (int)floor (ascent);
  int descI = (int)ceil (CTFontGetDescent (font));
  int cellH = ascI + descI + 4;
  for (DWORD c = first; c < first + count; c++) {
    unichar ch = (unichar)c;
    CGGlyph g = 0;
    CTFontGetGlyphsForCharacters (font, &ch, &g, 1);
    CGFloat advance = 0;
    if (g) {
      CGSize adv[1];
      CTFontGetAdvancesForGlyphs (font, kCTFontOrientationHorizontal, &g, adv, 1);
      advance = adv[0].width;
    }
    int cellW = (int)ceil (advance) + 2;
    if (cellW < 4)
      cellW = 4;
    // glBitmap wants 1 bit per pixel: rows packed MSB-first, each row
    // padded up to a byte boundary, FIRST ROW IS THE TOP. Feeding it
    // 8-bit pixels instead makes GL read eight bitmap rows' worth of
    // bits per byte and the glyphs come out squashed to eighth-height
    // streaks — that was the missing building names, found 2026-12-14.
    size_t rowBytes = (size_t)(cellW + 7) / 8;
    std::vector<unsigned char> bits (rowBytes * cellH, 0);
    if (g) {
      std::vector<unsigned char> gray (cellW * cellH, 0);
      CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray ();
      CGContextRef ctx = CGBitmapContextCreate (gray.data (), cellW, cellH, 8,
                                                cellW, cs, kCGImageAlphaOnly);
      // CG rows run bottom-up, so the packing loop below reverses them:
      // glBitmap reads its first stored row as the TOP of the glyph.
      CGPoint origin = { 1, (CGFloat)(descI + 2) };
      CGContextSetGrayFillColor (ctx, 1.0, 1.0);
      CTFontDrawGlyphs (font, &g, &origin, 1, ctx);
      CGContextRelease (ctx);
      CGColorSpaceRelease (cs);
      for (int row = 0; row < cellH; row++)
        for (int col = 0; col < cellW; col++)
          if (gray[(cellH - 1 - row) * cellW + col] > 96)
            bits[row * rowBytes + (col >> 3)] |= (unsigned char)(0x80 >> (col & 7));
    }
    GLuint list = (GLuint)(listBase + (c - first));
    glNewList (list, GL_COMPILE);
    // Bitmap rows are packed contiguously (ceil(width/8) bytes each);
    // without this the default GL_UNPACK_ALIGNMENT of 4 makes GL read
    // every row at the wrong stride and the glyph smears into comb
    // artifacts. Display lists capture pixel-store state at compile time.
    glPixelStorei (GL_UNPACK_ALIGNMENT, 1);
    if (g)
      // yskip descI+8: puts the baseline 8px below the raster point so
      // the glyph ink lands inside the 32px texture band the building
      // UVs sample (the sign code places names at band+24). Verified on
      // screen by Jonathan 2026-12-14: signs no longer crop at the top.
      glBitmap (cellW, cellH, 0, (GLfloat)(descI + 8), (GLfloat)advance, 0, bits.data ());
    else {
      unsigned char zero = 0;
      glBitmap (1, 1, 0, 0, (GLfloat)advance, 0, &zero);
    }
    glEndList ();
  }
  CFRelease (font);
  return TRUE;
}

/*-----------------------------------------------------------------------------

  INI shim: the original wrote .\pixelcity.ini; here the same key/value
  store lives in ~/Library/Application Support/PixelCity/pixelcity.ini.

 -----------------------------------------------------------------------------*/

static NSString* IniPath (void)
{
  NSString* dir = [NSHomeDirectory ()
                   stringByAppendingPathComponent:@"Library/Application Support/PixelCity"];
  [[NSFileManager defaultManager] createDirectoryAtPath:dir
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:nil];
  return [dir stringByAppendingPathComponent:@"pixelcity.ini"];
}

static NSMutableDictionary* IniLoad (void)
{
  NSMutableDictionary* sections = [NSMutableDictionary dictionary];
  NSString* contents = [NSString stringWithContentsOfFile:IniPath ()
                                                 encoding:NSUTF8StringEncoding
                                                    error:nil];
  NSString* section = @"Settings";
  sections[section] = [NSMutableDictionary dictionary];
  if (contents) {
    for (NSString* raw in [contents componentsSeparatedByString:@"\n"]) {
      NSString* line = [raw stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if ([line length] == 0)
        continue;
      if ([line hasPrefix:@"["] && [line hasSuffix:@"]"]) {
        section = [line substringWithRange:NSMakeRange (1, [line length] - 2)];
        if (!sections[section])
          sections[section] = [NSMutableDictionary dictionary];
        continue;
      }
      NSRange eq = [line rangeOfString:@"="];
      if (eq.location == NSNotFound)
        continue;
      NSString* key = [[line substringToIndex:eq.location]
                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      NSString* val = [[line substringFromIndex:eq.location + 1]
                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      sections[section][key] = val;
    }
  }
  return sections;
}

static void IniSave (NSMutableDictionary* sections)
{
  NSMutableString* out = [NSMutableString string];
  for (NSString* name in [sections allKeys]) {
    [out appendFormat:@"[%@]\n", name];
    for (NSString* key in [sections[name] allKeys])
      [out appendFormat:@"%@=%@\n", key, sections[name][key]];
    [out appendString:@"\n"];
  }
  [out writeToFile:IniPath () atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

int GetPrivateProfileInt (const char* section, const char* key, int def, const char* file)
{
  NSDictionary* s = IniLoad ()[@(section)];
  NSString* v = s[@(key)];
  return v ? atoi ([v UTF8String]) : def;
}

UINT GetPrivateProfileString (const char* section, const char* key, const char* def,
                              char* ret, UINT size, const char* file)
{
  NSDictionary* s = IniLoad ()[@(section)];
  NSString* v = s[@(key)];
  if (!v)
    v = @(def);
  strncpy (ret, [v UTF8String], size - 1);
  ret[size - 1] = 0;
  return (UINT)strlen (ret);
}

BOOL WritePrivateProfileString (const char* section, const char* key, const char* val, const char* file)
{
  NSMutableDictionary* sections = IniLoad ();
  NSMutableDictionary* s = sections[@(section)];
  if (!s) {
    s = [NSMutableDictionary dictionary];
    sections[@(section)] = s;
  }
  if (val)
    s[@(key)] = @(val);
  else
    [s removeObjectForKey:@(key)];
  IniSave (sections);
  return TRUE;
}

/*-----------------------------------------------------------------------------

  Win* : the window-facing API the rest of the code calls.

 -----------------------------------------------------------------------------*/

void WinPopup (const char* message, ...)
{
  va_list  marker;
  char     buf[1024];
  va_start (marker, message);
  vsprintf (buf, message, marker);
  va_end (marker);
  NSLog (@"%s", buf);
}

// The backing scale at init time: the saver's view may not be in a
// window yet when RenderInit asks for its size, so fall back to the
// main screen before trusting the view's own window.
static int WinScale (void)
{
  if (g_view) {
    NSScreen *screen = g_view.window.screen ?: [NSScreen mainScreen];
    if (screen)
      return (int)screen.backingScaleFactor;
  }
  return 1;
}

int WinWidth (void)
{
  // GL works in surface pixels; the window keeps point size.
  return width * WinScale ();
}

int WinHeight (void)
{
  return height * WinScale ();
}

void WinAttachView (void* view)
{
  // Saver wrapper: hand the ScreenSaverView to the shim before AppInit,
  // so RenderInit's GL context and font display lists bind to it.
  g_view = (__bridge NSView*)view;
}

void WinSetSize (int w, int h)
{
  // Saver wrapper: the app build's WinInit sets the point size; the
  // saver build has no WinInit, so the view's frame stands in.
  width = w;
  height = h;
}

void WinMousePosition (int* x, int* y)
{
  *x = (int)last_mouse.x;
  *y = (int)last_mouse.y;
}

void WinTerm (void)
{
  // Window teardown is owned by the delegate (windowWillClose -> AppTerm).
}

HWND WinHwnd (void)
{
  return (HWND)(__bridge void*)g_view;
}

/*-----------------------------------------------------------------------------

  The view: key and mouse input, mapped 1:1 from the original
  ScreenSaverProc message handler. App build only; the .saver build
  takes no input (ScreenSaverEngine ends the saver on user activity).

 -----------------------------------------------------------------------------*/

#if !SCREENSAVER

@interface PixelView : NSView
@end

@implementation PixelView

- (BOOL)acceptsFirstResponder
{
  return YES;
}

- (void)keyDown:(NSEvent*)event
{
  switch ([event keyCode]) {
    case 122: RenderHelpToggle ();   return;   // F1
    case 100: CameraReset ();        return;   // F5
    case 126: CameraMedial (1.0f);   return;   // Up
    case 125: CameraMedial (-1.0f);  return;   // Down
    case 123: CameraLateral (1.0f);  return;   // Left
    case 124: CameraLateral (-1.0f); return;   // Right
    case 116: CameraVertical (1.0f); return;   // Page up
    case 121: CameraVertical (-1.0f); return;  // Page down
    default: break;
  }
  NSString* chars = [event charactersIgnoringModifiers];
  if (![chars length])
    return;
  unichar c = (unichar)toupper ([chars characterAtIndex:0]);
  switch (c) {
    case 'R': WorldReset (); break;
    case 'W': RenderWireframeToggle (); break;
    case 'E': RenderEffectCycle (); break;
    case 'L': RenderLetterboxToggle (); break;
    case 'F': RenderFPSToggle (); break;
    case 'G': RenderFogToggle (); break;
    case 'T': RenderFlatToggle (); break;
#if !SCREENSAVER
    case 'C': CameraAutoToggle (); break;
    case 'B': CameraNextBehavior (); break;
#endif
    default: break;
  }
}

- (void)mouseDown:(NSEvent*)event
{
  if ([event buttonNumber] == 0)
    lmb = true;
  else if ([event buttonNumber] == 2)
    rmb = true;
  last_mouse = [event locationInWindow];
  CGDisplayHideCursor (kCGDirectMainDisplay);
}

- (void)mouseUp:(NSEvent*)event
{
  if ([event buttonNumber] == 0)
    lmb = false;
  else if ([event buttonNumber] == 2)
    rmb = false;
  if (!lmb && !rmb)
    CGDisplayShowCursor (kCGDirectMainDisplay);
}

- (void)mouseDragged:(NSEvent*)event
{
  NSPoint p = [event locationInWindow];
  // Window coordinates are y-up; the original worked in y-down screen
  // coordinates, so the delta signs below reproduce its camera moves.
  float delta_x = (float)(p.x - last_mouse.x) * MOUSE_MOVEMENT;
  float delta_y = (float)(p.y - last_mouse.y) * MOUSE_MOVEMENT;
  last_mouse = p;
  if (rmb && lmb) {
    CameraPan (delta_x);
    GLvector pos = CameraPosition ();
    pos.y += delta_y;
    CameraPositionSet (pos);
  } else if (rmb) {
    CameraPan (delta_x);
    CameraForward (delta_y);
  } else if (lmb) {
    GLvector angle = CameraAngle ();
    angle.y -= delta_x;
    angle.x += delta_y;
    CameraAngleSet (angle);
  }
}

@end

#endif  // !SCREENSAVER

/*-----------------------------------------------------------------------------

  Frame driver: one display-paced frame. The pacing keeps the frame
  cadence even (see the note in WinFrame); both the app's 7 ms tick and
  the saver's animateOneFrame run through here.

 -----------------------------------------------------------------------------*/

void WinFrame (void)
{
  if (g_gl)
    [g_gl makeCurrentContext];
  // Pacing, added 2026-12-14: sleep to an absolute grid deadline instead
  // of trusting the driver (measured: the raw loop ran ~99 fps of ragged
  // frames, and a driver interval equal to the grid beat-frequency-locked
  // against it - see SaverView.mm). The grid rate is FRAME_HZ: 60 for the
  // app window, 30 for the screensaver, where engine-side logs showed
  // episodic one-beat slips at 60 and the doubled budget removes them.
  // A frame that overruns its beat skips the missed beats rather than
  // bursting, so a hiccup reads as one slow frame, never as a clump.
  static uint64_t next_deadline = 0;
  const uint64_t beat = 1000000000ULL / FRAME_HZ;
  uint64_t now = clock_gettime_nsec_np (CLOCK_UPTIME_RAW);
  if (next_deadline == 0 || now >= next_deadline + beat)
    next_deadline = now + beat;               // (re)start; no catch-up burst
  uint64_t wait = (next_deadline > now) ? next_deadline - now : 0;
  next_deadline += beat;
  if (wait > 1000000ULL) {                    // under 1 ms, do not bother
    struct timespec ts;
    ts.tv_sec = (time_t)(wait / 1000000000ULL);
    ts.tv_nsec = (long)(wait % 1000000000ULL);
    nanosleep (&ts, NULL);
  }
  AppUpdate ();
}

#if !SCREENSAVER

/*-----------------------------------------------------------------------------

  Window, delegate and the 7 ms tick.

 -----------------------------------------------------------------------------*/

@interface TickDriver : NSObject
@end

@implementation TickDriver

- (void)tick:(NSTimer*)timer
{
  if (quit) {
    [timer invalidate];
    return;
  }
  WinFrame ();
}

@end

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@end

@implementation AppDelegate

- (void)windowDidResize:(NSNotification*)note
{
  NSRect bounds = [g_view bounds];
  width = (int)bounds.size.width;
  height = (int)bounds.size.height;
  IniIntSet ("WindowWidth", width);
  IniIntSet ("WindowHeight", height);
  if (g_gl) {
    [g_gl makeCurrentContext];
    RenderResize ();
  }
}

- (void)windowWillClose:(NSNotification*)note
{
  if (!quit) {
    quit = true;
    if (g_tick)
      [g_tick invalidate];
    AppTerm ();
  }
  [NSApp terminate:nil];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app
{
  return YES;
}

@end

bool WinInit (void)
{
  int w = IniInt ("WindowWidth");
  int h = IniInt ("WindowHeight");
  w = CLAMP (w ? w : 1024, 800, 2048);
  h = CLAMP (h ? h : 768, 600, 2048);

  NSRect content = NSMakeRect (0, 0, w, h);
  g_window = [[NSWindow alloc] initWithContentRect:content
                                         styleMask:(NSWindowStyleMaskTitled |
                                                    NSWindowStyleMaskClosable |
                                                    NSWindowStyleMaskMiniaturizable |
                                                    NSWindowStyleMaskResizable)
                                           backing:NSBackingStoreBuffered
                                             defer:NO];
  [g_window setTitle:@APP_TITLE];
  [g_window center];

  g_view = [[PixelView alloc] initWithFrame:NSMakeRect (0, 0, w, h)];
  [g_view setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  [g_window setContentView:g_view];

  width = w;
  height = h;
  [g_window setDelegate:[[AppDelegate alloc] init]];
  [g_window makeKeyAndOrderFront:nil];
  [g_window makeFirstResponder:g_view];

  g_tick = [NSTimer scheduledTimerWithTimeInterval:TICK_INTERVAL
                                            target:[[TickDriver alloc] init]
                                          selector:@selector(tick:)
                                          userInfo:nil
                                           repeats:YES];
  return true;
}

/*-----------------------------------------------------------------------------

  m a i n

 -----------------------------------------------------------------------------*/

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
    [appMenu addItemWithTitle:@"Quit PixelCity" action:@selector(terminate:) keyEquivalent:@"q"];
    [app setMainMenu:mainMenu];

    [app setDelegate:[[AppDelegate alloc] init]];

    if (!WinInit ())
      return 1;
    AppInit ();
    [app activateIgnoringOtherApps:YES];
    [app run];
  }
  return 0;
}

#endif  // !SCREENSAVER
