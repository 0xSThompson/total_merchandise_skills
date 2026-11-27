# Total Merchandise API reference

Base URL: `https://totalmerchandiseweb3.com/api/v1/`
MCP server: `https://totalmerchandiseweb3.com/api/v1/mcp/`

Auth: none required for catalog reads or purchases (payment authenticates the
buyer). Optional `X-API-Key: <key>` identifies a partner agent and unlocks
webhooks; an invalid key returns 401.

All money values are strings (e.g. `"49.99"`). Prices are USD; payment settles
in USDC on Base.

## MCP tools

| Tool | Arguments | Returns |
|------|-----------|---------|
| `get_products` | `category?`, `search?`, `limit?` (≤100) | `{count, products[]}` |
| `get_quote` | `items: [{variant_id, quantity}]`, `shipping_address?` or `ship_to_saved: true` + `buyer_wallet` | quote object (saved address masked) |
| `create_order` | `quote_id`, `idempotency_key?` | order object |
| `check_order` | `order_id` | order object |
| `cancel_order` | `order_id` | order object (status `cancelled`) |
| `request_return` | `order_id`, `reason`, `items?`, `notes?`, `timestamp?`, `signature?` | without signature: `{signature_required, message_to_sign, timestamp, signer}`; signed: `{order_id, returns[]}` |
| `check_returns` | `order_id` | `{order_id, returns[]}` |

MCP `tools/call` results include `structuredContent` (the object) and a text
copy. Tool-level problems come back with `isError: true`.

## REST endpoints

### Catalog (GET, public)
- `GET /products/?search=&category=&page=` — paginated list. Each product:
  `{id, name, brand, categories[], primary_image, min_price, max_price,
  has_price_range, in_stock}`.
- `GET /products/{id}/` — adds `description`, `variants[]`
  (`{id, sku, price, msrp, stock, in_stock}`), and `images[]`.
- `GET /categories/`.

### Quote
`POST /quotes/`
```json
{ "items": [{"variant_id": 1201, "quantity": 2}],
  "shipping_address": {"zipcode": "10001", "state": "NY", "city": "New York"} }
```
→ `201` `{id, subtotal, tax, shipping, total, currency, line_items[],
expires_at, is_expired}`. `GET /quotes/{id}/` re-reads it.

Ship to a saved address instead (agents acting in public, e.g. "@bankrbot buy me that"):
```json
{ "items": [{"variant_id": 2012, "quantity": 1}], "ship_to_saved": true, "buyer_wallet": "0x..." }
```
Uses the default saved address of the account that linked `buyer_wallet` at `/account/linked-wallets/`.
`shipping_address` in the response is masked: `{saved_address: true, city, state, zipcode: "112**", pay_from}`.
`400` if the wallet isn't linked or the account has no saved address. The order must then be paid from
`buyer_wallet`; any other payer gets `403 {"reason": "payer_mismatch"}`.

### Order
`POST /orders/`  (header `Idempotency-Key: <unique>` recommended)
```json
{ "quote_id": "<uuid>" }
```
→ `201` `{id, status:"reserved", total, reservation_expires_at, line_items[], ...}`.
Re-posting with the same idempotency key returns the original order (`200`).
The quote must be unexpired and include a shipping address.

- `GET /orders/{id}/` — poll status.
- `POST /orders/{id}/cancel/` — cancel + release the inventory hold.

`referral_code` (optional, on `POST /orders/` and the `create_order` tool): the partner code from a
`?ref=CODE` link. The partner earns a share of the merchandise price, paid as its own leg of the USDC split
(out of the store's margin; the price you pay does not change).

### Checkout (x402)
`POST /orders/{id}/checkout/`
- **Without** a `PAYMENT-SIGNATURE` header → `402 Payment Required` with a
  `PAYMENT-REQUIRED` header and body:
  ```json
  { "x402Version": 1,
    "accepts": [{ "scheme": "exact", "network": "eip155:8453",
                  "amount": "<USDC atomic>", "asset": "<USDC contract>",
                  "payTo": "<merchant wallet>", "maxTimeoutSeconds": 900,
                  "extra": {"assetTransferMethod": "eip3009", "name": "USDC", "version": "2"} }] }
  ```
- **With** a valid `PAYMENT-SIGNATURE` (EIP-3009 authorization) → the server
  verifies + settles via the x402 facilitator, the order becomes `paid`, and it
  returns `200` with a `PAYMENT-RESPONSE` header.

An x402-capable client handles the 402 → pay → retry loop automatically.

**Spending limits (403).** When the paying wallet is linked to a customer
account with agent spending limits, checkout checks them before settling:
- `{"error": "approval_required", "detail", "approval": {"id", "status", "amount", "expires_at"}, "next"}`:
  the account owner was emailed. Retry after they approve (24 h window; the
  approval matches the same variant ids and quantities at ≤ the approved total,
  once, and also works for a re-quoted order of the same items).
- `{"error": "approval_declined"}`: declined by the owner.
- `{"error": "spending_limit_exceeded", "detail"}`: over the per-purchase or monthly limit.
Website checkouts by the owner themselves are never limited.

### Returns

- `GET /orders/{id}/returns/` — every return on the order.
- `POST /orders/{id}/returns/` `{ "reason": "DAMAGED", "items": [{"variant_id": 1, "quantity": 1}], "notes": "..." }`
  → `401` with `message_to_sign`, `timestamp`, `signer` (the paying wallet).
  Sign `message_to_sign` with that wallet (EIP-191 `personal_sign`) and POST the same body plus
  `timestamp` and `signature` → `201` `{order_id, returns[]}` (`200` with the same returns on a retry).
  The message is:

  ```
  Total Merchandise return request
  Order: <order id>
  Items: <variant_id>x<qty>,... (or "all")
  Reason: <REASON>
  Timestamp: <unix seconds>
  ```

  Signatures are valid for 10 minutes. Errors: `400` bad input, `403` wrong wallet / tampered /
  expired, `409` not paid, already returned, or past the 30-day window.
- A return object: `return_id`, `status` (`approved`, `received`, `refunded`, `rejected`, `cancelled`),
  `items[]`, `refund_amount`, `refund_method` (`usdc`), `refund_to`, `refund_tx` + `refund_tx_url` once
  refunded, `how_to_return[]`, `rejection_reason`.

## Order lifecycle

```
draft → quoted → reserved → awaiting_payment → paid → fulfilled → shipped → completed
                                   (x402 happens here)        (+ cancelled / expired)
```

## Webhooks (optional, partner-only — needs an API key)

`POST /webhooks/` `{ "url": "...", "event_types": ["order.paid"] }` → returns a
signing `secret` **once**. Deliveries are POSTed to your URL, signed with
HMAC-SHA256 over `"{timestamp}.{body}"`:

- `X-TM-Webhook-Signature: sha256=<hex>`
- `X-TM-Webhook-Timestamp`, `X-TM-Webhook-Event`, `X-TM-Webhook-Id`

Verify by recomputing the HMAC with your secret and comparing.

Events: `order.paid`, `order.fulfilled`, `order.shipped`, `return.requested`,
`return.rejected`, `return.refunded` (return events carry `order_id` plus the return object).
