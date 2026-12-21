TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = QuickDial
QuickDial_ARCHS = arm64
QuickDial_FILES = main.m AppDelegate.m DialViewController.m RecentsViewController.m CallDetailViewController.m ContactsViewController.m SettingsViewController.m QDSettings.m PhoneUtils.m QDStore.m QDRecordings.m QDBackup.m QDStorage.m QDLabelSheet.m BlockViewController.m QDBackground.m QDSimPicker.m QDContactsUI.m QDRecColors.m QDNumberPopover.m
QuickDial_FRAMEWORKS = UIKit CoreTelephony AudioToolbox AVFoundation Contacts ContactsUI UserNotifications UniformTypeIdentifiers
QuickDial_CFLAGS = -fobjc-arc
QuickDial_LIBRARIES = sqlite3
QuickDial_CODESIGN_FLAGS = -Sentitlements.plist

# Tweak nhỏ trong SpringBoard để đọc bộ nhớ tạm cho nút Dán
TWEAK_NAME = QuickDialClip
QuickDialClip_FILES = QuickDialClip.x QDCallCard.m QDBackground.m
QuickDialClip_CFLAGS = -fobjc-arc
QuickDialClip_FRAMEWORKS = UIKit Contacts AudioToolbox
QuickDialClip_LIBRARIES = sqlite3

include $(THEOS_MAKE_PATH)/application.mk
include $(THEOS_MAKE_PATH)/tweak.mk
