# Ellixar Chat branding

This repo is Chatwoot with the Ellixar Chat name, logos and colors on top.
All the branding lives in this folder, so taking a new Chatwoot release stays easy.

## What is here

- `rebrand.sh`: puts the branding on the code. Running it twice changes nothing.
- `assets/brand-assets/`: `logo.svg` (light mode), `logo_dark.svg` (dark mode, light text), `logo_thumbnail.svg` (the chat bubble on its own).
- `assets/icons/`: favicons and home screen icons. Each one replaces the file with the same name in `public/`.

## Getting Chatwoot's latest changes

Do not use GitHub's "Sync fork" button: it cannot handle the branding and may offer to discard it.
Do this instead, on `develop`:

```sh
git remote add upstream https://github.com/chatwoot/chatwoot.git   # once per clone
git fetch upstream
git merge -X theirs upstream/develop   # where Chatwoot and the branding touch the same line, Chatwoot wins
./ellixar/rebrand.sh                   # then the branding goes back on
git add -A && git commit -m "Reapply Ellixar branding"
git push --no-verify origin develop   # see note below
```

Chatwoot only changes its own files, never `ellixar/`, so `-X theirs` cannot lose anything here.
`--no-verify` skips Chatwoot's own hook (`bin/validate_push`), which blocks every push to `develop`
because Chatwoot's staff must use pull requests. It checks nothing else.
For a server, use a release tag (`git merge -X theirs v4.x.y`) instead of `upstream/develop`.

## Run it locally (macOS)

You need Ruby 3.4.13 (rbenv), Node 24 with pnpm (`corepack enable pnpm`) and Docker (Colima).

```sh
colima start
docker compose -f ellixar/dev/compose.yaml up -d     # Postgres on 5442, Redis on 6380
cp .env.example .env    # then set the lines listed below
bundle config set --local path vendor/bundle && bundle install
pnpm install && pnpm build:sdk                       # build:sdk once, for the widget loader
gem install foreman dotenv
bundle exec rails db:chatwoot_prepare
pnpm start:dev          # web on http://localhost:3000, plus Sidekiq and Vite
```

`.env` lines that matter: `POSTGRES_HOST=127.0.0.1`, `POSTGRES_PORT=5442`, `POSTGRES_PASSWORD=postgres`,
`REDIS_URL=redis://127.0.0.1:6380`, `FRONTEND_URL=http://localhost:3000`, `DISABLE_ENTERPRISE=true`,
`LETTER_OPENER=true` (emails open in the browser and are never sent) and `ANNOTATERB_SKIP_ON_DB_TASKS=1`.

With a copy of real data, switch off its email and WhatsApp credentials before starting Sidekiq,
or it logs in to the real inboxes. After a migration, discard any `db/schema.rb` change that only
reorders columns.

## Server settings that must stay

- `DISABLE_ENTERPRISE=true`. Without it, Chatwoot's enterprise code resets the name, logo and brand
  link settings to "Chatwoot" on the free plan. The `enterprise/` folder also has its own license:
  do not edit it, and do not run it in production without a paid Chatwoot plan.
- The name, logo and link that people see come from the database settings `INSTALLATION_NAME`,
  `BRAND_NAME`, `LOGO`, `LOGO_DARK`, `LOGO_THUMBNAIL`, `BRAND_URL` and `WIDGET_BRAND_URL`.
  `rebrand.sh` only changes the defaults for a new install. An existing database keeps its values.

## Upgrading the old database (October 2022) to v4.20.3

Do not jump straight to v4.20.3. It fails twice: Chatwoot merged its old database steps in v3.6.0,
and one step in v4.1.0 crashes with newer code. Run `bundle exec rails db:chatwoot_prepare` with
each of these releases in turn, each with its own code:

1. `v3.5.2` (49 steps)
2. `v4.1.0` (36 steps)
3. `v4.20.3` (167 steps)

This was tested on a copy of the October 2022 dump on 3 December 2026. All rows and the Ellixar
settings survived. Back up the database first, and keep the background worker (sidekiq)
stopped until the last hop is done.

After the upgrade, run `bundle exec rails runner ellixar/rotate_logins.rb` to give every user a
new password and replace all API tokens.

## Never commit

Database dumps, `.env` files or any other file with passwords or customer data. This repo was
public once with a production dump in it.
