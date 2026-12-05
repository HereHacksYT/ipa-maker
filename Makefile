ARCHS = arm64
TARGET = iphone:clang:latest:16.0
THEOS_PACKAGE_SCHEME = ipa
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = BlokDunya
BlokDunya_FILES = App/BlokDunyaApp.swift App/ContentView.swift
BlokDunya_FRAMEWORKS = SwiftUI WebKit
BlokDunya_SWIFT_VERSION = 5.0
include $(THEOS_MAKE_PATH)/application.mk
