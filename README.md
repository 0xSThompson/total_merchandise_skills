# Total Merchandise agent skill

A [Bankr](https://bankr.bot)-format skill that lets an AI agent browse and buy from
[Total Merchandise](https://totalmerchandiseweb3.com): home-improvement products (wall panels, ceiling tiles,
LED lighting, bathroom vanities), paid in USDC on Base with x402. No API key needed.

The skill also works with other skill-aware agents: it is just instructions pointing at the store's public
REST and MCP API (`https://totalmerchandiseweb3.com/api/v1/`).

## Install in Bankr

    install the total-merchandise skill from https://github.com/0xSThompson/total_merchandise_skills/tree/main/total-merchandise

Then, for example, reply to a post that links a Total Merchandise product:
"@bankrbot buy me that on totalmerchandise".

## Before buying

- **Link your wallet once** at https://totalmerchandiseweb3.com/account/linked-wallets/ (sign a short message
  with your Bankr wallet). Orders paid from it ship to the saved address on your Total Merchandise account,
  so your address never appears in a public post.
- **Beta:** the store's checkout currently settles on the Base Sepolia test network. Payments from a Base
  mainnet wallet will not complete until the store moves to mainnet.
- Bankr's default spending limit is $500 per transaction; some products cost more.

## Files

- `total-merchandise/SKILL.md`: the skill (what the agent reads)
- `total-merchandise/references/api.md`: endpoint reference
- `total-merchandise/catalog.json`: Bankr catalog metadata

Source of truth: the store's own copy (served at https://totalmerchandiseweb3.com/agents/SKILL.md). This repo
mirrors it.
