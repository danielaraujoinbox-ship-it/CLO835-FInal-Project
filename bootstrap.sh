#!/bin/bash
set -e

STUDENT_ID="108142266"
export STUDENT_ID
CLUSTER_NAME="multitenant-${STUDENT_ID}"
ENVIRONMENT="${1:-aws}"

#Select the Kubernetes environment
if [[ "$ENVIRONMENT" == "kind" ]]; then
    if ! kind get clusters | grep -qx "$CLUSTER_NAME"; then
        kind create cluster --name "$CLUSTER_NAME" --config kind-config.yaml
    fi

    kubectl config use-context "kind-${CLUSTER_NAME}"

elif [[ "$ENVIRONMENT" == "aws" ]]; then
    echo "Using the existing AWS kubeadm cluster"

    if [[ "$(kubectl config current-context)" != "kubernetes-admin@kubernetes" ]]; then
        echo "Error: Expected the AWS kubeadm administrator context"
        exit 1
    fi

else
    echo "Usage: bash bootstrap.sh [aws|kind]"
    exit 1
fi

#Apply the tenant resources of all my steps 
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/01-namespaces.yaml | kubectl apply -f -
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/02-serviceaccounts.yaml | kubectl apply -f -
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/03-rbac.yaml | kubectl apply -f -
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/05-resourcequotas.yaml | kubectl apply -f -
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/06-limitranges.yaml | kubectl apply -f -
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/07-namespace-seeding.yaml | kubectl apply -f -

#Wait for Nginx deployments
for tenant in a b c; do
    kubectl rollout status deployment/web-${STUDENT_ID} -n tenant-${STUDENT_ID}-${tenant} --timeout=180s
done

#Generate fresh tenant kubeconfigs
for tenant in a b c; do
    bash mint-kubeconfig.sh "$tenant"
done

#Verify tenant namespaces
kubectl get namespaces -l owner="$STUDENT_ID"

#Print authorization matrix
bash scripts/08-authz-matrix.sh
