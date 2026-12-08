TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = OsmanBrowser

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = OsmanBrowser

OsmanBrowser_FILES = main.m AppDelegate.m RootTabBarController.m \
                     BrowserViewController.m SettingsViewController.m \
                     ConsoleViewController.m HistoryManager.m \
                     HistoryViewController.m AdBlocker.m
OsmanBrowser_FRAMEWORKS = UIKit Foundation WebKit
OsmanBrowser_CFLAGS = -fobjc-arc
OsmanBrowser_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
