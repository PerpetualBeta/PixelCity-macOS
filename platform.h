/*-----------------------------------------------------------------------------

  platform.h

  macOS port shim, December 2026 (Jorvik Software).

  Stands in for <windows.h>. It provides the small slice of the
  Win32/WGL/GDI/INI surface the original PixelCity code calls, so the
  simulation and rendering files compile unmodified. GetTickCount is
  inline here; everything else is declared and implemented in Win.mm
  on top of Cocoa, NSOpenGLContext and Core Text.

  Legacy immediate-mode OpenGL is deliberate: the port keeps Shamus
  Young's renderer as-is.

-----------------------------------------------------------------------------*/

#ifndef PLATFORM_H
#define PLATFORM_H

#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>
#include <time.h>
#include <mach/mach_time.h>

typedef uint32_t DWORD;
typedef int32_t  LONG;
typedef uint16_t WORD;
typedef uint8_t  BYTE;
typedef uint32_t UINT;

#ifdef __OBJC__
/* Objective-C translation units already carry BOOL from objc/objc.h. */
#else
typedef int BOOL;
#endif

#define TRUE  1
#define FALSE 0

#define WINAPI
#define PASCAL
#define APIENTRY
#define CALLBACK

/* Win32 memory macros used by the original code. */
#define ZeroMemory(dest, bytes) memset ((dest), 0, (bytes))
#define RtlZeroMemory(dest, bytes) memset ((dest), 0, (bytes))

/* Win32 COLORREF byte extraction. COLORREF packs 0x00BBGGRR. */
#define GetRValue(color) (((DWORD)(color) & 0x000000FF))
#define GetGValue(color) (((DWORD)(color) & 0x0000FF00) >> 8)
#define GetBValue(color) (((DWORD)(color) & 0x00FF0000) >> 16)

typedef void* HWND;
typedef void* HDC;
typedef void* HGLRC;
typedef void* HFONT;
typedef void* HINSTANCE;

typedef struct { int x, y; } POINT;
typedef struct { int left, top, right, bottom; } RECT;

/* Pixel format descriptor. The shim ignores the contents; the layout
   matches the Win32 struct so the original initialiser compiles. */
typedef struct
{
  WORD   nSize;
  WORD   nVersion;
  DWORD  dwFlags;
  BYTE   iPixelType;
  BYTE   cColorBits;
  BYTE   cRedBits;   BYTE cRedShift;
  BYTE   cGreenBits; BYTE cGreenShift;
  BYTE   cBlueBits;  BYTE cBlueShift;
  BYTE   cAlphaBits; BYTE cAlphaShift;
  BYTE   cAccumBits;
  BYTE   cAccumRedBits;   BYTE cAccumGreenBits;
  BYTE   cAccumBlueBits;  BYTE cAccumAlphaBits;
  BYTE   cDepthBits;
  BYTE   cStencilBits;
  BYTE   cAuxBuffers;
  BYTE   iLayerType;
  BYTE   bReserved;
  DWORD  dwLayerMask;
  DWORD  dwVisibleMask;
  DWORD  dwDamageMask;
} PIXELFORMATDESCRIPTOR;

#define PFD_DRAW_TO_WINDOW  1
#define PFD_SUPPORT_OPENGL  2
#define PFD_DOUBLEBUFFER    4
#define PFD_TYPE_RGBA       8
#define PFD_MAIN_PLANE      0

/* GDI font constants. Only the height and face name are honoured. */
#define FW_BOLD             700
#define DEFAULT_CHARSET     1
#define OUT_TT_PRECIS       4
#define CLIP_DEFAULT_PRECIS 0
#define ANTIALIASED_QUALITY 5
#define FF_DONTCARE         0
#define DEFAULT_PITCH       0

/* Virtual key codes used by the input layer. */
#define VK_ESCAPE  0x1B
#define VK_PRIOR   0x21
#define VK_NEXT    0x22
#define VK_END     0x23
#define VK_HOME    0x24
#define VK_LEFT    0x25
#define VK_UP      0x26
#define VK_RIGHT   0x27
#define VK_DOWN    0x28
#define VK_F1      0x70
#define VK_F5      0x74

/* Win32 millisecond tick, wrapped to 32 bits exactly like the original
   (the LIMIT_INTERVAL macro relies on the wrap-around comparison). */
static inline DWORD GetTickCount (void)
{
  static mach_timebase_info_data_t info;
  static int inited = 0;
  if (!inited) {
    mach_timebase_info (&info);
    inited = 1;
  }
  uint64_t ns = mach_absolute_time ();
  ns = ns * info.numer / info.denom;
  return (DWORD)(ns / 1000000);
}

/* Implemented in Win.mm (Cocoa/WGL/GDI/INI shim). */
HDC   GetDC (HWND hWnd);
UINT  ChoosePixelFormat (HDC hDC, const PIXELFORMATDESCRIPTOR* pfd);
BOOL  SetPixelFormat (HDC hDC, int format, const PIXELFORMATDESCRIPTOR* pfd);
HGLRC wglCreateContext (HDC hDC);
BOOL  wglMakeCurrent (HDC hDC, HGLRC hRC);
BOOL  wglDeleteContext (HGLRC hRC);
BOOL  SwapBuffers (HDC hDC);
HFONT CreateFont (int height, int width, int escapement, int orientation,
                  int weight, int italic, int underline, int strikeout,
                  int charset, int outputPrecision, int clipPrecision,
                  int quality, int pitchAndFamily, const char* faceName);
HFONT SelectObject (HDC hDC, HFONT font);
BOOL  DeleteObject (HFONT font);
BOOL  wglUseFontBitmaps (HDC hDC, DWORD first, DWORD count, DWORD listBase);
int   GetPrivateProfileInt (const char* section, const char* key, int def, const char* file);
UINT  GetPrivateProfileString (const char* section, const char* key, const char* def,
                               char* ret, UINT size, const char* file);
BOOL  WritePrivateProfileString (const char* section, const char* key, const char* val, const char* file);

#endif /* PLATFORM_H */
