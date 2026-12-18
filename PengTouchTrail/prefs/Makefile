TARGET ?= iphone:clang:16.5:15.0
TARGET_PRIVATE_FRAMEWORK_PATH = $(THEOS)/sdks/iPhoneOS16.5.sdk/System/Library/PrivateFrameworks
ARCHS = arm64 arm64e
include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PggTouchTrailPrefs
PggTouchTrailPrefs_FILES = PGTPrefsController.m PGTPrefsSupport.m
PggTouchTrailPrefs_CFLAGS = -fobjc-arc -fblocks -Wall -Wextra -Werror -Wstrict-prototypes -Werror=unguarded-availability
PggTouchTrailPrefs_FRAMEWORKS = UIKit Foundation CoreFoundation QuartzCore ImageIO UniformTypeIdentifiers PhotosUI
PggTouchTrailPrefs_PRIVATE_FRAMEWORKS = Preferences
PggTouchTrailPrefs_INSTALL_PATH = /Library/PreferenceBundles
# Explicit resources retain folder names; source/store artwork is not installed.
PggTouchTrailPrefs_RESOURCE_FILES = Info.plist ../assets/icons ../assets/styles ../assets/gif ../assets/icons/settings-icon.png ../assets/icons/settings-icon@2x.png ../assets/icons/settings-icon@3x.png
include $(THEOS_MAKE_PATH)/bundle.mk
