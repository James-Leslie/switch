.PHONY: app run install stop test icon pictures clean

app:            ## Build build/Switch.app
	Scripts/build-app.sh

stop:           ## Quit any running Switch (only one copy runs at a time)
	-pkill -x Switch && while pgrep -x Switch >/dev/null; do sleep 0.1; done

run: app stop   ## Build, then launch the build
	open build/Switch.app

install: app    ## Build, copy to /Applications, and launch
	@# Another app could be called Switch: only ever stop and replace this one.
	@if [ -d /Applications/Switch.app ] && [ "$$(defaults read /Applications/Switch.app/Contents/Info CFBundleIdentifier 2>/dev/null)" != "com.jamesleslie.Switch" ]; then \
		echo "/Applications/Switch.app is a different app; not replacing it"; exit 1; \
	fi
	@$(MAKE) --no-print-directory stop
	rm -rf /Applications/Switch.app
	cp -R build/Switch.app /Applications/Switch.app
	@# To macOS an ad-hoc signed build is a new app each time, and what was allowed for the last
	@# one stays switched on in System Settings without working. Forgotten, so Switch asks again.
	@if codesign -dv /Applications/Switch.app 2>&1 | grep -q "Signature=adhoc"; then \
		tccutil reset Accessibility com.jamesleslie.Switch >/dev/null; \
		tccutil reset ScreenCapture com.jamesleslie.Switch >/dev/null; \
		echo "Ad-hoc signed: Switch will ask for its permissions again"; \
	fi
	open /Applications/Switch.app

test:           ## Run the tests (the plugin path is needed with Command Line Tools and no Xcode)
	swift test -Xswiftc -plugin-path -Xswiftc "$$(xcode-select -p)/usr/lib/swift/host/plugins/testing"

icon:           ## Regenerate Resources/AppIcon.icns and docs/icon.png
	swift Scripts/make-icon.swift Resources/AppIcon.icns
	sips -s format png -Z 256 Resources/AppIcon.icns --out docs/icon.png >/dev/null

pictures:       ## Regenerate the README's animations in docs/
	Scripts/make-pictures.sh

clean:
	rm -rf .build build
