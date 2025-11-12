# Customization Guide - ServiceNow AI PoC Backend

This guide shows how to adapt the ServiceNow + Knowledge Base RAG backend for your specific organization.

## Quick Start - No Customization Needed

If you're building a ServiceNow + KB documentation RAG system, **you can use this as-is!**

Just:
1. Create secrets with your passwords
2. Deploy: `oc apply -f openshift/postgres-pgvector.yaml -n servicenow-ai-poc`
3. Start ingesting data

## Common Customizations

### 1. Different Namespace

**Current**: `servicenow-ai-poc`

**To change**:
```bash
cd /path/to/pgvector-poc-backend

# Replace namespace (macOS)
find openshift kustomize -name "*.yaml" -exec sed -i '' 's/servicenow-ai-poc/your-namespace/g' {} \;

# Replace namespace (Linux)
find openshift kustomize -name "*.yaml" -exec sed -i 's/servicenow-ai-poc/your-namespace/g' {} \;

# Deploy
./scripts/deploy-backend.sh your-namespace
```

### 2. Different ITSM Platform (Not ServiceNow)

If you use **Jira, Zendesk, FreshService**, etc.:

**Edit** `openshift/postgres-pgvector.yaml` ConfigMap section:

```sql
-- Change from:
CREATE SCHEMA IF NOT EXISTS servicenow;
CREATE TABLE IF NOT EXISTS servicenow.cases (...)

-- To your platform:
CREATE SCHEMA IF NOT EXISTS jira;
CREATE TABLE IF NOT EXISTS jira.issues (
    issue_id VARCHAR(50) PRIMARY KEY,
    issue_key VARCHAR(50) UNIQUE NOT NULL,
    summary TEXT,
    description TEXT,
    issue_type VARCHAR(50),
    priority VARCHAR(20),
    status VARCHAR(50),
    created TIMESTAMP,
    resolved TIMESTAMP,
    resolution TEXT,
    metadata JSONB,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

**Keep these tables unchanged**:
- `embeddings` - Generic vector storage
- `documentation` - Generic KB storage

### 3. Different Vector Dimension

**Current**: `embedding vector(1536)` - for OpenAI

**To change** (edit line 24 in postgres-pgvector.yaml):

```sql
-- For Nomic Embed, BERT, Granite
embedding vector(768)

-- For sentence-transformers MiniLM
embedding vector(384)

-- For OpenAI (current - no change)
embedding vector(1536)
```

### 4. Add Custom Fields to ServiceNow Schema

**Example**: Add SLA fields

```sql
CREATE TABLE IF NOT EXISTS servicenow.cases (
    -- ... existing fields ...

    -- Add SLA tracking
    sla_due_date TIMESTAMP,
    sla_breached BOOLEAN DEFAULT FALSE,
    assigned_to VARCHAR(100),
    assignment_group VARCHAR(100),

    -- ... rest of fields ...
);
```

### 5. Multiple Environments

Use Kustomize overlays:

```bash
# Development
oc apply -k kustomize/overlays/dev
# Namespace: servicenow-ai-poc-dev

# Staging
oc apply -k kustomize/overlays/staging
# Namespace: servicenow-ai-poc-staging

