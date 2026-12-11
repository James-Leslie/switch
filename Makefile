.PHONY: app run install stop test icon clean

app:            ## Build build/Switch.app
	Scripts/build-app.sh

stop:           ## Quit any running Switch (only one copy runs at a time)
	-pkill -x Switch && while pgrep -x Switch >/dev/null; do sleep 0.1; done

run: app stop   ## Build, then launch the build
	open build/Switch.app

install: app stop  ## Build, copy to /Applications, and launch
	rm -rf /Applications/Switch.app
	cp -R build/Switch.app /Applications/Switch.app
	open /Applications/Switch.app

test:           ## Run the tests (the plugin path is needed with Command Line Tools and no Xcode)
	swift test -Xswiftc -plugin-path -Xswiftc "$$(xcode-select -p)/usr/lib/swift/host/plugins/testing"

icon:           ## Regenerate Resources/AppIcon.icns and docs/icon.png
	swift Scripts/make-icon.swift Resources/AppIcon.icns
	sips -s format png -Z 256 Resources/AppIcon.icns --out docs/icon.png >/dev/null

clean:
	rm -rf .build build
