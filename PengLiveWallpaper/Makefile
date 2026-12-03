ARCHS = arm64 arm64e
TARGET = iphone:clang:16.5:16.0
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard
include $(THEOS)/makefiles/common.mk
# Plain injected library: no hook backend or CydiaSubstrate load command.
LIBRARY_NAME = PengLiveWallpaper
PengLiveWallpaper_FILES = Tweak.xm
PengLiveWallpaper_LOGOS_DEFAULT_GENERATOR = internal
PengLiveWallpaper_FRAMEWORKS = UIKit AVFoundation QuartzCore
PengLiveWallpaper_CFLAGS = -fobjc-arc -Wall -Wextra -Werror -Wno-unused-parameter -Wno-unused-variable
PengLiveWallpaper_INSTALL_PATH = /Library/MobileSubstrate/DynamicLibraries
include $(THEOS_MAKE_PATH)/library.mk
SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk

after-stage::
	install -m 644 PengLiveWallpaper.plist $(THEOS_STAGING_DIR)/Library/MobileSubstrate/DynamicLibraries/PengLiveWallpaper.plist
