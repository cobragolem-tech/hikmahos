#!/bin/sh
# Hikmah OS 2.0 (Zahida) — Markaz Terminal Startup Banner
# Edit MARKAZ_WEBSITE / MARKAZ_SOCIAL below anytime to customize your branding.

MARKAZ_OS="Hikmah OS 2.0 (Zahida)"
MARKAZ_WEBSITE="hikmahos.org"
MARKAZ_SOCIAL="@hikmahos"

C_RST='\033[0m'
C_CYN='\033[1;36m'
C_BLU='\033[1;34m'
C_WHT='\033[1;37m'
C_DIM='\033[0;90m'
C_GRN='\033[0;32m'

printf "\n"
printf "  ${C_CYN}Welcome to Markaz${C_RST} ${C_DIM}— Hikmah Command Center${C_RST}\n"
printf "  ${C_DIM}──────────────────────────────────────────────${C_RST}\n"
printf "  ${C_BLU}OS      ${C_DIM}:${C_RST} ${C_WHT}%s${C_RST}\n" "$MARKAZ_OS"
printf "  ${C_BLU}Kernel  ${C_DIM}:${C_RST} %s\n" "$(uname -r)"
printf "  ${C_BLU}User    ${C_DIM}:${C_RST} ${C_GRN}%s@%s${C_RST}\n" "$(id -un)" "$(hostname)"
printf "  ${C_BLU}Web     ${C_DIM}:${C_RST} %s  ${C_DIM}|${C_RST}  %s\n" "$MARKAZ_WEBSITE" "$MARKAZ_SOCIAL"
printf "  ${C_DIM}──────────────────────────────────────────────${C_RST}\n"
printf "\n"
