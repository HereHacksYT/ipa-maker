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
                     OsmanBrowser/BrowserTab.m \
                     OsmanBrowser/TabSwitcherViewController.m \
                     OsmanBrowser/SettingsViewController.m \
                     OsmanBrowser/ConsoleViewController.m \
                     OsmanBrowser/HistoryManager.m \
                     OsmanBrowser/HistoryViewController.m \
                     OsmanBrowser/DownloadManager.m \
                     OsmanBrowser/DownloadsViewController.m \
                     OsmanBrowser/LocalServer.m \
                     OsmanBrowser/StartPage.m \
                     OsmanBrowser/UIStyle.m \
                     OsmanBrowser/AdBlocker.m \
                     OsmanBrowser/SearchEngine.m \
                     OsmanBrowser/AppLock.m \
                     OsmanBrowser/DataReset.m \
                     OsmanBrowser/MediaDownloaderViewController.m \
                     OsmanBrowser/SpeedDialManager.m \
                     OsmanBrowser/OsHereAI.m \
                     OsmanBrowser/AILogoView.m \
                     OsmanBrowser/AIFloatingView.m \
                     OsmanBrowser/AIChatViewController.m

# Info.plist ve ikonların olduğu klasör (ÇOK ÖNEMLİ):
OsmanBrowser_RESOURCE_DIRS = OsmanBrowser/Resources

OsmanBrowser_FRAMEWORKS = UIKit Foundation WebKit QuickLook UniformTypeIdentifiers LocalAuthentication AVFoundation ImageIO
OsmanBrowser_CFLAGS = -fobjc-arc
OsmanBrowser_INSTALL_PATH = /Applications

# "Varsayılan tarayıcı" yetkisi (entitlements.plist) ldid ile imzaya eklenir.
# İmzalama aracın (AltStore/Sideloadly vb.) bu yetkiden şikayet ederse
# aşağıdaki satırı silebilirsin; uygulama yine çalışır.
OsmanBrowser_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
