TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = OsmanBrowser

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = OsmanBrowser

# Dosyaların OsmanBrowser klasöründe olduğunu belirtiyoruz:
OsmanBrowser_FILES = OsmanBrowser/main.m \
                     OsmanBrowser/AppDelegate.m \
                     OsmanBrowser/RootTabBarController.m \
                     OsmanBrowser/BrowserViewController.m \
                     OsmanBrowser/SettingsViewController.m \
                     OsmanBrowser/ConsoleViewController.m \
                     OsmanBrowser/HistoryManager.m \
                     OsmanBrowser/HistoryViewController.m \
                     OsmanBrowser/AdBlocker.m

# Info.plist ve ikonların olduğu klasör (ÇOK ÖNEMLİ):
OsmanBrowser_RESOURCE_DIRS = OsmanBrowser/Resources

OsmanBrowser_FRAMEWORKS = UIKit Foundation WebKit
OsmanBrowser_CFLAGS = -fobjc-arc
OsmanBrowser_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
