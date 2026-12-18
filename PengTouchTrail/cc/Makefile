TARGET_PRIVATE_FRAMEWORK_PATH = $(THEOS)/sdks/iPhoneOS16.5.sdk/System/Library/PrivateFrameworks
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = PggTouchTrailCC
PggTouchTrailCC_FILES = PGTModule.m
PggTouchTrailCC_INSTALL_PATH = /Library/ControlCenter/Bundles
PggTouchTrailCC_CFLAGS = -fobjc-arc -Wall -Wextra -Werror
PggTouchTrailCC_FRAMEWORKS = Foundation UIKit
PggTouchTrailCC_PRIVATE_FRAMEWORKS = ControlCenterUIKit
PggTouchTrailCC_RESOURCE_FILES = Info.plist
include $(THEOS_MAKE_PATH)/bundle.mk
