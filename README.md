# homelab-k8s-omni-bootstrap
Easy-to-run scripts for bootstrapping a Sidero Labs Omni controller

## Prequel

These instructions are for deploying Omni as a pet (vs livestock), but at least it's a designer pet and can be recreated pretty quickly/easily. To follow the design principle of not allowing circular dependencies (Omni in a K8s cluster managed by Omni), Omni runs as its own VM; Omni runs in a container, but you will have to manage the OS. One could take a less manual approach and deploy via Helm chart, but the author isn't that smart yet.

The technology stack used is
* Proxmox
* Sidero Labs' Omni (+ Talos Linux for K8s and its management
* Authentik for SSO
* Cilium 1.19.4 (initially)
* TrueNAS' tns-csi driver to manage iSCSI volumes
* Let's Encrypt for SSL certs via Certbot
* Cloudflare for DNS-01 ACME challenges

These steps are all loosely based on sources from around the web:
* Official Sidero Labs instructions
* https://andreivasiliu.com/need-for-speed-automating-proxmox-k8s-clusters-with-talos-omni
* https://integrations.goauthentik.io/infrastructure/omni/ <-- Authentik/Omni instructions

# Installation

## Overall Prereqs
- Cloudflare manages a DNS zone which will be used by Certbot, and you'll need an API token with all the right permissions to use the DNS-01 challenge method
- Authentik is already deployed and accessible via DNS and has SSL configured
- omni.whatever DNS entry is already created and points to the IP of the Omni VM
- Brew is installed on the Omni VM (https://github.com/Homebrew/install)
- Run your own local DNS (Pihole, etc) as you'll need to create a bunch of DNS entries you probably don't need publicly nor do you want to manage local hosts files

## Omni VM Prereqs
- Debian Trixie
- Set a static IP or DHCP reservation
- Put you Cloudflare API token in assets/cloudflare.ini.template
- Update assets/private.env.template to use your own values

## Omni

```bash
# remove the old junk
sudo apt remove $(dpkg --get-selections docker.io docker-compose docker-doc podman-docker containerd runc | cut -f1)

# install required packages
sudo apt-get install -y git curl openssl

# upgrade
sudo apt-get update && sudo apt-get upgrade

# install docker via the helper script
curl -fsSL https://test.docker.com -o test-docker.sh
sudo sh test-docker.sh

# grab this repo
cd ~
git clone https://github.com/discojohnson/homelab-k8s-omni-bootstrap

# run the prereqs and then launch Omni
cd homelab-k8s-omni-bootstrap/scripts
sudo sh 00_prereqs.sh
sudo sh 01_launch_omni.sh
```

## Proxmox Provider
Follow step 3 from this blog (https://andreivasiliu.com/need-for-speed-automating-proxmox-k8s-clusters-with-talos-omni/#step-2-configure-the-omni-infrastructure-provider) to create a Provider named proxmox. Place the values in assets/proxmox_provider.env.template file.
Next update assets/proxmox_provider.config.yaml.template to include the URL for your proxmox cluster, as well as the tokenID and tokenSecret values for the API token you create which has permissions to deploy and destroy these clusters. Admin is probably fine for home users. Example workflow from (https://andreivasiliu.com/need-for-speed-automating-proxmox-k8s-clusters-with-talos-omni/#step-1-create-a-proxmox-api-token).

Then run the script to put it together and deploy
```bash
sudo sh 02_proxmox_provider.sh
```

## Install omnictl

```bash
brew install siderolabs/tap/sidero-tools
```

Next follow step 4 from this blog (https://andreivasiliu.com/need-for-speed-automating-proxmox-k8s-clusters-with-talos-omni/#step-4-install-and-configure-omnictl) to do the configuration. This isn't worth me scripting yet. Basically, log in to Omni, download the omniconfig, and place it as ~/.talos/omni/config

## Import Machine Classes

Use machine-classes/samples/control-plane.yaml.template to define how your control plane VMs should run. Repeat for worker.yaml.template for the worker nodes. Place these modifications in the ../working/ directory so you can add them all at once with a single command. Note that you may need to modify, at a minimum, the storage_selector value first.

```bash
omnictl apply -f machine-classes/working/
```

## Install helm

```bash
brew install helm
```

## Configure TrueNAS CSI

Following the official instructions (https://www.truenas.com/docs/solutions/integrations/csi-driver/administrators-guide/) you'll need to create an API token for a user to create the iSCSI volumes. Modify the values in assets/truenas.env.template with whatever is right for your environment.

```bash
sudo sh 03_truenas-csi.sh
```

## Configure ArgoCD single-node cluster

This is a multi-step process, where first we create a single-node cluster, then get some configuration items needed for a second script, then run said second script

```bash
omnictl cluster template validate -f ../cluster-template/argocd.yaml
omnictl cluster template sync -f ../cluster-template/argocd.yaml --verbose
sudo sh 04_argocd.sh
sh 05_argocd_bootstrap.sh
brew install argocd
```

## Create your cluster

```bash
omnictl cluster template sync -f cluster-template/your-cluster.yaml
```
After a couple of minutes, it will have stalled thanks to not having a CNI installed. Complete the configuration by following the steps in https://github.com/discojohnson/homelab-k8s-argo-config/blob/main/_initial_setup/README.md which will get Cilium and ArgoCD going.

## Configure kubectl

We need the proper .kube/config file, and using the downloaded version will not work if the VM you're running everything from does not run a GUI with a browser. Instead, have omnictl pull it down for you and then you'll authenticate in a separate browser.

```bash
omnictl kubeconfig --cluster bunker --grant-type=authcode-keyboard
```
