-- Create the default namespace and database
DEFINE NAMESPACE IF NOT EXISTS default;
USE NS default;

-- Create a namespace-level user for MCP server authentication
DEFINE USER IF NOT EXISTS root ON NAMESPACE PASSWORD 'root' ROLES OWNER;

DEFINE DATABASE IF NOT EXISTS default;
USE DB default;

-- Create a database-level user for MCP server authentication
DEFINE USER IF NOT EXISTS root ON DATABASE PASSWORD 'root' ROLES OWNER;
