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

echo "Replacing template with values from truenas.env"
cp ${TRUENAS_CSI_DRIVER_TEMPLATE} ${TRUENAS_CSI_DRIVER}
sed -i "s|your-api-key|${TRUENAS_API_KEY}|g" ${TRUENAS_CSI_DRIVER}
sed -i "s|YOUR-TRUENAS-IP|${TRUENAS_IP}|g" ${TRUENAS_CSI_DRIVER}
sed -i "s|tank|${TRUENAS_POOL_PATH}|g" ${TRUENAS_CSI_DRIVER}



