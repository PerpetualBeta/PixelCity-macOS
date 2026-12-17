# PixelCity macOS port.
#
# Dev-harness binary, the .saver target, and the shared release pipeline.
# Legacy immediate-mode OpenGL is deliberate (the port keeps Shamus Young's
# renderer as-is), so deprecated-declarations warnings from NSOpenGL* and
# the OpenGL headers are expected and suppressed.
#
# The release pipeline is delegated to the shared `release.mk` include (in
# PerpetualBeta/jorvik-release), as in every Jorvik project. release.mk's
# three build systems are xcode, spm and swiftc, so a C++ project defines
# `build-impl` itself and names its BUILD_SYSTEM `make`: the recipe below
# compiles, lipos and assembles the bundle, unsigned, and the release
# stages downstream (stamp, sign, notarise, staple, package) are
# bundle-agnostic and do the rest. Reverie, the estate's other traditional
# .saver, is the pattern; its build-impl is swiftc's.

CXX      := clang++
CXXFLAGS := -std=c++14 -O2 -g -I. -Wno-deprecated-declarations -MMD -MP
# Release flavour: same core, without the dev -g (the swiftc path in
# release.mk compiles -O for the same reason).
REL_CXXFLAGS := -std=c++14 -O2 -I. -Wno-deprecated-declarations -MMD -MP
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

# ─── Project identity (the release.mk contract) ─────────────────────────────
BUNDLE_NAME      := PixelCity
BUNDLE_TYPE      := saver
PRODUCT_NAME     := PixelCity.saver
BUNDLE_ID        := cc.jorviksoftware.PixelCity
BUILD_SYSTEM     := make
INFO_PLIST       := PixelCity-Info.plist
# Reverie's shape: pkg-primary, which ships the .pkg AND the .zip (the
# pkg branch runs both package stages unconditionally). The .pkg installs
# system-wide into /Library/Screen Savers; the .zip is what the Homebrew
# cask fetches.
PACKAGE_TYPE     := pkg

# release.mk lives in a sibling repo (PerpetualBeta/jorvik-release). The
# relative path resolves correctly from any project directory under it;
# an env-var override would not work because the absolute path contains a
# space — and Make's `include` treats whitespace as a path-list separator.
include ../jorvik-release/release.mk

# Override release.mk's default goal: a bare `make` should build the fast
# dev harness, not run a full release pipeline.
.DEFAULT_GOAL := all

all: $(BIN)

$(BIN): $(OBJS)
	$(CXX) $(CXXFLAGS) -o $@ $(OBJS) $(LDFLAGS)

# ScreenSaverEngine enforces a launch constraint on the modules it loads,
# and kills ad-hoc signed bundles outright (measured: "Launch Constraint
# Violation", SIGKILL). The saver must carry a real Developer ID
# signature, same rule as every estate app. Note the certificate name
# carries the spelling in Jonathan's keychain, typo included.
#
# This is the DEV saver's identity. release.mk's own SIGN_ID ?= - default
# keeps working for the pipeline because the value below is pinned to the
# same certificate the pipeline is handed; the release stages sign the
# OUT_DIR bundle themselves, so build-impl below leaves it unsigned.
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

# ─── Release build (BUILD_SYSTEM := make) ────────────────────────────────────
# release.mk's `build` target dispatches to build-impl; with none of its
# three build-system blocks matching, this recipe is the one. Compile every
# source per architecture with -DSCREENSAVER=1, lipo the slices together,
# and assemble the bundle under OUT_DIR, unsigned. A single-arch ARCH_LIST
# lipos to a thin binary, which is exactly right.

build-impl:
	@echo "→ build $(PRODUCT_NAME) (make, $(ARCH_LIST))"
	rm -rf "$(BUILT_BUNDLE)" "$(BUILD)/rel"
	mkdir -p "$(BUILT_BUNDLE)/Contents/MacOS"
	for ARCH in $(ARCH_LIST); do \
		OBJDIR="$(BUILD)/rel/$$ARCH"; \
		mkdir -p "$$OBJDIR"; \
		OBJLIST=""; \
		for SRC in $(CPP_SRCS) $(MM_SRCS); do \
			OBJ="$$OBJDIR/$${SRC%.*}.o"; \
			case "$$SRC" in \
				*.mm) OBJFLAGS="-fobjc-arc" ;; \
				*)    OBJFLAGS="" ;; \
			esac; \
			$(CXX) $(REL_CXXFLAGS) -DSCREENSAVER=1 \
				-target $$ARCH-apple-macos$(MACOS_TARGET) $$OBJFLAGS \
				-c "$$SRC" -o "$$OBJ" || exit 1; \
			OBJLIST="$$OBJLIST $$OBJ"; \
		done; \
		$(CXX) $(REL_CXXFLAGS) -DSCREENSAVER=1 \
			-target $$ARCH-apple-macos$(MACOS_TARGET) \
			-bundle -o "$$OBJDIR/$(BUNDLE_NAME)" $$OBJLIST $(LDFLAGS) \
			-framework ScreenSaver || exit 1; \
	done; \
	lipo -create $(foreach A,$(ARCH_LIST),"$(BUILD)/rel/$(A)/$(BUNDLE_NAME)") \
		-output "$(BUILT_BUNDLE)/Contents/MacOS/$(BUNDLE_NAME)"; \
	cp "$(INFO_PLIST)" "$(BUILT_BUNDLE)/Contents/Info.plist"; \
	if [[ -f "$(ICON_FILE)" ]]; then \
		mkdir -p "$(BUILT_BUNDLE)/Contents/Resources"; \
		cp "$(ICON_FILE)" "$(BUILT_BUNDLE)/Contents/Resources/$(ICON_FILE)"; \
	fi

run: $(BIN)
	./$(BIN)

dev-clean:
	rm -rf $(BUILD)

# release.mk already defines `clean` (with its own recipe and the
# deregister prerequisite); adding a prerequisite here merges without
# overriding its recipe, so one `gmake clean` empties both trees.
clean: dev-clean

.PHONY: all saver harness run clean dev-clean
-include $(wildcard $(BUILD)/*.d)
