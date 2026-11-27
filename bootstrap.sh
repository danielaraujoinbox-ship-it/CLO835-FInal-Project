#!/bin/bash
set -e

STUDENT_ID="108142266"
CLUSTER_NAME="multitenant-${STUDENT_ID}"

# Create the cluster if it does not exist
if ! kind get clusters | grep -qx "$CLUSTER_NAME"; then
    kind create cluster --name "$CLUSTER_NAME" --config kind-config.yaml
fi

# Replace the student ID placeholder and create namespaces
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/01-namespaces.yaml | kubectl apply -f -

# Create a developer ServiceAccount in each tenant
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/02-serviceaccounts.yaml | kubectl apply -f -

# Create tenant Roles and RoleBindings
sed "s/__STUDENT_ID__/${STUDENT_ID}/g" manifests/03-rbac.yaml | kubectl apply -f -

# Show the three tenant namespaces
kubectl get namespaces -l owner="$STUDENT_ID"
