# anon-prayer-intentions-tg-bot

## Environment variables

| Name                | Value                                                                    |
| ------------------- | ------------------------------------------------------------------------ |
| TELEGRAM_BOT_TOKEN  | Bot token obtained through Telegram                                      |
| ACTIVATION_PASSWORD | A string with the password to be used when activating the bot in a group |
| REDIS_HOST          | Redis host (default should be 'localhost' locally, 'redis' in Docker)    |
| REDIS_PORT          | Redis port (default should be 6379)                                      |

## Running with Docker

1. Create a `.env` file:

```
TELEGRAM_BOT_TOKEN=...
ACTIVATION_PASSWORD=...
REDIS_HOST=redis
REDIS_PORT=6379
```

2. Build and run:

```
docker compose up --build
```

This will start the Telegram bot and a Redis instance.

## Running locally

### Requirements

- Python 3.10+
- Redis

### Setup

1. Create a virtual environment:

   ```
   python -m venv .venv
   source .venv/bin/activate
   ```

2. Install dependencies:

   ```
   pip install -r requirements.txt
   ```

3. Create a `.env` file:

   ```
   TELEGRAM_BOT_TOKEN=...
   ACTIVATION_PASSWORD=...
   REDIS_HOST=localhost
   REDIS_PORT=6379
   ```

4. Start Redis (if not already running):

   ```
   redis-server
   ```

5. Run the bot:

   ```
   python main.py
   ```

## Bots and local testing

- Production bot: `@intencoes_anon_bot` (runs on the server).
- Test bot: `@dev_intencoes_anon_bot` (local development only, in a private test group).

Never point the test bot at production credentials. Use a local `.env.test` (ignored by Git) or shell env, a separate local Redis instance/volume, and a different `ACTIVATION_PASSWORD`. Since `python-dotenv` does not override already-set variables:

```bash
set -a
source .env.test
set +a
python main.py
```

For UI/button behavior changes, manually smoke-test the flow with the test bot before merging to `master`.

## CI/CD

- `chore/*`, `feat/*`, `fix/*`, `hotfix/*` branches and PRs trigger CI: Ruff lint, pytest (Python 3.10/3.12), Docker build.
- Pushes/merges to `master` trigger production deploy: build and push `ghcr.io/tumut/anon-prayer-intentions-tg-bot:<commit-sha>` to GHCR, then SSH with a restricted deploy key/forced command to `/srv/intentions-bot` on the server.
- Required GitHub configuration:
  - Secrets: `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS`
  - Variables (production environment/repo): `DEPLOY_HOST`, `DEPLOY_USER`
  - `production` deployment environment (manual approval recommended)
- Rollback: re-run the `Deploy production` workflow with an earlier 40-character image SHA (`workflow_dispatch` input).
- Server logs: stdout logs are archived to `/srv/intentions-bot/logs/archive/` before each deploy and retained 90 days; `/srv/intentions-bot/logs` is mounted at `/app/logs` for application log files.
