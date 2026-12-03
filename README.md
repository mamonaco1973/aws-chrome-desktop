# Chrome Remote Desktop on AWS: Windows Server 2025 + Xubuntu

Two cloud desktops you reach from any browser with **Chrome Remote Desktop**
(CRD): a **Windows Server 2025** host and an **Xubuntu** (Xfce) desktop on
**Ubuntu 26.04 LTS**. Neither host has a single inbound port open. Each host
connects out to Google, and your browser meets it there with a PIN.

The goal is as few manual steps as possible. `./apply.sh` builds everything.
The only manual part is pasting one Google code per host, because CRD
deliberately won't let a script do that. No Active Directory is involved;
each host has one local account.

| Piece | Where | Role |
|---|---|---|
| **Xubuntu desktop** | public subnet | Packer-built AMI (Xfce, XRDP, CRD host, Chrome); no inbound ports |
| **Windows Server 2025** | public subnet | CRD host (curtain mode) and Chrome installed at boot; no inbound ports |
| **Secrets Manager** | regional | crduser's password (the same on both hosts) and the CRD PIN |
| **SSM Run Command** | regional | carries each one-time code to its host |
| **Chrome Remote Desktop** | Google | sign-in, device list, session relay |

## Architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="architecture-dark.svg">
  <img alt="Packer builds a Chrome Desktop AMI (Xfce, XRDP and the Chrome Remote Desktop host) from Canonical's Ubuntu 26.04 LTS image, and the Xubuntu desktop is launched from it. A Windows Server 2025 host runs beside it. Both hosts read their crduser password and the Chrome Remote Desktop PIN from Secrets Manager, and both make outbound HTTPS connections to Google's Chrome Remote Desktop service, where your browser gets a one-time code and later connects with the PIN. register-crd.sh on your workstation sends each code to its host through SSM Run Command, which runs start-host on Xubuntu and remoting_start_host on Windows. Neither host accepts inbound connections; XRDP and RDP are reached through SSM port forwarding, and a shell through Session Manager." src="architecture-light.svg">
</picture>

Regenerate with `python3 make_diagram.py`.

- **`01-network/`**: the VPC (`crd-vpc`, 10.0.0.0/24) with one public subnet,
  and the two secrets: `crduser_credentials_crd` and `pin_crd`.
- **`02-packer/`**: builds a deliberately light Xubuntu AMI from Canonical's
  Ubuntu 26.04 image: `xubuntu-desktop-minimal`, XRDP with an Xfce session,
  the CRD host (`crd.sh`), Google Chrome, and the AWS CLI that user data and
  registration use to read Secrets Manager. It's a CRD demo, not a
  development machine.
- **`03-servers/`**: the two hosts, their IAM role (SSM plus read access to the
  two secrets) and security groups.
- **`register-crd.sh`**: links each host to your Google account.

## Why one manual step remains

