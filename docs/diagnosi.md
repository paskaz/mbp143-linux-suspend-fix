# La diagnosi: 6 test falliti prima della soluzione

Cronaca tecnica di una mattinata su un **MacBookPro14,3** (15" 2017, i7-7820HQ,
Intel HD 630 + Radeon Pro 560) con Ubuntu 24.04. Chi possiede lo stesso Mac
può risparmiarsi le stesse ore: **nessuna di queste strade funziona**, e le
firme d'errore permettono di riconoscere subito lo stesso vicolo cieco.

## Il sintomo di partenza

Chiusura del coperchio → alla riapertura schermo nero, sistema apparentemente
morto, unico rimedio lo spegnimento forzato. Nei log, a ogni risveglio:

```text
amdgpu 0000:01:00.0: PM: failed to resume async: error -22
amdgpu 0000:01:00.0: ring sdma0 timeout, signaled seq=157833, emitted seq=157835
amdgpu 0000:01:00.0: GPU reset begin!. Source: 1
amdgpu: last message was failed ret is 0        ← ripetuto ogni ~5s, per sempre
```

Dettaglio importante scoperto strada facendo: **il sistema in realtà si
risveglia** (tastiera e rete rispondono). È solo lo schermo a essere morto,
perché il firmware Apple lo cabla alla Radeon quando avvia un non-macOS.
Ogni spegnimento forzato lascia sporca la partizione EFI (`Dirty bit is set`)
e rallenta gli avvii successivi di ~4 secondi di fsck.

## Test 1 — s2idle invece di deep: FALLITO

Ipotesi: `deep` (S3) toglie corrente ai bus PCIe; `s2idle` li tiene alimentati.

```bash
echo s2idle > /sys/power/mem_sleep && systemctl suspend
```

Esito: la macchina entra in sospensione e **non la sveglia più niente** —
né la tastiera né la sveglia hardware (`rtcwake -m freeze -s 45` non torna).
Due sorgenti di risveglio indipendenti fallite = s2idle si pianta in discesa.

## Test 2 — S3 con thunderbolt.host_reset=0 + pcie_port_pm=off + amdgpu.runpm=0: PARZIALE

Il trace del risveglio incolpava il reset del router USB4:

```text
WARNING: drivers/thunderbolt/ctl.c:1131 at tb_cfg_read+0x73/0x120
tb_switch_reset ← tb_resume_noirq        tb_cfg_read: -108
```

Esito: **due problemi su tre risolti** (niente più crash Thunderbolt, discesa
pulita, sonno vero di 18 secondi) — questi due parametri sono rimasti anche
nella configurazione finale. Ma la Radeon continua a morire:

```text
amdgpu 0000:01:00.0: PM: dpm_run_callback(): pci_pm_resume returns -22
```

## Test 3 — amdgpu.dpm=0: FALLITO (e costoso)

Ipotesi: il colpevole è powerplay (la gestione dinamica della potenza).

Esito: identico. In più `dpm=0` **elimina il monitoraggio termico** della GPU
(sparisce l'intera cartella hwmon: niente temperatura, niente consumo).
Rimosso subito. La firma vera, finalmente ben visibile:

```text
amdgpu: SMU load firmware failed
amdgpu: fw load failed
amdgpu: smu firmware loading failed
amdgpu 0000:01:00.0: amdgpu_device_ip_resume failed (-22)
```

**Questa è la causa radice**: dopo un ciclo di alimentazione la GPU non
accetta più l'upload del firmware nel proprio SMC. Non è configurabile via
parametri: fallisce a monte di tutto.

## Test 4 — Ibernazione (S4): FALLITO, stessa causa

Ipotesi: l'ibernazione riparte da un avvio a freddo, e a freddo la GPU
funziona sempre.

Esito: sorpresa amara. Per scattare l'istantanea atomica il kernel fa un
mini ciclo interno spegni/riaccendi dei dispositivi, e la Radeon muore **lì**,
prima ancora di scrivere l'immagine su disco:

```text
amdgpu: SMU load firmware failed
#PF: supervisor write access in kernel mode      ← crash in iowrite32
PM: Image not found (code -22)                   ← al riavvio: nessuna immagine
```

## Test 5 — spoof apple_set_os da solo: FALLITO (ma istruttivo)

rEFInd con `spoof_osx_version 10.9`, chainload da GRUB.

Esito: `boot_vga` resta sulla Radeon, la Intel prova ad agganciare il pannello
e non lo trova (`[ENCODER:109:DDI A/PHY A] failed to retrieve link info,
disabling eDP`). **Lo spoof accende la Intel ma non le dà lo schermo**: il
mux resta puntato sulla Radeon. Era metà della ricetta.

## Test 6 — kernel 6.17 invece di 7.0: FALLITO

Ipotesi: regressione del kernel HWE appena installato.

Esito: firma identica sul 6.17. Non è il kernel: è il modo in cui il firmware
Apple lascia la GPU dopo un power cycle quando il sistema non è macOS.

## La svolta

Le fonti mantenute della comunità
([wiki Gentoo](https://wiki.gentoo.org/wiki/Apple_MacBook_Pro_15-inch_(2016,_Intel,_Four_Thunderbolt_3_Ports)),
[Dunedan/mbp-2016-linux](https://github.com/Dunedan/mbp-2016-linux)) sono
esplicite: *"For the 15" models with additional AMD GPU **resume only works
when using the internal Intel GPU**"*. E per spostare il pannello sulla Intel
servono **quattro pezzi insieme** — il test 5 ne aveva uno solo:

1. variabile NVRAM `gpu-power-prefs` = integrated (il pezzo mancante, byte
   esatti da [0xbb/gpu-switch](https://github.com/0xbb/gpu-switch))
2. spoof `apple_set_os` a ogni avvio
3. Radeon rimossa dal bus PCI a ogni avvio
4. `d3cold_allowed=0` sui bridge

Applicati tutti e quattro (→ `install.sh`): **prima S3 pulita nella storia
della macchina**, risveglio in ~2 secondi, zero errori GPU nei log.

```text
14:20:54 PM: suspend entry (deep)
14:21:14 ACPI: PM: Waking up from system sleep state S3
          (nessun errore amdgpu)
```
