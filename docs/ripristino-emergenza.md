# 🆘 Ripristino d'emergenza

Tutte le vie d'uscita, dalla più leggera alla più drastica. La catena di avvio
installata è fatta apposta per non lasciare mai a piedi: le voci di avvio
originali **non vengono mai toccate**.

## Schermo nero dopo l'installazione

1. Tenere premuto il tasto di accensione finché il Mac si spegne.
2. Riaccendere **tenendo premuto ⌥ (Option)**: compare il selettore di avvio
   del firmware Apple.
3. Scegliere **"EFI Boot"** → parte Ubuntu per la via originale (Radeon).
4. Da lì, due strade:
   - `sudo bash uninstall.sh` per rimuovere tutto, oppure
   - correggere e riprovare (i backup sono in `/root/backup-intel-<data>/`).

> In un avvio via Radeon il servizio `gpu-boot-fixup` mette automaticamente
> il coperchio su "ignora": niente rischio di schermo morto da sospensione
> accidentale nemmeno in emergenza.

## rEFInd non compare / il Mac avvia direttamente Ubuntu

Il firmware è scalato alla voce successiva (è il comportamento previsto se
rEFInd manca o è corrotto). Verificare e ricreare:

```bash
efibootmgr                      # c'è la voce rEFInd-GPU-Intel? è prima?
sudo bash install.sh            # idempotente: sistema tutto da solo
```

## Tornare all'assetto originale per una sola sessione

Riavviare con **⌥ (Option)** premuto e scegliere **"EFI Boot"**: Radeon
attiva, monitor esterni funzionanti, niente sospensione. Al riavvio
successivo (senza ⌥) si torna automaticamente all'assetto Intel.

## Reset NVRAM (l'ultima spiaggia)

Se l'avvio è irrimediabilmente rotto: riaccendere tenendo premuti
**Cmd + Alt + P + R** finché il suono di avvio si sente una seconda volta
(o il logo compare e scompare due volte).

Effetti:
- cancella `gpu-power-prefs` → pannello di nuovo alla Radeon
- cancella l'ordine di avvio → il firmware ripiega su
  `\EFI\BOOT\BOOTX64.EFI` (la copia di shim che nessuno ha toccato) → Ubuntu
  parte normalmente

Dopo il reset, per riavere la sospensione: `sudo bash install.sh`.

## Ripristinare i backup a mano

Ogni esecuzione di `install.sh` salva in `/root/backup-intel-<data>/`:

| File | Contenuto | Ripristino |
|---|---|---|
| `efibootmgr.prima` | voci e ordine di avvio EFI | ricrearle con `efibootmgr -c ...` |
| `esp.tar.gz` | intera cartella `EFI/` della ESP | `sudo tar xzf esp.tar.gz -C /boot/efi` |
