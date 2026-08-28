#!/usr/bin/env bash
# ============================================================================
#  uninstall.sh — Rimuove tutto e torna alla configurazione originale
#
#  Riporta il Mac a com'era prima di install.sh:
#    1. variabile gpu-power-prefs = discrete (il pannello torna alla Radeon)
#    2. via la voce di avvio rEFInd (le voci originali sono rimaste intatte)
#    3. via rEFInd dalla ESP
#    4. via il servizio gpu-boot-fixup
#    5. RIMETTE LE PROTEZIONI: senza questa ricetta la sospensione è letale
#       su questi Mac, quindi coperchio = ignora e sospensione bloccata.
# ============================================================================
set -u
export LANG=C

[ "$(id -u)" -eq 0 ] || { echo "Va lanciato con sudo: sudo bash uninstall.sh"; exit 1; }

ESP=/boot/efi
EFIVAR="/sys/firmware/efi/efivars/gpu-power-prefs-fa4ce28d-b62f-4c99-9cc3-6815686e30f9"

echo "########## 1. VARIABILE gpu-power-prefs = DISCRETE ##########"
if [ -e "$EFIVAR" ]; then
    chattr -i "$EFIVAR" 2>/dev/null
    # 4 byte di attributi + 0x00 = discrete (default Apple)
    printf '\x07\x00\x00\x00\x00\x00\x00\x00' > "$EFIVAR"
    echo "pannello di nuovo alla Radeon dal prossimo avvio"
else
    echo "variabile assente: nulla da fare"
fi

echo
echo "########## 2. VOCE DI AVVIO rEFInd ##########"
for n in $(efibootmgr | grep "rEFInd-GPU-Intel" | sed 's/^Boot\([0-9A-F]*\).*/\1/'); do
    efibootmgr -b "$n" -B >/dev/null && echo "rimossa Boot$n"
done
efibootmgr | grep "^BootOrder"

echo
echo "########## 3. rEFInd VIA DALLA ESP ##########"
rm -rf "$ESP/EFI/refind"
echo "fatto"

echo
echo "########## 4. SERVIZIO gpu-boot-fixup ##########"
systemctl disable gpu-boot-fixup.service 2>/dev/null
rm -f /etc/systemd/system/gpu-boot-fixup.service /usr/local/sbin/gpu-boot-fixup
rm -f /run/systemd/logind.conf.d/coperchio.conf
systemctl daemon-reload
echo "fatto"

echo
echo "########## 5. PROTEZIONI ANTI-SOSPENSIONE ##########"
# Tornati sulla Radeon, una sospensione = schermo morto + spegnimento
# forzato. Meglio impedirla del tutto, come prima dell'installazione.
mkdir -p /etc/systemd/logind.conf.d
cat > /etc/systemd/logind.conf.d/coperchio.conf <<'CONF'
# La GPU AMD di questo Mac muore a ogni risveglio: il coperchio non sospende.
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
CONF
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target 2>/dev/null
echo "coperchio = ignora; sospensione bloccata"

echo
echo "########## DISINSTALLAZIONE COMPLETATA ##########"
read -rp "Riavviare adesso? [s/N] " r
[ "$r" = "s" ] && reboot
exit 0
