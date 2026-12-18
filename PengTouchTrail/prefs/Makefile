TARGET ?= iphone:clang:latest:15.0
ARCHS = arm64 arm64e
include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PggTouchTrailPrefs
PggTouchTrailPrefs_FILES = PGTPrefsController.m PGTPrefsSupport.m
PggTouchTrailPrefs_CFLAGS = -fobjc-arc -fblocks -Wall -Wextra -Werror -Wstrict-prototypes -Werror=unguarded-availability
PggTouchTrailPrefs_FRAMEWORKS = UIKit Foundation CoreFoundation QuartzCore ImageIO UniformTypeIdentifiers
PggTouchTrailPrefs_PRIVATE_FRAMEWORKS = Preferences
PggTouchTrailPrefs_INSTALL_PATH = /Library/PreferenceBundles
# Explicit resources retain folder names; source/store artwork is not installed.
PggTouchTrailPrefs_RESOURCE_FILES = Info.plist ../assets/icons ../assets/styles ../assets/gif ../assets/icons/icon.png
include $(THEOS_MAKE_PATH)/bundle.mk
