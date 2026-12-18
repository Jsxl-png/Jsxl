ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PggTouchTrail
PggTouchTrail_FILES = $(wildcard runtime/*.m) $(wildcard shared/*.m)
PggTouchTrail_CFLAGS = -fobjc-arc -Wall -Wextra -Werror -Wno-deprecated-declarations
PggTouchTrail_FRAMEWORKS = Foundation UIKit CoreGraphics QuartzCore ImageIO

include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += prefs cc
include $(THEOS_MAKE_PATH)/aggregate.mk

internal-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/Library/Application Support/PggTouchTrail.bundle"
	cp -R assets/icons assets/styles assets/gif "$(THEOS_STAGING_DIR)/Library/Application Support/PggTouchTrail.bundle/"
	cp resources/RuntimeBundle-Info.plist "$(THEOS_STAGING_DIR)/Library/Application Support/PggTouchTrail.bundle/Info.plist"
	mkdir -p "$(THEOS_STAGING_DIR)/usr/share/doc/com.pgg.touchtrail"
	cp NOTICE.md licenses/*.txt "$(THEOS_STAGING_DIR)/usr/share/doc/com.pgg.touchtrail/"
