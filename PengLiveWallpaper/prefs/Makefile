ARCHS = arm64 arm64e
TARGET = iphone:clang:16.5:16.0
THEOS_PACKAGE_SCHEME = rootless
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = PengLiveWallpaperPrefs
PengLiveWallpaperPrefs_FILES = PLWRootListController.m
PengLiveWallpaperPrefs_FRAMEWORKS = UIKit PhotosUI UniformTypeIdentifiers AVFoundation ImageIO
PengLiveWallpaperPrefs_PRIVATE_FRAMEWORKS = Preferences
PengLiveWallpaperPrefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
PengLiveWallpaperPrefs_INSTALL_PATH = /Library/PreferenceBundles
include $(THEOS_MAKE_PATH)/bundle.mk
