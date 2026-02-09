#!/bin/bash
# sys-inv — inventario de software e imágenes de contenedores
# Copyright (C) 2026 Heiliv
# SPDX-License-Identifier: GPL-3.0-only

greenColour="\e[0;32m\033[1m"
endColour="\033[0m\e[0m"
redColour="\e[0;31m\033[1m"
blueColour="\e[0;34m\033[1m"
yellowColour="\e[0;33m\033[1m"
purpleColour="\e[0;35m\033[1m"
turquoiseColour="\e[0;36m\033[1m"
grayColour="\e[0;37m\033[1m"

usage(){ echo -e "${yellowColour}Usage:${endColour} $0 [-h|--help] [--no-color] [-o|--out PATH] [--list-appimaged] [-f|--format txt|json] [--format=txt|json]"; }

distroName () {
	if source /etc/os-release 2>/dev/null || source /usr/lib/os-release 2>/dev/null ; then
		dist="${ID:-}"
		if [[ -n "$dist" ]]; then
			echo "$dist"
		else
			echo -e "\n${redColour}[!] Distro ID not found in os-release.${endColour}\n" >&2
			exit 1
		fi
	else
		echo -e "\n${redColour}[!] os-release not found.${endColour}\n" >&2
		exit 1
	fi
}

has () { command -v "$1" >/dev/null 2>&1; }

has timeout || { echo -e "${redColour}[!] Missing 'timeout' (coreutils). Install it first.${endColour}" >&2; exit 1; }

WARN_FILE="$(mktemp -t pkglist-warnings.XXXXXX)"
trap 'rm -f "$WARN_FILE"' EXIT

warn() {
	printf '%s\n' "$1" >>"$WARN_FILE"
	[[ "$FORMAT" == "txt" ]] && echo -e "${yellowColour}[!] $1${endColour}"
}

list_installed() {
	case "$1" in
		dpkg)		dpkg-query -W -f='${binary:Package}\n' ;;
		apt)		apt-mark showmanual ;;
		pacman)		pacman -Qq ;;
		aur)		pacman -Qmq 2>/dev/null ;;
		rpm)		rpm -qa --qf '%{NAME}\n' 2>/dev/null | sort -u ;;
		dnf)		dnf repoquery --installed --qf '%{name}\n' 2>/dev/null | sort -u ;;
		yum)		yum repoquery --installed --qf '%{name}\n' 2>/dev/null | sort -u ;;
		flatpak)	timeout 3 flatpak list --app --columns=application 2>/dev/null ;;
		snap)		timeout 3 snap list 2>/dev/null | awk 'NR>1{print $1}' ;;
		pkcon)		timeout 5 pkcon get-packages 2>/dev/null | awk '{print $1}' ;;
		nix)		timeout 5 nix-env -q 2>/dev/null ;;
		guix)		timeout 5 guix package -I 2>/dev/null | awk '{print $1}' ;;
		brew)		timeout 5 brew list --formula 2>/dev/null; timeout 5 brew list --cask 2>/dev/null ;;
		pipx)		timeout 3 pipx list --short 2>/dev/null ;;
		npm)		timeout 5 npm -g ls --depth=0 --parseable 2>/dev/null | awk -F/ 'NR>1{print $NF}' ;;
		cargo)		timeout 5 cargo install --list 2>/dev/null | awk -F: '/:/{print $1}' ;;
		docker)
			if ! docker image ls >/dev/null 2>&1; then
				warn "docker not accessible (daemon/permissions)."
				return 0
			fi
			timeout 3 docker image ls --format '{{.Repository}}:{{.Tag}}' 2>/dev/null
			;;
		podman)
			if ! podman image ls >/dev/null 2>&1; then
				warn "podman not accessible."
				return 0
			fi
			timeout 3 podman image ls --format '{{.Repository}}:{{.Tag}}' 2>/dev/null
			;;
		*) return 1 ;;
	esac
}

pms=()
aur_helpers=()
has_aur=false
rpm_helpers=()
has_rpm_compat=false

FORMAT="txt"
NO_COLOR=false
LIST_APPIMAGED=false
OUT=""
DISTRO="$(distroName)"
extras=(
	flatpak
	snap
	pkcon
	nix
	guix
	brew
	docker
	podman
	pipx
	npm
	cargo
)

while [[ $# -gt 0 ]]; do
	case "$1" in
		-h|--help)
			usage; exit 0
			;;
		-f|--format)
			[[ $# -ge 2 ]] || { echo -e "${redColour}[!] Missing value for --format.${endColour}" >&2; exit 1; }
			FORMAT="$2"; shift 2
			;;
		--format=*)
			FORMAT="${1#*=}"; shift
			;;
		--no-color)
			NO_COLOR=true; shift
			;;
		-o|--out)
			[[ $# -ge 2 ]] || { echo -e "${redColour}[!] Missing value for --out.${endColour}" >&2; exit 1; }
			OUT="$2"; shift 2
			;;
		--out=*)
			OUT="${1#*=}"; shift
			;;
		--list-appimaged)
			LIST_APPIMAGED=true; shift
			;;
		--)
			shift; break
			;;
		*)
			echo -e "${redColour}[!] Unknown option:${endColour} $1" >&2
			exit 1
			;;
	esac
