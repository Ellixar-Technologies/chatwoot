#!/usr/bin/env bash
# Puts the Ellixar Chat branding on top of Chatwoot.
# Run it after every merge from Chatwoot. Running it twice changes nothing.
#
#   ./ellixar/rebrand.sh
#
# It changes only these things:
#   1. Logos and icons in public/ (copied from ellixar/assets).
#   2. The default name and brand link for new installs (config/installation_config.yml).
#   3. The word "Chatwoot" in text people read: translations, page and email templates,
#      and the app manifest. Ruby code such as Chatwoot.config is left alone.
#   4. The browser theme color.
#
# It does not touch the enterprise/ folder. Run the server with DISABLE_ENTERPRISE=true,
# or Chatwoot resets the name and logo settings to "Chatwoot" (see ellixar/README.md).

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KIT="$ROOT/ellixar"
cd "$ROOT"

export BRAND_NAME='Ellixar Chat'
export BRAND_URL='https://chat.ellixar.com'
export BRAND_COLOR='#EBB22F'
UPSTREAM_COLOR='#2781F6'

echo "1. Logos and icons"
cp "$KIT"/assets/brand-assets/*.svg public/brand-assets/
cp "$KIT"/assets/icons/*.png "$KIT"/assets/icons/favicon.ico public/

echo "2. Default settings for new installs"
perl -0pi -e '
  s/(- name: (?:INSTALLATION_NAME|BRAND_NAME)\n  value: )'"'"'Chatwoot'"'"'/$1'"'"'$ENV{BRAND_NAME}'"'"'/g;
  s/(- name: (?:BRAND_URL|WIDGET_BRAND_URL)\n  value: )'"'"'https:\/\/www\.chatwoot\.com'"'"'/$1'"'"'$ENV{BRAND_URL}'"'"'/g;
' config/installation_config.yml

echo "3. Text people read"
# "Chatwoot" as a whole word, but not when it is Ruby code (Chatwoot.config, Chatwoot::Foo).
# Words like ChatwootApp, chatwoot.com and UPDATE_CHATWOOT do not match.
{
  find app/javascript -path '*/i18n/locale/*' -name '*.json'
  find config/locales -name '*.yml'
  find app/views -name '*.erb' -o -name '*.liquid'
  echo public/manifest.json
} | while IFS= read -r file; do
  if grep -qw 'Chatwoot' "$file"; then
    perl -pi -e 's/\bChatwoot\b(?!\.[a-z_]|::)/$ENV{BRAND_NAME}/g' "$file"
  fi
done

# The Super Admin tab title uses the Rails app's internal name, which is "Chatwoot".
perl -pi -e 's/<%= application_title %>/$ENV{BRAND_NAME}/' app/views/layouts/super_admin/application.html.erb

echo "4. Browser theme color"
perl -pi -e "s/\Q$UPSTREAM_COLOR\E/$BRAND_COLOR/g" public/manifest.json app/views/layouts/vueapp.html.erb

left=$( (grep -rlw 'Chatwoot' app/javascript/*/i18n/locale config/locales 2>/dev/null || true) | wc -l | tr -d ' ')
echo "Done. Translation files that still say Chatwoot: $left"
