# Claude Code Agent Farm - Docker Setup

Containerized setup for running Claude Code agents in isolation.

## Quick Start

### 1. Setup API Key

```bash
# Copy and edit the secrets file
cp secrets/.env.example secrets/.env
nano secrets/.env  # Fill in your ANTHROPIC_API_KEY
```

**Important**: Get your API key from [console.anthropic.com/settings/keys](https://console.anthropic.com/settings/keys)

### 2. Activate the reviewed configuration

```bash
cp Dockerfile.reviewed Dockerfile
cp docker-compose.reviewed.yml docker-compose.yml
```

### 3. Build and start the container

```bash
docker-compose build
docker-compose up -d
```

### 4. Open a shell in the container

```bash
docker-compose exec claude-agent bash
```

### 5. Test Claude Code

```bash
# Inside the container:
cc --version
cc "Hello, create a test file in /workspace"
```

## Folder Structure

```
.
├── Dockerfile              # Container definition
├── docker-compose.yml      # Service configuration
├── workspace/             # Your projects (mounted in container)
├── secrets/               # API keys and secrets
│   └── .env              # ANTHROPIC_API_KEY here
└── README.md
```

## Workspace Usage

- All projects go in `./workspace/`
- This is mounted to `/workspace` in the container
- Persists between container restarts
- Agent farm repos are cloned here

## Security Features

- ✅ Non-root user (`claudeuser`)
- ✅ Read-only filesystem where possible
- ✅ Resource limits (2 CPU, 4GB RAM)
- ✅ No new privileges
- ✅ Secrets outside the image
- ✅ Tmpfs for temporary files
- ✅ Logging limits

## Agent Farm Usage

The container already contains the agent farm repo:

```bash
docker-compose exec claude-agent bash
cd claude_code_agent_farm
# Use the farm scripts
```

## Troubleshooting

### API Key not working
```bash
# Check if the env var is loaded:
docker-compose exec claude-agent env | grep ANTHROPIC
```

### Permission errors
```bash
# Fix workspace permissions:
sudo chown -R 1000:1000 ./workspace
```

### Container rebuild
```bash
docker-compose down
docker-compose build --no-cache
docker-compose up -d
```

## Shortcuts

The `cc` alias is already configured in the container:
```bash
cc "your prompt here"
# Is shorthand for:
# IS_DEMO=true ENABLE_BACKGROUND_TASKS=1 claude --dangerously-skip-permissions "your prompt"
```

## Non-Interactive Mode

The container is configured to suppress all interactive prompts via:
- `IS_DEMO=true` - Skips ALL onboarding flows (theme selection, login, etc.)
- `DISABLE_AUTOUPDATER=1` - No update prompts
- `DISABLE_TELEMETRY=1` - No telemetry prompts
- `DISABLE_ERROR_REPORTING=1` - No error reporting prompts

This ensures Claude Code works immediately in tmux sessions without setup wizards.