done

case "$FORMAT" in
	txt|json) ;;
	*) echo -e "${redColour}[!] Invalid format:${endColour} $FORMAT (allowed: txt, json)" >&2; exit 1 ;;
esac

if $NO_COLOR || [[ ! -t 1 ]]; then
	greenColour=""; endColour=""
	redColour=""; blueColour=""; yellowColour=""
	purpleColour=""; turquoiseColour=""; grayColour=""
fi

if [[ -n "$OUT" ]]; then
	mkdir -p "$(dirname -- "$OUT")" 2>/dev/null || true
	exec 3>&1
	exec > >(tee "$OUT" >&3)
fi

case "$DISTRO" in
	pop|debian|ubuntu|mint|kali)
		has dpkg-query || { echo -e "${redColour}[!] dpkg-query not found.${endColour}" >&2; exit 1; }
		pms+=("dpkg")
		has apt-mark && pms+=("apt")
		;;
	arch|manjaro|endeavouros|cachyos)
		has pacman || { echo -e "${redColour}[!] pacman not found.${endColour}" >&2; exit 1; }
		pms+=("pacman")
		has yay  && aur_helpers+=("yay")  && has_aur=true
		has paru && aur_helpers+=("paru") && has_aur=true
		;;
	fedora|nobara)
		has rpm || { echo -e "${redColour}[!] rpm not found.${endColour}" >&2; exit 1; }
		pms+=("rpm")
		has dnf && rpm_helpers+=("dnf") && has_rpm_compat=true
		has yum && rpm_helpers+=("yum") && has_rpm_compat=true
		;;
	*)
		echo -e "${redColour}[!] Unsupported distro ID:${endColour} $DISTRO" >&2
		exit 1
		;;
esac

for item in "${extras[@]}"; do
	has "$item" && pms+=("$item")
done

if [[ "$FORMAT" == "json" ]]; then
	has jq || { echo -e "${redColour}[!] Missing 'jq'. Install it for JSON output.${endColour}" >&2; exit 1; }

	{
		jq -n --arg distro "$DISTRO" '{distro: $distro}'

		for pm_name in "${pms[@]}"; do
			pm_out="$(list_installed "$pm_name" 2>/dev/null || true)"
			jq -R -s --arg key "$pm_name" 'split("\n") | map(select(length>0)) | {($key): .}' <<<"$pm_out"
		done

		if $has_aur; then
			aur_out="$(list_installed "aur" 2>/dev/null || true)"
			jq -R -s --arg key "aur" 'split("\n") | map(select(length>0)) | {($key): .}' <<<"$aur_out"
		fi

		if $has_rpm_compat; then
			for item in "${rpm_helpers[@]}"; do
				rpm_out="$(list_installed "$item" 2>/dev/null || true)"
				jq -R -s --arg key "$item" 'split("\n") | map(select(length>0)) | {($key): .}' <<<"$rpm_out"
			done
		fi

		if $LIST_APPIMAGED; then
			app_out="$(timeout 10 find "$HOME" -maxdepth 4 -type f -iname '*.AppImage' 2>/dev/null || true)"
			jq -R -s --arg key "appimaged" 'split("\n") | map(select(length>0)) | {($key): .}' <<<"$app_out"
		fi

		jq -R -s --arg key "warnings" 'split("\n") | map(select(length>0)) | {($key): .}' <"$WARN_FILE"
	} | jq -s 'add'
else
	for pm_name in "${pms[@]}"; do
		echo -e "${greenColour}== ${pm_name} ==${endColour}"
		list_installed "$pm_name" | sed '/^$/d'
		echo
	done

	if $has_aur; then
		echo -e "${greenColour}== aur (helpers: ${aur_helpers[*]}) ==${endColour}"
		list_installed "aur" | sed '/^$/d'
		echo
	fi

	if $has_rpm_compat; then
		for item in "${rpm_helpers[@]}"; do
			echo -e "${greenColour}== ${item} ==${endColour}"
			list_installed "$item" | sed '/^$/d'
			echo
		done
	fi

	if $LIST_APPIMAGED; then
		if has find; then
			echo -e "${greenColour}== appimaged ==${endColour}"
			timeout 10 find "$HOME" -maxdepth 4 -type f -iname '*.AppImage' 2>/dev/null | sed '/^$/d'
			echo
		else
			echo -e "${redColour}[!] 'find' not found.${endColour}" >&2
		fi
	fi
fi

if [[ -n "$OUT" ]]; then
	echo -e "${greenColour}[+] Exported:${endColour} $OUT" >&3
fi