# Production
oc apply -k kustomize/overlays/production
# Namespace: servicenow-ai-poc-prod
```

**Customize per environment**:
Edit `kustomize/overlays/{env}/kustomization.yaml`:
```yaml
namespace: servicenow-ai-poc-dev  # Change per environment
```

## Schema Customization Examples

### Example 1: Jira + Confluence

```sql
-- Jira issues
CREATE SCHEMA IF NOT EXISTS jira;
CREATE TABLE IF NOT EXISTS jira.issues (
    issue_id VARCHAR(50) PRIMARY KEY,
    issue_key VARCHAR(50) UNIQUE NOT NULL,
    project VARCHAR(50),
    summary TEXT,
    description TEXT,
    issue_type VARCHAR(50),
    priority VARCHAR(20),
    status VARCHAR(50),
    reporter VARCHAR(100),
    assignee VARCHAR(100),
    created TIMESTAMP,
    updated TIMESTAMP,
    resolved TIMESTAMP,
    metadata JSONB,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Confluence pages (use documentation table as-is)
-- Just populate with Confluence content
```

### Example 2: Zendesk + Help Center

```sql
-- Zendesk tickets
CREATE SCHEMA IF NOT EXISTS zendesk;
CREATE TABLE IF NOT EXISTS zendesk.tickets (
    ticket_id BIGINT PRIMARY KEY,
    subject TEXT,
    description TEXT,
    priority VARCHAR(20),
    status VARCHAR(50),
    requester_id BIGINT,
    assignee_id BIGINT,
    group_id BIGINT,
    created_at TIMESTAMP,
    updated_at TIMESTAMP,
    solved_at TIMESTAMP,
    tags TEXT[],
    metadata JSONB
);

-- Help Center articles (use documentation table)
```

### Example 3: Multi-tenant SaaS

```sql
-- Add tenant isolation
CREATE TABLE IF NOT EXISTS tenants (
    tenant_id UUID PRIMARY KEY,
    tenant_name VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Modify servicenow.cases to include tenant
CREATE TABLE IF NOT EXISTS servicenow.cases (
    case_id VARCHAR(50) PRIMARY KEY,
    tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
    -- ... rest of fields ...
);

-- Modify embeddings for tenant isolation
CREATE TABLE IF NOT EXISTS embeddings (
    id SERIAL PRIMARY KEY,
    tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
    doc_id VARCHAR(255) NOT NULL,
    -- ... rest of fields ...
    UNIQUE(tenant_id, doc_id)
);

CREATE INDEX idx_embeddings_tenant ON embeddings(tenant_id);
```

## Performance Tuning

### For Large ServiceNow Deployments

**Partitioning by date**:
```sql
-- Partition cases table by year
CREATE TABLE servicenow.cases_2024 PARTITION OF servicenow.cases
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');

CREATE TABLE servicenow.cases_2025 PARTITION OF servicenow.cases
    FOR VALUES FROM ('2025-01-01') TO ('2026-01-01');
```

**Archiving old cases**:
```sql
-- Archive resolved cases older than 2 years
CREATE TABLE servicenow.cases_archive AS
SELECT * FROM servicenow.cases
WHERE status = 'Resolved' AND created_date < NOW() - INTERVAL '2 years';

DELETE FROM servicenow.cases
WHERE case_id IN (SELECT case_id FROM servicenow.cases_archive);
```

### Index Optimization

**For high-volume searches**:
```sql
-- Use HNSW instead of IVFFlat (better recall, pgvector 0.5.0+)
CREATE INDEX idx_embeddings_embedding_hnsw ON embeddings
  USING hnsw (embedding vector_cosine_ops)
  WITH (m = 16, ef_construction = 64);

-- Add indexes for common filters
CREATE INDEX idx_cases_category ON servicenow.cases(category);
CREATE INDEX idx_cases_priority ON servicenow.cases(priority);
CREATE INDEX idx_cases_created ON servicenow.cases(created_date DESC);
```

## Resource Adjustment

### Small Organization (<1K cases/month)

Edit `openshift/postgres-pgvector.yaml`:
```yaml
resources:
  requests:
    memory: "512Mi"
    cpu: "250m"
  limits:
    memory: "1Gi"
    cpu: "500m"

# Storage
storage: 10Gi
```

### Large Organization (>10K cases/month)

```yaml
resources:
  requests:
    memory: "4Gi"
    cpu: "1000m"
  limits:
    memory: "8Gi"
    cpu: "2000m"

# Storage
storage: 100Gi
```

## Deployment Patterns

### Pattern 1: Single Namespace, Multiple Apps

```yaml
# All apps share same backend namespace
namespace: servicenow-ai-backend

# App 1: Ticket router (servicenow-ticket-router namespace)
# App 2: KB assistant (servicenow-kb-assistant namespace)
# Both connect to servicenow-ai-backend
```

### Pattern 2: Namespace Per Environment

```
servicenow-ai-poc-dev
servicenow-ai-poc-staging
servicenow-ai-poc-prod
```

Use Kustomize overlays for each.

### Pattern 3: Namespace Per Team

```
team-support-ai
team-operations-ai
team-security-ai
```

Each team has isolated backend.

## Integration Examples

### ServiceNow REST API Integration

```python
import asyncio
import asyncpg
from pysnow import Client

async def sync_servicenow_cases():
    # Connect to ServiceNow
    sn = Client(instance='your-instance', user='api-user', password='api-pass')

    # Connect to PostgreSQL
    conn = await asyncpg.connect(
        host='postgres-pgvector.servicenow-ai-poc.svc.cluster.local',
        user='raguser',
        password='your-password',
        database='ragdb'
    )

    # Fetch recent cases
    cases = sn.query(table='incident', query={'created_at': 'LAST 7 DAYS'})

    for case in cases:
        await conn.execute("""
            INSERT INTO servicenow.cases
            (case_id, case_number, title, description, category, priority, status)
            VALUES ($1, $2, $3, $4, $5, $6, $7)
            ON CONFLICT (case_id) DO UPDATE SET
                status = EXCLUDED.status,
                resolution = EXCLUDED.resolution
        """, case['sys_id'], case['number'], case['short_description'],
            case['description'], case['category'], case['priority'], case['state'])

    await conn.close()

# Run sync
asyncio.run(sync_servicenow_cases())
```

### Confluence/SharePoint KB Sync

```python
from atlassian import Confluence
import asyncpg

async def sync_confluence_docs():
    # Connect to Confluence
    confluence = Confluence(
        url='https://your-domain.atlassian.net',
        username='api@example.com',
        password='api-token'
    )

    # Get space pages
    pages = confluence.get_all_pages_from_space('KB', start=0, limit=100)

    conn = await asyncpg.connect(...)

    for page in pages:
        content = confluence.get_page_by_id(page['id'], expand='body.storage')

        await conn.execute("""
            INSERT INTO documentation
            (doc_path, doc_type, title, content, metadata)
            VALUES ($1, 'confluence', $2, $3, $4)
            ON CONFLICT (doc_path) DO UPDATE SET
                content = EXCLUDED.content,
                updated_at = NOW()
        """, page['id'], page['title'],
            content['body']['storage']['value'],
            {'space': 'KB', 'url': page['_links']['webui']})

    await conn.close()
```

## Testing Customizations

### 1. Validate YAML Syntax

```bash
# Dry-run to check for errors
oc apply -f openshift/postgres-pgvector.yaml --dry-run=client -n servicenow-ai-poc
```

### 2. Test Schema Changes

```bash
# Deploy to test namespace
export NS=test-customization
oc new-project $NS
./scripts/deploy-backend.sh $NS

# Verify schema
oc exec postgres-pgvector-0 -n $NS -- \
  psql -U raguser -d ragdb -c "\dt servicenow.*"
oc exec postgres-pgvector-0 -n $NS -- \
  psql -U raguser -d ragdb -c "\d servicenow.cases"

# Cleanup
oc delete project $NS
```

### 3. Load Test

```python
# Generate synthetic cases for testing
import asyncpg
import asyncio

async def load_test():
    conn = await asyncpg.connect(...)

    for i in range(1000):
        await conn.execute("""
            INSERT INTO servicenow.cases
            (case_id, case_number, title, description, category, priority, status)
            VALUES ($1, $2, $3, $4, 'Hardware', 'Medium', 'New')
        """, f'test-{i}', f'TEST{i:06d}',
            f'Test Case {i}', f'Description for test case {i}')

    await conn.close()

asyncio.run(load_test())
```

## Migration from Other Systems

### From Standalone Vector Database

If migrating from Pinecone, Weaviate, etc.:

1. **Export embeddings** from current system
2. **Transform to PostgreSQL format**:
```python
async def migrate_embeddings(embeddings_list):
    conn = await asyncpg.connect(...)

    for item in embeddings_list:
        await conn.execute("""
            INSERT INTO embeddings
            (doc_id, source, title, content, metadata, embedding)
            VALUES ($1, $2, $3, $4, $5, $6)
        """, item['id'], item['source'], item['title'],
            item['content'], item['metadata'], item['vector'])

    await conn.close()
```

### From Elasticsearch

If using Elasticsearch for KB search:

1. **Keep Elasticsearch query** results as metadata
2. **Add vector search** for semantic matching
3. **Hybrid search**: Combine both approaches

## Troubleshooting Customizations

### Schema Changes Not Applied

**Issue**: Modified init.sql but changes don't appear

**Cause**: Database already initialized (init only runs once)

**Fix**:
```bash
# WARNING: Deletes all data
oc delete pvc postgres-storage-postgres-pgvector-0 -n servicenow-ai-poc
oc delete pod postgres-pgvector-0 -n servicenow-ai-poc

# Pod will restart with fresh database
```

### Namespace Already Exists

**Issue**: `oc apply` fails with "already exists"

**Fix**:
```bash
# Use apply instead of create
oc apply -f openshift/postgres-pgvector.yaml -n servicenow-ai-poc

# Or delete and recreate (WARNING: deletes data)
oc delete -f openshift/postgres-pgvector.yaml -n servicenow-ai-poc
oc apply -f openshift/postgres-pgvector.yaml -n servicenow-ai-poc
```

## Best Practices

1. **Test in dev first**: Always test customizations in dev overlay
2. **Backup before changes**: Use `pg_dump` before modifying schema
3. **Version control**: Commit customizations to Git
4. **Document changes**: Add comments explaining custom fields
5. **Monitor performance**: Watch query times after schema changes

## Support

For common ServiceNow + KB RAG patterns, this backend works out-of-the-box. Customization is only needed for:
- Different ITSM platforms (Jira, Zendesk, etc.)
- Custom fields specific to your org
- Multi-tenant deployments
- Different vector dimensions

---

**Need Help?**
- Check deployment logs: `oc logs -f postgres-pgvector-0`
- Verify schema: `oc exec postgres-pgvector-0 -- psql -U raguser -d ragdb -c "\dt"`
- Test vector ops: `SELECT '[1,2,3]'::vector <-> '[4,5,6]'::vector;`
