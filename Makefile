# PixelCity macOS port.
#
# Dev-harness binary. The .saver target comes with the screensaver
# wrapper. Legacy immediate-mode OpenGL is deliberate (the port keeps
# Shamus Young's renderer as-is), so deprecated-declarations warnings
# from NSOpenGL* and the OpenGL headers are expected and suppressed.

CXX      := clang++
CXXFLAGS := -std=c++14 -O2 -g -I. -Wno-deprecated-declarations -MMD -MP
LDFLAGS  := -framework Cocoa -framework OpenGL -framework CoreText
BUILD    := build
BIN      := $(BUILD)/pixelcity

CPP_SRCS := $(wildcard *.cpp)
MM_SRCS  := $(wildcard *.mm)
OBJS     := $(patsubst %.cpp,$(BUILD)/%.o,$(CPP_SRCS)) \
             $(patsubst %.mm,$(BUILD)/%.o,$(MM_SRCS))

# The .saver build: same sources with -DSCREENSAVER=1, linked as a Mach-O
# bundle whose principal class is PixelCitySaverView (SaverView.mm). No
# main(); ScreenSaverEngine instantiates the class itself.
SAVER       := $(BUILD)/PixelCity.saver
SAVER_OBJS  := $(patsubst %.cpp,$(BUILD)/saver/%.o,$(CPP_SRCS)) \
               $(patsubst %.mm,$(BUILD)/saver/%.o,$(MM_SRCS))
SAVER_FLAGS := $(CXXFLAGS) -DSCREENSAVER=1

# Local test harness for the saver build: ScreenSaverEngine will not run
# from a terminal (launch constraint, measured), so Harness.mm hosts the
# saver view in a plain NSWindow - see the note in Harness.mm.
HARNESS     := $(BUILD)/pixelcity-harness
HARNESS_FLAGS := $(SAVER_FLAGS) -DHARNESS=1

all: $(BIN)

$(BIN): $(OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $(OBJS) $(LDFLAGS)

# ScreenSaverEngine enforces a launch constraint on the modules it loads,
# and kills ad-hoc signed bundles outright (measured: "Launch Constraint
# Violation", SIGKILL). The saver must carry a real Developer ID
# signature, same rule as every estate app. Note the certificate name
# carries the spelling in Jonathan's keychain, typo included.
SIGN_ID := Developer ID Application: Jonthan Hollin (EG86BCGUE7)
SIGN    := --force --timestamp --options runtime --identifier cc.jorviksoftware.PixelCity --sign "$(SIGN_ID)"

saver: $(SAVER)/Contents/MacOS/PixelCity

$(SAVER)/Contents/MacOS/PixelCity: $(SAVER_OBJS) PixelCity-Info.plist
	@mkdir -p $(dir $@)
	$(CXX) $(CXXFLAGS) -bundle -o $@ $(SAVER_OBJS) $(LDFLAGS) -framework ScreenSaver
	cp PixelCity-Info.plist $(SAVER)/Contents/Info.plist
	codesign $(SIGN) $@
	codesign $(SIGN) $(SAVER)

harness: $(HARNESS)

$(HARNESS): $(SAVER_OBJS) $(BUILD)/harness/Harness.o
	$(CXX) $(CXXFLAGS) -o $@ $(SAVER_OBJS) $(BUILD)/harness/Harness.o $(LDFLAGS) -framework ScreenSaver

$(BUILD)/harness/Harness.o: Harness.mm
	@mkdir -p $(BUILD)/harness
	$(CXX) $(HARNESS_FLAGS) -fobjc-arc -c $< -o $@

$(BUILD)/%.o: %.cpp
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD)/%.o: %.mm
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) -fobjc-arc -c $< -o $@

$(BUILD)/saver/%.o: %.cpp
	@mkdir -p $(BUILD)/saver
	$(CXX) $(SAVER_FLAGS) -c $< -o $@

$(BUILD)/saver/%.o: %.mm
	@mkdir -p $(BUILD)/saver
	$(CXX) $(SAVER_FLAGS) -fobjc-arc -c $< -o $@

run: $(BIN)
	./$(BIN)

clean:
	rm -rf $(BUILD)

.PHONY: all saver harness run clean
-include $(wildcard $(BUILD)/*.d)
