# OpenStick Network Wizard docs

The wizard is meant to be a **transparent, auditable layer** over NetworkManager, ModemManager, nftables and Tailscale: every change it makes is a short list of ordinary commands that you can read before they run, copy, and run yourself. These pages explain how, and help you go further than the wizard does.

| Page | Read it to… |
|---|---|
| [How it works](how-it-works.md) | Understand the pieces, what happens when you press Apply, plans and undo, permissions, and where everything lives |
| [Command templates](command-templates.md) | Do every wizard setting by hand, plus the advanced NetworkManager options the wizard doesn't expose |
| [Plan examples](plan-examples.md) | See complete real plans (run, undo, cleanup), generated from the code by `scripts/plan-examples.sh` |
| [Multiple configurations](multiple-configurations.md) | Keep several setups and switch between them: scenes, several known networks, scheduled switching, backups |
| [Tutorial](../TUTORIAL.md) | Set up a stick step by step, with the UI and with `nmcli` |

## In the wizard

- **Show commands** next to every Apply opens the Command Preview: each command in order, what it does in plain words, what each setting means, and how it would be undone.
- **Show the commands before every change** (under the Wi-Fi and mobile data switches, and in System) makes the preview appear before *every* change, including taps on the mode switches.
- **Copy as script** / **Download .sh** turns a preview into a shell script you can keep, edit and run over SSH.
- **System → Last change** shows the commands the last change actually ran, with their output.

## Keeping the docs honest

`scripts/plan-examples.sh` runs the real API against a simulated stick and rewrites `plan-examples.md`. `sh scripts/plan-examples.sh --check` fails if the docs no longer match the code.
