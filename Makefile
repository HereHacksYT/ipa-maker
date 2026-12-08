TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = OsmanCamera

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = OsmanCamera

OsmanCamera_FILES = OsmanCamera/main.m \
                    OsmanCamera/AppDelegate.m \
                    OsmanCamera/RootTabBarController.m \
                    OsmanCamera/CameraViewController.m \
                    OsmanCamera/SettingsViewController.m \
                    OsmanCamera/AboutViewController.m \
                    OsmanCamera/CameraManager.m

OsmanCamera_RESOURCE_DIRS = OsmanCamera/Resources

OsmanCamera_FRAMEWORKS = UIKit Foundation AVFoundation CoreImage CoreGraphics Photos
OsmanCamera_CFLAGS = -fobjc-arc
OsmanCamera_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
