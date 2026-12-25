# VM on `kube`, defined in the kube-gitops repo.
{
  imports = [ ../kubevirt-guest.nix ];

  system.stateVersion = "26.11";

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBAWuca3o8DuudsZvlPz+cK/pUYti8A6TdWCgpBY1vSb";
}
