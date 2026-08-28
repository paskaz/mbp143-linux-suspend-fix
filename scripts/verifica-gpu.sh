#!/usr/bin/env bash
# ============================================================================
#  verifica-gpu.sh — Dice quale GPU sta pilotando il pannello interno
#  Da lanciare dopo ogni riavvio per capire in che assetto sei.
#  Non serve sudo.
# ============================================================================
set -u
export LANG=C

echo "=== LO SPOOF apple_set_os HA FUNZIONATO? ==="
# Indicatore più affidabile: la scheda che il firmware elegge a primaria.
VGA_INTEL=$(cat /sys/bus/pci/devices/0000:00:02.0/boot_vga 2>/dev/null)
echo "  scheda primaria del firmware: Intel=$VGA_INTEL"
if [ "$VGA_INTEL" = "1" ]; then
    echo "  --> SPOOF ATTIVO: avvio via rEFInd riuscito."
else
    echo "  --> spoof non attivo: avvio per la via normale (Radeon)."
fi

echo
echo "=== LA RADEON E' SUL BUS? ==="
if [ -e /sys/bus/pci/devices/0000:01:00.0 ]; then
    echo "  presente (assetto Radeon: monitor esterni ok, sospensione NO)"
else
    echo "  rimossa dal fixup (assetto Intel: sospensione OK)"
fi

echo
echo "=== CHI HA IL PANNELLO INTERNO (eDP) ==="
TROVATO=""
for c in /sys/class/drm/card*-eDP-*; do
    [ -e "$c/status" ] || continue
    DRV=$(basename "$(readlink -f "$c/../device/driver")" 2>/dev/null)
    ST=$(cat "$c/status")
    printf '  %-22s stato=%-13s driver=%s\n' "$(basename "$c")" "$ST" "$DRV"
    [ "$ST" = "connected" ] && TROVATO="$DRV"
done

echo
echo "=== RISULTATO ==="
case "$TROVATO" in
    i915)
        echo "  INTEL: il pannello è sulla GPU integrata."
        echo "  La sospensione funziona: chiudere il coperchio per provarla."
        ;;
    amdgpu)
        echo "  RADEON: assetto originale."
        echo "  NON sospendere in questa sessione (schermo morto garantito):"
        echo "  il servizio gpu-boot-fixup ha già messo il coperchio su 'ignora'."
        ;;
    *)
        echo "  Situazione da leggere a mano nell'elenco qui sopra."
        ;;
esac
