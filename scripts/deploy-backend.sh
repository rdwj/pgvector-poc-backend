#!/bin/bash

# Backend Services Deployment Script
# Deploys PostgreSQL+pgvector, Redis, and Neo4j to OpenShift

set -e

NAMESPACE=${1:-servicenow-ai-poc}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "🚀 Deploying backend services to namespace: $NAMESPACE"
echo "======================================================="

# Check if secrets file exists
if [ ! -f "$PROJECT_ROOT/openshift/secrets.yaml" ]; then
    echo "❌ ERROR: secrets.yaml not found!"
    echo ""
    echo "Please create secrets.yaml from the template:"
    echo "  cp openshift/secrets-template.yaml openshift/secrets.yaml"
    echo ""
    echo "Then edit openshift/secrets.yaml and replace all CHANGE_ME values with strong passwords."
    echo ""
    echo "For quick testing, default credentials are provided in the template."
    exit 1
fi

# Check if namespace exists, create if needed
if ! oc get namespace "$NAMESPACE" >/dev/null 2>&1; then
    echo "📝 Creating namespace: $NAMESPACE"
    oc new-project "$NAMESPACE"
else
    echo "✅ Namespace exists: $NAMESPACE"
fi

echo ""
echo "🔐 Step 1: Deploying secrets..."
oc apply -f "$PROJECT_ROOT/openshift/secrets.yaml" -n "$NAMESPACE"

echo ""
echo "📦 Step 2: Deploying PostgreSQL+pgvector..."
oc apply -f "$PROJECT_ROOT/openshift/postgres-pgvector.yaml" -n "$NAMESPACE"

echo ""
echo "📦 Step 3: Deploying Redis..."
oc apply -f "$PROJECT_ROOT/openshift/redis.yaml" -n "$NAMESPACE"

echo ""
echo "📦 Step 4: Deploying Neo4j..."
oc apply -f "$PROJECT_ROOT/openshift/neo4j.yaml" -n "$NAMESPACE"

echo ""
echo "======================================================="
echo "✅ Backend services deployed successfully!"
echo ""
echo "Monitor deployment:"
echo "  oc get pods -n $NAMESPACE -w"
echo ""
echo "Check status:"
echo "  oc get all -n $NAMESPACE"
echo ""
echo "Check logs:"
echo "  oc logs -f statefulset/postgres-pgvector -n $NAMESPACE"
echo "  oc logs -f deployment/redis -n $NAMESPACE"
echo "  oc logs -f deployment/neo4j -n $NAMESPACE"
echo ""
echo "Verify PostgreSQL:"
echo "  oc exec -it postgres-pgvector-0 -n $NAMESPACE -- psql -U raguser -d ragdb -c 'SELECT version();'"