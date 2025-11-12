-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS btree_gin;

-- Create schema for ServiceNow data
CREATE SCHEMA IF NOT EXISTS servicenow;

-- Create embeddings table for RAG
CREATE TABLE IF NOT EXISTS embeddings (
    id SERIAL PRIMARY KEY,
    doc_id VARCHAR(255) UNIQUE NOT NULL,
    source VARCHAR(100) NOT NULL,
    doc_type VARCHAR(50),
    title TEXT,
    content TEXT NOT NULL,
    metadata JSONB,
    embedding vector(1536),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Create indexes for performance
CREATE INDEX idx_embeddings_source ON embeddings(source);
CREATE INDEX idx_embeddings_metadata ON embeddings USING gin(metadata);
CREATE INDEX idx_embeddings_embedding ON embeddings USING ivfflat (embedding vector_cosine_ops);
CREATE INDEX idx_embeddings_content ON embeddings USING gin(to_tsvector('english', content));

-- Create ServiceNow cases table
CREATE TABLE IF NOT EXISTS servicenow.cases (
    case_id VARCHAR(50) PRIMARY KEY,
    case_number VARCHAR(50) UNIQUE NOT NULL,
    title TEXT,
    description TEXT,
    category VARCHAR(100),
    priority VARCHAR(20),
    status VARCHAR(50),
    created_date TIMESTAMP,
    resolved_date TIMESTAMP,
    resolution TEXT,
    metadata JSONB,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Create FLUX/SLURM documentation table
CREATE TABLE IF NOT EXISTS documentation (
    id SERIAL PRIMARY KEY,
    doc_path VARCHAR(500) UNIQUE NOT NULL,
    doc_type VARCHAR(50),
    title VARCHAR(500),
    content TEXT,
    version VARCHAR(50),
    metadata JSONB,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Function to update timestamps
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Add update triggers
CREATE TRIGGER update_embeddings_updated_at BEFORE UPDATE ON embeddings
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_documentation_updated_at BEFORE UPDATE ON documentation
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Grant permissions
GRANT ALL ON SCHEMA servicenow TO raguser;
GRANT ALL ON ALL TABLES IN SCHEMA servicenow TO raguser;
GRANT ALL ON ALL SEQUENCES IN SCHEMA servicenow TO raguser;

-- Verify installation
DO $$ 
BEGIN 
    RAISE NOTICE 'PostgreSQL with pgvector initialized successfully'; 
    RAISE NOTICE 'Vector dimension set to 1536 for OpenAI embeddings'; 
END $$;