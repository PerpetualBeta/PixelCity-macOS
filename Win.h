#include "platform.h"

//Versioning info
#define APP_TITLE           "PixelCity"
#define APP                 "pixelcity"
#define VERSION_MAJOR       1
#define VERSION_MINOR       0
#define VERSION_REVISION    10
//Best to disable screensaver mode when working on the program.
//The .saver build overrides this with -DSCREENSAVER=1 (see Makefile);
//the dev harness binary keeps 0.
#ifndef SCREENSAVER
#define SCREENSAVER         0
#endif
//Do we hide scene building behing a loading screen or show it?
#define LOADING_SCREEN      1
//Controls the density of cars.
#define CARS                500
//The "dead zone" along the edge of the world, with super-low detail.
#define WORLD_EDGE          200
//How often to rebuild the city
#define RESET_INTERVAL      (SCREENSAVER ? 120000 : 999999)//milliseconds
//How long the screen fade takes when transitioning to a new city
#define FADE_TIME           (SCREENSAVER ? 1500 : 1) //milliseconds
//Frame pacing grid, port addition 2026-12-14: measured inside the
//screensaver engine, the 60 Hz grid left only ~3 ms of slack per frame
//at full Retina resolution, and episodic scheduler/GPU hiccups landed
//frames one beat late - the drop-then-catch-up judder. A uniform 30 Hz
//grid gives every frame the full 33 ms budget, so those hiccups become
//ordinary frames instead of stutters; the panel shows each frame twice,
//which reads as even motion for a slowly drifting city. The app window
//keeps 60 Hz, where it measured genuinely stable.
#define FRAME_HZ            (SCREENSAVER ? 30 : 60)
//Debug ground texture that shows traffic lanes
#define SHOW_DEBUG_GROUND   0
//Controls the ammount of space available for buildings.  
//Other code is wrtten assuming this will be a power of two.
#define WORLD_SIZE          1024
#define WORLD_HALF          (WORLD_SIZE / 2)
//Bitflags used to track how world space is being used.
#define CLAIM_ROAD          1
#define CLAIM_WALK          2
#define CLAIM_BUILDING      4
#define MAP_ROAD_NORTH      8
#define MAP_ROAD_SOUTH      16
#define MAP_ROAD_EAST       32
#define MAP_ROAD_WEST       64
//Random SATURATED color
#define RANDOM_COLOR          (glRgbaFromHsl ((float)RandomVal (255)/255,1.0f, 0.75f))
//Used in orienting roads and cars
enum
{
  NORTH,
  EAST,
  SOUTH,
  WEST
};

HWND  WinHwnd (void);
void  WinPopup (const char* message, ...);
void  WinTerm (void);
bool  WinInit (void);
int   WinWidth (void);
int   WinHeight (void);
void  WinMousePosition (int* x, int* y);
// Saver wrapper hooks (implemented in Win.mm): attach the ScreenSaverView
// before AppInit so the GL context and font lists bind to it, and run one
// display-paced frame (pacing + AppUpdate).
void  WinAttachView (void* view);
void  WinSetSize (int w, int h);
void  WinFrame (void);