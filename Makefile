TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = OsmanTransfer

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = OsmanTransfer

# Dosyaların OsmanTransfer klasöründe olduğunu belirtiyoruz:
OsmanTransfer_FILES = OsmanTransfer/main.m \
                      OsmanTransfer/AppDelegate.m \
                      OsmanTransfer/ViewController.m

# Resources klasörünün (Info.plist ve ikonlar) yolunu belirtiyoruz:
OsmanTransfer_RESOURCE_DIRS = OsmanTransfer/Resources

OsmanTransfer_FRAMEWORKS = UIKit Foundation Network CoreImage CoreGraphics
OsmanTransfer_CFLAGS = -fobjc-arc
OsmanTransfer_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
