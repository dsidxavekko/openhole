# Local install first, then whatever `godot` is on PATH (e.g. Homebrew on macOS).
GODOT        ?= $(firstword $(wildcard $(HOME)/.local/opt/godot/godot) $(shell command -v godot 2>/dev/null) godot)
# First existing path wins: Linux layout in ~/.local/opt, then macOS (Homebrew, ~/.android).
ANDROID_HOME ?= $(firstword $(wildcard $(HOME)/.local/opt/android-sdk /opt/homebrew/share/android-commandlinetools $(HOME)/Library/Android/sdk) $(HOME)/.local/opt/android-sdk)
KEYSTORE     ?= $(firstword $(wildcard $(HOME)/.local/opt/debug.keystore $(HOME)/.android/debug.keystore) $(HOME)/.local/opt/debug.keystore)
ADB          ?= $(firstword $(wildcard $(ANDROID_HOME)/platform-tools/adb) adb)
PKG          := org.openhole.game
APK          := build/openhole.apk

# JDK 21: Linux package path or Homebrew openjdk@21; otherwise keep the environment's.
JAVA_HOME    ?= $(firstword $(wildcard /usr/lib/jvm/java-21-openjdk-amd64 /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home))
export ANDROID_HOME JAVA_HOME
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH     := $(KEYSTORE)
export GODOT_ANDROID_KEYSTORE_DEBUG_USER     := androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD := android

.PHONY: import test smoke apk install run logcat run-pc web serve-web

import:
	out=$$($(GODOT) --headless --import --path . 2>&1); status=$$?; \
	printf '%s\n' "$$out" | grep -Ei "error|warn" || true; \
	exit $$status

# Godot exits with 0 when the -s script itself does not parse, so look for that too.
define run_checked
out=$$(timeout 180 $(GODOT) --headless --path . -s $(1) 2>&1); status=$$?; \
printf '%s\n' "$$out"; \
if printf '%s\n' "$$out" | grep -qE "SCRIPT ERROR|Parse Error"; then exit 1; fi; \
exit $$status
endef

test: import
	$(call run_checked,tests/check_load.gd)
	$(call run_checked,tests/run_tests.gd)

# Runs a full bot-driven match without graphics, e.g. make smoke MODE=battle
MODE ?= classic
smoke: import
	timeout 400 $(GODOT) --headless --fixed-fps 60 --path . -- --autoplay --mode=$(MODE)

# .gdignore keeps Godot from importing build output; created before import runs.
build/.gdignore:
	mkdir -p build
	touch $@

# In out/, not out/web, so it is never served or zipped.
out/.gdignore:
	mkdir -p out
	touch $@

apk: build/.gdignore import
	$(GODOT) --headless --path . --export-debug "Android" $(APK)

install:
	$(ADB) install -r $(APK)
	$(ADB) shell am start -n $(PKG)/com.godot.game.GodotAppLauncher || $(ADB) shell monkey -p $(PKG) 1

run: apk install

logcat:
	$(ADB) logcat -s godot:V

run-pc:
	$(GODOT) --path . --rendering-driver opengl3

# Browser build for itch.io (single-threaded, gl_compatibility renderer)
web: out/.gdignore import
	mkdir -p out/web
	$(GODOT) --headless --path . --export-release "Web" out/web/index.html

# wasm does not load from file://, so serve it over HTTP
serve-web:
	python3 -m http.server 8000 --bind 127.0.0.1 --directory out/web
