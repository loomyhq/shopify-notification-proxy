# NotificationProxy

Announces Loomy's Shopify activity on Slack:

* `POST /api/shopify` receives Shopify order webhooks, verifies the Shopify signature and announces the order.
* Every hour it polls the Shopify Admin API and announces every payout that has been paid out since the previous poll,
  together with the money that has not reached the bank yet: the Shopify Payments balance plus the payouts that are scheduled but not yet deposited.
  The first poll runs at boot and only records the payouts that already exist, so payouts paid while the service was down are not announced.

## Environment variables

| Variable             | Required | Default | Description                                                                                          |
| -------------------- | -------- | ------- | ---------------------------------------------------------------------------------------------------- |
| `SLACK_HOOK`         | Yes      | —       | Slack incoming webhook URL the messages are posted to.                                               |
| `SHOPIFY_SHOP`       | Yes      | —       | Shop name: the `<shop>` in `<shop>.myshopify.com`.                                                   |
| `SHOPIFY_API_TOKEN`  | Yes      | —       | Admin API access token with the `read_shopify_payments_accounts` and `read_shopify_payments_payouts` scopes. |
| `SHOPIFY_SECRET_KEY` | Yes      | —       | Secret Shopify signs the webhooks with: the app's API secret key for webhooks the app created, or the signing secret shown under Settings › Notifications › Webhooks for webhooks created there. |
| `PORT`               | No       | `4000`  | Port to listen on.                                                                                   |

The variables are read when the application starts, in every environment except `test`.
A request whose signature does not match `SHOPIFY_SECRET_KEY` is answered with 401 and logged as a warning.
Shopify retries a rejected delivery 8 times over 4 hours and then deletes a subscription that was created through the Admin API,
so fix a wrong secret promptly and re-create the webhook if it disappeared.

## Development

```sh
mix deps.get
mix test
mix credo --strict
SLACK_HOOK=... SHOPIFY_SHOP=... SHOPIFY_API_TOKEN=... SHOPIFY_SECRET_KEY=... mix run --no-halt
```

In Shopify, subscribe the `orders/create` webhook to `https://<host>/api/shopify`.

## Deployment

CI builds the `Dockerfile` into a release image on every push, tagged with the branch and commit;
only pushes to `main` update the `latest` tag that `docker compose up -d` runs.
The container reads the environment variables above from the shell that starts it.

Upgrading from the Phoenix version: `SHOPIFY_SECRET_KEY` is new and required;
`SHOPIFY_API_KEY`, `SECRET_KEY_BASE`, `PHX_HOST`, `PHX_SERVER` and `DNS_CLUSTER_QUERY` are no longer read.
