if [ `whoami` != "root" ]; then
  echo "Must run this as root"
  exit 1
fi

export OMNI_ASSETS=~/omni

echo "ArgoCD cluster and bootstrapping"

#######
####### environment file
#######
echo "Environment file"
ARGOCD_ENV=${OMNI_ASSETS}/argocd.env
echo "..Copying template to ${ARGOCD_ENV}"
cp ../assets/argocd.env.template ${ARGOCD_ENV}

echo "..Checking if encrypted version already exists"
if [ -e ../assets/argocd.env.encrypted ]; then
  echo "....It does, so decrypt it"
  sh decrypt.sh ../assets/argocd.env.encrypted ${ARGOCD_ENV}
fi

echo "..Sourcing ${ARGOCD_ENV}"
. ${ARGOCD_ENV}

OMNI_ENV=${OMNI_ASSETS}/private.env
echo "..Sourcing ${OMNI_ENV} for Let's Encrypt email address"
. ${OMNI_ENV}
export OMNI_ADMIN_EMAIL

echo "..Capturing Cloudflare API token"
CLOUDFLARE_INI=${OMNI_ASSETS}/cloudflare.ini
CLOUDFLARE_API_TOKEN=`cat ${CLOUDFLARE_INI} | egrep "^dns" | head -n1 | cut -d '=' -f 2 | sed 's/ //g'`

echo " "
echo " "
echo "Settings needed for the ArgoCD Bootstrap script:"
echo "ARGOCD_DOMAIN=${ARGOCD_DOMAIN}"
echo "ARGOCD_IP=${ARGOCD_IP}"
echo "LETSENCRYPT_EMAIL=${OMNI_ADMIN_EMAIL}"
echo "CLOUDFLARE_API_TOKEN=${CLOUDFLARE_API_TOKEN}"
