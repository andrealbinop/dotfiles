#!/bin/bash

echo "Disabling window animations and UI effects"
defaults write NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false
defaults write NSGlobalDomain NSWindowResizeTime -float 0.001
defaults write NSGlobalDomain com.apple.swipescrolldirection -bool false
defaults write com.apple.dock launchanim -bool false
defaults write com.apple.dock expose-animation-duration -float 0.1
defaults write com.apple.dock autohide-time-modifier -float 0
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.WindowManager StandardHideWidgets -bool true

echo "Always hiding Dock"
defaults write com.apple.dock autohide -bool true

echo "Removing all pinned icons from the Dock"
defaults write com.apple.dock persistent-apps -array
defaults write com.apple.dock persistent-others -array

echo "Setting background wallpaper to solid black"
osascript -e 'tell application "System Events" to tell every desktop to set picture to "/System/Library/Desktop Pictures/Solid Colors/Black.png"'

echo "Disabling transparency"
defaults write com.apple.universalaccess reduceTransparency -bool true

echo "Disabling Mission Control animations"
defaults write com.apple.dock workspaces-swoosh-animation-off -bool YES

echo "Disabling Spotlight indexing (major performance win in VMs)"
sudo mdutil -a -i off

echo "Disabling Siri"
defaults write com.apple.assistant.support "Assistant Enabled" -bool false

echo "Disabling Dictation"
defaults write com.apple.HIToolbox AppleDictationAutoEnable -int 0
defaults write com.apple.assistant.support "Dictation Enabled" -bool false

echo "Disabling Translate features"
defaults write com.apple.Translate AutoTranslateEnabled -bool false 2>/dev/null || true

echo "Disabling Notification Center"
launchctl unload -w /System/Library/LaunchAgents/com.apple.notificationcenterui.plist 2>/dev/null

echo "Disabling Handoff"
defaults write com.apple.coreservices.useractivityd ActivityAdvertisingAllowed -bool false
defaults write com.apple.coreservices.useractivityd ActivityReceivingAllowed -bool false

echo "Disabling iCloud Drive sync"
defaults write NSGlobalDomain NSDocumentSaveNewDocumentsToCloud -bool false

echo "Disabling Time Machine local snapshots"
sudo tmutil disablelocal 2>/dev/null

echo "Disabling automatic updates"
sudo softwareupdate --schedule off

echo "Restarting affected services"
killall Dock
killall Finder