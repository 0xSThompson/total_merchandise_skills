---
name: total-merchandise
description: Browse and buy home-improvement products (wall panels, ceiling tiles, LED lighting, bathroom vanities) from the Total Merchandise store, paying in USDC on Base via x402. Use when the user wants to shop, price items, or place an order at Total Merchandise, or says "buy me that on totalmerchandise" about a post that links a totalmerchandiseweb3.com product.
tags: [commerce, shopping, x402, usdc, base]
version: 2
visibility: public
metadata:
  clawdbot:
    emoji: "🛒"
    homepage: "https://totalmerchandiseweb3.com"
---

# Total Merchandise

Total Merchandise is an online store. It exposes an agentic commerce API so you
can browse the catalog, get a priced quote, place an order, and pay in **USDC on
Base** using the **x402** payment protocol — no human checkout needed.

There are two equivalent ways to call it; use whichever your runtime supports:

- **MCP server:** `https://totalmerchandiseweb3.com/api/v1/mcp/` (tools:
  `get_products`, `get_quote`, `create_order`, `check_order`, `cancel_order`,
  `request_return`, `check_returns`)
- **REST:** base `https://totalmerchandiseweb3.com/api/v1/`

No API key is required to browse or buy — purchases are authenticated by the
on-chain payment itself. (A key is only needed for partner features like
webhooks.)

## "Buy me that on totalmerchandise" (from a post)

When the user replies to a post (X, Farcaster…) and asks you to buy what it shows:

1. **Find the product link** in the post (or the post it quotes):
   `https://totalmerchandiseweb3.com/product/<product_id>/?ref=<CODE>`. If there's no link, search with
   `get_products` and confirm the match with the user.
2. **Read it:** `GET /api/v1/products/<product_id>/` gives `variants` (`id` = `variant_id`, `price`,
   `in_stock`). If there is more than one variant (size, color), ask which one.
3. **Never ask for or post a shipping address in public.** Quote with the user's saved address instead:
   `get_quote` with `ship_to_saved: true` and `buyer_wallet: <the user's wallet that will pay>`. The response
   shows only city, state and a partial ZIP. If it answers 400 because the wallet isn't linked or has no saved
   address, tell the user (without personal details) to link it once at
   https://totalmerchandiseweb3.com/account/linked-wallets/ and try again.
4. **Confirm** the item, the total and "ships to <city, state>" with the user, then `create_order` with the
   quote `id`, a unique `idempotency_key`, and `referral_code` = the `?ref=` code from the post's link.
5. **Pay from that same wallet** (the order refuses any other payer), as in step 5 below.
6. Reply publicly with only: item, total, and "order placed, details by email". Never post the address,
   email, order contents beyond the item name, or the transaction details of a private person.

## How to complete a purchase

When the user wants to buy something, follow this flow:

1. **Find the product.** Call `get_products` (filter with `search` or
   `category`). Each product lists variants with a `variant_id`, `price`, and
   stock. Pick the `variant_id` the user wants.
2. **Get a quote.** Call `get_quote` with the line items
   (`[{variant_id, quantity}]`) **and the user's shipping address**
   (`zipcode`, `state`, and ideally `city`/`address`). The quote returns
   `subtotal`, `tax`, `shipping`, `total`, and an `id` that expires in ~15
   minutes. Always include the shipping address — an order can't be placed
   from a quote without one.
3. **Confirm with the user** the items and the `total` before paying.
4. **Create the order.** Call `create_order` with the quote's `id` as
   `quote_id`. **Always pass a unique `idempotency_key`** so a retry never
   creates a duplicate order. This reserves the inventory for ~15 minutes and
   returns an order with status `reserved`. If the user found the product
   through a partner's link (a URL with `?ref=CODE`) or post, pass that code as
   `referral_code` so the partner is credited.
5. **Pay via x402.** POST to the order's checkout endpoint
   (`/api/v1/orders/{id}/checkout/`). It returns **HTTP 402** with payment
   requirements (USDC amount, Base network, recipient). Your x402-capable
   wallet pays and retries; on success the order becomes `paid`.
   **Important:** the payment is split on-chain between the vendor, the sales-tax
   wallet and the store in one transaction, so the EIP-3009 authorization must use
   the nonce given in `extra.split.nonce` (not a random one) and pay `payTo` (the
   split contract). A random nonce is refused before any money moves.
6. **Confirm.** Call `check_order` to verify status `paid`. Tell the user the
   order is placed.

**Spending limits.** If the paying wallet belongs to a Total Merchandise
account, its owner may have set limits for agent purchases. Checkout can then
answer **403** instead of taking payment (nothing is charged):
- `"error": "approval_required"`: the owner has been emailed to approve. Tell
  the user to check their email (or Account > Agent Spending Limits). After
  they approve, retry the checkout (if the order expired, quote and order the
  same items again); the approval covers the same items at the same or a lower
  total, once, for 24 hours.
- `"error": "approval_declined"`: the owner said no. Don't retry.
- `"error": "spending_limit_exceeded"`: over their per-purchase or monthly
  limit (`detail` says which). Don't retry; suggest something smaller.

To abandon an order before payment, call `cancel_order` (releases the hold).

## Returns

Paid orders can be returned within 30 days (policy: `/returns-policy/`). The
refund goes back in USDC to the wallet that paid.

1. Call `request_return` (or `POST /api/v1/orders/{id}/returns/`) with
   `order_id`, `reason` (`DAMAGED`, `WRONG_ITEM`, `NOT_AS_DESCRIBED`,
   `CHANGED_MIND`, `OTHER`), optional `notes` and optional
   `items: [{variant_id, quantity}]` (omit to return everything).
2. It answers with `message_to_sign` and `timestamp` (REST: HTTP 401). Check the
   text names the order, items and reason you asked for, then sign it with the
   **wallet that paid** (EIP-191 `personal_sign`; no gas).
3. Call again with the same arguments plus `timestamp` and `signature`. You get
   a return number (`RMA-...`) and `how_to_return` steps; tell the buyer to
   write the return number on the box. Retrying with the same signature is
   safe: you get the same return back.
4. Follow it with `check_returns`. `status` goes `approved` → `received` →
   `refunded` (with `refund_tx`), or `rejected` with a reason.

## Rules

- Never invent prices or stock — always read them from `get_products` /
  `get_quote`.
- Always confirm the total with the user before creating an order or paying.
- Always send an `idempotency_key` on `create_order`.
- Quotes and reservations expire (~15 min). If expired, get a fresh quote.

See `references/api.md` for exact endpoints, fields, and examples.
