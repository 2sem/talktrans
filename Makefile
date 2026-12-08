# Tuist is pinned in mise.toml (4.217.0).
# Workspace/scheme: talktrans.xcworkspace / App (see Workspace.swift, xcodebuild -list).
TUIST := mise x -- tuist
WORKSPACE := talktrans.xcworkspace
SCHEME := App

.PHONY: help setup init install generate generate-open generate-no-cache generate-clean build test cache clean install-clean graph archive archive-clean
.PHONY: ins gen ca s i c ic b t g gc gn o gr ar r
.PHONY: ig go bt rebuild

# Show the most common shortcuts without running any setup
help:
	@printf '%s\n' \
		'make s        First-time setup (requires git-secret and the GPG key)' \
		'make i        Install dependencies' \
		'make g        Generate the workspace' \
		'make o        Generate and open in Xcode' \
		'make b        Build' \
		'make t        Run tests' \
		'make ig       Install and generate' \
		'make go       Install, generate, and build' \
		'make bt       Build and test' \
		'make c        Remove this checkout’s Tuist dependencies and generated Xcode files' \
		'make r        Clean locally, install, generate, and build' \
		'make ar       Clean, generate without cache, and archive'

# First-time bootstrap: tools, secrets, packages, workspace
setup: init
	git secret reveal
	$(MAKE) ig

# Install mise (if missing, needs Homebrew) and the tuist version pinned in mise.toml
init:
	@command -v mise >/dev/null 2>&1 || brew install mise
	mise install

# Resolve Swift package dependencies
install:
	$(TUIST) install

# Generate the Xcode workspace
generate:
	$(TUIST) generate --no-open

# Generate the Xcode workspace and open it
generate-open:
	$(TUIST) generate

# Generate building every package from source (cache profile none)
generate-no-cache:
	$(TUIST) generate --no-open --cache-profile none

# Remove project-local artifacts, re-fetch, then generate
generate-clean: install-clean
	$(MAKE) generate

# Build the app
build:
	$(TUIST) build

# Run tests
test:
	$(TUIST) test

# Warm the binary cache
cache:
	$(TUIST) cache warm

# Remove only generated files in this checkout; leave shared caches untouched.
clean:
	rm -rf -- Tuist/.build talktrans.xcworkspace Projects/App/App.xcodeproj

# Remove project-local artifacts, then re-fetch packages
install-clean: clean
	$(MAKE) install

# Generate the dependency graph without external dependencies
graph:
	$(TUIST) graph --skip-external-dependencies

# Archive the current generation into Xcode's Organizer
archive:
	xcodebuild archive \
		-workspace $(WORKSPACE) \
		-scheme $(SCHEME) \
		-configuration Release \
		-destination 'generic/platform=iOS' \
		-allowProvisioningUpdates

# Archive a release. Never archive off a cached generation: `tuist cache` stores
# xcframeworks with no dSYMs, so prebuilt frameworks get linked and the dSYMs
# Crashlytics needs are never produced.
archive-clean: install-clean
	$(MAKE) generate-no-cache
	$(MAKE) archive

# --- Short aliases ---
ins: install
gen: generate
ca: cache
s: setup
i: install
c: clean
ic: install-clean
b: build
t: test
g: generate
gc: generate-clean
gn: generate-no-cache
o: generate-open
gr: graph
ar: archive-clean
r: rebuild

# --- Combos (each step waits for the previous one) ---

# Resolve packages, then generate the workspace
ig: install
	$(MAKE) generate

# Resolve packages, generate the workspace, then build
go: ig
	$(MAKE) build

# Build then run tests
bt: build
	$(MAKE) test

# Project-local reset: clean, re-fetch, regenerate, build
rebuild: generate-clean
	$(MAKE) build
