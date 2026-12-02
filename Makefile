APP      := CalBar
BUNDLE   := build/$(APP).app
INSTALL  := /Applications/$(APP).app

.PHONY: build app install run clean icon

build:
	swift build -c release

# Assemble a signed (ad-hoc) .app bundle in ./build
app: build
	rm -rf "$(BUNDLE)"
	mkdir -p "$(BUNDLE)/Contents/MacOS" "$(BUNDLE)/Contents/Resources"
	cp "$$(swift build -c release --show-bin-path)/$(APP)" "$(BUNDLE)/Contents/MacOS/$(APP)"
	cp Resources/Info.plist "$(BUNDLE)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(BUNDLE)/Contents/Resources/AppIcon.icns"
	codesign --force --sign - "$(BUNDLE)"

# Copy into /Applications and launch (quits a running copy first)
install: app
	-osascript -e 'tell application id "local.calbar.CalBar" to quit'
	rm -rf "$(INSTALL)"
	cp -R "$(BUNDLE)" "$(INSTALL)"
	open "$(INSTALL)"

# Run from ./build without installing
run: app
	-osascript -e 'tell application id "local.calbar.CalBar" to quit'
	open "$(BUNDLE)"

clean:
	rm -rf .build build

# Regenerate Resources/AppIcon.icns from scripts/make-icon.swift
icon:
	rm -rf build/AppIcon.iconset
	swift scripts/make-icon.swift build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
