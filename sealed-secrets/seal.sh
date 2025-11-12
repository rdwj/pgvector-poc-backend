#!/usr/bin/env bash
set -euo pipefail
ENV="${1:-}"
if [[ -z "$ENV" ]]; then
  echo "Usage: $0 <dev|staging|production>"
  exit 1
fi
NAMESPACE=llnl-poc
OUT_DIR="$(dirname "$0")/generated/$ENV"
mkdir -p "$OUT_DIR"

# Create temporary Secret manifests from env
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

source "$(dirname "$0")/values/$ENV.env"

cat > "$TMP_DIR/postgres-secret.yaml" <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: postgres-pgvector-secret
  namespace: $NAMESPACE
stringData:
  POSTGRES_USER: "$POSTGRES_USER"
  POSTGRES_PASSWORD: "$POSTGRES_PASSWORD"
  POSTGRES_DB: "$POSTGRES_DB"
EOF

cat > "$TMP_DIR/neo4j-secret.yaml" <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: neo4j-secret
  namespace: $NAMESPACE
stringData:
  NEO4J_AUTH: "$NEO4J_AUTH"
EOF

cat > "$TMP_DIR/vector-search-secret.yaml" <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: vector-search-service-secret
  namespace: $NAMESPACE
stringData:
  POSTGRES_PASSWORD: "$POSTGRES_PASSWORD"
  NOMIC_EMBED_TEXT_API_KEY: "$NOMIC_EMBED_TEXT_API_KEY"
EOF

# Seal
kubeseal --format yaml < "$TMP_DIR/postgres-secret.yaml" > "$OUT_DIR/postgres-pgvector-sealedsecret.yaml"
kubeseal --format yaml < "$TMP_DIR/neo4j-secret.yaml" > "$OUT_DIR/neo4j-sealedsecret.yaml"
kubeseal --format yaml < "$TMP_DIR/vector-search-secret.yaml" > "$OUT_DIR/vector-search-sealedsecret.yaml"

echo "SealedSecrets written to $OUT_DIR"
