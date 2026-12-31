if [ `whoami` == "root" ]; then
  echo "You can run this as anyone but root"
  exit 1
fi

echo "Main Cluster bootstrapping"

CLUSTER_NAME=bunker

echo "Building Helm values for Cilium for installation"
CILIUM_BOOTSTRAP=/tmp/cilium-bootstrap.yaml
helm template cilium oci://quay.io/cilium/charts/cilium \
  --version 1.20.5 \
  --namespace kube-system \
  --set ipam.mode=kubernetes \
  --set kubeProxyReplacement=true \
  --set l2announcements.enabled=true \
  --set externalIPs.enabled=true \
  --set devices="{eth0,eth1}" \
  --set k8sServiceHost=localhost \
  --set k8sServicePort=7445 \
  --set operator.replicas=1 \
  --set hubble.enabled=false \
  --set envoy.enabled=false \
  --set securityContext.capabilities.ciliumAgent="{CHOWN,KILL,NET_ADMIN,NET_RAW,IPC_LOCK,SYS_ADMIN,SYS_RESOURCE,DAC_OVERRIDE,FOWNER,SETGID,SETUID}" \
  --set securityContext.capabilities.cleanCiliumState="{NET_ADMIN,SYS_ADMIN,SYS_RESOURCE}" \
  --set=gatewayAPI.enabled=true \
  --set=gatewayAPI.enableAlpn=true \
  --set=gatewayAPI.enableAppProtocol=true \
  --set cgroup.autoMount.enabled=false \
  --set cgroup.hostRoot=/sys/fs/cgroup > ${CILIUM_BOOTSTRAP}

python3 -c '
import yaml

with open("/tmp/cilium-bootstrap.yaml") as f:
    cilium_text = f.read()

with open("/tmp/truenas-csi-driver.yaml") as f:
    csi_text = f.read()

with open("../cluster-template/bunker-cluster.yaml") as f:
    docs = list(yaml.safe_load_all(f))

docs[0]["patches"].append({
    "name": "bootstrap_inline-manifests",
    "inline": {
        "cluster": {
            "inlineManifests": [
                {
                    "name": "cilium",
                    "contents": cilium_text
                },
                {
                    "name": "truenas-csi",
                    "contents": csi_text
                }
            ]
        }
    }
})

with open("../cluster-template/bunker-cluster-release.yaml", "w") as f:
    yaml.safe_dump_all(docs, f, sort_keys=False)
'

omnictl cluster template validate -f ../cluster-template/bunker-cluster-release.yaml
