TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = QuickDial
QuickDial_FILES = main.m AppDelegate.m DialViewController.m ContactsViewController.m PhoneUtils.m
QuickDial_FRAMEWORKS = UIKit AudioToolbox Contacts
QuickDial_CFLAGS = -fobjc-arc
QuickDial_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
