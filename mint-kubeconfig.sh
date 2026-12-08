#!/bin/bash
set -e

: "${STUDENT_ID:?Set STUDENT_ID before running this script}"
TENANT="$1"
NAMESPACE="tenant-${STUDENT_ID}-${TENANT}"
CLUSTER_NAME=$(kubectl config view --minify -o jsonpath='{.clusters[0].name}')

if [[ "$TENANT" != "a" && "$TENANT" != "b" && "$TENANT" != "c" ]]; then
    echo "Usage: bash mint-kubeconfig.sh <a|b|c>"
    exit 1
fi

mkdir -p kubeconfigs

TOKEN=$(kubectl create token "dev-${TENANT}" -n "$NAMESPACE" --duration=2h)

SERVER=$(kubectl config view --raw --minify -o jsonpath='{.clusters[0].cluster.server}')

CA_DATA=$(kubectl config view --raw --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')

cat > "kubeconfigs/tenant-${TENANT}.kubeconfig" <<EOF
apiVersion: v1
kind: Config
clusters:
- name: ${CLUSTER_NAME}
  cluster:
    certificate-authority-data: ${CA_DATA}
    server: ${SERVER}
users:
- name: dev-${TENANT}
  user:
    token: ${TOKEN}
contexts:
- name: tenant-${TENANT}
  context:
    cluster: ${CLUSTER_NAME}
    user: dev-${TENANT}
    namespace: ${NAMESPACE}
current-context: tenant-${TENANT}
EOF

echo "Created kubeconfigs/tenant-${TENANT}.kubeconfig"
