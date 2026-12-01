# Global Duplicate Bot — Koyeb + Render deployment

This build adds **global cross-channel duplicate detection using Telegram `file_unique_id` only**.

- No MD5 matching.
- No pHash/perceptual matching.
- No video download for hashing.
- No file-size matching.
- Fingerprints remain in MongoDB after scans and after `/clear` report cleanup.
- A scan of a new channel checks fingerprints saved from every earlier channel for the same bot partition and owner.
- Every scanned media message is stored with its channel ID, message ID, and `file_unique_id`.
- Duplicate result documents store original channel/message IDs and duplicate channel/message IDs.

## Required environment variables

| Variable | Required | Value |
|---|---:|---|
| `BOT_TOKEN` | Yes | Token from @BotFather |
| `TELEGRAM_API` | Yes | API ID from my.telegram.org |
| `TELEGRAM_HASH` | Yes | API hash from my.telegram.org |
| `OWNER_ID` | Yes | Your numeric Telegram user ID |
| `DATABASE_URL` | Yes | MongoDB Atlas connection URI |
| `USER_SESSION_STRING` | Yes, for scanning | One Telegram user session with access to every channel to scan |
| `RUN_UPDATE_SCRIPT` | No | Leave `false`; enables legacy updater only when `true` |
| `UPSTREAM_REPO` | No | Leave empty unless intentionally using the legacy updater |
| `UPSTREAM_BRANCH` | No | Existing upstream branch setting; not needed for this build |

The names above are the names read by this repository. Do not rename `TELEGRAM_API` to `API_ID` or `TELEGRAM_HASH` to `API_HASH`.

## MongoDB Atlas preparation

1. Create a MongoDB Atlas cluster and database user.
2. Copy the application connection string and put it in `DATABASE_URL`.
3. Replace the username, password, and cluster hostname in the URI.
4. In Atlas Network Access, allow the outbound connections from the hosting service. If the host does not provide fixed egress IPs, use an appropriately secured network rule and a strong database password; do not expose the database user to anyone.
5. Keep the same MongoDB cluster and the same bot token when moving between Koyeb and Render if you want to keep using the same stored data. The bot partition is derived from the bot ID.

## Deploy on Koyeb

1. Push the contents of this `Duplicate` directory to a GitHub repository. `Dockerfile` must be at the repository root.
2. In Koyeb, create an App and add a service from that GitHub repository.
3. Select **Dockerfile** as the build method and use the repository root as the build context.
4. Add all required environment variables from the table above.
5. Set `RUN_UPDATE_SCRIPT=false` (or leave it unset).
6. Deploy one instance. Do not run multiple replicas of the same polling bot token; multiple pollers can conflict.
7. Check the service logs. Successful startup should proceed through Telegram client initialization and bot handler registration. If MongoDB fails, check `DATABASE_URL` and Atlas Network Access.

The supplied Dockerfile runs `start.sh`, which starts the bot directly. No web port is required for the Telegram polling worker.

## Deploy on Render

1. Push the contents of this `Duplicate` directory to GitHub with `render.yaml` at the repository root.
2. In Render, choose **New → Blueprint** and select the repository.
3. Review the `global-duplicate-bot` background worker.
4. Add `BOT_TOKEN`, `TELEGRAM_API`, `TELEGRAM_HASH`, `OWNER_ID`, `DATABASE_URL`, and `USER_SESSION_STRING`. Helper bot tokens are no longer used.
5. Deploy the worker. This is configured as a persistent background worker; it is not a free static/web site. Select an available paid worker plan if required by your Render account/region.
6. Keep a single worker instance for a single bot token.

If you deploy manually instead of using the Blueprint, choose a **Background Worker**, Docker runtime, and the repository-root `Dockerfile`.

## Helper-free and faster scanning

- The scan reader is the single `USER_SESSION_STRING` account; helper bot tokens are removed.
- The user account must be a member of every target channel and have permission to read its history.
- Telegram history is fetched in batches of up to 100 message IDs. Fingerprint database work is processed with bounded concurrency (20 tasks) to reduce per-message wait time.
- The scanner discovers the latest message by reading chat history; it no longer posts and deletes a sentinel message in the channel.
- Actual throughput still depends on Telegram rate limits, channel size, host resources, and MongoDB latency.

## How the global matching behaves

1. Scan Channel A. Each media message is saved in MongoDB.
2. Scan Channel B. Its `file_unique_id` values are searched against all saved records for that owner, without a channel filter.
3. A match is saved as a duplicate with `original_channel_id`, `original_msg_id`, `duplicate_channel_id`, and `duplicate_msg_id`.
4. Channel C is compared against the same persistent collection, so records from A and B remain available.

`/clear` clears the saved scan/report selection data, but intentionally does **not** erase fingerprint records. The old `/clear` behavior would have removed the fingerprints, so this was changed for the global database requirement.

## Important limits

Telegram `file_unique_id` is the only matching key in this build. If Telegram gives two uploads different `file_unique_id` values, this build will not identify them as duplicates. In particular, it does not promise to detect re-encoded, compressed, or resolution-changed copies. It also does not compare fingerprints across separate bot-token database partitions; use the same bot token and MongoDB database when you need one shared index.

The original ZIP's scan, status, resume, delete, and other bot modules are retained. The scan engine no longer uses the old MD5/file-size fallback path.
