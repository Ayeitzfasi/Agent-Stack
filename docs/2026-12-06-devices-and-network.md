# Devices and network

## Devices

| Device | Holds | Notes |
|---|---|---|
| This Mac | Approved checkouts | Check any IT restrictions before setup |
| Second Mac | Separately authorised checkouts | Use setup-mac and verify access in both directions |
| Phone | Nothing | Orca Mobile, paired through Orca Relay. Needs no Tailscale (decision 14). Used to check in and steer |

Both Macs stay on and plugged in. Either can be carried and opened elsewhere. With Vorssaint switched on, a Mac does not sleep at all, even on battery with the lid shut (decision 15). So switch Vorssaint off before unplugging a Mac or putting it in a bag: then it sleeps as usual, and work pauses until it is opened again.

## Tailscale

Tailscale links the two Macs to each other, and it waits until the second Mac (decision 14). The phone does not need it.

- Use the free Tailscale Personal plan on the second Mac before release (decision 14). The owner controls sign-in and admin settings.
- Each device gets a private `100.x` address that works across any wifi or mobile network.
- The phone uses Orca Relay (decision 14).
- Only the owner may change key expiry in the admin console. An expired key requires a new sign-in.
- SSH is a separate thing: a way to open a terminal on another machine. Orca does not need it for this setup.

## Staying awake

- No `pmset` change (decision 15). Vorssaint keeps the Mac awake when switched on. Switch it off before unplugging or closing the lid.
- Never `sudo pmset -a disablesleep 1`. A laptop that cannot sleep overheats in a bag.
- Orca and Tailscale go in Login Items.
- The owner chooses the macOS update schedule. FileVault locks the disk after a restart. Remote access waits for a local unlock. Only the owner may arrange a one-time authenticated restart.

## What does not sync

- Claude Code session history stays on the Mac it ran on. The handoff note is how work moves between Macs.
- Plugins and skills are installed per Mac. The bootstrap script handles that.
- Orca bots live on one Mac. Their `SOUL.md` files are kept in this repo so they can be recreated.
- Code moves between Macs through GitHub. Never through a synced folder such as OneDrive. Sync tools corrupt git folders.

## Reaching one Mac from the other

Orca's Remote Orca Servers feature (beta) lets one Mac show workspaces running on the other. Orca Mobile pairs through Orca Relay. A workspace card shows a host badge once the sidebar holds workspaces from more than one machine.
