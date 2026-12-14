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

all: $(BIN)

$(BIN): $(OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $(OBJS) $(LDFLAGS)

$(BUILD)/%.o: %.cpp
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD)/%.o: %.mm
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) -fobjc-arc -c $< -o $@

run: $(BIN)
	./$(BIN)

clean:
	rm -rf $(BUILD)

.PHONY: all run clean
-include $(wildcard $(BUILD)/*.d)
