#!/usr/bin/env bash
# ============================================================================
#  install.sh — Sospensione funzionante su MacBook Pro 15" 2016/2017 + Linux
#
#  Sposta il pannello interno sulla GPU Intel integrata, l'unica
#  configurazione in cui il risveglio dalla sospensione funziona.
#  Vedi README.md per la spiegazione completa e le limitazioni.
#
#  Cosa fa, in ordine:
#    0. controlli preliminari e BACKUP completo (voci EFI + partizione ESP)
#    1. variabile NVRAM gpu-power-prefs = integrated (sposta il pannello)
#    2. rEFInd sulla ESP con spoof_osx_version (senza, il firmware ignora la
#       variabile quando avvia un non-macOS)
#    3. voce di avvio EFI per rEFInd, PRIMA nell'ordine; le voci esistenti
#       restano intatte come ripiego automatico
#    4. servizio gpu-boot-fixup: a ogni avvio rimuove la Radeon dal bus e
#       disattiva d3cold; su un avvio via Radeon rimette coperchio=ignora
#    5. sblocca la sospensione (unmask) e rimuove le vecchie protezioni
#
#  SE SCHERMO NERO al riavvio: accensione forzata, poi riaccendere tenendo
#  premuto ⌥ (Option) e scegliere "EFI Boot" → si torna alla situazione di prima.
# ============================================================================
set -u
export LANG=C

[ "$(id -u)" -eq 0 ] || { echo "Va lanciato con sudo: sudo bash install.sh"; exit 1; }

ESP=/boot/efi
EFIVAR="/sys/firmware/efi/efivars/gpu-power-prefs-fa4ce28d-b62f-4c99-9cc3-6815686e30f9"
STAMP=$(date +%Y%m%d-%H%M%S)
ERRORI=0

# ----------------------------------------------------------------------------
echo "########## 0. CONTROLLI E BACKUP ##########"

# Modello: la ricetta è pensata per i 15" 2016/2017. Su altri Mac avvisa.
MODELLO=$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo sconosciuto)
case "$MODELLO" in
    MacBookPro13,3|MacBookPro14,3) echo "modello: $MODELLO (supportato)" ;;
    *)  echo "ATTENZIONE: modello '$MODELLO' non testato (attesi 13,3/14,3)."
        read -rp "Continuare comunque? [s/N] " r; [ "$r" = "s" ] || exit 1 ;;
esac

[ -f "$ESP/EFI/ubuntu/shimx64.efi" ] || { echo "manca $ESP/EFI/ubuntu/shimx64.efi"; exit 1; }
mount | grep -q efivars || { echo "efivarfs non montato"; exit 1; }
command -v efibootmgr >/dev/null || { echo "manca efibootmgr"; exit 1; }

# La ESP: ricava disco e numero di partizione da dove è montata /boot/efi
ESP_DEV=$(findmnt -no SOURCE "$ESP")                       # es. /dev/nvme0n1p1
ESP_DISK="/dev/$(lsblk -no PKNAME "$ESP_DEV")"             # es. /dev/nvme0n1
ESP_PART=$(cat "/sys/class/block/$(basename "$ESP_DEV")/partition")
echo "ESP: $ESP_DEV (disco $ESP_DISK, partizione $ESP_PART)"

BK="/root/backup-intel-$STAMP"
mkdir -p "$BK"
efibootmgr -v > "$BK/efibootmgr.prima" 2>&1
tar czf "$BK/esp.tar.gz" -C "$ESP" EFI
echo "backup in $BK (voci EFI + intera cartella EFI della ESP)"

# ----------------------------------------------------------------------------
echo
echo "########## 1. VARIABILE gpu-power-prefs = INTEGRATED ##########"
# Byte da 0xbb/gpu-switch: 4 byte di attributi (NV+BS+RT) + 0x01 = integrated
[ -e "$EFIVAR" ] && chattr -i "$EFIVAR" 2>/dev/null
printf '\x07\x00\x00\x00\x01\x00\x00\x00' > "$EFIVAR" || { echo "ERRORE scrittura variabile"; ERRORI=1; }
echo "contenuto: $(od -An -tx1 "$EFIVAR" | head -1)  (attesi: 07 00 00 00 01 00 00 00)"

# ----------------------------------------------------------------------------
echo
echo "########## 2. rEFInd CON SPOOF SULLA ESP ##########"
# Il binario: dalla copia locale della repo, o estratto dal pacchetto Ubuntu
# (dpkg-deb non richiede installazione: rEFInd NON diventa il boot manager
# del sistema, ne copiamo solo il binario dove serve a noi).
QUI="$(cd "$(dirname "$0")" && pwd)"
REFIND_BIN=""
[ -f "$QUI/refind_x64.efi" ] && REFIND_BIN="$QUI/refind_x64.efi"
if [ -z "$REFIND_BIN" ]; then
    TMP=$(mktemp -d)
    ( cd "$TMP" && apt-get download refind >/dev/null 2>&1 && dpkg-deb -x refind_*.deb fs )
    REFIND_BIN="$TMP/fs/usr/share/refind/refind/refind_x64.efi"
fi
[ -f "$REFIND_BIN" ] || { echo "ERRORE: refind_x64.efi non trovato (serve rete o il file nella repo)"; exit 1; }

