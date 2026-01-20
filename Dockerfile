FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# Create a non-root user
RUN useradd -m -u 1000 -s /bin/bash claudeuser

# Install base dependencies + agent farm requirements
RUN apt-get update && apt-get install -y \
    git \
    curl \
    tmux \
    direnv \
    ca-certificates \
    software-properties-common \
    python3-pip \
    wget \
    && rm -rf /var/lib/apt/lists/*

# Install Node.js 20 via NodeSource
RUN curl -fsSL https://deb.nodesource.com/setup_20.x | bash - && \
    apt-get install -y nodejs && \
    rm -rf /var/lib/apt/lists/*

# Add ALL PPAs BEFORE setting Python 3.13 as default
RUN add-apt-repository ppa:deadsnakes/ppa -y && \
    add-apt-repository ppa:ondrej/php -y

# Install Python 3.13 and PHP 8.3 in one go
RUN apt-get update && \
    apt-get install -y \
    python3.13 \
    python3.13-venv \
    python3.13-dev \
    php8.3-cli \
    php8.3-mbstring \
    php8.3-xml \
    php8.3-curl \
    php8.3-zip \
    unzip \
    && rm -rf /var/lib/apt/lists/*

# Now set Python 3.13 as default
RUN update-alternatives --install /usr/bin/python3 python3 /usr/bin/python3.13 1 && \
    update-alternatives --set python3 /usr/bin/python3.13

# Install Composer
RUN curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

# Install uv (modern Python package manager) via official installer
RUN curl -LsSf https://astral.sh/uv/install.sh | sh && \
    mv /root/.local/bin/uv /usr/local/bin/uv

# Install Bun (JavaScript runtime & package manager)
RUN curl -fsSL https://bun.sh/install | bash && \
    mv /root/.bun/bin/bun /usr/local/bin/bun

# Switch to claudeuser for Claude Code installation
USER claudeuser
WORKDIR /home/claudeuser

# Install Claude Code via official install script as claudeuser
RUN curl -fsSL https://claude.ai/install.sh | bash

# Ensure claude is in PATH
ENV PATH="/home/claudeuser/.local/bin:${PATH}"

# Pre-configure Claude Code to skip setup wizard
RUN mkdir -p ~/.claude/state && \
    echo '{"apiKey": "PLACEHOLDER", "skipWelcome": true, "defaultModel": "claude-sonnet-4-5-20250929", "hasCompletedOnboarding": true, "colorMode": "dark", "telemetryEnabled": false}' > ~/.claude/config.json && \
    echo '{"hasSeenWelcome": true, "hasCompletedSetup": true}' > ~/.claude/state/global.json

# Create workspace as root with correct permissions
USER root
RUN mkdir -p /workspace && chown -R claudeuser:claudeuser /workspace /home/claudeuser

# Create wrapper script in /usr/local/bin (must be as root)
RUN echo '#!/bin/bash\n# Force API key usage and skip all prompts\n# Load API key from .env if not in environment\nif [ -z "$ANTHROPIC_API_KEY" ] && [ -f "$HOME/.env" ]; then\n  export $(grep -v "^#" "$HOME/.env" | xargs)\nfi\nexport IS_DEMO=true\nexport DISABLE_AUTOUPDATER=1\nexport DISABLE_TELEMETRY=1\nexport ANTHROPIC_API_KEY="$ANTHROPIC_API_KEY"\nexport ENABLE_BACKGROUND_TASKS=1\nclaude --dangerously-skip-permissions "$@"' > /usr/local/bin/cc && \
    chmod +x /usr/local/bin/cc

# Switch back to non-root user
USER claudeuser
WORKDIR /home/claudeuser

# Clone the agent farm repo to home directory
RUN git clone https://github.com/Sandersm90/claude_code_agent_farm

# Install agent farm with uv (as root for system-wide install)
USER root
WORKDIR /home/claudeuser/claude_code_agent_farm
RUN uv pip install --system -e .

# Back to claudeuser
USER claudeuser

# Create a convenient symlink in workspace for quick access
WORKDIR /workspace
RUN ln -s /home/claudeuser/claude_code_agent_farm agent_farm

# Set environment variables for non-interactive Claude Code
ENV PYTHONUNBUFFERED=1 \
    HOME=/home/claudeuser \
    IS_DEMO=true \
    DISABLE_AUTOUPDATER=1 \
    DISABLE_TELEMETRY=1 \
    DISABLE_ERROR_REPORTING=1

# Configure bashrc to always load .env
RUN echo '# Load environment from .env\nif [ -f "$HOME/.env" ]; then\n  export $(grep -v "^#" "$HOME/.env" | xargs)\nfi\n# Export variables for Claude Code\nexport IS_DEMO=true\nexport DISABLE_AUTOUPDATER=1\nexport DISABLE_TELEMETRY=1\nexport ENABLE_BACKGROUND_TASKS=1' >> /home/claudeuser/.bashrc

# Ensure bashrc is always loaded (even for non-interactive shells)
ENV BASH_ENV=/home/claudeuser/.bash_aliases
RUN echo '# Load environment from .env\nif [ -f "$HOME/.env" ]; then\n  export $(grep -v "^#" "$HOME/.env" | xargs)\nfi\nexport IS_DEMO=true\nexport DISABLE_AUTOUPDATER=1\nexport DISABLE_TELEMETRY=1\nexport ENABLE_BACKGROUND_TASKS=1' > /home/claudeuser/.bash_aliases

# Configure tmux to pass through environment variables
RUN echo 'set-option -g update-environment "ANTHROPIC_API_KEY IS_DEMO DISABLE_AUTOUPDATER DISABLE_TELEMETRY ENABLE_BACKGROUND_TASKS"\nset-environment -g ANTHROPIC_API_KEY "$ANTHROPIC_API_KEY"\nset-environment -g IS_DEMO "true"\nset-environment -g DISABLE_AUTOUPDATER "1"\nset-environment -g DISABLE_TELEMETRY "1"\nset-environment -g ENABLE_BACKGROUND_TASKS "1"' > /home/claudeuser/.tmux.conf

# Switch temporarily to root to create entrypoint
USER root
RUN echo '#!/bin/bash\nif [ -n "$ANTHROPIC_API_KEY" ] && [ -f /home/claudeuser/.claude/config.json ]; then\n  su - claudeuser -c "sed -i \"s/PLACEHOLDER/$ANTHROPIC_API_KEY/\" ~/.claude/config.json 2>/dev/null || true"\nfi\nexec "$@"' > /entrypoint.sh && \
    chmod +x /entrypoint.sh

# Back to claudeuser for runtime
USER claudeuser
WORKDIR /workspace

# Default command
ENTRYPOINT ["/entrypoint.sh"]
CMD ["/bin/bash"]
