TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = QuickDial
QuickDial_FILES = main.m AppDelegate.m DialViewController.m RecentsViewController.m CallDetailViewController.m ContactsViewController.m PhoneUtils.m QDStore.m
QuickDial_FRAMEWORKS = UIKit AudioToolbox Contacts ContactsUI UserNotifications
QuickDial_CFLAGS = -fobjc-arc
QuickDial_LIBRARIES = sqlite3
QuickDial_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