mkdir -p "$ESP/EFI/refind"
cp "$REFIND_BIN" "$ESP/EFI/refind/refind_x64.efi"
cat > "$ESP/EFI/refind/refind.conf" <<'CONF'
# Configurazione minima: parte da sola in 3 secondi.
# spoof_osx_version: il firmware crede che parta macOS e quindi rispetta
# gpu-power-prefs, instradando il pannello sulla GPU Intel.
timeout 3
textonly
scanfor manual
spoof_osx_version 10.9
default_selection "Ubuntu"
menuentry "Ubuntu" {
    loader /EFI/ubuntu/shimx64.efi
}
CONF
echo "rEFInd pronto in EFI/refind (le altre voci della ESP sono intatte)"

# ----------------------------------------------------------------------------
echo
echo "########## 3. VOCE DI AVVIO EFI ##########"
# Toglie eventuali voci create da esecuzioni precedenti (idempotenza),
# poi crea la voce e la mette prima nell'ordine. Le voci esistenti restano:
# se rEFInd non partisse, il firmware scala da solo alla successiva.
for n in $(efibootmgr | grep "rEFInd-GPU-Intel" | sed 's/^Boot\([0-9A-F]*\).*/\1/'); do
    efibootmgr -b "$n" -B >/dev/null
done
efibootmgr -c -d "$ESP_DISK" -p "$ESP_PART" -L "rEFInd-GPU-Intel" \
           -l '\EFI\refind\refind_x64.efi' >/dev/null || { echo "ERRORE efibootmgr"; ERRORI=1; }
efibootmgr | grep -E "^BootOrder|rEFInd-GPU-Intel"

# ----------------------------------------------------------------------------
echo
echo "########## 4. SERVIZIO gpu-boot-fixup ##########"
# A ogni avvio decide il comportamento in base a chi pilota il pannello.
cat > /usr/local/sbin/gpu-boot-fixup <<'FIXUP'
#!/bin/sh
# Adatta GPU e coperchio all'avvio corrente. Installato da
# mbp143-linux-suspend-fix; eseguito da gpu-boot-fixup.service.
INTEL_VGA=$(cat /sys/bus/pci/devices/0000:00:02.0/boot_vga 2>/dev/null)
mkdir -p /run/systemd/logind.conf.d

if [ "$INTEL_VGA" = "1" ]; then
    # Pannello su Intel: la sospensione può funzionare.
    # La Radeon va tolta dal bus: il suo risveglio rotto ucciderebbe tutto.
    if [ -e /sys/bus/pci/devices/0000:01:00.0 ]; then
        echo 0000:01:00.0 > /sys/bus/pci/drivers/amdgpu/unbind 2>/dev/null
        echo 1 > /sys/bus/pci/devices/0000:01:00.0/remove 2>/dev/null
    fi
    # d3cold spento sui bridge: senza, risvegli lenti o falliti (wiki Gentoo)
    for d in /sys/bus/pci/devices/*/d3cold_allowed; do
        echo 0 > "$d" 2>/dev/null
    done
    # Nessun override: il coperchio sospende (default di logind)
    rm -f /run/systemd/logind.conf.d/coperchio.conf
else
    # Pannello su Radeon (avvio di ripiego): sospendere = schermo morto.
    # Protezione: il coperchio non sospende in questa sessione.
    cat > /run/systemd/logind.conf.d/coperchio.conf <<'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF
fi
exit 0
FIXUP
chmod +x /usr/local/sbin/gpu-boot-fixup

cat > /etc/systemd/system/gpu-boot-fixup.service <<'UNIT'
[Unit]
Description=Adatta GPU e coperchio in base a chi pilota il pannello
DefaultDependencies=no
After=sysinit.target
Before=systemd-logind.service graphical.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/gpu-boot-fixup
RemainAfterExit=yes

[Install]
WantedBy=sysinit.target
UNIT
systemctl daemon-reload
systemctl enable gpu-boot-fixup.service >/dev/null 2>&1
echo "servizio installato e abilitato"

# ----------------------------------------------------------------------------
echo
echo "########## 5. SBLOCCO DELLA SOSPENSIONE ##########"
# Rimuove le protezioni tipiche di chi convive col problema (target
# mascherati, coperchio ignorato in modo fisso): ora servono solo negli
# avvii via Radeon, e lì ci pensa il servizio.
systemctl unmask sleep.target suspend.target hibernate.target hybrid-sleep.target 2>/dev/null
rm -f /etc/systemd/logind.conf.d/coperchio.conf
echo "sospensione sbloccata"

# ----------------------------------------------------------------------------
echo
if [ "$ERRORI" -ne 0 ]; then
    echo "########## ERRORI: correggere prima di riavviare. Backup in $BK ##########"
    exit 1
fi
cat <<'TESTO'
########## INSTALLAZIONE COMPLETATA ##########
Al prossimo avvio: rEFInd (testo, 3s) → GRUB → Ubuntu sulla GPU Intel.
Dopo il riavvio verifica con:   bash scripts/verifica-gpu.sh
Se il risultato e' INTEL: chiudere il coperchio, contare fino a 5, riaprire.

SE SCHERMO NERO: accensione forzata → riaccendere con ⌥ (Option) premuto
→ scegliere "EFI Boot" → si torna alla situazione di prima.
TESTO
read -rp "Riavviare adesso? [s/N] " r
[ "$r" = "s" ] && reboot
exit 0
