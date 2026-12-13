#!/usr/bin/env bash
# M273: Printful order events → printfulOrderWebhook.
#
#   order-webhooks.sh <dev|prod> register         turn the order events on
#   order-webhooks.sh <dev|prod> show             print the store's webhook config
#   order-webhooks.sh <dev|prod> replay <event> <printfulOrderId>
#        send one event to the function, e.g. to backfill an order that shipped
#        before the webhook existed: replay shipment_sent 195160303
#        (safe: the function re-reads the order from Printful and acts only on
#        what Printful says; a repeat does nothing).
#
# Each event is set on its own (POST /v2/webhooks/{event}), so the store's
# default URL and the mockup_task_finished webhook are left untouched.
# Secrets come from Secret Manager; the token is never printed.
set -euo pipefail

env="${1:-}"; cmd="${2:-}"
case "$env" in
  dev) project=roavvy-dev ;;
  prod) project=roavvy-prod ;;
  *) echo "usage: $0 <dev|prod> <register|show|replay <event> <printfulOrderId>>" >&2; exit 2 ;;
esac

EVENTS=(shipment_sent shipment_delivered shipment_returned order_failed order_canceled order_put_hold order_remove_hold)

key="$(gcloud secrets versions access latest --secret=PRINTFUL_API_KEY --project="$project")"
token="$(gcloud secrets versions access latest --secret=PRINTFUL_WEBHOOK_TOKEN --project="$project")"
url="https://us-central1-${project}.cloudfunctions.net/printfulOrderWebhook?t=${token}"

show() {
  curl -fsS -H "Authorization: Bearer $key" https://api.printful.com/v2/webhooks |
    sed -E 's/t=[A-Za-z0-9_-]+/t=***/g'
  echo
}

case "$cmd" in
  register)
    for e in "${EVENTS[@]}"; do
      code="$(curl -sS -o /dev/null -w '%{http_code}' -X POST \
        -H "Authorization: Bearer $key" -H 'Content-Type: application/json' \
        "https://api.printful.com/v2/webhooks/$e" \
        -d "{\"type\":\"$e\",\"url\":\"$url\"}")"
      echo "$e: HTTP $code"
      [ "$code" = 200 ] || exit 1
    done
    show
    ;;
  show) show ;;
  replay)
    event="${3:?event}"; id="${4:?printfulOrderId}"
    curl -sS -w '\nHTTP %{http_code}\n' -X POST -H 'Content-Type: application/json' "$url" \
      -d "{\"type\":\"$event\",\"data\":{\"order\":{\"id\":$id}}}"
    ;;
  *) echo "unknown command: $cmd" >&2; exit 2 ;;
esac
