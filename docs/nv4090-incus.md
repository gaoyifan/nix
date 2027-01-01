# nv4090 Incus administration

Connect to the host on SSH port 822. Run the Incus commands in this guide
on the host as an Incus administrator. Grant membership in `incus-admin`
only to trusted administrators. Members have full control of the host.

Users connect through `incus-login` on port 2222 over the campus network or
Tailscale. They need no host account or Incus permissions. Each user's VM
is an unprivileged Incus system container in the local `default` project.
The instance name must match the user's login name.

## Create an Ubuntu VM

Replace `alice` with the username throughout this guide. Start the name with
a lowercase letter and use only lowercase letters, digits and hyphens.
Do not end the name with a hyphen or use `root` or a system account name.

Save the user's OpenSSH public key as `alice.pub` and verify its fingerprint
with the user. Omit `-p` to apply the `default` Ubuntu profile automatically.

```sh
ssh-keygen -lf alice.pub
incus launch ubuntu-lts-cloud alice -c user.ssh_key="$(cat alice.pub)"
incus exec alice -- cloud-init status --wait --long
incus exec alice -- ssh-keygen -lf /home/alice/.ssh/authorized_keys
incus exec alice -- runuser -u alice -- nvidia-smi -L
```

Wait for cloud-init to finish installing packages. Check that the installed
key fingerprint matches the one you verified and that both GPUs appear.
If initialization fails, inspect `/var/log/cloud-init-output.log` inside the VM.

## Connect to a VM

Before the first login, run `ssh-keygen -lf /var/lib/incus-login/host_ed25519.pub`
on the host. Give the user the fingerprint so they can verify the gateway's
host key. Users can run these commands on a client connected to Tailscale.
On the campus network, substitute a reachable address for the hostname.

```sh
ssh -p 2222 alice@nv4090.ts.gaof.net
sftp -P 2222 alice@nv4090.ts.gaof.net
```

Use TCP forwarding for VS Code Remote-SSH. The VM does not need to run `sshd`.
On the host, run `incus-last` to list successful gateway connections newest
first, or `incus-lastlog` to see the latest connection per username. Both
show the username, host-local date and time, and source IP. History covers
the retained journal and includes deleted VMs and SFTP connections.
For raw gateway logs, run `journalctl -u 'incus-login@*'`.

## Replace a user's SSH key

The gateway reads `~/.ssh/authorized_keys` inside the VM on every login.
Verify the new key with the user. Update both the initial configuration and
the live file so that reinitializing the VM cannot restore the old key.

These commands replace **all keys** in the file with the contents of `new.pub`.
Existing sessions stay connected.

```sh
ssh-keygen -lf new.pub
incus config set alice user.ssh_key="$(cat new.pub)"
incus exec alice -- runuser -u alice -- sh -c 'umask 077; cat > "$HOME/.ssh/authorized_keys.new" && mv "$HOME/.ssh/authorized_keys.new" "$HOME/.ssh/authorized_keys"' < new.pub
```

## Disable a VM

Disable automatic startup and stop the VM. This interrupts all jobs in the VM.

```sh
incus config set alice boot.autostart=false
incus stop alice
```

## Resources and isolation

- The Ubuntu 26.04 LTS profile provides isolated UID/GID mappings, passwordless
  sudo inside the VM, shared GPUs and support for nested containers.
- The `default` and `nixos` profiles currently limit each VM to 52 GiB of RAM
  and 16 GiB of swap. All VMs and host processes share 64 GiB of host swap.
  GPU memory and disk space have no per-user reservations.
- All VMs share the host kernel. Grant access only to trusted users.
- All VMs use `incusbr0`. Isolated bridge ports cannot communicate directly.
  The host trusts this bridge, so VMs can reach services listening on the host.
- The host blocks forwarding in both directions through `tailscale0`. A VM
  that needs Tailscale access can run its own Tailscale client.

## Maintain profiles and restore the host

NixOS manages `incus-login`, the `nixos` profile and the read-only NVIDIA
user-space libraries and tools that match the host driver. Specify `-p nixos`
when creating a NixOS instance.

Use `incus profile edit default` to maintain the Ubuntu profile directly.
Changes affect all instances using that profile.

Run the following commands **only when setting up an empty Incus installation**.

```sh
incus image copy images:ubuntu/26.04/cloud local: --alias ubuntu-lts-cloud --auto-update
incus profile edit default < /etc/incus/default.yaml
```

After a host driver update, wait until the new NVIDIA kernel module is loaded.
Then restart the Ubuntu VMs that use the read-only mounts and check the driver
version with `nvidia-smi` inside each VM.

When adding a service instance, remember that `incus-login` accepts login
attempts for any running instance with a matching local username. Review that
account's authorized keys before exposing the instance to users.