A CRD host joins your account with a one-time code from
[remotedesktop.google.com/headless](https://remotedesktop.google.com/headless).
The code:

- **works for one host**, so two hosts need two codes,
- **expires within minutes**, so it can't be supplied before a 30-minute build,
- **needs an interactive Google sign-in**, so a script can't fetch it without
  storing your Google credentials.

Everything around it is scripted. You get the code in **your own** browser,
and `register-crd.sh` runs the host's registration command over SSM. You never
log into either host to set it up.

## Deploy

```bash
git clone https://github.com/mamonaco1973/aws-chrome-desktop.git
cd aws-chrome-desktop
./apply.sh         # 1: VPC + secrets  2: AMI (Packer)  3: hosts  then validate.sh
./register-crd.sh  # link both hosts to your Google account
```

`apply.sh` builds everything and ends with `validate.sh`. Registration is a
separate step: run `./register-crd.sh` from an interactive terminal once the
build is done. For each host it:

1. waits for the host to come online in SSM and finish its user data. Windows
   takes the longest, since it installs the AWS CLI, the CRD host
   and Chrome.
2. prompts:

   ```
   In your browser, open: https://remotedesktop.google.com/headless
   Sign in, click Begin > Next > Authorize, and copy the command shown
   (any OS tab) or just the code. It expires in a few minutes.
   Paste for Xubuntu desktop (Enter to skip):
   ```

   Paste the whole command or just the `4/0A...` code. The script extracts
   the code.
3. runs the registration on the host with the PIN from `pin_crd`. If a code
   has expired, the script asks for a fresh one.

`validate.sh` (run at the end of `apply.sh`, or any time) prints the PIN
and logins:

```
============================================================
BUILD VALIDATION RESULTS
============================================================

Chrome Remote Desktop: https://remotedesktop.google.com/access
PIN (both hosts):      482915
Sign-in (both hosts):  crduser / orange-481920

Windows instance:      i-0123456789abcdef0
Xubuntu instance:      i-0fedcba9876543210

Shell over SSM (no open ports):
  aws ssm start-session --target i-0123456789abcdef0
  aws ssm start-session --target i-0fedcba9876543210

Next: link the hosts to Google with ./register-crd.sh
============================================================
```

Run `./register-crd.sh` again if you skipped a host or to register again.
Use `./register-crd.sh linux` or `./register-crd.sh windows` for one host.

## Connect

1. Open [remotedesktop.google.com/access](https://remotedesktop.google.com/access),
   signed in to the same Google account. **AWS - Xubuntu 26.04** and
   **AWS - Windows 2025** are listed as online.
2. **Xubuntu:** enter the PIN. CRD starts an Xfce session as crduser; there is
   no second login.
3. **Windows:** enter the PIN, then sign in as `crduser` at the RDP-style
   sign-in. CRD runs in curtain mode (below), so the desktop resizes to your
   browser window.

Ordinary clients still work through an SSM tunnel, with no port opened.
Forward a local port, then point the client at `localhost`:

```bash
# XRDP (Xubuntu) or RDP (Windows): then RDP to localhost:53389 as crduser
aws ssm start-session --target <instance-id> \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["3389"],"localPortNumber":["53389"]}'

# A shell on either host, no SSH needed
aws ssm start-session --target <instance-id>
```

This needs the [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)
for the AWS CLI.

## How it works

- **Xubuntu.** The AMI has the CRD host from Google's `.deb`, and
  `/etc/skel/.chrome-remote-desktop-session` starts Xfce through
  `/etc/X11/Xsession`. At boot, user data creates `crduser` with the password
  from Secrets Manager and adds it to `sudo`.
  Registration runs `start-host` as crduser. `start-host` then enables
  `chrome-remote-desktop@crduser` with `sudo -k`, which is why crduser has
  passwordless sudo.
- **Windows curtain mode.** EC2 gives Windows only the Microsoft Basic
  Display Adapter, with a single 800x600 mode, and CRD normally mirrors the
  console. User data sets `RemoteAccessHostRequireCurtain`, so CRD connects
  through a local RDP session instead: any resolution, and the physical
  console stays blank. Google's curtain-mode setup needs RDP without Network
  Level Authentication, so NLA is off. User data also turns off the
  Ctrl+Alt+Del prompt (`DisableCAD`, plus `SoftwareSASGeneration` for the CRD
  menu) and reboots once so the logon settings apply.
- **Windows.** User data installs the AWS CLI, creates `crduser`
  (Administrators, Remote Desktop Users), and installs the CRD host MSI and
  Chrome. Registration runs `remoting_start_host.exe` as SYSTEM, which
  configures the `chromoting` service.
- **One login for both hosts:** `crduser` with a `<word>-<6 digits>` password.
  The PIN is 6 digits, because CRD PINs are digits only.

## Security groups

```
internet ──✗──▶ either host               (no ingress rules at all)
both hosts ─443 out─▶ Google (CRD), AWS (SSM, Secrets Manager)
```

Both hosts share `crd-egress-only`, which has no inbound rules. Everything the
lab uses starts from the host: CRD's connection to Google, the SSM agent,
and Secrets Manager. On Windows, curtain mode's RDP session stays inside the
instance. The only port opened at any point is SSH to Packer's temporary
build instance, for the length of the AMI build.

## Prerequisites

* [An AWS Account](https://aws.amazon.com/console/)
* [Install AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
* [Install Terraform](https://developer.hashicorp.com/terraform/install)
* [Install Packer](https://developer.hashicorp.com/packer/install)
* [Install jq](https://jqlang.github.io/jq/download/)
* A Google account for Chrome Remote Desktop

If this is your first time watching our content, we recommend starting with
this video: [AWS + Terraform: Easy Setup](https://youtu.be/BCMQo0CB9wk).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `register-crd.sh` waits a long time on Windows | Expected: Windows boots slowly and installs three MSIs first. Check `C:\ProgramData\userdata.log` over SSM (`aws ssm start-session --target <instance-id>`). |
| Registration fails with an OAuth or invalid-grant error | The code expired or was already used. Paste a fresh one; the script asks again. |
| The host shows **offline** after registering | Xubuntu: `systemctl status chrome-remote-desktop@crduser` and `~crduser/.config/chrome-remote-desktop/`. Windows: `Get-Service chromoting`. |
| Xubuntu CRD session is a black screen or closes | crduser may also be logged in over XRDP; one Xfce session per user at a time. Sign out of XRDP. |
| User data failed | Xubuntu: `sudo cat /root/userdata.log`. Windows: `C:\ProgramData\userdata.log`. |
| Packer can't SSH to the build instance | The build runs in the public subnet behind a temporary security group. Check that outbound SSH (port 22) isn't blocked where you run Packer. |

## Teardown

```bash
./destroy.sh       # destroys the hosts, deregisters the AMIs, destroys the VPC and secrets
```

The hosts stay in your CRD device list as offline. Delete **AWS - Xubuntu 26.04**
and **AWS - Windows 2025** at [remotedesktop.google.com/access](https://remotedesktop.google.com/access).
There is no supported way to script this, so it stays manual.

## Notes

- **Lab only.** Windows RDP runs without NLA (curtain mode needs it),
  reachable only inside the instance or through an SSM tunnel, and crduser
  is an administrator on both hosts.
- One PIN serves both hosts. Running `./register-crd.sh` again re-registers a
  host with the current `pin_crd`.
