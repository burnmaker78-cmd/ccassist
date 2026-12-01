ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = Chess

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CCAssist
CCAssist_FILES = Tweak.xm CCEngine.m CCBoard.m CCOverlay.m CCHuman.m CCHUD.m CCHide.m
CCAssist_CFLAGS = -fobjc-arc
CCAssist_FRAMEWORKS = UIKit CoreGraphics QuartzCore Foundation
CCAssist_LIBRARIES = substrate
CCAssist_LOGOSFLAGS = -c warn

include $(THEOS_MAKE_PATH)/tweak.mk
