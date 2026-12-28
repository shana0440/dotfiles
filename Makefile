.PHONY: nixos nixos-update home home-linux home-mac home-wsl update shell-memory

DOTFILES := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))

NIX_FLAGS = --extra-experimental-features "nix-command flakes"

NIX_SYSTEM ?= $(shell nix $(NIX_FLAGS) eval --impure --raw --expr builtins.currentSystem)
NIX_ARCH = $(firstword $(subst -, ,$(NIX_SYSTEM)))

IS_WSL = $(shell if [ -n "$$WSL_DISTRO_NAME" ] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then printf true; else printf false; fi)

update:
	nix $(NIX_FLAGS) flake update --refresh --flake "$(DOTFILES)"
	$(MAKE) home
	nvim --headless "+Lazy! sync" +qa

nixos:
	sudo nixos-rebuild switch -I "nixos-config=$(DOTFILES)/nixos/configuration.nix"

nixos-update:
	sudo nixos-rebuild switch --upgrade -I "nixos-config=$(DOTFILES)/nixos/configuration.nix"

home:
	@if [ "$$(uname -s)" = Darwin ]; then \
		$(MAKE) home-mac; \
	elif [ "$$(uname -s)" = Linux ]; then \
		if [ "$(IS_WSL)" = true ]; then \
			$(MAKE) home-wsl; \
		else \
			$(MAKE) home-linux; \
		fi; \
	else \
		echo "Unsupported OS. Use home-linux, home-mac, or home-wsl explicitly." >&2; \
		exit 1; \
	fi

home-linux:
	home-manager $(NIX_FLAGS) switch --flake "$(DOTFILES)#$(or $(HOME_CONFIG),kwguo-$(NIX_ARCH)-linux)"
	systemctl --user restart rex

home-mac:
	home-manager $(NIX_FLAGS) switch --flake "$(DOTFILES)#$(or $(HOME_CONFIG),kwguo-$(NIX_ARCH)-darwin)"

home-wsl:
	home-manager $(NIX_FLAGS) switch --flake "$(DOTFILES)#$(or $(HOME_CONFIG),kwguo-$(NIX_ARCH)-linux-wsl)"

shell-memory:
	@pids="$$(pgrep -f '^([^ ]*/)?quickshell( |$$)')"; \
	if [ -z "$$pids" ]; then echo "quickshell is not running" >&2; exit 1; fi; \
	for pid in $$pids; do \
		echo "quickshell pid $$pid"; \
		awk '/^(Rss|Pss|Private_Dirty|Swap):/ { printf "%-15s %8.1f MiB\n", $$1, $$2 / 1024 }' /proc/$$pid/smaps_rollup; \
		awk '/^VmHWM:/ { printf "%-15s %8.1f MiB\n", "Peak_Rss:", $$2 / 1024 }' /proc/$$pid/status; \
	done
