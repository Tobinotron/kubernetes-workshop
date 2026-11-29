#!/usr/bin/env bash
# metrics-server provides CPU/memory measurements for "kubectl top" and the HPA.
# Local kind cluster only: GKE has it built in.
set -euo pipefail
VERSION=v0.7.2
kubectl apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/${VERSION}/components.yaml"
# kind's kubelets use self-signed certificates; acceptable for a local practice cluster only.
kubectl -n kube-system patch deployment metrics-server --type=json \
  -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' \
  2>/dev/null || true
kubectl -n kube-system rollout status deployment/metrics-server --timeout=120s
