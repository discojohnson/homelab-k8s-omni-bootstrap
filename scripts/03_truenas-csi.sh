if [ `whoami` != "root" ]; then
  echo "Must run this as root"
  exit 1
fi

export OMNI_ASSETS=~/omni

echo "TrueNAS CSI Driver"

#######
####### environment file
#######
echo "Environment file"
TRUENAS_ENV=${OMNI_ASSETS}/truenas.env
echo "..Copying template to ${TRUENAS_ENV}"
cp ../assets/truenas.env.template ${TRUENAS_ENV}

echo "..Checking if encrypted version already exists"
if [ -e ../assets/truenas.env.encrypted ]; then
  echo "....It does, so decrypt it"
  sh decrypt.sh ../assets/truenas.env.encrypted ${TRUENAS_ENV}
fi

echo "..Sourcing ${TRUENAS_ENV}"
. ${TRUENAS_ENV}
export TRUENAS_API_KEY
export TRUENAS_IP
export TRUENAS_POOL_PATH

echo "Fetching CSI Driver yaml"
TRUENAS_CSI_DRIVER_TEMPLATE=${OMNI_ASSETS}/truenas-csi-driver.yaml.template
TRUENAS_CSI_DRIVER=${OMNI_ASSETS}/truenas-csi-driver.yaml
curl https://raw.githubusercontent.com/truenas/truenas-csi/master/deploy/truenas-csi-driver.yaml -o ${TRUENAS_CSI_DRIVER_TEMPLATE}

python3 -c '
import yaml, os

with open("/root/omni/truenas-csi-driver.yaml.template") as f:
    docs = list(yaml.safe_load_all(f))

for doc in docs:
    if not doc:
        continue
    kind = doc.get("kind")
    name = doc.get("metadata", {}).get("name")

    # Add privileged Pod Security Standard label for Talos
    if kind == "Namespace" and name == "truenas-csi":
        doc["metadata"].setdefault("labels", {})["pod-security.kubernetes.io/enforce"] = "privileged"

    # Allow controller pod to schedule on tainted technitium worker nodes
    elif kind == "Deployment" and name == "truenas-csi-controller":
        doc["spec"]["template"]["spec"]["tolerations"] = [
            {
                "key": "workload",
                "operator": "Equal",
                "value": "technitium",
                "effect": "NoSchedule"
            }
        ]

# Append default iSCSI StorageClass
docs.append({
    "apiVersion": "storage.k8s.io/v1",
    "kind": "StorageClass",
    "metadata": {
        "name": "truenas-iscsi",
        "annotations": {
            "storageclass.kubernetes.io/is-default-class": "true"
        }
    },
    "provisioner": "csi.truenas.io",
    "parameters": {
        "protocol": "iscsi",
        "pool": os.environ["TRUENAS_POOL_PATH"],
        "fsType": "ext4"
    },
    "reclaimPolicy": "Delete",
    "volumeBindingMode": "Immediate",
    "allowVolumeExpansion": True
})

with open("/root/omni/truenas-csi-driver.yaml", "w") as f:
    yaml.safe_dump_all([d for d in docs if d], f, sort_keys=False)
'

echo "Replacing template with values from truenas.env"
sed -i "s|your-api-key|${TRUENAS_API_KEY}|g" ${TRUENAS_CSI_DRIVER}
sed -i "s|YOUR-TRUENAS-IP|${TRUENAS_IP}|g" ${TRUENAS_CSI_DRIVER}
sed -i "s|tank|${TRUENAS_POOL_PATH}|g" ${TRUENAS_CSI_DRIVER}

cp ${TRUENAS_CSI_DRIVER} ../cluster-template/patches/truenas-csi-driver.yaml
chown omni:omni ../cluster-template/patches/truenas-csi-driver.yaml
