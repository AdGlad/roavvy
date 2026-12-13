#!/usr/bin/env bash
# M229 — set the Functions backend secrets in Secret Manager, per project.
#
# Usage:  scripts/secrets/set-secrets.sh roavvy-dev|roavvy-prod
#
# Each command prompts for the value (nothing is echoed or stored in git).
#   roavvy-dev  → the Shopify DEVELOPMENT store + the dev/draft Printful store.
#   roavvy-prod → the live values (today's apps/functions/.env).
#
# A deploy fails if a bound secret is missing, so set all three for a
# project before deploying its functions. Then delete the secret lines from
# apps/functions/.env (the CLI refuses a name that is both an env var and a
# secret). Local emulator: apps/functions/.secret.local (gitignored).
set -euo pipefail

PROJECT="${1:-}"
case "$PROJECT" in
  roavvy-dev|roavvy-prod) ;;
  *) echo "usage: $0 roavvy-dev|roavvy-prod" >&2; exit 64 ;;
esac

SECRETS=(
  SHOPIFY_STOREFRONT_TOKEN   # Storefront API token (getMerchPrices, createMerchCart)
  SHOPIFY_CLIENT_SECRET      # Shopify app client secret (orders/create webhook HMAC)
  PRINTFUL_API_KEY           # Printful token (mockups + orders)
  PRINTFUL_WEBHOOK_TOKEN     # M273: random token in the Printful order-webhook URL (openssl rand -hex 24)
)

for name in "${SECRETS[@]}"; do
  echo "── $name → $PROJECT"
  firebase functions:secrets:set "$name" --project "$PROJECT"
done

echo "Done. Check with: firebase functions:secrets:access NAME --project $PROJECT"
