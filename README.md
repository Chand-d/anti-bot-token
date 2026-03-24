# AntiBotToken

Launch-ready ERC20 showcase built for meme coin and community-token gigs where clients want more than a vanilla deploy.

## What it demonstrates

- Trading gate before launch
- Max wallet and max transaction enforcement
- Buy and sell taxes routed to treasury
- Cooldown on buys
- Address blacklist controls
- Exemption controls for treasury, owner, and operational wallets

## Why it matters for gigs

Most low-end token deployment work is dead. This repo is positioned for the higher-value class of requests that still shows up in crypto freelancing:

- anti-bot launch logic
- tokenomics customization
- treasury routing
- post-launch admin controls

## Contract

- `src/AntiBotToken.sol`: ERC20 with launch protection and configurable tax / limit controls

## Tests

```bash
forge test
```

The test suite covers:

- trading lock before launch
- buy tax and cooldown behavior
- sell tax behavior
- limit enforcement

## Notes

- This contract is a portfolio example, not audited production code.
- Any live deployment should still be reviewed against the target DEX flow, liquidity bootstrap plan, and jurisdiction-specific token requirements.
