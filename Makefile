TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = OsmanAudio

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = OsmanAudio

OsmanAudio_FILES = OsmanAudio/main.m \
                   OsmanAudio/AppDelegate.m \
                   OsmanAudio/RootTabBarController.m \
                   OsmanAudio/PlayerViewController.m \
                   OsmanAudio/LibraryViewController.m \
                   OsmanAudio/SettingsViewController.m \
                   OsmanAudio/AboutViewController.m \
                   OsmanAudio/AudioManager.m

# İŞTE EKSİK OLAN SATIR (Info.plist ve ikonları pakete kopyalar):
OsmanAudio_RESOURCE_DIRS = OsmanAudio/Resources

OsmanAudio_FRAMEWORKS = UIKit Foundation AVFoundation
OsmanAudio_CFLAGS = -fobjc-arc
OsmanAudio_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
