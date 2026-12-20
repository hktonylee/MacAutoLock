APP := .build/Auto Lock.app

.PHONY: app
app:
	swift build -c release
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp Info.plist "$(APP)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(APP)/Contents/Resources/"
	cp "$$(swift build -c release --show-bin-path)/MacAutoLock" "$(APP)/Contents/MacOS/"
	codesign --force --sign - "$(APP)"
