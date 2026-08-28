# 💤 Working suspend on MacBook Pro 15" (2016/2017) + Linux

![Platform](https://img.shields.io/badge/hardware-MacBookPro13%2C3%20%7C%2014%2C3-silver?logo=apple)
![OS](https://img.shields.io/badge/OS-Ubuntu%2024.04-E95420?logo=ubuntu&logoColor=white)
![Status](https://img.shields.io/badge/suspend-working-brightgreen)
![License](https://img.shields.io/badge/license-MIT-blue)

**English** · [Italiano](#-italiano)

> Suspend/resume (close the lid → standby, open it → everything back in ~2
> seconds) has always been broken on 15" MacBook Pro 2016/2017 under Linux:
> the AMD GPU never survives a wake-up. This repository contains the complete
> recipe — verified on a real MacBookPro14,3 — that makes it work by driving
> the internal panel with the integrated Intel GPU.

## The problem

On dual-GPU 15" MacBook Pros (Intel HD 630 + AMD Radeon Pro 450–560), Apple's
firmware powers off the Intel GPU when booting anything that is not macOS,
leaving the internal panel wired to the Radeon. On resume, the Radeon fails
to reload its power-controller firmware:

```text
amdgpu: SMU load firmware failed
amdgpu 0000:01:00.0: PM: failed to resume async: error -22
amdgpu 0000:01:00.0: ring sdma0 timeout
```

The system actually wakes up — only the screen is dead — forcing a hard
power-off, which dirties the EFI partition and slows down later boots. This
happens on **every kernel** (verified on 6.17 and 7.0) and in **every sleep
mode**: S3 deep, s2idle, and even S4 hibernation, which dies at the same spot
during the atomic snapshot. The full account of six failed attempts is in
[docs/diagnosi.md](docs/diagnosi.md) (Italian; error signatures are universal).

## The solution

The maintained community sources ([Gentoo wiki], [Dunedan/mbp-2016-linux])
are explicit: on the 15" models, *"resume only works when using the internal
Intel GPU"*. Four pieces are required — **all together**; guides that fail
usually apply only some of them:

```text
power on
   │
   ▼
rEFInd  ──  spoof_osx_version: "macOS is booting"        (piece 2)
   │
   ▼
Apple firmware reads gpu-power-prefs = integrated         (piece 1)
   │        └─► eDP panel routed to the Intel HD 630
   ▼
shim → GRUB → Linux (on Intel)
   │
   ▼
gpu-boot-fixup.service                                    (pieces 3 & 4)
   ├─► Radeon removed from the PCI bus (it is what dies on resume)
   └─► d3cold disabled on PCI bridges (slow/failed wake-ups otherwise)
   │
   ▼
systemctl suspend  ✅  clean wake-up in ~2 seconds
```

1. **NVRAM variable `gpu-power-prefs` = integrated** — tells the firmware to
   hand the panel to the Intel GPU. This is the piece most guides miss: the
   spoof alone powers the Intel on, but the screen stays on the Radeon.
2. **`apple_set_os` at every boot** (rEFInd with `spoof_osx_version`) —
   without it, the firmware ignores the variable when booting a non-macOS.
3. **Radeon removed from the PCI bus at every boot** — even as a secondary
   GPU, its broken resume would still kill suspend.
4. **`d3cold_allowed = 0` on PCI bridges** — without it, wake-ups are slow or
   fail ([Gentoo wiki]).

## Installation

**Requirements**: MacBookPro13,3 or 14,3 · Ubuntu or derivatives booting via
UEFI (`shimx64.efi` in `/boot/efi/EFI/ubuntu/`) · internet connection (to
fetch rEFInd on first run).

```bash
git clone https://github.com/paskaz/mbp143-linux-suspend-fix.git
cd mbp143-linux-suspend-fix
sudo bash install.sh
```

The installer takes a full backup (EFI boot entries + ESP) into
`/root/backup-intel-<date>/`, explains every step, and asks before rebooting.
After the reboot:

```bash
bash scripts/verifica-gpu.sh
```

If it reports **INTEL**: close the lid, count to 5, open it. 🎉

## What changes

| | Before | After |
|---|---|---|
| Lid closed | dead screen, forced power-off | true standby (S3, ~0.5 W) |
| Lid opened | — | ~2 s wake-up, session intact |
| Boot | straight to GRUB | +3 s of rEFInd (text), fully automatic |
| Power draw | Radeon always on (~7 W) | Radeon off: longer battery life |
| Active GPU | AMD Radeon Pro | Intel HD 630 |

## Limitations (read them!)

- **No external video output** (USB-C/Thunderbolt → DisplayPort): those ports
  are wired to the Radeon, which gets removed. When an external monitor is
  needed: reboot holding **⌥ Option** and pick **"Ubuntu"** — that session
  runs on the Radeon (monitor works, suspend does not; a service
  automatically sets the lid to "ignore" as protection).
- **3D performance** = Intel HD 630. For heavy 3D work, same path: ⌥ at boot.
- **An NVRAM reset** (Cmd+Alt+P+R) clears the variable and the boot order,
  reverting to the Radeon. Remedy: run `install.sh` again.
- The Radeon is **never modified in any way**: it is only set aside at each
  boot. Everything is reversible.

## Uninstall

```bash
sudo bash uninstall.sh
```

Restores the original setup — and, since suspend is lethal without this
recipe, it also restores the protections (lid ignored, sleep targets masked).

## 🆘 Black screen after installing?

1. Hold the power button until the Mac turns off.
2. Power on **holding ⌥ (Option)**.
3. Pick **"EFI Boot"** → Linux boots the original way (Radeon).
4. From there: `sudo bash uninstall.sh`, or retry.

Full emergency guide: [docs/ripristino-emergenza.md](docs/ripristino-emergenza.md).

## Credits and sources

- [Gentoo wiki] — Apple MacBook Pro 15" (2016): the base recipe and the d3cold workaround
- [Dunedan/mbp-2016-linux] — Linux status on 2016/2017 MacBook Pros
- [0xbb/gpu-switch](https://github.com/0xbb/gpu-switch) — the exact `gpu-power-prefs` bytes
- [0xbb/apple_set_os.efi](https://github.com/0xbb/apple_set_os.efi) — the original hack
- [rEFInd](https://www.rodsbooks.com/refind/) by Roderick W. Smith — with `spoof_osx_version` built in
- [roadrunner2's gist](https://gist.github.com/roadrunner2/1289542a748d9a104e7baec6a92f9cd7) — Linux on Touch Bar MacBook Pros

## License

[MIT](LICENSE) — © 2026 Pasquale Rienzo

---

# 🇮🇹 Italiano

> La sospensione (coperchio chiuso → standby, coperchio aperto → tutto
> com'era in ~2 secondi) sui MacBook Pro 15" 2016/2017 con Linux è rotta da
> sempre: la GPU AMD non sopravvive a nessun risveglio. Questa repository
> contiene la ricetta completa — verificata su un MacBookPro14,3 reale — che
> la fa funzionare spostando il pannello interno sulla GPU Intel integrata.

## Il problema

Sui MacBook Pro 15" con doppia GPU (Intel HD 630 + AMD Radeon Pro 450–560),
il firmware Apple spegne la Intel quando avvia un sistema diverso da macOS e
lascia lo schermo interno cablato alla Radeon. Al risveglio la Radeon non
ricarica il firmware del proprio controller di potenza:

```text
amdgpu: SMU load firmware failed
amdgpu 0000:01:00.0: PM: failed to resume async: error -22
amdgpu 0000:01:00.0: ring sdma0 timeout
```

Il sistema in realtà si risveglia — è solo lo schermo a essere morto — e
l'unica uscita è lo spegnimento forzato, che sporca la partizione EFI e
rallenta gli avvii successivi. Succede su **qualsiasi kernel** (verificato su
6.17 e 7.0) e in **qualsiasi modalità**: S3 deep, s2idle, e perfino
l'ibernazione S4, che muore nello stesso punto durante l'istantanea atomica.
La cronaca completa dei sei tentativi falliti è in
[docs/diagnosi.md](docs/diagnosi.md).

## La soluzione

Le fonti mantenute della comunità ([wiki Gentoo][Gentoo wiki],
[Dunedan/mbp-2016-linux]) sono esplicite: sui modelli 15" *"resume only works
when using the internal Intel GPU"* (il risveglio funziona solo con la GPU
Intel interna). Servono **quattro pezzi, tutti insieme** — le guide che
falliscono ne applicano solo alcuni:

```text
accensione
   │
   ▼
rEFInd  ──  spoof_osx_version: "sta partendo macOS"      (pezzo 2)
   │
   ▼
il firmware Apple legge gpu-power-prefs = integrated      (pezzo 1)
   │        └─► pannello eDP instradato sulla Intel HD 630
   ▼
shim → GRUB → Linux (su Intel)
   │
   ▼
gpu-boot-fixup.service                                    (pezzi 3 e 4)
   ├─► Radeon rimossa dal bus PCI (è lei che muore al risveglio)
   └─► d3cold disattivato sui bridge (altrimenti risvegli lenti/falliti)
   │
   ▼
systemctl suspend  ✅  risveglio pulito in ~2 secondi
```

1. **Variabile NVRAM `gpu-power-prefs` = integrated** — ordina al firmware di
   dare il pannello alla Intel. È il pezzo che quasi tutte le guide
   dimenticano: lo spoof da solo accende la Intel, ma lo schermo resta sulla
   Radeon.
2. **`apple_set_os` a ogni avvio** (rEFInd con `spoof_osx_version`) — senza,
   il firmware ignora la variabile quando avvia un non-macOS.
3. **Radeon rimossa dal bus PCI a ogni avvio** — anche da scheda secondaria,
   il suo risveglio rotto ucciderebbe comunque la sospensione.
4. **`d3cold_allowed = 0` sui bridge PCI** — senza, il risveglio è lento o
   fallisce ([wiki Gentoo][Gentoo wiki]).

## Installazione

**Requisiti**: MacBookPro13,3 o 14,3 · Ubuntu o derivate con avvio UEFI
(`shimx64.efi` in `/boot/efi/EFI/ubuntu/`) · connessione a internet (per
scaricare rEFInd la prima volta).

```bash
git clone https://github.com/paskaz/mbp143-linux-suspend-fix.git
cd mbp143-linux-suspend-fix
sudo bash install.sh
```

L'installer esegue un backup completo (voci di avvio EFI + partizione ESP) in
`/root/backup-intel-<data>/`, spiega ogni passo e chiede conferma prima di
riavviare. Dopo il riavvio:

```bash
bash scripts/verifica-gpu.sh
```

Se il risultato è **INTEL**: chiudere il coperchio, contare fino a 5,
riaprirlo. 🎉

## Cosa cambia

| | Prima | Dopo |
|---|---|---|
| Coperchio chiuso | schermo morto, spegnimento forzato | standby vero (S3, ~0,5 W) |
| Coperchio aperto | — | risveglio in ~2 s, sessione intatta |
| Avvio | GRUB diretto | +3 s di rEFInd (testo), tutto automatico |
| Consumo | Radeon sempre accesa (~7 W) | Radeon spenta: più autonomia |
| GPU attiva | AMD Radeon Pro | Intel HD 630 |

## Limitazioni (da leggere!)

- **Niente uscite video esterne** (USB-C/Thunderbolt → DisplayPort): sono
  cablate alla Radeon, che viene rimossa. Quando serve un monitor esterno:
  riavviare tenendo premuto **⌥ Option** e scegliere **"Ubuntu"** — quella
  sessione gira sulla Radeon (monitor funzionante, sospensione no; un
  servizio imposta automaticamente il coperchio su "ignora" come protezione).
- **Prestazioni 3D** = Intel HD 630. Per lavori 3D pesanti, stessa via: ⌥
  all'avvio.
- **Un reset NVRAM** (Cmd+Alt+P+R) cancella la variabile e l'ordine di avvio:
  si torna alla Radeon. Rimedio: rilanciare `install.sh`.
- La Radeon **non viene modificata in alcun modo**: viene solo messa da parte
  a ogni avvio. Tutto è reversibile.

## Disinstallazione

```bash
sudo bash uninstall.sh
```

Riporta tutto com'era — e, dato che senza questa ricetta la sospensione è
letale, ripristina anche le protezioni (coperchio ignorato, sospensione
bloccata).

## 🆘 Schermo nero dopo l'installazione?

1. Tenere premuto il tasto di accensione finché il Mac si spegne.
2. Riaccendere **tenendo premuto ⌥ (Option)**.
3. Scegliere **"EFI Boot"** → Linux parte per la via originale (Radeon).
4. Da lì: `sudo bash uninstall.sh`, oppure riprovare.

Guida completa alle emergenze:
[docs/ripristino-emergenza.md](docs/ripristino-emergenza.md).

## Crediti e fonti

- [wiki Gentoo][Gentoo wiki] — Apple MacBook Pro 15" (2016): la ricetta base e il workaround d3cold
- [Dunedan/mbp-2016-linux] — stato di Linux sui MBP 2016/2017
- [0xbb/gpu-switch](https://github.com/0xbb/gpu-switch) — i byte esatti di `gpu-power-prefs`
- [0xbb/apple_set_os.efi](https://github.com/0xbb/apple_set_os.efi) — l'hack originale
- [rEFInd](https://www.rodsbooks.com/refind/) di Roderick W. Smith — con `spoof_osx_version` integrato
- [gist di roadrunner2](https://gist.github.com/roadrunner2/1289542a748d9a104e7baec6a92f9cd7) — Linux sui MBP con Touch Bar

## Licenza

[MIT](LICENSE) — © 2026 Pasquale Rienzo

[Gentoo wiki]: https://wiki.gentoo.org/wiki/Apple_MacBook_Pro_15-inch_(2016,_Intel,_Four_Thunderbolt_3_Ports)
[Dunedan/mbp-2016-linux]: https://github.com/Dunedan/mbp-2016-linux
