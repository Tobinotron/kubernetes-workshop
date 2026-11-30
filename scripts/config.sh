# Shared settings for the cluster scripts (kind and GKE). Sourced, not run:  . scripts/config.sh
# Override any value for one run, e.g.:  NODES=4 MACHINE=e2-standard-4 ./scripts/gke-up.sh

PROJECT="${PROJECT:-k8s-workshop-11-12-2026}"
REGION="${REGION:-europe-west3}"           # Frankfurt, closest to Salzburg
ZONE="${ZONE:-${REGION}-a}"                # zonal cluster: one free management fee
CLUSTER="${CLUSTER:-campus}"
NODES="${NODES:-2}"                        # practice: 2; rehearsal/workshop: 4 or more
MACHINE="${MACHINE:-e2-standard-2}"        # practice: 2 vCPU; workshop: e2-standard-4
REGISTRY="${REGION}-docker.pkg.dev/${PROJECT}/workshop"
IMAGE="${REGISTRY}/campus-feedback"         # the name used in every manifest
CONTEXT="gke_${PROJECT}_${ZONE}_${CLUSTER}" # kubectl context name gcloud creates

# kubectl needs gke-gcloud-auth-plugin on PATH to log in to GKE.
for d in /opt/homebrew/share/google-cloud-sdk/bin /usr/local/share/google-cloud-sdk/bin \
         "$HOME/google-cloud-sdk/bin"; do
  [ -d "$d" ] && case ":$PATH:" in *":$d:"*) ;; *) PATH="$d:$PATH" ;; esac
done
export PATH
