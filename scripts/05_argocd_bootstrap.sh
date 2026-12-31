if [ `whoami` == "root" ]; then
  echo "You can run this as anyone but root"
  exit 1
fi

echo "ArgoCD bootstrapping"

echo "Paste the values one at a time, as prompted, and hit ENTER after each"
read -p "ARGOCD_DOMAIN=" tempinput
ARGOCD_DOMAIN=${tempinput}
read -p "ARGOCD_IP=" tempinput
ARGOCD_IP=${tempinput}
read -p "LETSENCRYPT_EMAIL=" tempinput
LETSENCRYPT_EMAIL=${tempinput}
read -p "CLOUDFLARE_API_TOKEN=" tempinput
CLOUDFLARE_API_TOKEN=${tempinput}

echo "Captured values:"
echo "ARGOCD_DOMAIN=${ARGOCD_DOMAIN}"
echo "ARGOCD_IP=${ARGOCD_IP}"
echo "LETSENCRYPT_EMAIL=${OMNI_ADMIN_EMAIL}"
echo "CLOUDFLARE_API_TOKEN=${CLOUDFLARE_API_TOKEN}"

CLUSTER_NAME=argocd
KUBECONFIG_PATH=~/${CLUSTER_NAME}.kubeconfig
echo "Grabbing kubeconfig for ${CLUSTER_NAME} from Omni"
omnictl kubeconfig --cluster ${CLUSTER_NAME} --force ${KUBECONFIG_PATH}
export KUBECONFIG=${KUBECONFIG_PATH}

echo "Checking cluster nodes"
omnictl kubeconfig --cluster ${CLUSTER_NAME} --grant-type=authcode-keyboard
kubectl get nodes -o wide
kubectl taint nodes --all node-role.kubernetes.io/control-plane:NoSchedule- 2>/dev/null || true

echo "Installing cert-manager via Official OCI Registry"
helm upgrade --install cert-manager oci://quay.io/jetstack/charts/cert-manager \
  --namespace cert-manager \
  --create-namespace \
  --set crds.enabled=true
  --wait

echo "Configuring Let's Encrypt"
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl create secret generic cloudflare-api-token \
  --namespace cert-manager \
  --from-literal=api-token="${CLOUDFLARE_API_TOKEN}" \
  --dry-run=client -o yaml | kubectl apply -f -

cat <<EOF | kubectl apply -f -
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: ${LETSENCRYPT_EMAIL}
    privateKeySecretRef:
      name: letsencrypt-prod-account-key
    solvers:
      - dns01:
          cloudflare:
            apiTokenSecretRef:
              name: cloudflare-api-token
              key: api-token
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: argocd-server-tls
  namespace: argocd
spec:
  secretName: argocd-server-tls
  dnsNames:
    - ${ARGOCD_DOMAIN}
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
EOF

echo "Install ArgoCD"
cat <<EOF > /tmp/argocd-values.yaml
global:
  domain: ${ARGOCD_DOMAIN}

configs:
  params:
    server.insecure: false

server:
  service:
    type: ClusterIP
    externalIPs:
      - ${ARGOCD_IP}
  resources:
    requests:
      cpu: 50m
      memory: 128Mi
    limits:
      memory: 512Mi

controller:
  resources:
    requests:
      cpu: 100m
      memory: 256Mi
    limits:
      memory: 1Gi

repoServer:
  resources:
    requests:
      cpu: 50m
      memory: 128Mi
    limits:
      memory: 512Mi

redis:
  resources:
    requests:
      cpu: 25m
      memory: 64Mi
    limits:
      memory: 256Mi

applicationSet:
  enabled: false

notifications:
  enabled: false

dex:
  enabled: false
EOF

helm upgrade --install argocd oci://ghcr.io/argoproj/argo-helm/argo-cd \
  --namespace argocd \
  --values /tmp/argocd-values.yaml \
  --wait

rm -f /tmp/argocd-values.yaml

echo "..Retrieving Initial Admin Password"
ARGOCD_PASS=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d)

echo ""
echo "Bootstrap complete!"
echo "URL:                 https://${ARGOCD_DOMAIN} (bound to ${ARGOCD_IP})"
echo "Username:            admin"
echo "Password:            ${ARGOCD_PASS}"
echo ""
echo "Monitor TLS issuance with: kubectl -n argocd get certificate argocd-server-tls"
