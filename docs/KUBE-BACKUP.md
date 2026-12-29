# Backups of kube

`kube` takes a ZFS snapshot of every VM disk each hour. `nas` fetches them over the tailnet, and uploads the newest state to Google Drive every night.

| Where | What it keeps | Good for |
| --- | --- | --- |
| `kube`, `vaasapool` | Every hour for a day, every day for a week | Mistakes |
| `nas`, `naspool/kube` | Every hour for two days, every day for a month, every month for half a year | Losing the server |
| Google Drive | Every night since the start of the quarter, encrypted | Losing both. See the [zfs-backup README](../modules/system/services/zfs-backup/README.md#recovery) |

- **VM disks** are in `vaasapool/k8s`, named after their volume in Kubernetes (`pvc-...`). A restored disk looks like the VM lost power at that moment.
- **Forgejo and the K3s database** are copied to `/var/backup` every night at 02:30, which is the dataset `vaasapool/backup`.
- **Not backed up:** the Samba files on `vaasapool`, the SSH host key of the server, and everything about CI jobs: their disks (`vaasapool/ci`) and the images in Forgejo's registry.

If one of the two SSDs dies, nothing has to be restored. Replace it and let the mirror rebuild.

The jobs are in `hosts/kube/backup.nix` and `hosts/nas/backup.nix`. To see how they are doing, run `sudo zrepl status` on `nas`. To fetch now instead of at the next hour, run `sudo zrepl signal wakeup kube` there.

## Restore one VM disk

1. Stop the VM: set `runStrategy: Halted` in its file in `kube-gitops`, and wait until it is gone from `kubectl -n services get vmi`.

2. On `kube`, find the disk and pick a snapshot:

   ```sh
   DISK=$(kubectl -n services get pvc minecraft -o jsonpath='{.spec.volumeName}')
   zfs list -t snapshot -o name,creation vaasapool/k8s/$DISK
   ```

3. Get the old state as a separate disk, `vaasapool/restore`. If `kube` still has the snapshot:

   ```sh
   sudo zfs clone vaasapool/k8s/$DISK@zrepl_... vaasapool/restore
   ```

   Otherwise, [fetch it from `nas`](#fetch-from-nas).

4. Copy it over the disk of the VM. **This overwrites the current state**, but the snapshots of it stay:

   ```sh
   sudo dd if=/dev/zvol/vaasapool/restore of=/dev/zvol/vaasapool/k8s/$DISK bs=1M conv=fsync status=progress
   sudo zfs destroy -r vaasapool/restore
   ```

5. Start the VM again with `runStrategy: Always`.

Don't use `zfs rollback`. It deletes all newer snapshots, and `nas` can't continue from there.

If you only need some files, leave the VM running, stop after step 3 and mount a partition of the copy with `sudo mount -o ro,noload /dev/zvol/vaasapool/restore-part1 /mnt`.

## Fetch from nas

`sudo` needs a password on both servers, so first let your own user do it:

```sh
sudo zfs allow lajp send naspool/kube                # on nas
sudo zfs allow lajp create,mount,receive vaasapool   # on kube
```

Then, on `nas` (log in with `ssh -A`, so that you can go on to `kube` from there):

```sh
zfs list -t snapshot -o name,creation naspool/kube/vaasapool/k8s/pvc-...
zfs send naspool/kube/vaasapool/k8s/pvc-...@zrepl_... | ssh 100.64.0.11 zfs recv vaasapool/restore
```

Take the rights away again afterwards:

```sh
sudo zfs unallow lajp naspool/kube   # on nas
sudo zfs unallow lajp vaasapool      # on kube
```

## Restore Forgejo

`/var/backup/forgejo` has the dumps of the last two days. Older ones are in the snapshots, under `/var/backup/.zfs/snapshot/`. As root on `kube`:

```sh
systemctl stop forgejo
mv /var/lib/forgejo /var/lib/forgejo.old
systemd-tmpfiles --create

mkdir /root/dump && cd /root/dump
nix run nixpkgs#unzip -- -q /var/backup/forgejo/forgejo-dump-....zip
rm -f data/forgejo.db*   # copied while in use, the .sql file is the good one
nix run nixpkgs#sqlite -- data/forgejo.db < forgejo-db.sql

cp -r data custom /var/lib/forgejo/
cp -r repos/. /var/lib/forgejo/repositories/
chown -R git:git /var/lib/forgejo
systemctl start forgejo
```

When everything works, delete `/root/dump` and `/var/lib/forgejo.old`. They contain passwords and keys.

## Restore the whole server

1. **Install NixOS** on both SSDs, with the disk layout in `hosts/kube/disko.nix`. The new system has a new SSH host key: put it in `age.rekey.hostPubkey` in `hosts/kube/default.nix`, run `agenix rekey` and deploy again. Join the tailnet with the old address, `100.64.0.11`, or change it in `hosts/nas/backup.nix`.

2. **Stop K3s** until its database is back: `sudo systemctl stop k3s`.

3. **Bring back the pool.** If `vaasapool` survived, skip this step. Otherwise create it with the same name:

   ```sh
   sudo zpool create -o ashift=12 -m /media/vaasapool vaasapool raidz1 /dev/disk/by-id/...
   sudo zfs create -o com.sun:auto-snapshot=false vaasapool/k8s
   ```

   Give your user the rights from [Fetch from nas](#fetch-from-nas). Then copy the newest state of everything, on `nas`. The disks must keep their names, because the K3s database refers to them:

   ```sh
   for d in $(zfs list -H -o name -t volume -r naspool/kube/vaasapool/k8s) naspool/kube/vaasapool/backup; do
     s=$(zfs list -H -o name -t snapshot -s creation -d 1 $d | tail -1)
     zfs send $s | ssh 100.64.0.11 zfs recv -u ${d#naspool/kube/}
   done
   ```

   And on `kube`:

   ```sh
   sudo zfs set com.sun:auto-snapshot=false vaasapool/backup
   sudo zfs set mountpoint=/var/backup vaasapool/backup
   sudo zfs mount vaasapool/backup   # may say that it already is
   ```

   For CI jobs, create `vaasapool/ci` and push the images again, once Forgejo is back: see "Set up the runners" in `CONTRIBUTING.md` of `kube-gitops`.

   This also brings back disks of VMs that were deleted earlier. The hourly copies to `nas` continue by themselves.

4. **Put back the K3s database**, as root on `kube`:

   ```sh
   rm -rf /var/lib/rancher/k3s/server
   mkdir -p /var/lib/rancher/k3s/server/db
   cp /var/backup/k3s/state.db /var/lib/rancher/k3s/server/db/
   cp /var/backup/k3s/token /var/lib/rancher/k3s/server/
   systemctl start k3s
   ```

   Kubernetes now knows its VMs, disks and secrets again, and starts the VMs. This takes a few minutes, because all container images are downloaded again.

5. **[Restore Forgejo](#restore-forgejo).** Until then, Flux can't fetch `kube-gitops`, but the VMs run without it.

6. Set the Samba passwords again with `sudo smbpasswd -a`.
