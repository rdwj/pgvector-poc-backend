# SealedSecrets for backend-services

This directory contains templates and a helper script to generate SealedSecrets for Postgres and Neo4j.

## Prerequisites

### 1. Install kubeseal CLI

The `kubeseal` CLI is the client-side tool for encrypting secrets. Choose your installation method:

#### macOS
```bash
brew install kubeseal
```

#### Linux
```bash
# Get the latest version from https://github.com/bitnami-labs/sealed-secrets/releases
VERSION=0.27.2  # Replace with latest version
wget https://github.com/bitnami-labs/sealed-secrets/releases/download/v${VERSION}/kubeseal-${VERSION}-linux-amd64.tar.gz
tar -xvzf kubeseal-${VERSION}-linux-amd64.tar.gz kubeseal
sudo install -m 755 kubeseal /usr/local/bin/kubeseal
```

#### Windows
Download the latest `kubeseal.exe` from the [releases page](https://github.com/bitnami-labs/sealed-secrets/releases) and add it to your PATH.

#### Verify Installation
```bash
kubeseal --version
```

### 2. Install SealedSecrets Controller in OpenShift

The controller decrypts SealedSecrets in the cluster:

```bash
# Install using oc/kubectl
oc apply -f https://github.com/bitnami-labs/sealed-secrets/releases/download/v0.27.2/controller.yaml

# Or install via Helm
helm repo add sealed-secrets https://bitnami-labs.github.io/sealed-secrets
helm install sealed-secrets sealed-secrets/sealed-secrets \
  --namespace kube-system \
  --create-namespace
```

### 3. Configure kubectl/oc Context

Ensure your current context points to the target cluster:
```bash
oc config current-context
# or
kubectl config current-context
```

## Usage

1. **Configure credentials**: Edit `values/dev.env` (or staging/production) with desired credentials.
   ```bash
   vi values/dev.env
   ```

2. **Generate SealedSecrets**: Run the seal script to create encrypted manifests:
   ```bash
   ./seal.sh dev  # or staging, production
   ```
   This generates SealedSecret manifests in `generated/dev/`.

3. **Apply to cluster**: Deploy using Kustomize:
   ```bash
   kustomize build backend-services/kustomize/overlays/dev | oc apply -f -
   ```

## Directory Structure

```
sealed-secrets/
├── README.md           # This file
├── seal.sh            # Script to generate SealedSecrets
├── values/            # Environment-specific credential files
│   ├── dev.env
│   ├── staging.env    # Create as needed
│   └── production.env # Create as needed
└── generated/         # Output directory for SealedSecrets (gitignored)
    ├── dev/
    ├── staging/
    └── production/
```

## Security Notes

- Never commit plain text secrets or `.env` files to version control
- Only commit the generated SealedSecret YAML files from `generated/` if using GitOps
- SealedSecrets can only be decrypted by the controller that sealed them
- Rotate credentials regularly in production environments
